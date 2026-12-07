export const RELAY_VERSION = '1.3.0';

export interface RelayConfig {
  port: number;
  dataDir: string;
  serverName: string;
  publicBaseUrl?: string;
  adminToken?: string;
  pairingTtlMinutes: number;
  tokenTtlDays: number;
  fcmServiceAccount?: string;
  trustProxy: boolean;
  logLevel: string;
  /** Certificato e chiave TLS per servire HTTPS direttamente dal relay. */
  tlsCertFile?: string;
  tlsKeyFile?: string;
}

function intEnv(value: string | undefined, fallback: number): number {
  const parsed = Number.parseInt(value ?? '', 10);
  return Number.isFinite(parsed) && parsed > 0 ? parsed : fallback;
}

function trimSlash(value: string | undefined): string | undefined {
  const trimmed = value?.trim();
  return trimmed ? trimmed.replace(/\/+$/, '') : undefined;
}

export function configFromEnv(env: NodeJS.ProcessEnv = process.env): RelayConfig {
  return {
    port: intEnv(env.PORT, 3000),
    dataDir: env.DATA_DIR?.trim() || './data',
    serverName: env.SERVER_NAME?.trim() || 'Tactical Relay',
    publicBaseUrl: trimSlash(env.PUBLIC_BASE_URL),
    adminToken: env.ADMIN_TOKEN?.trim() || undefined,
    pairingTtlMinutes: intEnv(env.PAIRING_TTL_MINUTES, 15),
    tokenTtlDays: intEnv(env.TOKEN_TTL_DAYS, 90),
    fcmServiceAccount: env.FCM_SERVICE_ACCOUNT?.trim() || undefined,
    trustProxy: env.TRUST_PROXY === '1' || env.TRUST_PROXY === 'true',
    logLevel: env.LOG_LEVEL?.trim() || 'info',
    tlsCertFile: env.TLS_CERT_FILE?.trim() || undefined,
    tlsKeyFile: env.TLS_KEY_FILE?.trim() || undefined,
  };
}
