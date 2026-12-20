/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
/* Transport-independent sync protocol: encrypted envelopes, the initiator
   pull/push driver and the responder. Electron HTTP, the relay and the
   preview BroadcastChannel all feed encrypted envelopes into this code. */
import { base64ToBytes, bytesToBase64 } from './base64';
import {
  chunkCount,
  diffManifests,
  parseSyncJournal,
  parseSyncSettings,
  parseSyncStrategies,
  parseSyncWatchlist,
  sanitizeDevice,
  validateManifest,
  SYNC_DOCS,
  SYNC_DOC_LIMITS,
  SYNC_LIMITS,
  type SyncChoices,
  type SyncDevice,
  type SyncDocName,
  type SyncIncoming,
  type SyncManifest,
  type SyncResultSummary,
  type SyncSnapshot,
} from './sync';
import {
  openJson,
  sealJson,
  sha256Hex,
  tokenProof,
  verifyTokenProof,
  type SyncCryptoKey,
} from './syncCrypto';
import type { SyncProgress } from './syncState';

export interface SyncEnvelope {
  v: 1;
  sid: string;
  seq: number;
  k: 't' | 's';
  iv: string;
  ct: string;
}

const B64URL_RE = /^[A-Za-z0-9_-]+$/;

export function isSyncEnvelope(raw: unknown): raw is SyncEnvelope {
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return false;
  const value = raw as Record<string, unknown>;
  return (
    value.v === 1 &&
    typeof value.sid === 'string' &&
    value.sid.length >= 16 &&
    value.sid.length <= 64 &&
    typeof value.seq === 'number' &&
    Number.isInteger(value.seq) &&
    value.seq >= 1 &&
    (value.k === 't' || value.k === 's') &&
    typeof value.iv === 'string' &&
    value.iv.length >= 16 &&
    value.iv.length <= 32 &&
    B64URL_RE.test(value.iv) &&
    typeof value.ct === 'string' &&
    value.ct.length >= 16 &&
    value.ct.length <= SYNC_LIMITS.envelopeBytes &&
    B64URL_RE.test(value.ct)
  );
}

/**
 * Seals outgoing payloads and opens incoming ones for one key (the token key
 * before pairing, the session key after). Sequence numbers stop replays.
 */
export class EnvelopeCipher {
  private seq = 0;
  private lastPeerSeq = 0;

  constructor(
    private readonly sid: string,
    private readonly key: SyncCryptoKey,
  ) {}

  async seal(kind: 't' | 's', payload: unknown): Promise<SyncEnvelope> {
    this.seq += 1;
    const box = await sealJson(this.key, payload, `${this.sid}|${this.seq}|${kind}`);
    return { v: 1, sid: this.sid, seq: this.seq, k: kind, ...box };
  }

  async open<T>(raw: unknown, expectKind: 't' | 's'): Promise<T> {
    if (!isSyncEnvelope(raw) || raw.sid !== this.sid || raw.k !== expectKind) {
      throw new Error('The sync message is not valid for this session.');
    }
    if (raw.seq <= this.lastPeerSeq) {
      throw new Error('A repeated sync message was rejected.');
    }
    if (raw.seq > this.lastPeerSeq + 100_000) {
      throw new Error('The sync message sequence is invalid.');
    }
    const payload = await openJson<T>(this.key, { iv: raw.iv, ct: raw.ct }, `${this.sid}|${raw.seq}|${raw.k}`);
    this.lastPeerSeq = raw.seq;
    return payload;
  }
}

/** Sends one encrypted request and returns the decrypted reply payload. */
export interface SyncChannel {
  call(kind: 't' | 's', type: string, payload?: Record<string, unknown>): Promise<Record<string, unknown>>;
}

export class SyncRpcError extends Error {}

function payloadRecord(raw: unknown): Record<string, unknown> {
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) throw new SyncRpcError('The other device sent an invalid reply.');
  return raw as Record<string, unknown>;
}

function base64Field(raw: unknown, maxLength: number, label: string): Uint8Array {
  if (typeof raw !== 'string' || raw.length > maxLength) throw new SyncRpcError(`Invalid ${label}.`);
  const bytes = base64ToBytes(raw);
  if (!bytes) throw new SyncRpcError(`Invalid ${label}.`);
  return bytes;
}

export function parseSyncDoc(
  name: SyncDocName,
  bytes: Uint8Array,
): { ok: true } | { ok: false; error: string } {
  switch (name) {
    case 'journal': {
      const parsed = parseSyncJournal(bytes);
      return parsed.ok ? { ok: true } : { ok: false, error: parsed.error };
    }
    case 'strategies': {
      const parsed = parseSyncStrategies(bytes);
      return parsed.ok ? { ok: true } : { ok: false, error: parsed.error };
    }
    case 'watchlist': {
      const parsed = parseSyncWatchlist(bytes);
      return parsed.ok ? { ok: true } : { ok: false, error: parsed.error };
    }
    case 'settings': {
      const parsed = parseSyncSettings(bytes);
      return parsed.ok ? { ok: true } : { ok: false, error: parsed.error };
    }
    default:
      return { ok: false, error: 'Unknown document.' };
  }
}

export function buildSyncIncoming(
  docs: Partial<Record<SyncDocName, Uint8Array>>,
): { ok: true; incoming: SyncIncoming; remoteUpdatedAt: string } | { ok: false; error: string } {
  let journal: SyncIncoming['journal'] = null;
  let strategies: SyncIncoming['strategies'] = null;
  let watchlist: SyncIncoming['watchlist'] = null;
  let settings: SyncIncoming['settings'] = null;
  let remoteUpdatedAt = new Date(0).toISOString();

  for (const name of SYNC_DOCS) {
    const bytes = docs[name];
    if (!bytes) continue;
    if (bytes.length > SYNC_DOC_LIMITS[name]) return { ok: false, error: `${name}.json is too large.` };
    if (name === 'journal') {
      const parsed = parseSyncJournal(bytes);
      if (!parsed.ok) return { ok: false, error: parsed.error };
      journal = parsed.journal;
      remoteUpdatedAt = parsed.journal.updatedAt;
    } else if (name === 'strategies') {
      const parsed = parseSyncStrategies(bytes);
      if (!parsed.ok) return { ok: false, error: parsed.error };
      strategies = parsed.strategies;
    } else if (name === 'watchlist') {
      const parsed = parseSyncWatchlist(bytes);
      if (!parsed.ok) return { ok: false, error: parsed.error };
      watchlist = parsed.watchlist;
    } else {
      const parsed = parseSyncSettings(bytes);
      if (!parsed.ok) return { ok: false, error: parsed.error };
      settings = parsed.settings;
    }
  }
  return {
    ok: true,
    incoming: { journal, strategies, watchlist, settings },
    remoteUpdatedAt,
  };
}

export interface SyncApplied {
  trades: number;
  strategies: number;
  watchlist: number;
  screenshots: number;
  settingsApplied: boolean;
}

export interface SyncApplyInput {
  docs: Partial<Record<SyncDocName, Uint8Array>>;
  media: Map<string, Uint8Array>;
  remoteManifest: SyncManifest;
  /** Conflict choices the initiator's user made ('local' or 'remote' per section). */
  choices?: SyncChoices;
}

export interface InitiatorOptions {
  device: SyncDevice;
  syncSettings: boolean;
  /** push (LAN initiator wins) or pull (QR host wins and the guest receives). */
  settingsMode?: 'push' | 'pull';
  channel: SyncChannel;
  token: string;
  transcript: string;
  peerName: string;
  buildLocal: () => Promise<{ snapshot: SyncSnapshot; manifest: SyncManifest }>;
  applyIncoming: (input: SyncApplyInput) => Promise<SyncApplied>;
  onProgress: (progress: SyncProgress) => void;
}

function report(
  onProgress: (progress: SyncProgress) => void,
  label: string,
  done: number,
  total: number,
  bytesDone: number,
  bytesTotal: number,
): void {
  onProgress({ label, done, total, bytesDone, bytesTotal });
}

async function pullChunks(
  call: SyncChannel['call'],
  type: 'get-doc-chunk' | 'get-media-chunk',
  key: 'doc' | 'name',
  keyValue: string,
  expectedBytes: number,
  expectedSha: string,
  label: string,
  onProgress: InitiatorOptions['onProgress'],
  state: { done: number; total: number; bytesDone: number; bytesTotal: number },
): Promise<Uint8Array> {
  const total = chunkCount(expectedBytes);
  const out = new Uint8Array(expectedBytes);
  let offset = 0;
  for (let index = 0; index < total; index += 1) {
    const reply = payloadRecord(
      await call('s', type, { [key]: keyValue, index }),
    );
    if (reply.ok === false) throw new SyncRpcError(String(reply.error ?? 'Transfer failed.'));
    const data = base64Field(reply.data, Math.ceil(SYNC_LIMITS.chunkBytes * 1.4) + 16, `${label} chunk`);
    const expectedChunk = Math.min(SYNC_LIMITS.chunkBytes, expectedBytes - offset);
    if (data.length !== expectedChunk) throw new SyncRpcError(`${label} chunk has the wrong size.`);
    out.set(data, offset);
    offset += data.length;
    state.bytesDone += data.length;
    report(onProgress, label, state.done, state.total, state.bytesDone, state.bytesTotal);
  }
  if (offset !== expectedBytes) throw new SyncRpcError(`${label} is incomplete.`);
  const digest = await sha256Hex(out);
  if (digest !== expectedSha) throw new SyncRpcError(`${label} failed the SHA-256 check.`);
  return out;
}

async function pushChunks(
  call: SyncChannel['call'],
  type: 'put-doc-chunk' | 'put-media-chunk',
  key: 'doc' | 'name',
  keyValue: string,
  bytes: Uint8Array,
  sha256: string,
  label: string,
  onProgress: InitiatorOptions['onProgress'],
  state: { done: number; total: number; bytesDone: number; bytesTotal: number },
): Promise<void> {
  const total = chunkCount(bytes.length);
  for (let index = 0; index < total; index += 1) {
    const start = index * SYNC_LIMITS.chunkBytes;
    const chunk = bytes.subarray(start, Math.min(bytes.length, start + SYNC_LIMITS.chunkBytes));
    const reply = payloadRecord(
      await call('s', type, {
        [key]: keyValue,
        sha256,
        bytes: bytes.length,
        index,
        total,
        data: bytesToBase64(chunk),
      }),
    );
    if (reply.ok === false) throw new SyncRpcError(String(reply.error ?? 'Transfer failed.'));
    state.bytesDone += chunk.length;
    report(onProgress, label, state.done, state.total, state.bytesDone, state.bytesTotal);
  }
}

/** Runs the initiator (scanner in QR mode, lower device id in LAN mode). */
export async function runInitiator(options: InitiatorOptions): Promise<SyncResultSummary> {
  const { channel, onProgress } = options;
  const call: SyncChannel['call'] = (kind, type, payload = {}) => channel.call(kind, type, payload);

  report(onProgress, 'Handshake', 0, 0, 0, 0);
  const local = await options.buildLocal();
  const proof = await tokenProof(options.token, options.transcript);
  const manifestReply = payloadRecord(
    await call('s', 'manifest', {
      manifest: local.manifest,
      proof,
      syncSettings: options.syncSettings,
    }),
  );
  if (manifestReply.ok === false) throw new SyncRpcError(String(manifestReply.error ?? 'Pairing failed.'));
  if (!(await verifyTokenProof(options.token, options.transcript, manifestReply.proof))) {
    throw new SyncRpcError('The other device could not prove it holds the pairing token.');
  }
  const validatedRemote = validateManifest(manifestReply.manifest);
  if ('error' in validatedRemote) throw new SyncRpcError(validatedRemote.error);
  const remoteManifest = validatedRemote.manifest;
  if (remoteManifest.device.id === options.device.id) {
    throw new SyncRpcError('The other device has the same identity as this one.');
  }
  const remoteDevice = sanitizeDevice(remoteManifest.device);
  if (!remoteDevice) throw new SyncRpcError('The other device sent invalid device details.');

  const diff = diffManifests(
    local.manifest,
    remoteManifest,
    options.syncSettings,
    options.settingsMode ?? 'push',
  );

  const docBytesTotal =
    diff.docsToPull.reduce((sum, name) => sum + (remoteManifest.docs[name]?.bytes ?? 0), 0) +
    diff.docsToPush.reduce((sum, name) => sum + local.snapshot.docs[name].length, 0);
  const mediaBytesTotal =
    diff.mediaToPull.reduce((sum, entry) => sum + entry.bytes, 0) +
    diff.mediaToPush.reduce((sum, entry) => sum + entry.bytes, 0);
  const state = {
    done: 0,
    total:
      diff.docsToPull.length +
      diff.mediaToPull.length +
      diff.docsToPush.length +
      diff.mediaToPush.length,
    bytesDone: 0,
    bytesTotal: docBytesTotal + mediaBytesTotal,
  };

  const docsIn: Partial<Record<SyncDocName, Uint8Array>> = {};
  for (const name of diff.docsToPull) {
    const entry = remoteManifest.docs[name];
    if (!entry) continue;
    const bytes = await pullChunks(
      call,
      'get-doc-chunk',
      'doc',
      name,
      entry.bytes,
      entry.sha256,
      `Receiving ${name}.json`,
      onProgress,
      state,
    );
    const check = parseSyncDoc(name, bytes);
    if (!check.ok) throw new SyncRpcError(check.error);
    docsIn[name] = bytes;
    state.done += 1;
    report(onProgress, `Receiving ${name}.json`, state.done, state.total, state.bytesDone, state.bytesTotal);
  }

  const mediaIn = new Map<string, Uint8Array>();
  for (const entry of diff.mediaToPull) {
    const bytes = await pullChunks(
      call,
      'get-media-chunk',
      'name',
      entry.name,
      entry.bytes,
      entry.sha256,
      'Receiving screenshots',
      onProgress,
      state,
    );
    mediaIn.set(entry.name, bytes);
    state.done += 1;
    report(onProgress, 'Receiving screenshots', state.done, state.total, state.bytesDone, state.bytesTotal);
  }

  for (const name of diff.docsToPush) {
    const bytes = local.snapshot.docs[name];
    const entry = local.manifest.docs[name];
    if (!entry) continue;
    await pushChunks(
      call,
      'put-doc-chunk',
      'doc',
      name,
      bytes,
      entry.sha256,
      `Sending ${name}.json`,
      onProgress,
      state,
    );
    state.done += 1;
    report(onProgress, `Sending ${name}.json`, state.done, state.total, state.bytesDone, state.bytesTotal);
  }

  for (const entry of diff.mediaToPush) {
    const media = local.snapshot.media.get(entry.name);
    if (!media) throw new SyncRpcError(`The local screenshot ${entry.name} disappeared during the transfer.`);
    await pushChunks(
      call,
      'put-media-chunk',
      'name',
      entry.name,
      media.bytes,
      entry.sha256,
      'Sending screenshots',
      onProgress,
      state,
    );
    state.done += 1;
    report(onProgress, 'Sending screenshots', state.done, state.total, state.bytesDone, state.bytesTotal);
  }

  report(onProgress, 'Applying changes', state.total, state.total, state.bytesTotal, state.bytesTotal);
  const commitReply = payloadRecord(
    await call('s', 'commit', {
      pulledDocs: diff.docsToPull,
      pulledMedia: diff.mediaToPull.length,
    }),
  );
  if (commitReply.ok === false) throw new SyncRpcError(String(commitReply.error ?? 'The other device could not save the sync.'));
  const responderReceived = payloadRecord(commitReply.received);
  const remoteCounts: SyncApplied = {
    trades: Number(responderReceived.trades ?? 0) || 0,
    strategies: Number(responderReceived.strategies ?? 0) || 0,
    watchlist: Number(responderReceived.watchlist ?? 0) || 0,
    screenshots: Number(responderReceived.screenshots ?? 0) || 0,
    settingsApplied: commitReply.settingsApplied === true,
  };

  const applied = await options.applyIncoming({ docs: docsIn, media: mediaIn, remoteManifest });

  try {
    await call('s', 'finalize', {
      sent: {
        trades: applied.trades,
        strategies: applied.strategies,
        watchlist: applied.watchlist,
        screenshots: applied.screenshots,
      },
    });
  } catch {
    // The data is already committed on both sides; a lost summary must not undo it.
  }

  return {
    peerName: options.peerName,
    receivedTrades: applied.trades,
    receivedStrategies: applied.strategies,
    receivedWatchlist: applied.watchlist,
    receivedScreenshots: applied.screenshots,
    sentTrades: remoteCounts.trades,
    sentStrategies: remoteCounts.strategies,
    sentWatchlist: remoteCounts.watchlist,
    sentScreenshots: remoteCounts.screenshots,
    settingsApplied: applied.settingsApplied || remoteCounts.settingsApplied,
  };
}

export interface ResponderOptions {
  device: SyncDevice;
  token: string;
  transcript: string;
  buildLocal: (syncSettings: boolean) => Promise<{ snapshot: SyncSnapshot; manifest: SyncManifest }>;
  /** Stages one verified document after schema validation. */
  stageDoc: (name: SyncDocName, bytes: Uint8Array) => Promise<void>;
  /** Stages one verified screenshot after path/name validation. */
  stageMedia: (name: string, bytes: Uint8Array) => Promise<void>;
  commit: (input: {
    docs: Map<SyncDocName, Uint8Array>;
    media: Map<string, Uint8Array>;
    remoteManifest: SyncManifest;
    syncSettings: boolean;
    choices?: SyncChoices;
  }) => Promise<{ received: SyncApplied }>;
  onProgress?: (progress: SyncProgress) => void;
  onFinalize?: (sent: { trades: number; strategies: number; watchlist: number; screenshots: number }) => void;
  onAbort?: () => void;
}

interface StagedUpload {
  sha256: string;
  bytes: number;
  total: number;
  chunks: Array<Uint8Array | null>;
  received: number;
}

/** Handles encrypted session RPCs on the responder (host or higher device id). */
export class SyncResponder {
  private local: { snapshot: SyncSnapshot; manifest: SyncManifest } | null = null;
  private syncSettings = false;
  private remoteManifest: SyncManifest | null = null;
  private stagedDocs = new Map<SyncDocName, Uint8Array>();
  private stagedMedia = new Map<string, Uint8Array>();
  private uploads = new Map<string, StagedUpload>();
  private committed = false;
  private aborted = false;

  constructor(private readonly options: ResponderOptions) {}

  reset(): void {
    this.local = null;
    this.syncSettings = false;
    this.remoteManifest = null;
    this.stagedDocs.clear();
    this.stagedMedia.clear();
    this.uploads.clear();
    this.committed = false;
    this.aborted = false;
  }

  private async ensureLocal(): Promise<{ snapshot: SyncSnapshot; manifest: SyncManifest }> {
    if (!this.local) this.local = await this.options.buildLocal(this.syncSettings);
    return this.local;
  }

  private progress(done: number, total: number, bytesDone: number, bytesTotal: number, label: string): void {
    this.options.onProgress?.({ label, done, total, bytesDone, bytesTotal });
  }

  async handle(rawPayload: unknown): Promise<Record<string, unknown>> {
    if (this.aborted) throw new SyncRpcError('This sync session was cancelled.');
    const payload = payloadRecord(rawPayload);
    const type = payload.type;
    if (typeof type !== 'string') throw new SyncRpcError('The sync request has no type.');

    switch (type) {
      case 'manifest': {
        if (this.remoteManifest) throw new SyncRpcError('The manifest was already exchanged.');
        if (!(await verifyTokenProof(this.options.token, this.options.transcript, payload.proof))) {
          throw new SyncRpcError('The other device could not prove it holds the pairing token.');
        }
        const validated = validateManifest(payload.manifest);
        if ('error' in validated) throw new SyncRpcError(validated.error);
        const remote = validated.manifest;
        if (remote.device.id === this.options.device.id) {
          throw new SyncRpcError('The other device has the same identity as this one.');
        }
        this.syncSettings = payload.syncSettings === true;
        this.remoteManifest = remote;
        const local = await this.ensureLocal();
        return {
          manifest: local.manifest,
          proof: await tokenProof(this.options.token, this.options.transcript),
        };
      }

      case 'get-doc-chunk': {
        const remote = this.remoteManifest;
        if (!remote) throw new SyncRpcError('The manifest was not exchanged yet.');
        const doc = payload.doc;
        if (doc !== 'journal' && doc !== 'strategies' && doc !== 'watchlist' && doc !== 'settings') {
          throw new SyncRpcError('That document cannot be requested.');
        }
        if (doc === 'settings' && !this.syncSettings) {
          throw new SyncRpcError('Settings were not enabled for this sync.');
        }
        const index = payload.index;
        if (typeof index !== 'number' || !Number.isInteger(index) || index < 0) {
          throw new SyncRpcError('Invalid chunk index.');
        }
        const local = await this.ensureLocal();
        const bytes = local.snapshot.docs[doc];
        const start = index * SYNC_LIMITS.chunkBytes;
        if (start >= bytes.length) throw new SyncRpcError('Chunk index is out of range.');
        const chunk = bytes.subarray(start, Math.min(bytes.length, start + SYNC_LIMITS.chunkBytes));
        const entry = local.manifest.docs[doc];
        this.progress(index + 1, chunkCount(entry?.bytes ?? bytes.length), start + chunk.length, entry?.bytes ?? bytes.length, `Sending ${doc}.json`);
        return { ok: true, data: bytesToBase64(chunk) };
      }

      case 'get-media-chunk': {
        if (!this.remoteManifest) throw new SyncRpcError('The manifest was not exchanged yet.');
        const name = payload.name;
        if (typeof name !== 'string') throw new SyncRpcError('Invalid screenshot name.');
        const index = payload.index;
        if (typeof index !== 'number' || !Number.isInteger(index) || index < 0) {
          throw new SyncRpcError('Invalid chunk index.');
        }
        const local = await this.ensureLocal();
        const entry = local.manifest.media.find((item) => item.name === name);
        if (!entry) throw new SyncRpcError('That screenshot is not in the manifest.');
        const media = local.snapshot.media.get(name);
        if (!media) throw new SyncRpcError('The requested screenshot is not available.');
        const start = index * SYNC_LIMITS.chunkBytes;
        if (start >= media.bytes.length) throw new SyncRpcError('Chunk index is out of range.');
        const chunk = media.bytes.subarray(start, Math.min(media.bytes.length, start + SYNC_LIMITS.chunkBytes));
        this.progress(index + 1, chunkCount(entry.bytes), start + chunk.length, entry.bytes, 'Sending screenshots');
        return { ok: true, data: bytesToBase64(chunk) };
      }

      case 'put-doc-chunk':
      case 'put-media-chunk': {
        const remote = this.remoteManifest;
        if (!remote) throw new SyncRpcError('The manifest was not exchanged yet.');
        if (this.committed) throw new SyncRpcError('The sync was already committed.');
        const isDoc = type === 'put-doc-chunk';
        const keyValue = isDoc ? payload.doc : payload.name;
        if (typeof keyValue !== 'string') throw new SyncRpcError('Invalid upload target.');
        let expectedBytes: number;
        let expectedSha: string;
        if (isDoc) {
          const doc = keyValue as SyncDocName;
          if (!SYNC_DOCS.includes(doc)) throw new SyncRpcError('Unknown document.');
          if (doc === 'settings' && !this.syncSettings) {
            throw new SyncRpcError('Settings were not enabled for this sync.');
          }
          const entry = remote.docs[doc];
          if (!entry) throw new SyncRpcError('That document is not in the manifest.');
          expectedBytes = entry.bytes;
          expectedSha = entry.sha256;
        } else {
          const entry = remote.media.find((item) => item.name === keyValue);
          if (!entry) throw new SyncRpcError('That screenshot is not in the manifest.');
          expectedBytes = entry.bytes;
          expectedSha = entry.sha256;
        }
        if (payload.sha256 !== expectedSha || payload.bytes !== expectedBytes) {
          throw new SyncRpcError('The upload does not match the manifest.');
        }
        const total = chunkCount(expectedBytes);
        if (payload.total !== total) throw new SyncRpcError('Invalid chunk count.');
        const index = payload.index;
        if (typeof index !== 'number' || !Number.isInteger(index) || index < 0 || index >= total) {
          throw new SyncRpcError('Invalid chunk index.');
        }
        const maxBase64 = Math.ceil(SYNC_LIMITS.chunkBytes * 1.4) + 16;
        const chunk = base64Field(payload.data, maxBase64, 'chunk');
        const expectedChunk = Math.min(SYNC_LIMITS.chunkBytes, expectedBytes - index * SYNC_LIMITS.chunkBytes);
        if (chunk.length !== expectedChunk) throw new SyncRpcError('The chunk has the wrong size.');

        const uploadKey = isDoc ? `doc:${keyValue}` : `media:${keyValue}`;
        let upload = this.uploads.get(uploadKey);
        if (!upload) {
          upload = { sha256: expectedSha, bytes: expectedBytes, total, chunks: new Array(total).fill(null), received: 0 };
          this.uploads.set(uploadKey, upload);
        }
        if (upload.sha256 !== expectedSha || upload.bytes !== expectedBytes || upload.total !== total) {
          throw new SyncRpcError('The upload does not match the manifest.');
        }
        if (upload.chunks[index]) throw new SyncRpcError('That chunk was already received.');
        upload.chunks[index] = chunk;
        upload.received += 1;
        if (upload.received === total) {
          const out = new Uint8Array(expectedBytes);
          let offset = 0;
          for (let i = 0; i < total; i += 1) {
            const part = upload.chunks[i];
            if (!part) throw new SyncRpcError('The upload is incomplete.');
            out.set(part, offset);
            offset += part.length;
          }
          if (offset !== expectedBytes) throw new SyncRpcError('The upload is incomplete.');
          if ((await sha256Hex(out)) !== expectedSha) {
            this.uploads.delete(uploadKey);
            throw new SyncRpcError('The upload failed the SHA-256 check.');
          }
          if (isDoc) {
            const doc = keyValue as SyncDocName;
            const check = parseSyncDoc(doc, out);
            if (!check.ok) {
              this.uploads.delete(uploadKey);
              throw new SyncRpcError(check.error);
            }
            await this.options.stageDoc(doc, out);
            this.stagedDocs.set(doc, out);
          } else {
            await this.options.stageMedia(keyValue, out);
            this.stagedMedia.set(keyValue, out);
          }
          this.uploads.delete(uploadKey);
        }
        return { ok: true };
      }

      case 'commit': {
        if (this.committed) throw new SyncRpcError('The sync was already committed.');
        const remote = this.remoteManifest;
        if (!remote) throw new SyncRpcError('The manifest was not exchanged yet.');
        this.committed = true;
        this.progress(1, 1, 1, 1, 'Applying changes');
        const rawChoices =
          payload.choices && typeof payload.choices === 'object' && !Array.isArray(payload.choices)
            ? (payload.choices as Record<string, unknown>)
            : {};
        const choices: SyncChoices = {};
        for (const section of ['journal', 'strategies', 'watchlist'] as const) {
          const pick = rawChoices[section];
          if (pick === 'local' || pick === 'remote') choices[section] = pick;
        }
        const result = await this.options.commit({
          docs: new Map(this.stagedDocs),
          media: new Map(this.stagedMedia),
          remoteManifest: remote,
          syncSettings: this.syncSettings,
          choices,
        });
        const received = result.received;
        return {
          ok: true,
          received: {
            trades: received.trades,
            strategies: received.strategies,
            watchlist: received.watchlist,
            screenshots: received.screenshots,
          },
          settingsApplied: received.settingsApplied,
        };
      }

      case 'finalize': {
        const sentRaw = payloadRecord(payload.sent);
        this.options.onFinalize?.({
          trades: Number(sentRaw.trades ?? 0) || 0,
          strategies: Number(sentRaw.strategies ?? 0) || 0,
          watchlist: Number(sentRaw.watchlist ?? 0) || 0,
          screenshots: Number(sentRaw.screenshots ?? 0) || 0,
        });
        return { ok: true };
      }

      case 'abort': {
        this.aborted = true;
        this.stagedDocs.clear();
        this.stagedMedia.clear();
        this.uploads.clear();
        this.options.onAbort?.();
        return { ok: true };
      }

      default:
        throw new SyncRpcError('Unknown sync request.');
    }
  }
}
