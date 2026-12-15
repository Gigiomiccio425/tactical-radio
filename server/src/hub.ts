import type { Server } from 'node:http';
import type { Server as HttpsServer } from 'node:https';
import { WebSocket, WebSocketServer, type RawData } from 'ws';
import { verifyConsoleTicket, verifyDeviceToken } from './auth';
import { clientMessageSchema } from './protocol';
import type { PushService } from './push';
import { CONSOLE_DEVICE_ID, type JsonStore } from './store';
import type {
  AuditEvent,
  Channel,
  Device,
  Envelope,
  Incident,
  IncidentCategory,
  IncidentDisposition,
  IncidentPriority,
  IncidentStatus,
  MemberView,
  SosEvent,
  StoredMessage,
  TacticalStatus,
} from './types';
import { toPublicDevice } from './types';

const AUTH_TIMEOUT_MS = 15_000;
const TALK_TIMEOUT_MS = 6_000;
const HEARTBEAT_MS = 30_000;
const MAX_RATE_PER_SECOND = 90;

const INCIDENT_STATUS_LABEL: Record<IncidentStatus, string> = {
  new: 'NUOVA',
  assigned: 'ASSEGNATA',
  enroute: 'IN ROUTE',
  onscene: 'SUL POSTO',
  closed: 'CHIUSA',
};

const DISPOSITION_LABEL: Record<IncidentDisposition, string> = {
  resolved: 'RISOLTA',
  false_alarm: 'FALSO ALLARME',
  transferred: 'TRASFERITA',
  no_action: 'NESSUNA AZIONE',
  other: 'ALTRO',
};

interface Talker {
  deviceId: string;
  callsign: string;
  priority: boolean;
  timer: NodeJS.Timeout;
}

interface DirectTalker {
  fromDeviceId: string;
  toDeviceId: string;
  callsign: string;
  timer: NodeJS.Timeout;
}

interface Conn {
  socket: WebSocket;
  device?: Device;
  channels: Set<string>;
  status: TacticalStatus;
  transmit?: {
    channelId: string;
    timer: NodeJS.Timeout;
    startedAt: number;
  };
  directTransmit?: {
    toDeviceId: string;
    timer: NodeJS.Timeout;
  };
  authTimer?: NodeJS.Timeout;
  rateWindow: number;
  rateCount: number;
  alive: boolean;
}

export interface HubOptions {
  serverName: string;
}

export class RelayHub {
  private readonly wss: WebSocketServer;
  private readonly conns = new Map<WebSocket, Conn>();
  private readonly online = new Map<string, Set<WebSocket>>();
  private readonly statuses = new Map<string, TacticalStatus>();
  private readonly batteries = new Map<string, number>();
  // PTT full-duplex: più operatori possono trasmettere sullo stesso canale.
  // La mappa è canale -> dispositivo -> talker.
  private readonly talkers = new Map<string, Map<string, Talker>>();
  // Chiamate dirette 1:1. Chiave: dispositivo chiamante -> dispositivo
  // chiamato. Una sola trasmissione diretta per dispositivo alla volta.
  private readonly directTalkers = new Map<string, DirectTalker>();
  // Stato dentro/fuori per coppia zona-unità: evita avvisi ripetuti.
  private readonly zonePresence = new Map<string, boolean>();
  private readonly heartbeat: NodeJS.Timeout;
  private closed = false;

  constructor(
    server: Server | HttpsServer,
    private readonly store: JsonStore,
    private readonly push: PushService,
    private readonly options: HubOptions,
  ) {
    this.wss = new WebSocketServer({ server, path: '/ws', maxPayload: 64 * 1024 });
    this.wss.on('connection', (socket) => {
      try {
        this.onConnection(socket);
      } catch (error) {
        console.error('[hub] errore durante la connessione:', error);
        socket.terminate();
      }
    });
    this.heartbeat = setInterval(() => this.pingAll(), HEARTBEAT_MS);
    this.heartbeat.unref();
  }

  isOnline(deviceId: string): boolean {
    const sockets = this.online.get(deviceId);
    return Boolean(sockets && sockets.size > 0);
  }

  onlineCount(): number {
    return this.online.size;
  }

  async close(): Promise<void> {
    if (this.closed) {
      return;
    }
    this.closed = true;
    clearInterval(this.heartbeat);
    for (const byDevice of this.talkers.values()) {
      for (const talker of byDevice.values()) {
        clearTimeout(talker.timer);
      }
    }
    this.talkers.clear();
    for (const talker of this.directTalkers.values()) {
      clearTimeout(talker.timer);
    }
    this.directTalkers.clear();
    for (const conn of this.conns.values()) {
      if (conn.authTimer) {
        clearTimeout(conn.authTimer);
      }
      if (conn.transmit) {
        clearTimeout(conn.transmit.timer);
      }
      conn.socket.terminate();
    }
    this.conns.clear();
    await new Promise<void>((resolve) => {
      this.wss.close(() => resolve());
    });
  }

  disconnectDevice(deviceId: string): void {
    for (const [socket, conn] of this.conns) {
      if (conn.device?.id === deviceId) {
        socket.close(4003, 'revoked');
      }
    }
  }

  /** Una postazione eliminata non deve restare nella lista delle unità. */
  announceDeviceRemoved(deviceId: string): void {
    this.broadcast({ type: 'presence_removed', deviceId });
  }

  announceChannel(channel: Channel): void {
    this.broadcast({ type: 'channel_created', channel });
  }

  /**
   * Riallinea i canali delle connessioni e ripubblica la presenza dopo una
   * modifica di operatore o canali: i dispositivi già online devono perdere
   * i canali rimossi e acquisire quelli aggiunti senza rifare il pairing.
   */
  refreshPresence(): void {
    for (const conn of this.conns.values()) {
      const device = conn.device;
      if (!device) {
        continue;
      }
      const fresh = this.store.findDevice(device.id);
      if (!fresh || fresh.revoked) {
        conn.socket.close(4003, 'revoked');
        continue;
      }
      conn.device = fresh;
      conn.channels = new Set(
        fresh.channels.filter((channelId) => Boolean(this.store.findChannel(channelId))),
      );
      if (this.isOnline(fresh.id)) {
        this.broadcast({ type: 'presence', member: this.memberView(fresh) });
      }
    }
  }

  createSosFromDevice(
    device: Device,
    input: { lat?: number; lng?: number; accuracy?: number; message?: string },
  ): SosEvent {
    const event = this.store.addSos({
      deviceId: device.id,
      callsign: device.callsign,
      ...(input.lat !== undefined ? { lat: input.lat } : {}),
      ...(input.lng !== undefined ? { lng: input.lng } : {}),
      ...(input.accuracy !== undefined ? { accuracy: input.accuracy } : {}),
      ...(input.message ? { message: input.message.slice(0, 240) } : {}),
    });

    this.broadcast({ type: 'sos', event });
    this.recordAudit({
      category: 'sos',
      action: 'created',
      actor: device.callsign,
      deviceId: device.id,
      text: `SOS da ${device.callsign}${input.message ? ' · ' + input.message.slice(0, 100) : ''}`,
    });
    const targets = this.push.targetsFromDevices(
      this.store.listDevices().filter((candidate) => candidate.pushToken),
      device.id,
    );
    void this.push.send(targets, {
      title: `SOS · ${device.callsign}`,
      body: input.message?.slice(0, 120) || 'Richiesta di soccorso',
      data: {
        type: 'sos',
        sosId: event.id,
      },
    });
    return event;
  }

  acknowledgeSos(
    device: Device,
    sosId: string,
  ): { event: SosEvent; alreadyAcknowledged: boolean } | null {
    const existing = this.store.findSos(sosId);
    if (!existing || existing.status !== 'active') {
      return null;
    }
    const alreadyAcknowledged = existing.acknowledgedBy.includes(device.id);
    const event = this.store.acknowledgeSos(sosId, device.id) ?? existing;
    if (!alreadyAcknowledged) {
      this.broadcast({
        type: 'sos_ack',
        sosId,
        deviceId: device.id,
        callsign: device.callsign,
        acknowledgedBy: event.acknowledgedBy,
      });
      this.recordAudit({
        category: 'sos',
        action: 'ack',
        actor: device.callsign,
        deviceId: device.id,
        text: `${device.callsign} ha preso in carico il SOS di ${event.callsign}`,
      });
    }
    return { event, alreadyAcknowledged };
  }

  resolveSos(device: Device, sosId: string): SosEvent | null {
    const event = this.store.findSos(sosId);
    if (!event || event.status !== 'active') {
      return null;
    }
    if (
      event.deviceId !== device.id &&
      device.role !== 'commander' &&
      device.role !== 'dispatcher'
    ) {
      throw new Error('forbidden');
    }
    return this.finishSos(sosId, device.callsign);
  }

  resolveSosAsAdmin(sosId: string): SosEvent | null {
    return this.finishSos(sosId, 'ADMIN');
  }

  private finishSos(sosId: string, resolvedBy: string): SosEvent | null {
    const target = this.store.findSos(sosId);
    const resolved = this.store.resolveSos(sosId, resolvedBy);
    if (!resolved) {
      return null;
    }
    this.broadcast({
      type: 'sos_resolved',
      sosId,
      resolvedBy,
      resolvedAt: resolved.resolvedAt ?? new Date().toISOString(),
    });
    this.recordAudit({
      category: 'sos',
      action: 'resolved',
      actor: resolvedBy,
      ...(target ? { deviceId: target.deviceId } : {}),
      text: `SOS${target ? ' di ' + target.callsign : ''} chiuso da ${resolvedBy}`,
    });
    return resolved;
  }

  private onConnection(socket: WebSocket): void {
    const conn: Conn = {
      socket,
      channels: new Set(),
      status: '10-8',
      rateWindow: Date.now(),
      rateCount: 0,
      alive: true,
    };
    this.conns.set(socket, conn);
    conn.authTimer = setTimeout(() => {
      if (!conn.device) {
        socket.close(4001, 'auth timeout');
      }
    }, AUTH_TIMEOUT_MS);
    conn.authTimer.unref();

    socket.on('pong', () => {
      conn.alive = true;
    });
    socket.on('message', (data: RawData) => {
      // Un handler che lancia non deve abbattere il processo: la connessione
      // riceve un errore e il relay continua a servire gli altri dispositivi.
      try {
        this.onRaw(conn, data);
      } catch (error) {
        this.handleHandlerError(conn, error);
      }
    });
    socket.on('close', () => {
      try {
        this.onClose(conn);
      } catch (error) {
        console.error('[hub] errore in chiusura connessione:', error);
      }
    });
    socket.on('error', () => {
      /* 'close' follows and cleans up */
    });
  }

  private onRaw(conn: Conn, data: RawData): void {
    const now = Date.now();
    if (now - conn.rateWindow > 1000) {
      conn.rateWindow = now;
      conn.rateCount = 0;
    }
    conn.rateCount += 1;
    if (conn.rateCount > MAX_RATE_PER_SECOND) {
      this.sendError(conn, 'rate_limited', 'Troppi messaggi al secondo');
      return;
    }

    const text = Buffer.isBuffer(data)
      ? data.toString('utf8')
      : Array.isArray(data)
        ? Buffer.concat(data).toString('utf8')
        : Buffer.from(data).toString('utf8');
    if (text.length > 32 * 1024) {
      conn.socket.close(1009, 'message too large');
      return;
    }

    let parsedJson: unknown;
    try {
      parsedJson = JSON.parse(text);
    } catch {
      this.sendError(conn, 'bad_message', 'JSON non valido');
      return;
    }
    const parsed = clientMessageSchema.safeParse(parsedJson);
    if (!parsed.success) {
      this.sendError(conn, 'bad_message', 'Messaggio non valido');
      return;
    }
    const message = parsed.data;

    if (message.type === 'auth') {
      this.handleAuth(conn, message.token);
      return;
    }
    if (message.type === 'console_auth') {
      this.handleConsoleAuth(conn, message.ticket);
      return;
    }
    if (!conn.device) {
      this.sendError(conn, 'not_authed', 'Autenticazione richiesta');
      conn.socket.close(4003, 'not authenticated');
      return;
    }

    switch (message.type) {
      case 'ping':
        this.send(conn, { type: 'pong', at: Date.now() });
        break;
      case 'join_channel':
        this.joinChannel(conn, message.channelId);
        break;
      case 'leave_channel':
        this.leaveChannel(conn, message.channelId);
        break;
      case 'ptt_start':
        this.startPtt(conn, message.channelId, message.priority === true);
        break;
      case 'ptt_end':
        this.stopPtt(conn, message.channelId);
        break;
      case 'audio':
        this.relayAudio(conn, message.channelId, message.seq, message.envelope);
        break;
      case 'message':
        this.relayMessage(conn, message.channelId, message.envelope);
        break;
      case 'direct_message':
        this.relayDirectMessage(conn, message.toDeviceId, message.envelope);
        break;
      case 'direct_history':
        this.sendDirectHistory(conn, message.toDeviceId, message.limit ?? 60);
        break;
      case 'direct_ptt_start':
        this.startDirectPtt(conn, message.toDeviceId);
        break;
      case 'direct_ptt_end':
        this.stopDirectPtt(conn, message.toDeviceId);
        break;
      case 'direct_audio':
        this.relayDirectAudio(conn, message.toDeviceId, message.seq, message.envelope);
        break;
      case 'incident_create':
        this.createIncident(conn, message);
        break;
      case 'incident_update':
        this.updateIncident(conn, message);
        break;
      case 'incident_assign':
        this.assignIncident(conn, message);
        break;
      case 'incident_note':
        this.addIncidentNote(conn, message);
        break;
      case 'dispatch_broadcast':
        this.broadcastDispatch(conn, message.text);
        break;
      case 'location':
        this.relayLocation(conn, message);
        break;
      case 'status':
        this.relayStatus(conn, message.status);
        break;
      case 'sos':
        this.createSosFromDevice(conn.device, message);
        break;
      case 'sos_ack':
        this.handleSosAck(conn, message.sosId);
        break;
      case 'sos_resolve':
        this.handleSosResolve(conn, message.sosId);
        break;
      default:
        this.sendError(conn, 'bad_message', 'Tipo non gestito');
    }
  }

  private handleAuth(conn: Conn, token: string): void {
    if (conn.device) {
      return;
    }
    const payload = verifyDeviceToken(this.store.metaData.secret, token);
    if (!payload) {
      this.sendError(conn, 'unauthorized', 'Token non valido o scaduto');
      conn.socket.close(4003, 'unauthorized');
      return;
    }
    const device = this.store.findDevice(payload.sub);
    if (!device || device.revoked) {
      this.sendError(conn, 'unauthorized', 'Dispositivo non autorizzato');
      conn.socket.close(4003, 'unauthorized');
      return;
    }
    this.establishDevice(conn, device);
  }

  /** La console web entra come postazione dispatcher CENTRALE. */
  private handleConsoleAuth(conn: Conn, ticket: string): void {
    if (conn.device) {
      return;
    }
    const payload = verifyConsoleTicket(this.store.metaData.secret, ticket);
    if (!payload || payload.sub !== CONSOLE_DEVICE_ID) {
      this.sendError(conn, 'unauthorized', 'Biglietto console non valido o scaduto');
      conn.socket.close(4003, 'unauthorized');
      return;
    }
    const device = this.store.findDevice(payload.sub);
    if (!device || device.revoked || device.role !== 'dispatcher') {
      this.sendError(conn, 'unauthorized', 'Postazione CENTRALE non disponibile');
      conn.socket.close(4003, 'unauthorized');
      return;
    }
    this.establishDevice(conn, device);
  }

  private establishDevice(conn: Conn, device: Device): void {
    conn.device = device;
    if (conn.authTimer) {
      clearTimeout(conn.authTimer);
      conn.authTimer = undefined;
    }
    this.statuses.set(device.id, this.statuses.get(device.id) ?? '10-8');
    this.store.touchDevice(device.id);
    for (const channelId of device.channels) {
      if (this.store.findChannel(channelId)) {
        conn.channels.add(channelId);
      }
    }
    let sockets = this.online.get(device.id);
    if (!sockets) {
      sockets = new Set();
      this.online.set(device.id, sockets);
    }
    sockets.add(conn.socket);

    this.send(conn, {
      type: 'auth_ok',
      device: toPublicDevice(device),
      server: {
        name: this.options.serverName,
      },
      channels: this.store.listChannels(),
      members: this.store.listDevices().map((candidate) => this.memberView(candidate)),
      incidents: this.incidentSnapshot(),
      activeSos: this.store.activeSos(),
      serverTime: new Date().toISOString(),
    });
    this.broadcast({ type: 'presence', member: this.memberView(device) });
  }

  /** Vista omogenea delle unità per la console web. */
  memberViews(): MemberView[] {
    return this.store.listDevices().map((device) => this.memberView(device));
  }

  private joinChannel(conn: Conn, channelId: string): void {
    const device = conn.device;
    if (!device) {
      return;
    }
    const channel = this.store.findChannel(channelId);
    if (!channel) {
      this.sendError(conn, 'unknown_channel', 'Canale inesistente');
      return;
    }
    if (!conn.channels.has(channel.id)) {
      conn.channels.add(channel.id);
      this.store.addChannelToDevice(device.id, channel.id);
    }
    this.send(conn, {
      type: 'channel_joined',
      channel,
      members: this.membersOfChannel(channel.id),
      messages: this.store.messagesForChannel(channel.id, 80),
    });
    this.broadcast({ type: 'presence', member: this.memberView(device) });
  }

  private leaveChannel(conn: Conn, channelId: string): void {
    const device = conn.device;
    if (!device) {
      return;
    }
    conn.channels.delete(channelId);
    this.store.removeChannelFromDevice(device.id, channelId);
    this.send(conn, { type: 'channel_left', channelId });
    this.broadcast({ type: 'presence', member: this.memberView(device) });
  }

  private startPtt(conn: Conn, channelId: string, requestedPriority: boolean): void {
    const device = conn.device;
    if (!device) {
      return;
    }
    if (!conn.channels.has(channelId) || !this.store.findChannel(channelId)) {
      this.sendError(conn, 'not_member', 'Non sei iscritto a questo canale');
      return;
    }
    const wantsPriority =
      requestedPriority &&
      (device.role === 'commander' || device.role === 'dispatcher');
    // Un dispositivo usa un solo microfono alla volta: se stava trasmettendo
    // su un altro canale, chiude quella trasmissione.
    if (conn.transmit && conn.transmit.channelId !== channelId) {
      this.endTalker(conn.transmit.channelId, device.id, 'released');
    }

    let byDevice = this.talkers.get(channelId);
    if (byDevice?.has(device.id)) {
      return;
    }
    if (!byDevice) {
      byDevice = new Map<string, Talker>();
      this.talkers.set(channelId, byDevice);
    }
    const timer = this.watchdog(channelId, device.id);
    const talker: Talker = {
      deviceId: device.id,
      callsign: device.callsign,
      priority: wantsPriority,
      timer,
    };
    byDevice.set(device.id, talker);
    conn.transmit = {
      channelId,
      timer,
      startedAt: Date.now(),
    };
    this.broadcastChannel(channelId, {
      type: 'ptt_start',
      channelId,
      talker: {
        deviceId: device.id,
        callsign: device.callsign,
      },
      priority: wantsPriority,
      since: new Date().toISOString(),
    });
  }

  private stopPtt(conn: Conn, channelId: string): void {
    if (!conn.device) {
      return;
    }
    this.endTalker(channelId, conn.device.id, 'released');
  }

  private endTalker(channelId: string, deviceId: string, reason: string): void {
    const byDevice = this.talkers.get(channelId);
    const talker = byDevice?.get(deviceId);
    if (!byDevice || !talker) {
      return;
    }
    byDevice.delete(deviceId);
    if (byDevice.size === 0) {
      this.talkers.delete(channelId);
    }
    clearTimeout(talker.timer);
    for (const conn of this.conns.values()) {
      if (
        conn.device?.id === deviceId &&
        conn.transmit?.channelId === channelId
      ) {
        clearTimeout(conn.transmit.timer);
        conn.transmit = undefined;
      }
    }
    this.broadcastChannel(channelId, {
      type: 'ptt_end',
      channelId,
      deviceId: talker.deviceId,
      callsign: talker.callsign,
      reason,
    });
  }

  private watchdog(channelId: string, deviceId: string): NodeJS.Timeout {
    const timer = setTimeout(() => {
      this.endTalker(channelId, deviceId, 'timeout');
    }, TALK_TIMEOUT_MS);
    timer.unref();
    return timer;
  }

  private relayAudio(conn: Conn, channelId: string, seq: number, envelope: Envelope): void {
    const device = conn.device;
    if (!device) {
      return;
    }
    const talker = this.talkers.get(channelId)?.get(device.id);
    if (!talker || conn.transmit?.channelId !== channelId) {
      this.sendError(conn, 'not_transmitting', 'Non stai trasmettendo su questo canale');
      return;
    }
    if (Buffer.byteLength(envelope.ciphertext, 'base64') > 8192) {
      this.sendError(conn, 'bad_message', 'Frame audio troppo grande');
      return;
    }
    clearTimeout(talker.timer);
    talker.timer = this.watchdog(channelId, device.id);
    this.broadcastChannel(
      channelId,
      {
        type: 'audio',
        channelId,
        from: device.id,
        callsign: device.callsign,
        seq,
        envelope,
        sentAt: new Date().toISOString(),
      },
      device.id,
    );
  }

  private relayMessage(conn: Conn, channelId: string, envelope: Envelope): void {
    const device = conn.device;
    if (!device) {
      return;
    }
    const channel = this.store.findChannel(channelId);
    if (!channel) {
      this.sendError(conn, 'unknown_channel', 'Canale inesistente');
      return;
    }
    if (!conn.channels.has(channelId)) {
      this.sendError(conn, 'not_member', 'Non sei iscritto a questo canale');
      return;
    }
    const stored = this.store.addMessage({
      channelId,
      fromDeviceId: device.id,
      fromCallsign: device.callsign,
      envelope,
    });
    this.broadcastChannel(channelId, { type: 'message', message: stored });

    const targets = this.push.targetsFromDevices(
      this.store
        .listDevices()
        .filter(
          (candidate) =>
            candidate.channels.includes(channelId) && !this.isOnline(candidate.id),
        ),
      device.id,
    );
    if (targets.length > 0) {
      void this.push.send(targets, {
        title: `${device.callsign} · ${channel.name}`,
        body: 'Nuovo messaggio cifrato',
        data: {
          type: 'message',
          channelId,
          messageId: stored.id,
        },
      });
    }
  }

  private canDispatch(device: Device): boolean {
    return device.role === 'commander' || device.role === 'dispatcher';
  }

  /** All'auth manda prima le chiamate aperte, poi le chiuse più recenti. */
  private incidentSnapshot(limit = 80): Incident[] {
    const incidents = this.store.listIncidents();
    const open = incidents.filter((incident) => incident.status !== 'closed');
    const closed = incidents.filter((incident) => incident.status === 'closed');
    return [...open, ...closed].slice(0, limit);
  }

  private createIncident(
    conn: Conn,
    input: {
      title: string;
      category: IncidentCategory;
      priority: IncidentPriority;
      summary?: string;
      lat?: number;
      lng?: number;
      locationLabel?: string;
    },
  ): void {
    const device = conn.device;
    if (!device) {
      return;
    }
    if (!this.canDispatch(device)) {
      this.sendError(conn, 'forbidden', 'Solo la centrale può aprire una chiamata');
      return;
    }
    if ((input.lat === undefined) !== (input.lng === undefined)) {
      this.sendError(conn, 'bad_message', 'Coordinate incomplete');
      return;
    }
    const incident = this.store.createIncident(input, device);
    this.broadcast({ type: 'incident_created', incident });
    this.recordAudit({
      category: 'incident',
      action: 'created',
      actor: device.callsign,
      incidentId: incident.id,
      text: `${incident.id} aperta · ${incident.title} (${incident.priority})`,
    });
  }

  private updateIncident(
    conn: Conn,
    input: {
      incidentId: string;
      title?: string;
      priority?: IncidentPriority;
      status?: IncidentStatus;
      disposition?: IncidentDisposition | null;
      summary?: string;
      lat?: number;
      lng?: number;
      locationLabel?: string;
    },
  ): void {
    const device = conn.device;
    if (!device) {
      return;
    }
    if (!this.canDispatch(device)) {
      this.sendError(conn, 'forbidden', 'Solo la centrale può aggiornare una chiamata');
      return;
    }
    if ((input.lat === undefined) !== (input.lng === undefined)) {
      this.sendError(conn, 'bad_message', 'Coordinate incomplete');
      return;
    }
    const existing = this.store.findIncident(input.incidentId);
    const before = existing
      ? {
          status: existing.status,
          priority: existing.priority,
          disposition: existing.disposition,
        }
      : null;
    const incident = this.store.updateIncident(input.incidentId, {
      ...(input.title !== undefined ? { title: input.title } : {}),
      ...(input.priority !== undefined ? { priority: input.priority } : {}),
      ...(input.status !== undefined ? { status: input.status } : {}),
      ...(input.disposition !== undefined ? { disposition: input.disposition } : {}),
      ...(input.summary !== undefined ? { summary: input.summary } : {}),
      ...(input.lat !== undefined && input.lng !== undefined
        ? { lat: input.lat, lng: input.lng }
        : {}),
      ...(input.locationLabel !== undefined
        ? { locationLabel: input.locationLabel }
        : {}),
    });
    if (!incident) {
      this.sendError(conn, 'incident_not_found', 'Chiamata inesistente');
      return;
    }
    this.broadcast({ type: 'incident_updated', incident });
    let text = `${incident.id} aggiornata`;
    let action = 'updated';
    if (before && before.status !== incident.status) {
      action = 'status';
      text = `${incident.id} · stato ${INCIDENT_STATUS_LABEL[incident.status]}`;
    } else if (before && before.priority !== incident.priority) {
      action = 'priority';
      text = `${incident.id} · priorità ${incident.priority}`;
    } else if (incident.disposition && (!before || before.disposition !== incident.disposition)) {
      action = 'disposition';
      text = `${incident.id} · esito ${DISPOSITION_LABEL[incident.disposition]}`;
    }
    this.recordAudit({
      category: 'incident',
      action,
      actor: device.callsign,
      incidentId: incident.id,
      text,
    });
  }

  private assignIncident(
    conn: Conn,
    input: { incidentId: string; deviceIds: string[] },
  ): void {
    const device = conn.device;
    if (!device) {
      return;
    }
    if (!this.canDispatch(device)) {
      this.sendError(conn, 'forbidden', 'Solo la centrale può assegnare le unità');
      return;
    }
    for (const deviceId of input.deviceIds) {
      const target = this.store.findDevice(deviceId);
      if (!target || target.revoked) {
        this.sendError(conn, 'unknown_device', 'Unità non trovata');
        return;
      }
    }
    const existing = this.store.findIncident(input.incidentId);
    const previous = new Set(existing?.assignedDeviceIds ?? []);
    const incident = this.store.assignIncident(input.incidentId, input.deviceIds);
    if (!incident) {
      this.sendError(conn, 'incident_not_found', 'Chiamata inesistente');
      return;
    }
    this.broadcast({ type: 'incident_updated', incident });
    const added = incident.assignedDeviceIds.filter((id) => !previous.has(id));
    if (added.length > 0) {
      const callsigns = added
        .map((id) => this.store.findDevice(id)?.callsign ?? id.slice(0, 8))
        .join(' / ');
      this.recordAudit({
        category: 'incident',
        action: 'assigned',
        actor: device.callsign,
        incidentId: incident.id,
        text: `${incident.id} · unità assegnate: ${callsigns}`,
      });
    }
  }

  private addIncidentNote(
    conn: Conn,
    input: { incidentId: string; text: string },
  ): void {
    const device = conn.device;
    if (!device) {
      return;
    }
    if (!this.canDispatch(device)) {
      this.sendError(conn, 'forbidden', 'Solo la centrale può aggiornare la cronologia');
      return;
    }
    const incident = this.store.addIncidentNote(input.incidentId, device, input.text);
    if (!incident) {
      this.sendError(conn, 'incident_not_found', 'Chiamata inesistente');
      return;
    }
    this.broadcast({ type: 'incident_updated', incident });
    this.recordAudit({
      category: 'incident',
      action: 'note',
      actor: device.callsign,
      incidentId: incident.id,
      text: `${incident.id} · nota: ${input.text.trim().slice(0, 120)}`,
    });
  }

  private broadcastDispatch(conn: Conn, text: string): void {
    const device = conn.device;
    if (!device) {
      return;
    }
    if (!this.canDispatch(device)) {
      this.sendError(conn, 'forbidden', 'Solo la centrale può trasmettere a tutte le unità');
      return;
    }
    const clean = text.trim().slice(0, 240);
    this.broadcast({
      type: 'dispatch_broadcast',
      text: clean,
      fromDeviceId: device.id,
      fromCallsign: device.callsign,
      at: new Date().toISOString(),
    });
    this.recordAudit({
      category: 'dispatch',
      action: 'broadcast',
      actor: device.callsign,
      text: `Broadcast: ${clean}`,
    });
  }

  private directTarget(conn: Conn, targetId: string): Device | null {
    const device = conn.device;
    if (!device) {
      return null;
    }
    if (targetId === device.id) {
      this.sendError(conn, 'unknown_device', 'Non puoi chiamare te stesso');
      return null;
    }
    const target = this.store.findDevice(targetId);
    if (!target || target.revoked) {
      this.sendError(conn, 'unknown_device', 'Operatore non trovato');
      return null;
    }
    return target;
  }

  private relayDirectMessage(conn: Conn, toDeviceId: string, envelope: Envelope): void {
    const device = conn.device;
    if (!device) {
      return;
    }
    const target = this.directTarget(conn, toDeviceId);
    if (!target) {
      return;
    }
    if (Buffer.byteLength(envelope.ciphertext, 'base64') > 12000) {
      this.sendError(conn, 'bad_message', 'Messaggio diretto troppo grande');
      return;
    }
    const stored = this.store.addDirectMessage({
      fromDeviceId: device.id,
      toDeviceId: target.id,
      fromCallsign: device.callsign,
      envelope,
    });
    const event = { type: 'direct_message', message: stored };
    // Il mittente riceve l'eco: tutti i suoi dispositivi restano allineati.
    this.sendToDevice(target.id, event);
    this.sendToDevice(device.id, event);
  }

  private sendDirectHistory(conn: Conn, peerId: string, limit: number): void {
    const device = conn.device;
    if (!device) {
      return;
    }
    const peer = this.directTarget(conn, peerId);
    if (!peer) {
      return;
    }
    this.send(conn, {
      type: 'direct_history',
      peerId: peer.id,
      messages: this.store.directMessagesFor(device.id, peer.id, limit),
    });
  }

  private startDirectPtt(conn: Conn, toDeviceId: string): void {
    const device = conn.device;
    if (!device) {
      return;
    }
    const target = this.directTarget(conn, toDeviceId);
    if (!target) {
      return;
    }
    if (!this.isOnline(target.id)) {
      this.sendError(conn, 'offline', 'Operatore non in linea');
      return;
    }
    const from = device.id;
    const to = target.id;
    if (conn.directTransmit && conn.directTransmit.toDeviceId !== to) {
      this.endDirectTalker(from, conn.directTransmit.toDeviceId, 'released');
    }
    if (this.directTalkers.has(directKey(from, to))) {
      return;
    }
    // Chiamata 1:1: il peer può partecipare a una sola conversazione alla
    // volta, in entrambe le direzioni.
    const peerBusy = [...this.directTalkers.values()].some(
      (talker) => talker.toDeviceId === to || talker.fromDeviceId === to,
    );
    if (peerBusy) {
      this.sendError(conn, 'busy', 'Operatore già in trasmissione');
      return;
    }
    const timer = this.directWatchdog(from, to);
    this.directTalkers.set(directKey(from, to), {
      fromDeviceId: from,
      toDeviceId: to,
      callsign: device.callsign,
      timer,
    });
    conn.directTransmit = { toDeviceId: to, timer };
    const payload = {
      type: 'direct_ptt_start',
      fromDeviceId: from,
      toDeviceId: to,
      callsign: device.callsign,
      since: new Date().toISOString(),
    };
    this.sendToDevice(to, payload);
    // Ack solo alla connessione che ha aperto il microfono: gli altri
    // dispositivi dello stesso operatore non devono catturare audio.
    this.send(conn, payload);
  }

  private stopDirectPtt(conn: Conn, toDeviceId: string): void {
    const device = conn.device;
    if (!device) {
      return;
    }
    this.endDirectTalker(device.id, toDeviceId, 'released');
  }

  private endDirectTalker(fromDeviceId: string, toDeviceId: string, reason: string): void {
    const key = directKey(fromDeviceId, toDeviceId);
    const talker = this.directTalkers.get(key);
    if (!talker) {
      return;
    }
    this.directTalkers.delete(key);
    clearTimeout(talker.timer);
    for (const conn of this.conns.values()) {
      if (
        conn.device?.id === fromDeviceId &&
        conn.directTransmit?.toDeviceId === toDeviceId
      ) {
        clearTimeout(conn.directTransmit.timer);
        conn.directTransmit = undefined;
      }
    }
    const payload = {
      type: 'direct_ptt_end',
      fromDeviceId,
      toDeviceId,
      callsign: talker.callsign,
      reason,
    };
    this.sendToDevice(fromDeviceId, payload);
    this.sendToDevice(toDeviceId, payload);
  }

  private directWatchdog(fromDeviceId: string, toDeviceId: string): NodeJS.Timeout {
    const timer = setTimeout(() => {
      this.endDirectTalker(fromDeviceId, toDeviceId, 'timeout');
    }, TALK_TIMEOUT_MS);
    timer.unref();
    return timer;
  }

  private relayDirectAudio(
    conn: Conn,
    toDeviceId: string,
    seq: number,
    envelope: Envelope,
  ): void {
    const device = conn.device;
    if (!device) {
      return;
    }
    const target = this.directTarget(conn, toDeviceId);
    if (!target) {
      return;
    }
    const talker = this.directTalkers.get(directKey(device.id, target.id));
    if (!talker || conn.directTransmit?.toDeviceId !== target.id) {
      this.sendError(conn, 'not_transmitting', 'Non stai trasmettendo in diretta');
      return;
    }
    if (Buffer.byteLength(envelope.ciphertext, 'base64') > 8192) {
      this.sendError(conn, 'bad_message', 'Frame audio troppo grande');
      return;
    }
    clearTimeout(talker.timer);
    talker.timer = this.directWatchdog(device.id, target.id);
    conn.directTransmit.timer = talker.timer;
    this.sendToDevice(target.id, {
      type: 'direct_audio',
      from: device.id,
      callsign: device.callsign,
      toDeviceId: target.id,
      seq,
      envelope,
      sentAt: new Date().toISOString(),
    });
  }

  private sendToDevice(deviceId: string, payload: unknown): void {
    const data = JSON.stringify(payload);
    for (const conn of this.conns.values()) {
      if (
        conn.device?.id === deviceId &&
        conn.socket.readyState === WebSocket.OPEN
      ) {
        conn.socket.send(data);
      }
    }
  }

  private relayLocation(
    conn: Conn,
    message: {
      lat: number;
      lng: number;
      accuracy?: number;
      speed?: number;
      heading?: number;
      battery?: number;
    },
  ): void {
    const device = conn.device;
    if (!device) {
      return;
    }
    const point = {
      lat: message.lat,
      lng: message.lng,
      ...(message.accuracy !== undefined ? { accuracy: message.accuracy } : {}),
      at: new Date().toISOString(),
    };
    this.store.updateLocation(device.id, point);
    if (message.battery !== undefined) {
      this.batteries.set(device.id, message.battery);
    }
    this.broadcast({
      type: 'location',
      deviceId: device.id,
      callsign: device.callsign,
      ...point,
      speed: message.speed ?? null,
      heading: message.heading ?? null,
      battery: message.battery ?? this.batteries.get(device.id) ?? null,
    });
    this.checkZones(device, message.lat, message.lng);
  }

  private relayStatus(conn: Conn, status: TacticalStatus): void {
    const device = conn.device;
    if (!device) {
      return;
    }
    const previous = this.statuses.get(device.id);
    conn.status = status;
    this.statuses.set(device.id, status);
    this.broadcast({
      type: 'status',
      deviceId: device.id,
      callsign: device.callsign,
      status,
      at: new Date().toISOString(),
    });
    if (previous !== status) {
      this.recordAudit({
        category: 'unit',
        action: 'status',
        actor: device.callsign,
        deviceId: device.id,
        text: `${device.callsign} · stato ${status}`,
      });
    }
  }

  private handleSosAck(conn: Conn, sosId: string): void {
    const device = conn.device;
    if (!device) {
      return;
    }
    const result = this.acknowledgeSos(device, sosId);
    if (!result) {
      this.sendError(conn, 'sos_not_found', 'SOS inesistente o già chiuso');
    }
  }

  private handleSosResolve(conn: Conn, sosId: string): void {
    const device = conn.device;
    if (!device) {
      return;
    }
    try {
      const event = this.resolveSos(device, sosId);
      if (!event) {
        this.sendError(conn, 'sos_not_found', 'SOS inesistente o già chiuso');
      }
    } catch (error) {
      if (error instanceof Error && error.message === 'forbidden') {
        this.sendError(conn, 'forbidden', 'Solo il creatore o un comandante può chiudere il SOS');
      } else {
        throw error;
      }
    }
  }

  /** Avvisa la console che l'elenco zone è cambiato. */
  notifyZonesChanged(): void {
    this.sendToDevice(CONSOLE_DEVICE_ID, {
      type: 'zones',
      zones: this.store.listZones(),
    });
  }

  forgetZone(zoneId: string): void {
    const prefix = `${zoneId}|`;
    for (const key of [...this.zonePresence.keys()]) {
      if (key.startsWith(prefix)) {
        this.zonePresence.delete(key);
      }
    }
  }

  private checkZones(device: Device, lat: number, lng: number): void {
    if (device.id === CONSOLE_DEVICE_ID) {
      return;
    }
    for (const zone of this.store.listZones()) {
      const key = `${zone.id}|${device.id}`;
      const inside = haversineMeters(lat, lng, zone.lat, zone.lng) <= zone.radiusMeters;
      const was = this.zonePresence.get(key) === true;
      if (inside === was) {
        continue;
      }
      this.zonePresence.set(key, inside);
      if (!inside) {
        continue;
      }
      this.sendToDevice(CONSOLE_DEVICE_ID, {
        type: 'zone_alert',
        zone,
        deviceId: device.id,
        callsign: device.callsign,
        lat,
        lng,
        at: new Date().toISOString(),
      });
      this.recordAudit({
        category: 'zone',
        action: 'entered',
        actor: device.callsign,
        deviceId: device.id,
        text: `${device.callsign} è entrata nella zona ${zone.label}`,
      });
    }
  }

  /** Registra una riga del registro attività e la manda alla console. */
  private recordAudit(input: Omit<AuditEvent, 'id' | 'at'>): AuditEvent {
    const event = this.store.addAuditEvent(input);
    this.sendToDevice(CONSOLE_DEVICE_ID, { type: 'audit_event', event });
    return event;
  }

  private memberView(device: Device): MemberView {
    return {
      deviceId: device.id,
      operatorId: device.operatorId,
      deviceName: device.name,
      callsign: device.callsign,
      role: device.role,
      online: this.isOnline(device.id),
      status: this.statuses.get(device.id) ?? '10-7',
      channels: [...device.channels],
      lastSeenAt: device.lastSeenAt ?? null,
      location: device.lastLocation ?? null,
      battery: this.batteries.get(device.id) ?? null,
    };
  }

  private membersOfChannel(channelId: string): MemberView[] {
    return this.store
      .listDevices()
      .filter((device) => device.channels.includes(channelId))
      .map((device) => this.memberView(device));
  }

  private onClose(conn: Conn): void {
    if (conn.authTimer) {
      clearTimeout(conn.authTimer);
    }
    if (conn.transmit && conn.device) {
      this.endTalker(conn.transmit.channelId, conn.device.id, 'offline');
    }
    if (conn.directTransmit && conn.device) {
      this.endDirectTalker(conn.device.id, conn.directTransmit.toDeviceId, 'offline');
    }
    const closedDeviceId = conn.device?.id;
    if (closedDeviceId) {
      for (const talker of [...this.directTalkers.values()]) {
        if (talker.toDeviceId === closedDeviceId) {
          this.endDirectTalker(talker.fromDeviceId, talker.toDeviceId, 'offline');
        }
      }
    }
    this.conns.delete(conn.socket);
    const device = conn.device;
    if (!device) {
      return;
    }
    const sockets = this.online.get(device.id);
    if (sockets) {
      sockets.delete(conn.socket);
      if (sockets.size === 0) {
        this.online.delete(device.id);
      }
    }
    if (!this.store.findDevice(device.id)) {
      this.broadcast({ type: 'presence_removed', deviceId: device.id });
      return;
    }
    this.store.touchDevice(device.id);
    this.broadcast({ type: 'presence', member: this.memberView(device) });
  }

  private pingAll(): void {
    for (const conn of this.conns.values()) {
      if (!conn.alive) {
        conn.socket.terminate();
        continue;
      }
      conn.alive = false;
      try {
        conn.socket.ping();
      } catch {
        conn.socket.terminate();
      }
    }
  }

  private send(conn: Conn, payload: unknown): void {
    if (conn.socket.readyState === WebSocket.OPEN) {
      conn.socket.send(JSON.stringify(payload));
    }
  }

  private sendError(conn: Conn, code: string, message: string): void {
    this.send(conn, { type: 'error', code, message });
  }

  /** Un'eccezione in un handler resta locale: log e errore al client. */
  private handleHandlerError(conn: Conn, error: unknown): void {
    console.error('[hub] errore in un handler:', error);
    try {
      this.sendError(conn, 'internal', 'Errore interno del relay');
    } catch (sendError) {
      console.error('[hub] impossibile notificare l\'errore al client:', sendError);
    }
  }

  private broadcast(payload: unknown, exceptDeviceId?: string): void {
    const data = JSON.stringify(payload);
    for (const conn of this.conns.values()) {
      if (!conn.device || conn.device.id === exceptDeviceId) {
        continue;
      }
      if (conn.socket.readyState === WebSocket.OPEN) {
        conn.socket.send(data);
      }
    }
  }

  private broadcastChannel(
    channelId: string,
    payload: unknown,
    exceptDeviceId?: string,
  ): void {
    const data = JSON.stringify(payload);
    for (const conn of this.conns.values()) {
      if (!conn.device || !conn.channels.has(channelId) || conn.device.id === exceptDeviceId) {
        continue;
      }
      if (conn.socket.readyState === WebSocket.OPEN) {
        conn.socket.send(data);
      }
    }
  }
}

function directKey(fromDeviceId: string, toDeviceId: string): string {
  return `${fromDeviceId}|${toDeviceId}`;
}

/** Distanza geografica in metri (formula di Haversine). */
function haversineMeters(lat1: number, lng1: number, lat2: number, lng2: number): number {
  const radius = 6371000;
  const toRad = (value: number): number => (value * Math.PI) / 180;
  const dLat = toRad(lat2 - lat1);
  const dLng = toRad(lng2 - lng1);
  const a =
    Math.sin(dLat / 2) ** 2 +
    Math.cos(toRad(lat1)) * Math.cos(toRad(lat2)) * Math.sin(dLng / 2) ** 2;
  return 2 * radius * Math.asin(Math.min(1, Math.sqrt(a)));
}

export type { Channel, StoredMessage };
