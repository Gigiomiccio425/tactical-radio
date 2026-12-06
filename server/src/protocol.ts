import { z } from 'zod';

const channelId = z.string().min(1).max(64);
const envelopeSchema = z.object({
  // `nonce = 'plain'` identificA un canale aperto (nessuna cifratura): il
  // relay inoltra comunque solo un payload opaco. I canali con chiave usano un
  // nonce da 12+ caratteri.
  nonce: z.string().min(1).max(128),
  ciphertext: z.string().min(1).max(16000),
});

const lat = z.number().min(-90).max(90);
const lng = z.number().min(-180).max(180);
const accuracy = z.number().min(0).max(100000).optional();

export const tacticalStatusSchema = z.enum(['10-8', '10-6', '10-7', 'code-3', 'code-4']);

export const clientMessageSchema = z.discriminatedUnion('type', [
  z.object({
    type: z.literal('auth'),
    token: z.string().min(20).max(4096),
  }),
  z.object({
    type: z.literal('ping'),
    at: z.number().int().nonnegative().optional(),
  }),
  z.object({
    type: z.literal('join_channel'),
    channelId,
  }),
  z.object({
    type: z.literal('leave_channel'),
    channelId,
  }),
  z.object({
    type: z.literal('ptt_start'),
    channelId,
    priority: z.boolean().optional(),
  }),
  z.object({
    type: z.literal('ptt_end'),
    channelId,
  }),
  z.object({
    type: z.literal('audio'),
    channelId,
    seq: z.number().int().min(0).max(1_000_000_000),
    envelope: envelopeSchema,
  }),
  z.object({
    type: z.literal('message'),
    channelId,
    envelope: envelopeSchema,
  }),
  z.object({
    type: z.literal('location'),
    lat,
    lng,
    accuracy,
    speed: z.number().min(0).max(1000).optional(),
    heading: z.number().min(0).max(360).optional(),
    battery: z.number().int().min(0).max(100).optional(),
  }),
  z.object({
    type: z.literal('status'),
    status: tacticalStatusSchema,
  }),
  z.object({
    type: z.literal('sos'),
    lat: lat.optional(),
    lng: lng.optional(),
    accuracy,
    message: z.string().max(240).optional(),
  }),
  z.object({
    type: z.literal('sos_ack'),
    sosId: z.string().min(1).max(64),
  }),
  z.object({
    type: z.literal('sos_resolve'),
    sosId: z.string().min(1).max(64),
  }),
]);

export type ClientMessage = z.infer<typeof clientMessageSchema>;
export type Envelope = z.infer<typeof envelopeSchema>;
