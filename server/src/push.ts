import { readFileSync } from 'node:fs';
import { createSign } from 'node:crypto';
import type { Device } from './types';

interface ServiceAccount {
  project_id: string;
  client_email: string;
  private_key: string;
}

export interface PushNotification {
  title: string;
  body: string;
  data?: Record<string, string>;
}

export interface PushTarget {
  token: string;
  platform: 'android' | 'ios';
}

interface CachedAccessToken {
  value: string;
  expiresAt: number;
}

/**
 * Sends notifications through Firebase Cloud Messaging HTTP v1.
 * FCM delivers to both Android (directly) and iOS (through APNs), so a single
 * service account covers the whole team. When no service account is mounted,
 * the relay keeps working and simply skips push delivery.
 */
export class PushService {
  private readonly account: ServiceAccount | null = null;
  private cachedAccess: CachedAccessToken | null = null;

  constructor(
    serviceAccountPath?: string,
    private readonly onInvalidToken?: (token: string) => void,
  ) {
    if (!serviceAccountPath) {
      console.info('[push] disattivato: FCM_SERVICE_ACCOUNT non configurato');
      return;
    }
    try {
      const parsed = JSON.parse(readFileSync(serviceAccountPath, 'utf8')) as Partial<ServiceAccount>;
      if (!parsed.project_id || !parsed.client_email || !parsed.private_key) {
        throw new Error('campi project_id, client_email o private_key mancanti');
      }
      this.account = {
        project_id: parsed.project_id,
        client_email: parsed.client_email,
        private_key: parsed.private_key,
      };
      console.info(`[push] FCM attivo per il progetto ${this.account.project_id}`);
    } catch (error) {
      console.error('[push] service account non valido, push disattivate:', error);
    }
  }

  get enabled(): boolean {
    return this.account !== null;
  }

  targetsFromDevices(devices: Device[], excludeDeviceId?: string): PushTarget[] {
    const targets: PushTarget[] = [];
    const seen = new Set<string>();
    for (const device of devices) {
      if (device.id === excludeDeviceId || !device.pushToken || seen.has(device.pushToken)) {
        continue;
      }
      seen.add(device.pushToken);
      targets.push({
        token: device.pushToken,
        platform: device.pushPlatform ?? 'android',
      });
    }
    return targets;
  }

  async send(targets: PushTarget[], notification: PushNotification): Promise<void> {
    if (!this.account || targets.length === 0) {
      return;
    }
    try {
      const accessToken = await this.getAccessToken();
      await Promise.allSettled(
        targets.map((target) => this.sendOne(accessToken, target, notification)),
      );
    } catch (error) {
      console.error('[push] invio non riuscito:', error);
    }
  }

  private async sendOne(
    accessToken: string,
    target: PushTarget,
    notification: PushNotification,
  ): Promise<void> {
    if (!this.account) {
      return;
    }
    const body = {
      message: {
        token: target.token,
        notification: {
          title: notification.title,
          body: notification.body,
        },
        data: notification.data ?? {},
        android: {
          priority: 'HIGH',
          notification: {
            channel_id: 'tactical_radio_alerts',
            sound: 'default',
          },
        },
        apns: {
          headers: {
            'apns-priority': '10',
          },
          payload: {
            aps: {
              sound: 'default',
            },
          },
        },
      },
    };

    const response = await fetch(
      `https://fcm.googleapis.com/v1/projects/${this.account.project_id}/messages:send`,
      {
        method: 'POST',
        headers: {
          authorization: `Bearer ${accessToken}`,
          'content-type': 'application/json',
        },
        body: JSON.stringify(body),
      },
    );

    if (!response.ok) {
      const text = await response.text();
      if (response.status === 404 || text.includes('UNREGISTERED')) {
        this.onInvalidToken?.(target.token);
      }
      console.warn(`[push] FCM ${response.status}: ${text.slice(0, 300)}`);
    }
  }

  private async getAccessToken(): Promise<string> {
    if (this.cachedAccess && this.cachedAccess.expiresAt > Date.now() + 60_000) {
      return this.cachedAccess.value;
    }
    if (!this.account) {
      throw new Error('FCM non configurato');
    }

    const now = Math.floor(Date.now() / 1000);
    const header = Buffer.from(JSON.stringify({ alg: 'RS256', typ: 'JWT' })).toString('base64url');
    const claims = Buffer.from(
      JSON.stringify({
        iss: this.account.client_email,
        scope: 'https://www.googleapis.com/auth/firebase.messaging',
        aud: 'https://oauth2.googleapis.com/token',
        iat: now,
        exp: now + 3600,
      }),
    ).toString('base64url');
    const signingInput = `${header}.${claims}`;
    const signer = createSign('RSA-SHA256');
    signer.update(signingInput);
    signer.end();
    const assertion = `${signingInput}.${signer.sign(this.account.private_key).toString('base64url')}`;

    const response = await fetch('https://oauth2.googleapis.com/token', {
      method: 'POST',
      headers: { 'content-type': 'application/x-www-form-urlencoded' },
      body: new URLSearchParams({
        grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
        assertion,
      }).toString(),
    });
    if (!response.ok) {
      throw new Error(`token OAuth FCM ${response.status}: ${(await response.text()).slice(0, 300)}`);
    }
    const payload = (await response.json()) as {
      access_token?: string;
      expires_in?: number;
    };
    if (!payload.access_token) {
      throw new Error('risposta OAuth FCM senza access_token');
    }
    this.cachedAccess = {
      value: payload.access_token,
      expiresAt: Date.now() + (payload.expires_in ?? 3600) * 1000,
    };
    return payload.access_token;
  }
}
