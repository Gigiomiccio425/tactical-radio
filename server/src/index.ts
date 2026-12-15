import express, { type NextFunction, type Request, type Response } from 'express';
import { readFileSync } from 'node:fs';
import http from 'node:http';
import https from 'node:https';
import { join } from 'node:path';
import { createAdminRouter } from './admin';
import { createApiRouter } from './api';
import { configFromEnv, RELAY_VERSION, type RelayConfig } from './config';
import { RelayHub } from './hub';
import { PushService } from './push';
import { JsonStore } from './store';

export type RuntimeConfig = RelayConfig & { adminToken: string };

export interface CreateRelayOptions extends Partial<RelayConfig> {}

export interface RelayInstance {
  app: express.Express;
  server: http.Server | https.Server;
  store: JsonStore;
  hub: RelayHub;
  push: PushService;
  config: RuntimeConfig;
  start(port?: number): Promise<number>;
  close(): Promise<void>;
}

export async function createRelay(
  overrides: CreateRelayOptions = {},
): Promise<RelayInstance> {
  const envDefaults = configFromEnv();
  const merged: RelayConfig = { ...envDefaults, ...overrides };
  const store = JsonStore.open(merged.dataDir);
  const publicDir = join(__dirname, '..', 'public');
  const consoleHtml = readFileSync(join(publicDir, 'console.html'), 'utf8');
  const consoleCss = readFileSync(join(publicDir, 'console.css'), 'utf8');
  const consoleJs = readFileSync(join(publicDir, 'console.js'), 'utf8');
  const consoleFonts = new Map<string, Buffer>([
    ['JetBrainsMono-Medium.ttf', readFileSync(join(publicDir, 'fonts', 'JetBrainsMono-Medium.ttf'))],
    ['JetBrainsMono-Bold.ttf', readFileSync(join(publicDir, 'fonts', 'JetBrainsMono-Bold.ttf'))],
  ]);
  const config: RuntimeConfig = {
    ...merged,
    adminToken: merged.adminToken ?? store.metaData.adminToken,
  };
  const push = new PushService(config.fcmServiceAccount, (token) => store.clearPushToken(token));

  const app = express();
  app.disable('x-powered-by');
  if (config.trustProxy) {
    app.set('trust proxy', 1);
  }
  app.use(express.json({ limit: '256kb' }));
  app.use((req, res, next) => {
    res.setHeader('X-Content-Type-Options', 'nosniff');
    res.setHeader('Referrer-Policy', 'no-referrer');
    res.setHeader('X-Frame-Options', 'SAMEORIGIN');
    if (req.secure || req.header('x-forwarded-proto') === 'https') {
      res.setHeader(
        'Strict-Transport-Security',
        'max-age=31536000; includeSubDomains',
      );
    }
    res.setHeader(
      'Content-Security-Policy',
      "default-src 'self'; img-src 'self' data:; style-src 'self'; script-src 'self'; connect-src 'self' ws: wss:; media-src 'self' blob:",
    );
    next();
  });

  let tlsEnabled = false;
  let server: http.Server | https.Server;
  if (config.tlsCertFile && config.tlsKeyFile) {
    server = https.createServer(
      {
        cert: readFileSync(config.tlsCertFile),
        key: readFileSync(config.tlsKeyFile),
        minVersion: 'TLSv1.2',
      },
      app,
    );
    tlsEnabled = true;
  } else {
    if (config.tlsCertFile || config.tlsKeyFile) {
      console.warn(
        '[relay] TLS disattivato: imposta insieme TLS_CERT_FILE e TLS_KEY_FILE',
      );
    }
    server = http.createServer(app);
  }
  const hub = new RelayHub(server, store, push, { serverName: config.serverName });

  app.get('/health', (_req, res) => {
    res.json({
      ok: true,
      name: config.serverName,
      version: RELAY_VERSION,
      uptime: Math.round(process.uptime()),
      tls: tlsEnabled,
    });
  });

  app.use('/api/admin', createAdminRouter(store, config, hub, push.enabled));
  app.use('/api', createApiRouter({ store, config, hub }));

  app.get(['/console', '/console/', '/admin', '/admin/'], (_req, res) => {
    res.setHeader('Cache-Control', 'no-store');
    res.setHeader('X-Robots-Tag', 'noindex, nofollow');
    res.type('html').send(consoleHtml);
  });
  // no-cache: il browser rivalida gli asset dopo un aggiornamento del relay.
  app.get('/console/fonts/:file', (req, res) => {
    const font = consoleFonts.get(req.params.file ?? '');
    if (!font) {
      res.status(404).type('text/plain').send('Not found');
      return;
    }
    res.setHeader('Cache-Control', 'public, max-age=86400');
    res.type('font/ttf').send(font);
  });
  app.get('/console/console.css', (_req, res) => {
    res.setHeader('Cache-Control', 'no-cache');
    res.type('text/css').send(consoleCss);
  });
  app.get('/console/console.js', (_req, res) => {
    res.setHeader('Cache-Control', 'no-cache');
    res.type('application/javascript').send(consoleJs);
  });
  app.get('/', (_req, res) => {
    res.redirect('/console');
  });

  app.use((req, res) => {
    if (req.path.startsWith('/api')) {
      res.status(404).json({ error: 'not_found' });
      return;
    }
    res.status(404).type('text/plain').send('Not found');
  });

  app.use((error: unknown, _req: Request, res: Response, _next: NextFunction) => {
    const status =
      typeof error === 'object' && error !== null && 'status' in error
        ? Number((error as { status?: unknown }).status)
        : 500;
    if (status >= 400 && status < 500) {
      res.status(status).json({ error: 'bad_request' });
      return;
    }
    console.error('[http] errore non gestito:', error);
    res.status(500).json({ error: 'internal' });
  });

  let started = false;
  let closed = false;

  const start = async (port = config.port): Promise<number> => {
    if (started) {
      const address = server.address();
      return typeof address === 'object' && address ? address.port : port;
    }
    await new Promise<void>((resolve, reject) => {
      const onError = (error: Error): void => {
        server.off('error', onError);
        reject(error);
      };
      server.once('error', onError);
      server.listen(port, '0.0.0.0', () => {
        server.off('error', onError);
        resolve();
      });
    });
    started = true;
    const address = server.address();
    return typeof address === 'object' && address ? address.port : port;
  };

  const close = async (): Promise<void> => {
    if (closed) {
      return;
    }
    closed = true;
    await hub.close();
    if (started) {
      await new Promise<void>((resolve, reject) => {
        server.close((error) => (error ? reject(error) : resolve()));
      });
    }
  };

  return { app, server, store, hub, push, config, start, close };
}

async function main(): Promise<void> {
  const relay = await createRelay();
  const port = await relay.start();
  const scheme = relay.config.tlsCertFile && relay.config.tlsKeyFile ? 'https' : 'http';
  console.info(
    `[relay] ${relay.config.serverName} v${RELAY_VERSION} in ascolto su :${port} (${scheme})`,
  );
  console.info(`[relay] console operativa: ${scheme}://localhost:${port}/console`);
  if (scheme === 'http') {
    console.warn(
      '[relay] HTTP attivo: l\'app richiede HTTPS. Configura TLS_CERT_FILE/TLS_KEY_FILE o un reverse proxy TLS.',
    );
  }
  console.info(`[relay] cartella dati: ${relay.config.dataDir}`);
  if (relay.store.metaIsNew && !process.env.ADMIN_TOKEN) {
    console.info(
      `[relay] token admin generato e salvato in ${join(relay.config.dataDir, 'meta.json')}: ${relay.config.adminToken}`,
    );
  } else if (!process.env.ADMIN_TOKEN) {
    console.info(
      `[relay] token admin disponibile in ${join(relay.config.dataDir, 'meta.json')} (oppure imposta ADMIN_TOKEN)`,
    );
  }
  console.info(
    `[relay] push FCM: ${relay.push.enabled ? 'attivo' : 'disattivato (FCM_SERVICE_ACCOUNT non impostato)'}`,
  );

  // Rete di sicurezza: un errore sfuggito a un handler viene registrato e non
  // termina il relay, che deve restare in ascolto per il resto della squadra.
  process.on('uncaughtException', (error) => {
    console.error('[relay] eccezione non gestita, il relay resta attivo:', error);
  });
  process.on('unhandledRejection', (reason) => {
    console.error('[relay] promise rifiutata non gestita:', reason);
  });

  let shuttingDown = false;
  const shutdown = async (signal: string): Promise<void> => {
    if (shuttingDown) {
      return;
    }
    shuttingDown = true;
    console.info(`[relay] ricevuto ${signal}, chiusura…`);
    try {
      await relay.close();
      process.exit(0);
    } catch (error) {
      console.error('[relay] errore in chiusura:', error);
      process.exit(1);
    }
  };
  process.on('SIGINT', () => {
    void shutdown('SIGINT');
  });
  process.on('SIGTERM', () => {
    void shutdown('SIGTERM');
  });
}

if (typeof require !== 'undefined' && require.main === module) {
  void main().catch((error: unknown) => {
    console.error('[relay] avvio fallito:', error);
    process.exit(1);
  });
}
