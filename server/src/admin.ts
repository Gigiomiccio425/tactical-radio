import { Router, type NextFunction, type Request, type Response } from 'express';
import QRCode from 'qrcode';
import { z } from 'zod';
import { safeTokenEqual, signConsoleTicket } from './auth';
import { RELAY_VERSION, type RelayConfig } from './config';
import type { RelayHub } from './hub';
import {
  CONSOLE_DEVICE_ID,
  CONSOLE_OPERATOR_ID,
  type JsonStore,
} from './store';
import type { Operator } from './types';

type RuntimeConfig = RelayConfig & { adminToken: string };

const callsignSchema = z
  .string()
  .trim()
  .min(2)
  .max(24)
  .regex(/^[A-Za-z0-9][A-Za-z0-9 _-]*$/, 'nominativo non valido');

const operatorSchema = z.object({
  callsign: callsignSchema,
  role: z.enum(['operator', 'commander', 'dispatcher']),
  channels: z.array(z.string().trim().min(1).max(64)).max(24).optional(),
  notes: z.string().trim().max(240).optional(),
});

const operatorPatchSchema = operatorSchema.partial();

const devicePairingSchema = z.object({
  deviceName: z.string().trim().max(80).optional(),
});

const channelSchema = z.object({
  name: z.string().trim().min(2).max(24),
  frequency: z.string().trim().min(3).max(24),
});

const zoneSchema = z.object({
  label: z.string().trim().min(1).max(60),
  lat: z.number().min(-90).max(90),
  lng: z.number().min(-180).max(180),
  radiusMeters: z.number().min(50).max(10000),
});

async function pairingPayload(
  req: Request,
  store: JsonStore,
  config: RuntimeConfig,
  operator: Operator,
  deviceName?: string,
): Promise<{
  code: string;
  callsign: string;
  role: string;
  expiresAt: string;
  baseUrl: string;
  payload: string;
  qrDataUrl: string;
  operatorId: string;
  deviceName: string | null;
}> {
  const pairing = store.createPairingCode(
    operator.callsign,
    operator.role,
    config.pairingTtlMinutes * 60 * 1000,
    { operatorId: operator.id, ...(deviceName ? { deviceName } : {}) },
  );
  const host = req.get('host') ?? 'localhost';
  const baseUrl = config.publicBaseUrl ?? `${req.protocol}://${host}`;
  const payload = JSON.stringify({
    v: 1,
    kind: 'tactical-radio-pair',
    baseUrl,
    code: pairing.code,
    server: config.serverName,
    expiresAt: pairing.expiresAt,
    operatorId: operator.id,
    callsign: operator.callsign,
    deviceName: pairing.deviceName ?? null,
  });
  const qrDataUrl = await QRCode.toDataURL(payload, {
    errorCorrectionLevel: 'M',
    margin: 2,
    width: 420,
    color: { dark: '#07110a', light: '#f4fff7' },
  });
  return {
    code: pairing.code,
    callsign: pairing.callsign,
    role: pairing.role,
    expiresAt: pairing.expiresAt,
    baseUrl,
    payload,
    qrDataUrl,
    operatorId: operator.id,
    deviceName: pairing.deviceName ?? null,
  };
}

export function createAdminRouter(
  store: JsonStore,
  config: RuntimeConfig,
  hub: RelayHub,
  pushEnabled: boolean,
): Router {
  const router = Router();

  const adminAuth = (req: Request, res: Response, next: NextFunction): void => {
    // Solo header: un token nell'URL finirebbe in cronologia e log del proxy.
    const provided = req.header('x-admin-token')?.trim() ?? '';
    if (!provided || !safeTokenEqual(config.adminToken, provided)) {
      res.status(401).json({ error: 'unauthorized' });
      return;
    }
    next();
  };

  router.use(adminAuth);

  router.get('/overview', (_req, res) => {
    const devices = store.listDevices();
    const channels = store.listChannels().map((channel) => ({
      ...channel,
      memberCount: store.operatorsOfChannel(channel.id).length,
      deviceCount: devices.filter((device) => device.channels.includes(channel.id)).length,
    }));
    const operators = store.listOperators().map((operator) => {
      const owned = devices.filter((device) => device.operatorId === operator.id);
      return {
        ...operator,
        online: owned.some((device) => hub.isOnline(device.id)),
        onlineCount: owned.filter((device) => hub.isOnline(device.id)).length,
        deviceCount: owned.length,
        lastSeenAt:
          owned
            .map((device) => device.lastSeenAt)
            .filter((value): value is string => Boolean(value))
            .sort()
            .at(-1) ?? null,
        devices: owned.map((device) => ({
          id: device.id,
          name: device.name,
          callsign: device.callsign,
          platform: device.pushPlatform ?? null,
          online: hub.isOnline(device.id),
          lastSeenAt: device.lastSeenAt ?? null,
          location: device.lastLocation ?? null,
          revoked: device.revoked,
        })),
      };
    });
    res.json({
      server: {
        name: config.serverName,
        version: RELAY_VERSION,
        uptime: Math.round(process.uptime()),
        tls: Boolean(config.tlsCertFile && config.tlsKeyFile),
        publicBaseUrl: config.publicBaseUrl ?? null,
      },
      pushEnabled,
      operators,
      devices: devices.map((device) => ({
        id: device.id,
        operatorId: device.operatorId,
        name: device.name,
        callsign: device.callsign,
        role: device.role,
        online: hub.isOnline(device.id),
        channels: device.channels,
        lastSeenAt: device.lastSeenAt ?? null,
        revoked: device.revoked,
      })),
      channels,
      onlineCount: operators.filter((operator) => operator.online).length,
      activeSos: store.activeSos(),
      incidents: store.listIncidents().slice(0, 120),
      audit: store.listAuditEvents(200),
      zones: store.listZones(),
      members: hub.memberViews(),
      consoleDeviceId: CONSOLE_DEVICE_ID,
    });
  });

  // Biglietto a breve scadenza per aprire il WebSocket della console senza
  // esporre il token admin nell'URL. La console si autentica come CENTRALE.
  router.post('/console-ticket', (_req, res) => {
    const station = store.ensureConsoleStation();
    const { ticket, expiresAt } = signConsoleTicket(
      store.metaData.secret,
      station.id,
    );
    res.json({
      ticket,
      expiresAt,
      deviceId: station.id,
      callsign: station.callsign,
    });
  });

  router.post('/operators', (req, res) => {
    const parsed = operatorSchema.safeParse(req.body);
    if (!parsed.success) {
      res.status(400).json({ error: 'bad_request' });
      return;
    }
    try {
      const operator = store.createOperator(
        parsed.data.callsign,
        parsed.data.role,
        parsed.data.channels,
      );
      if (parsed.data.notes) {
        store.updateOperator(operator.id, { notes: parsed.data.notes });
      }
      res.status(201).json({ operator: store.findOperator(operator.id) ?? operator });
    } catch (error) {
      if (error instanceof Error && error.message === 'callsign_taken') {
        res.status(409).json({ error: 'callsign_taken' });
        return;
      }
      throw error;
    }
  });

  router.patch('/operators/:id', (req, res) => {
    const operatorId = req.params.id;
    if (!operatorId) {
      res.status(400).json({ error: 'bad_request' });
      return;
    }
    const parsed = operatorPatchSchema.safeParse(req.body);
    if (!parsed.success) {
      res.status(400).json({ error: 'bad_request' });
      return;
    }
    if (!store.findOperator(operatorId)) {
      res.status(404).json({ error: 'not_found' });
      return;
    }
    if (operatorId === CONSOLE_OPERATOR_ID) {
      res.status(400).json({ error: 'console_station' });
      return;
    }
    try {
      const operator = store.updateOperator(operatorId, parsed.data);
      if (!operator) {
        res.status(404).json({ error: 'not_found' });
        return;
      }
      // Il cambio di canali deve raggiungere subito i dispositivi connessi.
      hub.refreshPresence();
      res.json({ operator });
    } catch (error) {
      if (error instanceof Error && error.message === 'callsign_taken') {
        res.status(409).json({ error: 'callsign_taken' });
        return;
      }
      throw error;
    }
  });

  router.delete('/operators/:id', (req, res) => {
    const operatorId = req.params.id;
    if (!operatorId) {
      res.status(400).json({ error: 'bad_request' });
      return;
    }
    const operator = store.findOperator(operatorId);
    if (!operator) {
      res.status(404).json({ error: 'not_found' });
      return;
    }
    if (operatorId === CONSOLE_OPERATOR_ID) {
      res.status(400).json({ error: 'console_station' });
      return;
    }
    const devices = store.devicesOfOperator(operatorId);
    if (!store.deleteOperator(operatorId)) {
      res.status(404).json({ error: 'not_found' });
      return;
    }
    for (const device of devices) {
      hub.announceDeviceRemoved(device.id);
      hub.disconnectDevice(device.id);
    }
    res.json({ ok: true, removedDevices: devices.length });
  });

  router.post('/operators/:id/pairing', async (req, res) => {
    const operatorId = req.params.id;
    if (!operatorId) {
      res.status(400).json({ error: 'bad_request' });
      return;
    }
    const operator = store.findOperator(operatorId);
    if (!operator) {
      res.status(404).json({ error: 'not_found' });
      return;
    }
    if (operatorId === CONSOLE_OPERATOR_ID) {
      res.status(400).json({ error: 'console_station' });
      return;
    }
    const parsed = devicePairingSchema.safeParse(req.body ?? {});
    const deviceName = parsed.success ? parsed.data.deviceName : undefined;
    try {
      const data = await pairingPayload(req, store, config, operator, deviceName);
      res.json(data);
    } catch (error) {
      console.error('[admin] generazione QR fallita:', error);
      res.status(500).json({ error: 'qr_failed' });
    }
  });

  // Compatibilità: crea un nuovo operatore e il suo primo QR in un colpo solo.
  router.post('/pairing', async (req, res) => {
    const parsed = operatorSchema.safeParse(req.body);
    if (!parsed.success) {
      res.status(400).json({ error: 'bad_request' });
      return;
    }
    if (store.callsignExists(parsed.data.callsign)) {
      res.status(409).json({ error: 'callsign_taken' });
      return;
    }
    try {
      const operator = store.createOperator(
        parsed.data.callsign,
        parsed.data.role,
        parsed.data.channels,
      );
      const data = await pairingPayload(req, store, config, operator);
      res.json(data);
    } catch (error) {
      if (error instanceof Error && error.message === 'callsign_taken') {
        res.status(409).json({ error: 'callsign_taken' });
        return;
      }
      console.error('[admin] generazione QR fallita:', error);
      res.status(500).json({ error: 'qr_failed' });
    }
  });

  router.post('/devices/:id/revoke', (req, res) => {
    const deviceId = req.params.id;
    if (!deviceId) {
      res.status(400).json({ error: 'bad_request' });
      return;
    }
    if (deviceId === CONSOLE_DEVICE_ID) {
      res.status(400).json({ error: 'console_station' });
      return;
    }
    const device = store.revokeDevice(deviceId);
    if (!device) {
      res.status(404).json({ error: 'not_found' });
      return;
    }
    hub.disconnectDevice(device.id);
    res.json({ ok: true });
  });

  router.delete('/devices/:id', (req, res) => {
    const deviceId = req.params.id;
    if (!deviceId) {
      res.status(400).json({ error: 'bad_request' });
      return;
    }
    if (deviceId === CONSOLE_DEVICE_ID) {
      res.status(400).json({ error: 'console_station' });
      return;
    }
    const device = store.findDevice(deviceId);
    if (!device) {
      res.status(404).json({ error: 'not_found' });
      return;
    }
    store.deleteDevice(deviceId);
    hub.announceDeviceRemoved(deviceId);
    hub.disconnectDevice(deviceId);
    res.json({ ok: true });
  });

  router.post('/channels', (req, res) => {
    const parsed = channelSchema.safeParse(req.body);
    if (!parsed.success) {
      res.status(400).json({ error: 'bad_request' });
      return;
    }
    try {
      const channel = store.createChannel(
        parsed.data.name,
        parsed.data.frequency,
        'admin',
      );
      hub.announceChannel(channel);
      res.status(201).json({ channel });
    } catch (error) {
      if (error instanceof Error && error.message === 'channel_name_taken') {
        res.status(409).json({ error: 'channel_name_taken' });
        return;
      }
      throw error;
    }
  });

  router.post('/zones', (req, res) => {
    const parsed = zoneSchema.safeParse(req.body);
    if (!parsed.success) {
      res.status(400).json({ error: 'bad_request' });
      return;
    }
    const zone = store.addZone({ ...parsed.data, createdBy: 'CENTRALE' });
    hub.notifyZonesChanged();
    res.status(201).json({ zone, zones: store.listZones() });
  });

  router.delete('/zones/:id', (req, res) => {
    const zoneId = req.params.id;
    if (!zoneId) {
      res.status(400).json({ error: 'bad_request' });
      return;
    }
    if (!store.deleteZone(zoneId)) {
      res.status(404).json({ error: 'not_found' });
      return;
    }
    hub.forgetZone(zoneId);
    hub.notifyZonesChanged();
    res.json({ ok: true, zones: store.listZones() });
  });

  router.post('/sos/:id/resolve', (req, res) => {
    const sosId = req.params.id;
    if (!sosId) {
      res.status(400).json({ error: 'bad_request' });
      return;
    }
    const event = hub.resolveSosAsAdmin(sosId);
    if (!event) {
      res.status(404).json({ error: 'not_found' });
      return;
    }
    res.json({ event });
  });

  router.use((_req, res) => {
    res.status(404).json({ error: 'not_found' });
  });

  return router;
}
