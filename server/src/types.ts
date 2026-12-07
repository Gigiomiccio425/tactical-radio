export type DeviceRole = 'operator' | 'commander';

export type TacticalStatus = '10-8' | '10-6' | '10-7' | 'code-3' | 'code-4';

export interface GeoPoint {
  lat: number;
  lng: number;
  accuracy?: number;
  at: string;
}

/**
 * Un operatore è la persona (nominativo, ruolo, canali). Può avere più
 * dispositivi accoppiati: telefono personale, tablet di squadra, radio fissa.
 */
export interface Operator {
  id: string;
  callsign: string;
  role: DeviceRole;
  channels: string[];
  createdAt: string;
  notes?: string;
}

export interface Device {
  id: string;
  operatorId: string;
  /** Etichetta del dispositivo scelta in console (es. "iPhone ALFA"). */
  name: string;
  /** Copia del nominativo dell'operatore, per compatibilità e lookup rapidi. */
  callsign: string;
  /** Copia del ruolo dell'operatore. */
  role: DeviceRole;
  createdAt: string;
  revoked: boolean;
  pushToken?: string;
  pushPlatform?: 'android' | 'ios';
  channels: string[];
  lastSeenAt?: string;
  lastLocation?: GeoPoint;
}

export interface Channel {
  id: string;
  name: string;
  frequency: string;
  createdAt: string;
  createdBy: string;
}

export interface Envelope {
  nonce: string;
  ciphertext: string;
}

export interface StoredMessage {
  id: string;
  channelId: string;
  fromDeviceId: string;
  fromCallsign: string;
  sentAt: string;
  envelope: Envelope;
}

export interface SosEvent {
  id: string;
  deviceId: string;
  callsign: string;
  lat?: number;
  lng?: number;
  accuracy?: number;
  message?: string;
  createdAt: string;
  status: 'active' | 'resolved';
  acknowledgedBy: string[];
  resolvedBy?: string;
  resolvedAt?: string;
}

export interface PairingCode {
  code: string;
  callsign: string;
  role: DeviceRole;
  createdAt: string;
  expiresAt: string;
  usedAt?: string;
  deviceId?: string;
  operatorId?: string;
  deviceName?: string;
}

export interface PersistedState {
  version: 1;
  operators: Operator[];
  devices: Device[];
  channels: Channel[];
  messages: StoredMessage[];
  sos: SosEvent[];
  pairing: PairingCode[];
}

export interface ServerMeta {
  secret: string;
  adminToken: string;
  createdAt: string;
}

export interface MemberView {
  deviceId: string;
  operatorId: string;
  deviceName: string;
  callsign: string;
  role: DeviceRole;
  online: boolean;
  status: TacticalStatus;
  channels: string[];
  lastSeenAt: string | null;
  location: GeoPoint | null;
  battery: number | null;
}

export interface PublicDevice {
  id: string;
  operatorId: string;
  name: string;
  callsign: string;
  role: DeviceRole;
  channels: string[];
}

export function toPublicDevice(device: Device): PublicDevice {
  return {
    id: device.id,
    operatorId: device.operatorId,
    name: device.name,
    callsign: device.callsign,
    role: device.role,
    channels: [...device.channels],
  };
}
