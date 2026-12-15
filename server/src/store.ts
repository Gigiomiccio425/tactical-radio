import { randomBytes, randomInt, randomUUID } from 'node:crypto';
import {
  chmodSync,
  existsSync,
  mkdirSync,
  readFileSync,
  renameSync,
  writeFileSync,
} from 'node:fs';
import { join } from 'node:path';
import type {
  AlertZone,
  AuditEvent,
  Channel,
  Device,
  DeviceRole,
  GeoPoint,
  Operator,
  PairingCode,
  PersistedState,
  DirectMessage,
  Incident,
  IncidentCategory,
  IncidentDisposition,
  IncidentPriority,
  IncidentStatus,
  ServerMeta,
  SosEvent,
  StoredMessage,
} from './types';

const CODE_ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
const MAX_MESSAGES_PER_CHANNEL = 200;
const MAX_MESSAGES_TOTAL = 4000;
const MAX_DIRECT_MESSAGES = 2000;
const MAX_INCIDENTS = 300;
const MAX_INCIDENT_NOTES = 200;
const MAX_SOS_EVENTS = 200;
const MAX_AUDIT_EVENTS = 600;
const MAX_ZONES = 100;

/** Postazione web della centrale: un dispositivo reale del relay. */
export const CONSOLE_OPERATOR_ID = 'console-operator';
export const CONSOLE_DEVICE_ID = 'console-station';

function nowIso(): string {
  return new Date().toISOString();
}

/**
 * Porta un archivio della 1.2 (solo dispositivi) al modello a operatori:
 * ogni nominativo diventa un operatore e i dispositivi vengono collegati.
 * Restituisce true se il file va riscritto.
 */
function migrateOperators(state: PersistedState): boolean {
  let changed = false;
  const byCallsign = new Map<string, Operator>();
  for (const operator of state.operators) {
    byCallsign.set(operator.callsign.toLowerCase(), operator);
  }
  const labelCount = new Map<string, number>();

  for (const device of state.devices) {
    let operator = device.operatorId
      ? state.operators.find((candidate) => candidate.id === device.operatorId)
      : undefined;

    if (!operator) {
      const key = device.callsign.toLowerCase();
      operator = byCallsign.get(key);
      if (!operator) {
        operator = {
          id: `op_${randomBytes(6).toString('hex')}`,
          callsign: device.callsign,
          role: device.role,
          channels: [...(device.channels ?? [])],
          createdAt: device.createdAt ?? nowIso(),
        };
        state.operators.push(operator);
        byCallsign.set(key, operator);
      }
      device.operatorId = operator.id;
      changed = true;
    }

    for (const channelId of device.channels ?? []) {
      if (!operator.channels.includes(channelId)) {
        operator.channels.push(channelId);
        changed = true;
      }
    }
    if (!device.name) {
      const count = (labelCount.get(operator.id) ?? 0) + 1;
      device.name = `Dispositivo ${count}`;
      changed = true;
    }
    labelCount.set(operator.id, (labelCount.get(operator.id) ?? 0) + 1);
    if (device.callsign !== operator.callsign || device.role !== operator.role) {
      device.callsign = operator.callsign;
      device.role = operator.role;
      changed = true;
    }
    device.channels = [...operator.channels];
  }

  // Operatori senza dispositivi restano validi (possono ricevere un QR).
  for (const operator of state.operators) {
    if (operator.channels.length === 0) {
      operator.channels = ['alpha'];
      changed = true;
    }
  }
  return changed;
}

function writeAtomic(file: string, contents: string, mode?: number): void {
  const tmp = `${file}.${process.pid}.tmp`;
  writeFileSync(tmp, contents, mode ? { mode } : undefined);
  renameSync(tmp, file);
  if (mode) {
    try {
      chmodSync(file, mode);
    } catch {
      /* best effort (e.g. mounted filesystems without chmod) */
    }
  }
}

/**
 * Persistent JSON store. The relay is designed for a small team (tens of
 * devices) on a home server, so a compact atomic JSON file is enough and
 * keeps the Docker image dependency-free.
 */
export class JsonStore {
  readonly metaIsNew: boolean;

  private constructor(
    readonly dataDir: string,
    private readonly stateFile: string,
    private readonly metaFile: string,
    private state: PersistedState,
    private readonly meta: ServerMeta,
    metaIsNew: boolean,
  ) {
    this.metaIsNew = metaIsNew;
  }

  static open(dataDir: string): JsonStore {
    mkdirSync(dataDir, { recursive: true });
    const stateFile = join(dataDir, 'store.json');
    const metaFile = join(dataDir, 'meta.json');

    let meta: ServerMeta;
    let metaIsNew = false;
    if (existsSync(metaFile)) {
      meta = JSON.parse(readFileSync(metaFile, 'utf8')) as ServerMeta;
      if (!meta.secret || !meta.adminToken) {
        throw new Error('meta.json non valido: secret o adminToken mancanti');
      }
    } else {
      meta = {
        secret: randomBytes(48).toString('base64url'),
        adminToken: randomBytes(24).toString('base64url'),
        createdAt: nowIso(),
      };
      metaIsNew = true;
      writeAtomic(metaFile, `${JSON.stringify(meta, null, 2)}\n`, 0o600);
    }

    let state: PersistedState;
    if (existsSync(stateFile)) {
      const parsed = JSON.parse(readFileSync(stateFile, 'utf8')) as Partial<PersistedState>;
      state = {
        version: 1,
        operators: parsed.operators ?? [],
        devices: parsed.devices ?? [],
        channels: parsed.channels ?? [],
        messages: parsed.messages ?? [],
        directMessages: parsed.directMessages ?? [],
        incidents: parsed.incidents ?? [],
        sos: parsed.sos ?? [],
        pairing: parsed.pairing ?? [],
        audit: parsed.audit ?? [],
        zones: parsed.zones ?? [],
      };
    } else {
      const createdAt = nowIso();
      state = {
        version: 1,
        operators: [],
        devices: [],
        channels: [
          {
            id: 'alpha',
            name: 'ALPHA',
            frequency: '446.031',
            createdAt,
            createdBy: 'system',
          },
        ],
        messages: [],
        directMessages: [],
        incidents: [],
        sos: [],
        pairing: [],
        audit: [],
        zones: [],
      };
      writeAtomic(stateFile, `${JSON.stringify(state, null, 2)}\n`);
    }

    if (state.channels.length === 0) {
      state.channels.push({
        id: 'alpha',
        name: 'ALPHA',
        frequency: '446.031',
        createdAt: nowIso(),
        createdBy: 'system',
      });
    }

    // Migrazione 1.2 -> 1.3: i dispositivi esistenti diventano operatori con
    // un solo dispositivo. Le installazioni nuove partono già con il modello
    // a operatori.
    const migrated = migrateOperators(state);
    writeAtomic(stateFile, `${JSON.stringify(state, null, 2)}\n`);
    if (migrated) {
      console.info('[store] operatori migrati dai dispositivi esistenti');
    }

    return new JsonStore(dataDir, stateFile, metaFile, state, meta, metaIsNew);
  }

  get stateData(): PersistedState {
    return this.state;
  }

  get metaData(): ServerMeta {
    return this.meta;
  }

  private persist(): void {
    writeAtomic(this.stateFile, `${JSON.stringify(this.state, null, 2)}\n`);
  }

  purgePairing(): void {
    const cutoff = Date.now() - 60 * 60 * 1000;
    const before = this.state.pairing.length;
    this.state.pairing = this.state.pairing.filter((entry) => {
      if (!entry.usedAt) {
        return new Date(entry.expiresAt).getTime() > Date.now();
      }
      return new Date(entry.usedAt).getTime() > cutoff;
    });
    if (before !== this.state.pairing.length) {
      this.persist();
    }
  }

  createPairingCode(
    callsign: string,
    role: DeviceRole,
    ttlMs: number,
    options: { operatorId?: string; deviceName?: string } = {},
  ): PairingCode {
    this.purgePairing();
    let code = '';
    do {
      code = Array.from({ length: 8 }, () => CODE_ALPHABET[randomInt(CODE_ALPHABET.length)])
        .join('');
    } while (this.state.pairing.some((entry) => entry.code === code && !entry.usedAt));

    const entry: PairingCode = {
      code,
      callsign: callsign.trim().toUpperCase(),
      role,
      createdAt: nowIso(),
      expiresAt: new Date(Date.now() + ttlMs).toISOString(),
      ...(options.operatorId ? { operatorId: options.operatorId } : {}),
      ...(options.deviceName ? { deviceName: options.deviceName.slice(0, 80) } : {}),
    };
    this.state.pairing.unshift(entry);
    this.persist();
    return entry;
  }

  consumePairingCode(code: string): PairingCode | null {
    this.purgePairing();
    const normalized = code.trim().toUpperCase();
    const entry = this.state.pairing.find(
      (candidate) =>
        candidate.code === normalized &&
        !candidate.usedAt &&
        new Date(candidate.expiresAt).getTime() > Date.now(),
    );
    if (!entry) {
      return null;
    }
    entry.usedAt = nowIso();
    this.persist();
    return entry;
  }

  attachPairingDevice(code: string, deviceId: string): void {
    const entry = this.state.pairing.find((candidate) => candidate.code === code);
    if (entry) {
      entry.deviceId = deviceId;
      this.persist();
    }
  }

  callsignExists(callsign: string): boolean {
    return this.state.operators.some(
      (operator) => operator.callsign.toLowerCase() === callsign.trim().toLowerCase(),
    );
  }

  findOperatorByCallsign(callsign: string): Operator | undefined {
    return this.state.operators.find(
      (operator) => operator.callsign.toLowerCase() === callsign.trim().toLowerCase(),
    );
  }

  findOperator(id: string): Operator | undefined {
    return this.state.operators.find((operator) => operator.id === id);
  }

  listOperators(): Operator[] {
    return this.state.operators;
  }

  operatorForDevice(device: Device): Operator | undefined {
    return this.findOperator(device.operatorId);
  }

  operatorsOfChannel(channelId: string): Operator[] {
    return this.state.operators.filter((operator) => operator.channels.includes(channelId));
  }

  createOperator(callsign: string, role: DeviceRole, channels: string[] = ['alpha']): Operator {
    const normalized = callsign.trim().toUpperCase();
    if (this.callsignExists(normalized)) {
      throw new Error('callsign_taken');
    }
    const validChannels = channels.filter((channel) => this.findChannel(channel));
    const operator: Operator = {
      id: `op_${randomBytes(6).toString('hex')}`,
      callsign: normalized,
      role,
      channels: validChannels.length > 0 ? [...new Set(validChannels)] : ['alpha'],
      createdAt: nowIso(),
    };
    this.state.operators.push(operator);
    this.persist();
    return operator;
  }

  updateOperator(
    id: string,
    patch: { callsign?: string; role?: DeviceRole; channels?: string[]; notes?: string },
  ): Operator | undefined {
    const operator = this.findOperator(id);
    if (!operator) {
      return undefined;
    }
    if (patch.callsign !== undefined) {
      const normalized = patch.callsign.trim().toUpperCase();
      const duplicate = this.state.operators.some(
        (candidate) =>
          candidate.id !== id && candidate.callsign.toLowerCase() === normalized.toLowerCase(),
      );
      if (duplicate) {
        throw new Error('callsign_taken');
      }
      operator.callsign = normalized;
    }
    if (patch.role !== undefined) {
      operator.role = patch.role;
    }
    if (patch.channels !== undefined) {
      const valid = patch.channels.filter((channel) => this.findChannel(channel));
      operator.channels = [...new Set(valid)];
      if (operator.channels.length === 0) {
        operator.channels = ['alpha'];
      }
    }
    if (patch.notes !== undefined) {
      const notes = patch.notes.trim();
      if (notes) {
        operator.notes = notes.slice(0, 240);
      } else {
        delete operator.notes;
      }
    }
    for (const device of this.state.devices) {
      if (device.operatorId === operator.id) {
        device.callsign = operator.callsign;
        device.role = operator.role;
        device.channels = [...operator.channels];
      }
    }
    this.persist();
    return operator;
  }

  deleteOperator(id: string): boolean {
    const operator = this.findOperator(id);
    if (!operator) {
      return false;
    }
    this.state.operators = this.state.operators.filter((candidate) => candidate.id !== id);
    this.state.devices = this.state.devices.filter((device) => device.operatorId !== id);
    // I QR ancora validi non devono poter ricreare l'operatore eliminato.
    this.state.pairing = this.state.pairing.filter((entry) => entry.operatorId !== id);
    this.persist();
    return true;
  }

  devicesOfOperator(operatorId: string): Device[] {
    return this.state.devices.filter((device) => device.operatorId === operatorId);
  }

  /**
   * Crea (una volta sola) la postazione operatore della console web. È un
   * dispositivo dispatcher come gli altri: riceve presenza, chiamate CAD e
   * chat/PTT diretti, ma non richiede un QR di pairing.
   */
  ensureConsoleStation(): Device {
    let changed = false;
    let operator = this.findOperator(CONSOLE_OPERATOR_ID);
    if (!operator) {
      const callsign = this.callsignExists('CENTRALE') ? 'CENTRALE WEB' : 'CENTRALE';
      operator = {
        id: CONSOLE_OPERATOR_ID,
        callsign,
        role: 'dispatcher',
        channels: ['alpha'],
        createdAt: nowIso(),
        notes: 'Postazione web del relay',
      };
      this.state.operators.push(operator);
      changed = true;
    }

    let device = this.findDevice(CONSOLE_DEVICE_ID);
    if (!device) {
      device = {
        id: CONSOLE_DEVICE_ID,
        operatorId: operator.id,
        name: 'Console web',
        callsign: operator.callsign,
        role: 'dispatcher',
        createdAt: nowIso(),
        revoked: false,
        channels: [...operator.channels],
      };
      this.state.devices.push(device);
      changed = true;
    } else {
      if (device.revoked) {
        device.revoked = false;
        changed = true;
      }
      if (device.callsign !== operator.callsign || device.role !== operator.role) {
        device.callsign = operator.callsign;
        device.role = operator.role;
        changed = true;
      }
    }

    if (changed) {
      this.persist();
    }
    return device;
  }

  createDeviceForOperator(
    operatorId: string,
    name: string,
    platform?: 'android' | 'ios',
  ): Device {
    const operator = this.findOperator(operatorId);
    if (!operator) {
      throw new Error('operator_not_found');
    }
    const count = this.devicesOfOperator(operatorId).length + 1;
    const label = name.trim() || `Dispositivo ${count}`;
    const device: Device = {
      id: randomUUID(),
      operatorId: operator.id,
      name: label.slice(0, 80),
      callsign: operator.callsign,
      role: operator.role,
      createdAt: nowIso(),
      revoked: false,
      channels: [...operator.channels],
      ...(platform ? { pushPlatform: platform } : {}),
    };
    this.state.devices.push(device);
    this.persist();
    return device;
  }

  /** Compatibilità con le installazioni precedenti al modello a operatori. */
  createDevice(callsign: string, role: DeviceRole): Device {
    const operator = this.createOperator(callsign, role);
    return this.createDeviceForOperator(operator.id, 'Dispositivo 1');
  }

  deleteDevice(id: string): boolean {
    const before = this.state.devices.length;
    this.state.devices = this.state.devices.filter((device) => device.id !== id);
    if (this.state.devices.length !== before) {
      this.persist();
      return true;
    }
    return false;
  }

  findDevice(id: string): Device | undefined {
    return this.state.devices.find((device) => device.id === id);
  }

  listDevices(): Device[] {
    return this.state.devices;
  }

  revokeDevice(id: string): Device | undefined {
    const device = this.findDevice(id);
    if (device) {
      device.revoked = true;
      this.persist();
    }
    return device;
  }

  touchDevice(id: string): void {
    const device = this.findDevice(id);
    if (device) {
      device.lastSeenAt = nowIso();
      this.persist();
    }
  }

  setPushToken(id: string, token: string, platform: 'android' | 'ios'): void {
    const device = this.findDevice(id);
    if (device) {
      device.pushToken = token;
      device.pushPlatform = platform;
      this.persist();
    }
  }

  clearPushToken(token: string): void {
    let changed = false;
    for (const device of this.state.devices) {
      if (device.pushToken === token) {
        delete device.pushToken;
        delete device.pushPlatform;
        changed = true;
      }
    }
    if (changed) {
      this.persist();
    }
  }

  updateLocation(id: string, point: GeoPoint): void {
    const device = this.findDevice(id);
    if (device) {
      device.lastLocation = point;
      this.persist();
    }
  }

  addChannelToDevice(deviceId: string, channelId: string): void {
    const device = this.findDevice(deviceId);
    if (!device) {
      return;
    }
    const operator = this.findOperator(device.operatorId);
    if (operator && !operator.channels.includes(channelId)) {
      operator.channels.push(channelId);
    }
    // Il canale è dell'operatore: tutti i suoi dispositivi lo ricevono.
    for (const candidate of this.state.devices) {
      if (
        candidate.operatorId === device.operatorId &&
        !candidate.channels.includes(channelId)
      ) {
        candidate.channels.push(channelId);
      }
    }
    this.persist();
  }

  removeChannelFromDevice(deviceId: string, channelId: string): void {
    const device = this.findDevice(deviceId);
    if (!device) {
      return;
    }
    const operator = this.findOperator(device.operatorId);
    if (operator) {
      operator.channels = operator.channels.filter((id) => id !== channelId);
    }
    for (const candidate of this.state.devices) {
      if (candidate.operatorId === device.operatorId) {
        candidate.channels = candidate.channels.filter((id) => id !== channelId);
      }
    }
    this.persist();
  }

  findChannel(id: string): Channel | undefined {
    return this.state.channels.find((channel) => channel.id === id);
  }

  listChannels(): Channel[] {
    return this.state.channels;
  }

  createChannel(name: string, frequency: string, createdBy: string): Channel {
    const normalized = name.trim().toUpperCase();
    if (this.state.channels.some((channel) => channel.name === normalized)) {
      throw new Error('channel_name_taken');
    }
    const channel: Channel = {
      id: `ch_${randomBytes(4).toString('hex')}`,
      name: normalized,
      frequency: frequency.trim(),
      createdAt: nowIso(),
      createdBy,
    };
    this.state.channels.push(channel);
    this.persist();
    return channel;
  }

  addMessage(input: {
    channelId: string;
    fromDeviceId: string;
    fromCallsign: string;
    envelope: { nonce: string; ciphertext: string };
  }): StoredMessage {
    const message: StoredMessage = {
      id: randomUUID(),
      channelId: input.channelId,
      fromDeviceId: input.fromDeviceId,
      fromCallsign: input.fromCallsign,
      sentAt: nowIso(),
      envelope: input.envelope,
    };
    this.state.messages.push(message);

    const channelMessages = this.state.messages.filter(
      (candidate) => candidate.channelId === input.channelId,
    );
    if (channelMessages.length > MAX_MESSAGES_PER_CHANNEL) {
      const remove = new Set(
        channelMessages
          .slice(0, channelMessages.length - MAX_MESSAGES_PER_CHANNEL)
          .map((candidate) => candidate.id),
      );
      this.state.messages = this.state.messages.filter((candidate) => !remove.has(candidate.id));
    }
    if (this.state.messages.length > MAX_MESSAGES_TOTAL) {
      this.state.messages = this.state.messages.slice(-MAX_MESSAGES_TOTAL);
    }
    this.persist();
    return message;
  }

  messagesForChannel(channelId: string, limit = 100): StoredMessage[] {
    return this.state.messages
      .filter((message) => message.channelId === channelId)
      .slice(-limit);
  }

  addDirectMessage(input: {
    fromDeviceId: string;
    toDeviceId: string;
    fromCallsign: string;
    envelope: { nonce: string; ciphertext: string };
  }): DirectMessage {
    const message: DirectMessage = {
      id: randomUUID(),
      fromDeviceId: input.fromDeviceId,
      toDeviceId: input.toDeviceId,
      fromCallsign: input.fromCallsign,
      sentAt: nowIso(),
      envelope: input.envelope,
    };
    this.state.directMessages.push(message);
    if (this.state.directMessages.length > MAX_DIRECT_MESSAGES) {
      this.state.directMessages = this.state.directMessages.slice(-MAX_DIRECT_MESSAGES);
    }
    this.persist();
    return message;
  }

  /** Storico di una conversazione 1:1, in entrambe le direzioni. */
  directMessagesFor(firstDeviceId: string, secondDeviceId: string, limit = 60): DirectMessage[] {
    return this.state.directMessages
      .filter(
        (message) =>
          (message.fromDeviceId === firstDeviceId && message.toDeviceId === secondDeviceId) ||
          (message.fromDeviceId === secondDeviceId && message.toDeviceId === firstDeviceId),
      )
      .slice(-limit);
  }

  createIncident(
    input: {
      title: string;
      category: IncidentCategory;
      priority: IncidentPriority;
      summary?: string;
      lat?: number;
      lng?: number;
      locationLabel?: string;
    },
    author: { id: string; callsign: string },
  ): Incident {
    let highest = 0;
    for (const incident of this.state.incidents) {
      const match = /^CAD-(\d+)$/.exec(incident.id);
      if (match) {
        highest = Math.max(highest, Number(match[1]));
      }
    }
    const now = nowIso();
    const incident: Incident = {
      id: `CAD-${String(highest + 1).padStart(3, '0')}`,
      title: input.title.trim().slice(0, 120),
      category: input.category,
      priority: input.priority,
      status: 'new',
      createdAt: now,
      updatedAt: now,
      createdBy: author.id,
      createdByCallsign: author.callsign,
      assignedDeviceIds: [],
      notes: [],
      ...(input.summary?.trim() ? { summary: input.summary.trim().slice(0, 1000) } : {}),
      ...(input.lat !== undefined ? { lat: input.lat } : {}),
      ...(input.lng !== undefined ? { lng: input.lng } : {}),
      ...(input.locationLabel?.trim()
        ? { locationLabel: input.locationLabel.trim().slice(0, 120) }
        : {}),
    };
    this.state.incidents.unshift(incident);
    this.state.incidents = this.state.incidents.slice(0, MAX_INCIDENTS);
    this.persist();
    return incident;
  }

  listIncidents(): Incident[] {
    return this.state.incidents;
  }

  findIncident(id: string): Incident | undefined {
    return this.state.incidents.find((incident) => incident.id === id);
  }

  updateIncident(
    id: string,
    patch: {
      title?: string;
      priority?: IncidentPriority;
      status?: IncidentStatus;
      summary?: string;
      lat?: number;
      lng?: number;
      locationLabel?: string;
      disposition?: IncidentDisposition | null;
    },
  ): Incident | undefined {
    const incident = this.findIncident(id);
    if (!incident) {
      return undefined;
    }
    if (patch.title !== undefined) {
      incident.title = patch.title.trim().slice(0, 120);
    }
    if (patch.priority !== undefined) {
      incident.priority = patch.priority;
    }
    if (patch.status !== undefined) {
      if (patch.status === 'closed' && incident.status !== 'closed') {
        incident.closedAt = nowIso();
      } else if (patch.status !== 'closed') {
        delete incident.closedAt;
        delete incident.disposition;
      }
      incident.status = patch.status;
      if (patch.status === 'onscene' && !incident.firstOnSceneAt) {
        incident.firstOnSceneAt = nowIso();
      }
    }
    if (patch.disposition !== undefined) {
      if (patch.disposition === null) {
        delete incident.disposition;
      } else {
        incident.disposition = patch.disposition;
      }
    }
    if (patch.summary !== undefined) {
      const summary = patch.summary.trim();
      if (summary) {
        incident.summary = summary.slice(0, 1000);
      } else {
        delete incident.summary;
      }
    }
    if (patch.lat !== undefined && patch.lng !== undefined) {
      incident.lat = patch.lat;
      incident.lng = patch.lng;
    }
    if (patch.locationLabel !== undefined) {
      const label = patch.locationLabel.trim();
      if (label) {
        incident.locationLabel = label.slice(0, 120);
      } else {
        delete incident.locationLabel;
      }
    }
    incident.updatedAt = nowIso();
    this.persist();
    return incident;
  }

  assignIncident(id: string, deviceIds: string[]): Incident | undefined {
    const incident = this.findIncident(id);
    if (!incident) {
      return undefined;
    }
    incident.assignedDeviceIds = [
      ...new Set(
        deviceIds.filter((deviceId) => {
          const device = this.findDevice(deviceId);
          return Boolean(device && !device.revoked);
        }),
      ),
    ];
    if (incident.assignedDeviceIds.length > 0 && !incident.firstAssignedAt) {
      incident.firstAssignedAt = nowIso();
    }
    if (incident.status === 'new' && incident.assignedDeviceIds.length > 0) {
      incident.status = 'assigned';
    } else if (
      incident.status === 'assigned' &&
      incident.assignedDeviceIds.length === 0
    ) {
      incident.status = 'new';
    }
    incident.updatedAt = nowIso();
    this.persist();
    return incident;
  }

  addIncidentNote(
    id: string,
    author: { id: string; callsign: string },
    text: string,
  ): Incident | undefined {
    const incident = this.findIncident(id);
    if (!incident) {
      return undefined;
    }
    incident.notes.push({
      id: randomUUID(),
      authorDeviceId: author.id,
      authorCallsign: author.callsign,
      text: text.trim().slice(0, 500),
      at: nowIso(),
    });
    if (incident.notes.length > MAX_INCIDENT_NOTES) {
      incident.notes = incident.notes.slice(-MAX_INCIDENT_NOTES);
    }
    incident.updatedAt = nowIso();
    this.persist();
    return incident;
  }

  addAuditEvent(input: Omit<AuditEvent, 'id' | 'at'>): AuditEvent {
    const event: AuditEvent = {
      id: randomUUID(),
      at: nowIso(),
      ...input,
    };
    this.state.audit.unshift(event);
    if (this.state.audit.length > MAX_AUDIT_EVENTS) {
      this.state.audit = this.state.audit.slice(0, MAX_AUDIT_EVENTS);
    }
    this.persist();
    return event;
  }

  listAuditEvents(limit = 200): AuditEvent[] {
    return this.state.audit.slice(0, Math.max(1, limit));
  }

  addZone(input: {
    label: string;
    lat: number;
    lng: number;
    radiusMeters: number;
    createdBy: string;
  }): AlertZone {
    const zone: AlertZone = {
      id: `zone_${randomBytes(4).toString('hex')}`,
      label: input.label.trim().slice(0, 60),
      lat: input.lat,
      lng: input.lng,
      radiusMeters: Math.round(input.radiusMeters),
      createdAt: nowIso(),
      createdBy: input.createdBy,
    };
    this.state.zones.unshift(zone);
    this.state.zones = this.state.zones.slice(0, MAX_ZONES);
    this.persist();
    return zone;
  }

  listZones(): AlertZone[] {
    return this.state.zones;
  }

  findZone(id: string): AlertZone | undefined {
    return this.state.zones.find((zone) => zone.id === id);
  }

  deleteZone(id: string): boolean {
    const before = this.state.zones.length;
    this.state.zones = this.state.zones.filter((zone) => zone.id !== id);
    if (this.state.zones.length === before) {
      return false;
    }
    this.persist();
    return true;
  }

  addSos(input: {
    deviceId: string;
    callsign: string;
    lat?: number;
    lng?: number;
    accuracy?: number;
    message?: string;
  }): SosEvent {
    const event: SosEvent = {
      id: randomUUID(),
      deviceId: input.deviceId,
      callsign: input.callsign,
      createdAt: nowIso(),
      status: 'active',
      acknowledgedBy: [],
      ...(input.lat !== undefined ? { lat: input.lat } : {}),
      ...(input.lng !== undefined ? { lng: input.lng } : {}),
      ...(input.accuracy !== undefined ? { accuracy: input.accuracy } : {}),
      ...(input.message ? { message: input.message } : {}),
    };
    this.state.sos.unshift(event);
    this.state.sos = this.state.sos.slice(0, MAX_SOS_EVENTS);
    this.persist();
    return event;
  }

  findSos(id: string): SosEvent | undefined {
    return this.state.sos.find((event) => event.id === id);
  }

  activeSos(): SosEvent[] {
    return this.state.sos.filter((event) => event.status === 'active');
  }

  acknowledgeSos(id: string, deviceId: string): SosEvent | undefined {
    const event = this.findSos(id);
    if (event && !event.acknowledgedBy.includes(deviceId)) {
      event.acknowledgedBy.push(deviceId);
      this.persist();
    }
    return event;
  }

  resolveSos(id: string, resolvedBy: string): SosEvent | undefined {
    const event = this.findSos(id);
    if (event) {
      event.status = 'resolved';
      event.resolvedBy = resolvedBy;
      event.resolvedAt = nowIso();
      this.persist();
    }
    return event;
  }
}
