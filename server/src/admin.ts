import { Router, type NextFunction, type Request, type Response } from 'express';
import QRCode from 'qrcode';
import { z } from 'zod';
import { safeTokenEqual } from './auth';
import { RELAY_VERSION, type RelayConfig } from './config';
import type { RelayHub } from './hub';
import type { JsonStore } from './store';

type RuntimeConfig = RelayConfig & { adminToken: string };

const callsignSchema = z
  .string()
  .trim()
  .min(2)
  .max(24)
  .regex(/^[A-Za-z0-9][A-Za-z0-9 _-]*$/, 'nominativo non valido');

const pairingSchema = z.object({
  callsign: callsignSchema,
  role: z.enum(['operator', 'commander']),
});

const channelSchema = z.object({
  name: z.string().trim().min(2).max(24),
  frequency: z.string().trim().min(3).max(24),
});

export function createAdminRouter(
  store: JsonStore,
  config: RuntimeConfig,
  hub: RelayHub,
  pushEnabled: boolean,
): Router {
  const router = Router();

  const adminAuth = (req: Request, res: Response, next: NextFunction): void => {
    const header = req.header('x-admin-token');
    const queryToken = typeof req.query.token === 'string' ? req.query.token : null;
    const provided = header?.trim() || queryToken?.trim() || '';
    if (!provided || !safeTokenEqual(config.adminToken, provided)) {
      res.status(401).json({ error: 'unauthorized' });
      return;
    }
    next();
  };

  router.use(adminAuth);

  router.get('/overview', (_req, res) => {
    const channels = store.listChannels().map((channel) => ({
      ...channel,
      memberCount: store
        .listDevices()
        .filter((device) => device.channels.includes(channel.id)).length,
    }));
    res.json({
      server: {
        name: config.serverName,
        version: RELAY_VERSION,
        uptime: Math.round(process.uptime()),
      },
      pushEnabled,
      devices: store.listDevices().map((device) => ({
        id: device.id,
        callsign: device.callsign,
        role: device.role,
        online: hub.isOnline(device.id),
        channels: device.channels,
        lastSeenAt: device.lastSeenAt ?? null,
        revoked: device.revoked,
      })),
      channels,
      onlineCount: hub.onlineCount(),
      activeSos: store.activeSos(),
    });
  });

  router.post('/pairing', (req, res) => {
    const parsed = pairingSchema.safeParse(req.body);
    if (!parsed.success) {
      res.status(400).json({ error: 'bad_request' });
      return;
    }
    if (store.callsignExists(parsed.data.callsign)) {
      res.status(409).json({ error: 'callsign_taken' });
      return;
    }
    const pairing = store.createPairingCode(
      parsed.data.callsign,
      parsed.data.role,
      config.pairingTtlMinutes * 60 * 1000,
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
    });

    QRCode.toDataURL(payload, {
      errorCorrectionLevel: 'M',
      margin: 2,
      width: 420,
      color: { dark: '#07110a', light: '#f4fff7' },
    })
      .then((qrDataUrl) => {
        res.json({
          code: pairing.code,
          callsign: pairing.callsign,
          role: pairing.role,
          expiresAt: pairing.expiresAt,
          baseUrl,
          payload,
          qrDataUrl,
        });
      })
      .catch((error: unknown) => {
        console.error('[admin] generazione QR fallita:', error);
        res.status(500).json({ error: 'qr_failed' });
      });
  });

  router.post('/devices/:id/revoke', (req, res) => {
    const deviceId = req.params.id;
    if (!deviceId) {
      res.status(400).json({ error: 'bad_request' });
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
