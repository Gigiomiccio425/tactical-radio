import { createHmac, createHash, timingSafeEqual } from 'node:crypto';
import type { DeviceRole } from './types';

export interface DeviceTokenPayload {
  sub: string;
  role: DeviceRole;
  iat: number;
  exp: number;
}

function base64url(input: Buffer | string): string {
  return Buffer.from(input).toString('base64url');
}

export function signDeviceToken(
  secret: string,
  deviceId: string,
  role: DeviceRole,
  ttlDays: number,
): string {
  const now = Math.floor(Date.now() / 1000);
  const payload: DeviceTokenPayload = {
    sub: deviceId,
    role,
    iat: now,
    exp: now + Math.max(1, ttlDays) * 24 * 60 * 60,
  };
  const encoded = base64url(JSON.stringify(payload));
  const signature = createHmac('sha256', secret).update(encoded).digest('base64url');
  return `${encoded}.${signature}`;
}

export function verifyDeviceToken(secret: string, token: string): DeviceTokenPayload | null {
  const parts = token.split('.');
  if (parts.length !== 2) {
    return null;
  }
  const [encoded, signature] = parts;
  if (!encoded || !signature) {
    return null;
  }
  const expected = createHmac('sha256', secret).update(encoded).digest('base64url');
  const providedBuffer = Buffer.from(signature);
  const expectedBuffer = Buffer.from(expected);
  if (
    providedBuffer.length !== expectedBuffer.length ||
    !timingSafeEqual(providedBuffer, expectedBuffer)
  ) {
    return null;
  }
  try {
    const payload = JSON.parse(Buffer.from(encoded, 'base64url').toString('utf8')) as DeviceTokenPayload;
    if (
      typeof payload.sub !== 'string' ||
      (payload.role !== 'operator' && payload.role !== 'commander') ||
      typeof payload.exp !== 'number' ||
      payload.exp * 1000 <= Date.now()
    ) {
      return null;
    }
    return payload;
  } catch {
    return null;
  }
}

/** Constant-time comparison that does not leak the secret length. */
export function safeTokenEqual(expected: string, provided: string): boolean {
  const expectedHash = createHash('sha256').update(expected).digest();
  const providedHash = createHash('sha256').update(provided).digest();
  return timingSafeEqual(expectedHash, providedHash);
}
