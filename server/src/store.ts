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
  Channel,
  Device,
  DeviceRole,
  GeoPoint,
  PairingCode,
  PersistedState,
  ServerMeta,
  SosEvent,
  StoredMessage,
} from './types';

const CODE_ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
const MAX_MESSAGES_PER_CHANNEL = 200;
const MAX_MESSAGES_TOTAL = 4000;
const MAX_SOS_EVENTS = 200;

function nowIso(): string {
  return new Date().toISOString();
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
        devices: parsed.devices ?? [],
        channels: parsed.channels ?? [],
        messages: parsed.messages ?? [],
        sos: parsed.sos ?? [],
        pairing: parsed.pairing ?? [],
      };
    } else {
      const createdAt = nowIso();
      state = {
        version: 1,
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
        sos: [],
        pairing: [],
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

  createPairingCode(callsign: string, role: DeviceRole, ttlMs: number): PairingCode {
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
    return this.state.devices.some(
      (device) => device.callsign.toLowerCase() === callsign.trim().toLowerCase(),
    );
  }

  createDevice(callsign: string, role: DeviceRole): Device {
    const normalized = callsign.trim().toUpperCase();
    if (this.callsignExists(normalized)) {
      throw new Error('callsign_taken');
    }
    const device: Device = {
      id: randomUUID(),
      callsign: normalized,
      role,
      createdAt: nowIso(),
      revoked: false,
      channels: ['alpha'],
    };
    this.state.devices.push(device);
    this.persist();
    return device;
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
    if (device && !device.channels.includes(channelId)) {
      device.channels.push(channelId);
      this.persist();
    }
  }

  removeChannelFromDevice(deviceId: string, channelId: string): void {
    const device = this.findDevice(deviceId);
    if (device) {
      device.channels = device.channels.filter((id) => id !== channelId);
      this.persist();
    }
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
