import { z } from 'zod';

const channelId = z.string().min(1).max(64);
const deviceId = z.string().min(1).max(64);
const envelopeSchema = z.object({
  // `nonce = 'plain'` identificA un canale aperto (nessuna cifratura): il
  // relay inoltra comunque solo un payload opaco. I canali con chiave usano un
  // nonce da 12+ caratteri.
  nonce: z.string().min(1).max(128),
  ciphertext: z.string().min(1).max(16000),
});

const incidentId = z.string().trim().min(3).max(32);
const incidentCategory = z.enum(['medical', 'fire', 'security', 'traffic', 'other']);
const incidentPriority = z.enum(['P1', 'P2', 'P3']);
const incidentStatus = z.enum(['new', 'assigned', 'enroute', 'onscene', 'closed']);
const incidentDisposition = z.enum([
  'resolved',
  'false_alarm',
  'transferred',
  'no_action',
  'other',
]);
const incidentTitle = z.string().trim().min(2).max(120);
const incidentSummary = z.string().trim().max(1000);
const locationLabel = z.string().trim().max(120);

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
    type: z.literal('console_auth'),
    ticket: z.string().min(20).max(4096),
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
    type: z.literal('direct_message'),
    toDeviceId: deviceId,
    envelope: envelopeSchema,
  }),
  z.object({
    type: z.literal('direct_history'),
    toDeviceId: deviceId,
    limit: z.number().int().min(1).max(100).optional(),
  }),
  z.object({
    type: z.literal('direct_ptt_start'),
    toDeviceId: deviceId,
  }),
  z.object({
    type: z.literal('direct_ptt_end'),
    toDeviceId: deviceId,
  }),
  z.object({
    type: z.literal('direct_audio'),
    toDeviceId: deviceId,
    seq: z.number().int().min(0).max(1_000_000_000),
    envelope: envelopeSchema,
  }),
  z.object({
    type: z.literal('incident_create'),
    title: incidentTitle,
    category: incidentCategory,
    priority: incidentPriority,
    summary: incidentSummary.optional(),
    lat: lat.optional(),
    lng: lng.optional(),
    locationLabel: locationLabel.optional(),
  }),
  z.object({
    type: z.literal('incident_update'),
    incidentId,
    title: incidentTitle.optional(),
    priority: incidentPriority.optional(),
    status: incidentStatus.optional(),
    disposition: incidentDisposition.nullable().optional(),
    summary: incidentSummary.optional(),
    lat: lat.optional(),
    lng: lng.optional(),
    locationLabel: locationLabel.optional(),
  }),
  z.object({
    type: z.literal('incident_assign'),
    incidentId,
    deviceIds: z.array(deviceId).max(64),
  }),
  z.object({
    type: z.literal('incident_note'),
    incidentId,
    text: z.string().trim().min(1).max(500),
  }),
  z.object({
    type: z.literal('dispatch_broadcast'),
    text: z.string().trim().min(2).max(240),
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
