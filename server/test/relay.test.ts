import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterAll, afterEach, beforeAll, describe, expect, it } from 'vitest';
import WebSocket from 'ws';
import { createRelay, type RelayInstance } from '../src/index';

const ADMIN_TOKEN = 'test-admin-token';
let relay: RelayInstance;
let baseUrl = '';

interface ClientWaiter {
  type: string;
  resolve: (value: any) => void;
  reject: (error: Error) => void;
  timer: NodeJS.Timeout | null;
}

class TestClient {
  readonly ws: WebSocket;
  readonly opened: Promise<void>;
  private readonly inbox = new Map<string, any[]>();
  private waiters: ClientWaiter[] = [];

  constructor(token: string) {
    this.ws = new WebSocket(baseUrl.replace(/^http/, 'ws') + '/ws');
    this.opened = new Promise<void>((resolve, reject) => {
      this.ws.once('open', () => {
        this.send({ type: 'auth', token });
        resolve();
      });
      this.ws.once('error', reject);
    });
    this.ws.on('message', (data) => this.onMessage(data.toString()));
    this.ws.on('close', () => {
      for (const waiter of this.waiters) {
        if (waiter.timer) {
          clearTimeout(waiter.timer);
        }
        waiter.reject(new Error(`socket closed while waiting for ${waiter.type}`));
      }
      this.waiters = [];
    });
  }

  static async connect(token: string): Promise<{ client: TestClient; auth: any }> {
    const client = new TestClient(token);
    await client.opened;
    const auth = await client.next('auth_ok');
    return { client, auth };
  }

  send(payload: unknown): void {
    this.ws.send(JSON.stringify(payload));
  }

  next<T = any>(type: string, timeoutMs = 5000): Promise<T> {
    const queued = this.inbox.get(type);
    if (queued && queued.length > 0) {
      return Promise.resolve(queued.shift() as T);
    }
    return new Promise<T>((resolve, reject) => {
      const waiter: ClientWaiter = {
        type,
        resolve: (value: any) => {
          if (waiter.timer) {
            clearTimeout(waiter.timer);
            waiter.timer = null;
          }
          resolve(value as T);
        },
        reject,
        timer: null,
      };
      waiter.timer = setTimeout(() => {
        waiter.timer = null;
        this.waiters = this.waiters.filter((candidate) => candidate !== waiter);
        reject(new Error(`timeout waiting for "${type}"`));
      }, timeoutMs);
      this.waiters.push(waiter);
    });
  }

  async close(): Promise<void> {
    if (this.ws.readyState === WebSocket.CLOSED) {
      return;
    }
    await new Promise<void>((resolve) => {
      const finish = (): void => resolve();
      this.ws.once('close', finish);
      this.ws.close();
      setTimeout(finish, 1000);
    });
  }

  private onMessage(raw: string): void {
    const message = JSON.parse(raw) as { type?: string };
    if (!message.type) {
      return;
    }
    const index = this.waiters.findIndex((waiter) => waiter.type === message.type);
    if (index >= 0) {
      const waiter = this.waiters.splice(index, 1)[0];
      waiter?.resolve(message);
      return;
    }
    const queue = this.inbox.get(message.type) ?? [];
    queue.push(message);
    this.inbox.set(message.type, queue);
  }
}

async function adminGet(path: string): Promise<any> {
  const response = await fetch(`${baseUrl}${path}`, {
    headers: { 'x-admin-token': ADMIN_TOKEN },
  });
  if (!response.ok) {
    throw new Error(`admin ${path} failed: ${response.status} ${await response.text()}`);
  }
  return response.json();
}

async function adminPost(path: string, body: unknown): Promise<any> {
  const response = await fetch(`${baseUrl}${path}`, {
    method: 'POST',
    headers: {
      'content-type': 'application/json',
      'x-admin-token': ADMIN_TOKEN,
    },
    body: JSON.stringify(body),
  });
  if (!response.ok) {
    throw new Error(`admin ${path} failed: ${response.status} ${await response.text()}`);
  }
  return response.json();
}

async function createPairing(callsign: string, role = 'operator'): Promise<any> {
  return adminPost('/api/admin/pairing', { callsign, role });
}

async function adminDelete(path: string): Promise<any> {
  const response = await fetch(`${baseUrl}${path}`, {
    method: 'DELETE',
    headers: { 'x-admin-token': ADMIN_TOKEN },
  });
  if (!response.ok) {
    throw new Error(`admin ${path} failed: ${response.status} ${await response.text()}`);
  }
  return response.json();
}

async function pairDevice(code: string): Promise<any> {
  const response = await fetch(`${baseUrl}/api/pair`, {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    body: JSON.stringify({ code, deviceName: 'test-device', platform: 'android' }),
  });
  if (!response.ok) {
    throw new Error(`pairing failed: ${response.status} ${await response.text()}`);
  }
  return response.json();
}

let clients: TestClient[] = [];

async function connectDevice(
  callsign: string,
  role = 'operator',
): Promise<{ client: TestClient; auth: any; paired: any }> {
  const pairing = await createPairing(callsign, role);
  const paired = await pairDevice(pairing.code);
  const { client, auth } = await TestClient.connect(paired.token);
  clients.push(client);
  return { client, auth, paired };
}

beforeAll(async () => {
  relay = await createRelay({
    dataDir: mkdtempSync(join(tmpdir(), 'tactical-relay-test-')),
    port: 0,
    adminToken: ADMIN_TOKEN,
    serverName: 'Test Relay',
    pairingTtlMinutes: 5,
    tokenTtlDays: 1,
    trustProxy: false,
  });
  const port = await relay.start(0);
  baseUrl = `http://127.0.0.1:${port}`;
});

afterEach(async () => {
  for (const client of clients) {
    await client.close();
  }
  clients = [];
});

afterAll(async () => {
  await relay.close();
  rmSync(relay.config.dataDir, { recursive: true, force: true });
});

describe('relay tattico', () => {
  it('genera il QR, accoppia il dispositivo e autentica il WebSocket', async () => {
    const pairing = await createPairing('ALFA');
    expect(pairing.qrDataUrl).toMatch(/^data:image\/png;base64,/);
    const payload = JSON.parse(pairing.payload);
    expect(payload.kind).toBe('tactical-radio-pair');
    expect(payload.code).toBe(pairing.code);
    expect(payload.baseUrl).toBe(baseUrl);

    const paired = await pairDevice(pairing.code);
    expect(paired.device.callsign).toBe('ALFA');
    expect(paired.device.role).toBe('operator');
    expect(paired.channels.map((channel: any) => channel.id)).toContain('alpha');

    const { client, auth } = await TestClient.connect(paired.token);
    clients.push(client);
    expect(auth.device.callsign).toBe('ALFA');
    expect(auth.server.name).toBe('Test Relay');
    expect(auth.members.some((member: any) => member.callsign === 'ALFA')).toBe(true);

    const me = await fetch(`${baseUrl}/api/me`, {
      headers: { authorization: `Bearer ${paired.token}` },
    });
    expect(me.status).toBe(200);
    const meBody = (await me.json()) as any;
    expect(meBody.device.callsign).toBe('ALFA');
  });

  it('rilascia il QR una sola volta e blocca i nominativi duplicati', async () => {
    const pairing = await createPairing('BETA-UNIQUE');
    await pairDevice(pairing.code);
    const second = await fetch(`${baseUrl}/api/pair`, {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({ code: pairing.code }),
    });
    expect(second.status).toBe(404);

    const duplicate = await fetch(`${baseUrl}/api/admin/pairing`, {
      method: 'POST',
      headers: {
        'content-type': 'application/json',
        'x-admin-token': ADMIN_TOKEN,
      },
      body: JSON.stringify({ callsign: 'BETA-UNIQUE', role: 'operator' }),
    });
    expect(duplicate.status).toBe(409);
  });

  it('accetta canali aperti, PTT simultaneo e audio da più operatori', async () => {
    const alfa = await connectDevice('ALFA-PTT');
    const bravo = await connectDevice('BRAVO-PTT');
    const charlie = await connectDevice('CHARLIE-PTT', 'commander');

    for (const participant of [alfa, bravo, charlie]) {
      participant.client.send({ type: 'join_channel', channelId: 'alpha' });
      const joined = await participant.client.next('channel_joined');
      expect(joined.channel.id).toBe('alpha');
    }

    alfa.client.send({ type: 'ptt_start', channelId: 'alpha' });
    const alfaStart = await alfa.client.next('ptt_start');
    expect(alfaStart.talker.callsign).toBe('ALFA-PTT');
    const bravoStart = await bravo.client.next('ptt_start');
    expect(bravoStart.talker.callsign).toBe('ALFA-PTT');
    await charlie.client.next('ptt_start');

    // Secondo operatore sullo stesso canale: niente più "canale occupato".
    bravo.client.send({ type: 'ptt_start', channelId: 'alpha' });
    const bravoAck = await bravo.client.next('ptt_start');
    expect(bravoAck.talker.callsign).toBe('BRAVO-PTT');
    const alfaSeesBravo = await alfa.client.next('ptt_start');
    expect(alfaSeesBravo.talker.callsign).toBe('BRAVO-PTT');
    await charlie.client.next('ptt_start');

    // Canale aperto: envelope in chiaro accettato dal relay.
    const plainEnvelope = {
      nonce: 'plain',
      ciphertext: Buffer.from('frame-pcm-aperto').toString('base64'),
    };
    const encryptedEnvelope = {
      nonce: '0123456789abcdef',
      ciphertext: Buffer.from('frame-pcm-cifrato').toString('base64'),
    };
    alfa.client.send({ type: 'audio', channelId: 'alpha', seq: 1, envelope: plainEnvelope });
    const alfaAudio = await bravo.client.next('audio');
    expect(alfaAudio.envelope).toEqual(plainEnvelope);

    bravo.client.send({ type: 'audio', channelId: 'alpha', seq: 1, envelope: encryptedEnvelope });
    const bravoAudio = await alfa.client.next('audio');
    expect(bravoAudio.envelope).toEqual(encryptedEnvelope);

    // La priorità comandante non interrompe più gli altri: aggiunge un talker.
    charlie.client.send({ type: 'ptt_start', channelId: 'alpha', priority: true });
    const charlieStart = await charlie.client.next('ptt_start');
    expect(charlieStart.priority).toBe(true);
    const alfaSeesCharlie = await alfa.client.next('ptt_start');
    expect(alfaSeesCharlie.talker.callsign).toBe('CHARLIE-PTT');
    await bravo.client.next('ptt_start');

    charlie.client.send({ type: 'audio', channelId: 'alpha', seq: 2, envelope: encryptedEnvelope });
    const priorityAudio = await bravo.client.next('audio');
    expect(priorityAudio.envelope).toEqual(encryptedEnvelope);

    charlie.client.send({ type: 'ptt_end', channelId: 'alpha' });
    const ended = await bravo.client.next('ptt_end');
    expect(ended.deviceId).toBe(charlie.paired.device.id);

    // Alfa continua a trasmettere: la chiusura di Charlie non lo interrompe.
    alfa.client.send({ type: 'audio', channelId: 'alpha', seq: 2, envelope: plainEnvelope });
    const stillOnAir = await bravo.client.next('audio');
    expect(stillOnAir.envelope).toEqual(plainEnvelope);
  });

  it('inoltra messaggi cifrati e SOS con acknowledge e chiusura', async () => {
    const alfa = await connectDevice('ALFA-SOS');
    const bravo = await connectDevice('BRAVO-SOS');
    const charlie = await connectDevice('CHARLIE-SOS', 'commander');

    const envelope = {
      nonce: 'abcdefghijklmnop',
      ciphertext: Buffer.from('testo-cifrato').toString('base64'),
    };
    alfa.client.send({ type: 'message', channelId: 'alpha', envelope });
    const delivered = await bravo.client.next('message');
    expect(delivered.message.envelope).toEqual(envelope);
    expect(delivered.message.fromCallsign).toBe('ALFA-SOS');

    const historyResponse = await fetch(`${baseUrl}/api/channels/alpha/messages`, {
      headers: { authorization: `Bearer ${alfa.paired.token}` },
    });
    expect(historyResponse.status).toBe(200);
    const history = (await historyResponse.json()) as any;
    expect(history.messages.some((message: any) => message.id === delivered.message.id)).toBe(true);

    alfa.client.send({
      type: 'sos',
      lat: 45.4642,
      lng: 9.19,
      message: 'Emergenza test',
    });
    const sos = await bravo.client.next('sos');
    expect(sos.event.callsign).toBe('ALFA-SOS');
    expect(sos.event.lat).toBeCloseTo(45.4642);

    const activeResponse = await fetch(`${baseUrl}/api/sos/active`, {
      headers: { authorization: `Bearer ${bravo.paired.token}` },
    });
    const active = (await activeResponse.json()) as any;
    expect(active.events.some((event: any) => event.id === sos.event.id)).toBe(true);

    bravo.client.send({ type: 'sos_ack', sosId: sos.event.id });
    const ack = await alfa.client.next('sos_ack');
    expect(ack.acknowledgedBy).toContain(bravo.paired.device.id);

    charlie.client.send({ type: 'sos_resolve', sosId: sos.event.id });
    const resolved = await bravo.client.next('sos_resolved');
    expect(resolved.sosId).toBe(sos.event.id);
  });

  it('gestisce più dispositivi per operatore, QR dedicati e cancellazione', async () => {
    const first = await createPairing('MULTI-OP');
    const firstDevice = await pairDevice(first.code);
    const overview = await adminGet('/api/admin/overview');
    const operator = overview.operators.find((entry: any) => entry.callsign === 'MULTI-OP');
    expect(operator).toBeTruthy();
    expect(operator.deviceCount).toBe(1);

    const second = await adminPost(
      `/api/admin/operators/${operator.id}/pairing`,
      { deviceName: 'Tablet di squadra' },
    );
    expect(second.deviceName).toBe('Tablet di squadra');
    expect(second.operatorId).toBe(operator.id);
    const secondDevice = await pairDevice(second.code);
    expect(secondDevice.device.callsign).toBe('MULTI-OP');
    expect(secondDevice.device.operatorId).toBe(operator.id);
    expect(secondDevice.device.name).toBe('Tablet di squadra');

    // I canali sono dell'operatore: entrambi i dispositivi li condividono.
    const channel = await adminPost('/api/admin/channels', {
      name: 'MULTI-CH',
      frequency: '446.100',
    });
    const updated = await fetch(`${baseUrl}/api/admin/operators/${operator.id}`, {
      method: 'PATCH',
      headers: {
        'content-type': 'application/json',
        'x-admin-token': ADMIN_TOKEN,
      },
      body: JSON.stringify({
        channels: ['alpha', channel.channel.id],
        notes: 'Squadra MULTI',
      }),
    });
    expect(updated.status).toBe(200);
    const fresh = await adminGet('/api/admin/overview');
    const freshOperator = fresh.operators.find((entry: any) => entry.id === operator.id);
    expect(freshOperator.channels).toContain(channel.channel.id);
    expect(freshOperator.notes).toBe('Squadra MULTI');
    expect(
      fresh.operators
        .find((entry: any) => entry.id === operator.id)
        .devices.every((device: any) => device.name),
    ).toBe(true);

    await adminDelete(`/api/admin/devices/${secondDevice.device.id}`);
    const afterDevice = await adminGet('/api/admin/overview');
    expect(
      afterDevice.operators
        .find((entry: any) => entry.id === operator.id)
        .deviceCount,
    ).toBe(1);
    expect(
      afterDevice.devices.some((device: any) => device.id === firstDevice.device.id),
    ).toBe(true);

    // Un QR emesso prima della cancellazione non deve resuscitare l'operatore.
    const stalePairing = await adminPost(
      `/api/admin/operators/${operator.id}/pairing`,
      { deviceName: 'Dispositivo fantasma' },
    );
    await adminDelete(`/api/admin/operators/${operator.id}`);
    const afterOperator = await adminGet('/api/admin/overview');
    expect(afterOperator.operators.some((entry: any) => entry.id === operator.id)).toBe(false);
    expect(
      afterOperator.devices.some((device: any) => device.operatorId === operator.id),
    ).toBe(false);

    const staleResponse = await fetch(`${baseUrl}/api/pair`, {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({ code: stalePairing.code, deviceName: 'fantasma' }),
    });
    expect(staleResponse.status).toBe(404);
    const afterStale = await adminGet('/api/admin/overview');
    expect(
      afterStale.operators.some((entry: any) => entry.callsign === 'MULTI-OP'),
    ).toBe(false);
  });

  it('un errore in un handler non abbatte il relay', async () => {
    const echo = await connectDevice('ECHO-RESILIENT');
    const store = relay.store as unknown as {
      addMessage: (input: unknown) => unknown;
    };
    const original = store.addMessage;
    store.addMessage = () => {
      throw new Error('boom nel handler');
    };
    try {
      echo.client.send({
        type: 'message',
        channelId: 'alpha',
        envelope: {
          nonce: '0123456789abcdef',
          ciphertext: Buffer.from('payload').toString('base64'),
        },
      });
      const failure = await echo.client.next('error');
      expect(failure.code).toBe('internal');

      const health = await fetch(`${baseUrl}/health`);
      expect(health.status).toBe(200);

      echo.client.send({ type: 'ping' });
      const pong = await echo.client.next('pong');
      expect(typeof pong.at).toBe('number');
    } finally {
      store.addMessage = original;
    }
  });

  it('revoca il token di un dispositivo e chiude le API protette', async () => {
    const delta = await connectDevice('DELTA-REVOKE');
    await adminPost(`/api/admin/devices/${delta.paired.device.id}/revoke`, {});

    const me = await fetch(`${baseUrl}/api/me`, {
      headers: { authorization: `Bearer ${delta.paired.token}` },
    });
    expect(me.status).toBe(401);

    const overview = await adminGet('/api/admin/overview');
    expect(overview.devices.some((device: any) => device.id === delta.paired.device.id)).toBe(true);
  });
});
