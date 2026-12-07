import { Router, type NextFunction, type Request, type Response } from 'express';
import { z } from 'zod';
import { signDeviceToken, verifyDeviceToken } from './auth';
import { RELAY_VERSION, type RelayConfig } from './config';
import type { RelayHub } from './hub';
import type { JsonStore } from './store';
import type { Device } from './types';
import { toPublicDevice } from './types';

type RuntimeConfig = RelayConfig & { adminToken: string };
type AuthedRequest = Request & { device?: Device };

export interface ApiContext {
  store: JsonStore;
  config: RuntimeConfig;
  hub: RelayHub;
}

const deviceBodySchema = z.object({
  code: z.string().trim().min(4).max(32),
  deviceName: z.string().trim().max(80).optional(),
  platform: z.enum(['android', 'ios']).optional(),
});

const channelBodySchema = z.object({
  name: z.string().trim().min(2).max(24),
  frequency: z.string().trim().min(3).max(24),
});

const pushTokenBodySchema = z.object({
  token: z.string().trim().min(10).max(4096),
  platform: z.enum(['android', 'ios']),
});

const sosBodySchema = z.object({
  lat: z.number().min(-90).max(90).optional(),
  lng: z.number().min(-180).max(180).optional(),
  accuracy: z.number().min(0).max(100000).optional(),
  message: z.string().trim().max(240).optional(),
});

export function createApiRouter({ store, config, hub }: ApiContext): Router {
  const router = Router();

  // A pairing code is short; throttle globally to make guessing impractical.
  const pairingWindow = { start: Date.now(), count: 0 };
  const allowPairingAttempt = (): boolean => {
    if (Date.now() - pairingWindow.start > 10 * 60 * 1000) {
      pairingWindow.start = Date.now();
      pairingWindow.count = 0;
    }
    pairingWindow.count += 1;
    return pairingWindow.count <= 30;
  };

  const auth = (req: Request, res: Response, next: NextFunction): void => {
    const header = req.header('authorization');
    const token = header?.startsWith('Bearer ') ? header.slice(7).trim() : null;
    if (!token) {
      res.status(401).json({ error: 'unauthorized' });
      return;
    }
    const payload = verifyDeviceToken(store.metaData.secret, token);
    if (!payload) {
      res.status(401).json({ error: 'unauthorized' });
      return;
    }
    const device = store.findDevice(payload.sub);
    if (!device || device.revoked) {
      res.status(401).json({ error: 'unauthorized' });
      return;
    }
    (req as AuthedRequest).device = device;
    next();
  };

  router.get('/server', (_req, res) => {
    res.json({
      name: config.serverName,
      version: RELAY_VERSION,
      pairing: true,
      encryption: 'client-side-aes-256-gcm',
      transport: 'websocket',
    });
  });

  router.post('/pair', (req, res) => {
    if (!allowPairingAttempt()) {
      res.status(429).json({ error: 'too_many_attempts' });
      return;
    }
    const parsed = deviceBodySchema.safeParse(req.body);
    if (!parsed.success) {
      res.status(400).json({ error: 'bad_request' });
      return;
    }
    const pairing = store.consumePairingCode(parsed.data.code);
    if (!pairing) {
      res.status(404).json({ error: 'invalid_code' });
      return;
    }
    // Un QR può essere emesso per un operatore esistente (nuovo dispositivo
    // dello stesso nominativo) oppure per un operatore appena creato.
    // Se l'operatore del QR è stato eliminato, il codice non deve resuscitarlo.
    let operator = pairing.operatorId
      ? store.findOperator(pairing.operatorId)
      : store.findOperatorByCallsign(pairing.callsign);
    if (pairing.operatorId && !operator) {
      res.status(404).json({ error: 'invalid_code' });
      return;
    }
    if (!operator) {
      try {
        operator = store.createOperator(pairing.callsign, pairing.role);
      } catch (error) {
        if (error instanceof Error && error.message === 'callsign_taken') {
          operator = store.findOperatorByCallsign(pairing.callsign);
        }
        if (!operator) {
          res.status(409).json({ error: 'callsign_taken' });
          return;
        }
      }
    }
    const device = store.createDeviceForOperator(
      operator.id,
      pairing.deviceName ?? parsed.data.deviceName ?? `Dispositivo ${operator.callsign}`,
      parsed.data.platform,
    );
    store.attachPairingDevice(pairing.code, device.id);
    const token = signDeviceToken(
      store.metaData.secret,
      device.id,
      device.role,
      config.tokenTtlDays,
    );
    res.json({
      token,
      device: toPublicDevice(device),
      server: {
        name: config.serverName,
        version: RELAY_VERSION,
      },
      channels: store.listChannels(),
    });
  });

  router.get('/me', auth, (req, res) => {
    const device = (req as AuthedRequest).device;
    if (!device) {
      res.status(401).json({ error: 'unauthorized' });
      return;
    }
    res.json({
      device: toPublicDevice(device),
      channels: store.listChannels(),
      activeSos: store.activeSos(),
      server: {
        name: config.serverName,
        version: RELAY_VERSION,
      },
    });
  });

  router.get('/channels', auth, (req, res) => {
    const device = (req as AuthedRequest).device;
    res.json({
      channels: store.listChannels(),
      joined: device?.channels ?? [],
    });
  });

  router.post('/channels', auth, (req, res) => {
    const device = (req as AuthedRequest).device;
    if (!device) {
      res.status(401).json({ error: 'unauthorized' });
      return;
    }
    const parsed = channelBodySchema.safeParse(req.body);
    if (!parsed.success) {
      res.status(400).json({ error: 'bad_request' });
      return;
    }
    try {
      const channel = store.createChannel(
        parsed.data.name,
        parsed.data.frequency,
        device.id,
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

  router.get('/channels/:id/messages', auth, (req, res) => {
    const channelId = req.params.id;
    if (!channelId) {
      res.status(400).json({ error: 'bad_request' });
      return;
    }
    if (!store.findChannel(channelId)) {
      res.status(404).json({ error: 'not_found' });
      return;
    }
    const limit = Math.min(200, Math.max(1, Number.parseInt(req.query.limit as string, 10) || 100));
    res.json({
      messages: store.messagesForChannel(channelId, limit),
    });
  });

  router.post('/push-token', auth, (req, res) => {
    const device = (req as AuthedRequest).device;
    if (!device) {
      res.status(401).json({ error: 'unauthorized' });
      return;
    }
    const parsed = pushTokenBodySchema.safeParse(req.body);
    if (!parsed.success) {
      res.status(400).json({ error: 'bad_request' });
      return;
    }
    store.setPushToken(device.id, parsed.data.token, parsed.data.platform);
    res.json({ ok: true, pushEnabled: true });
  });

  router.post('/sos', auth, (req, res) => {
    const device = (req as AuthedRequest).device;
    if (!device) {
      res.status(401).json({ error: 'unauthorized' });
      return;
    }
    const parsed = sosBodySchema.safeParse(req.body);
    if (!parsed.success) {
      res.status(400).json({ error: 'bad_request' });
      return;
    }
    const event = hub.createSosFromDevice(device, parsed.data);
    res.status(201).json({ event });
  });

  router.post('/sos/:id/ack', auth, (req, res) => {
    const device = (req as AuthedRequest).device;
    if (!device) {
      res.status(401).json({ error: 'unauthorized' });
      return;
    }
    const sosId = req.params.id;
    if (!sosId) {
      res.status(400).json({ error: 'bad_request' });
      return;
    }
    const result = hub.acknowledgeSos(device, sosId);
    if (!result) {
      res.status(404).json({ error: 'not_found' });
      return;
    }
    res.json({ event: result.event, alreadyAcknowledged: result.alreadyAcknowledged });
  });

  router.get('/sos/active', auth, (_req, res) => {
    res.json({ events: store.activeSos() });
  });

  router.use((_req, res) => {
    res.status(404).json({ error: 'not_found' });
  });

  return router;
}
