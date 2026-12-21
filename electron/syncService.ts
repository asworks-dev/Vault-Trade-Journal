/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
/* Electron sync service: same-network UDP discovery + mutual pairing, QR
   invite sessions with a 5-minute hold rule, encrypted chunk transfer, and an
   optional relay for two different internet connections. The vault files are
   only touched in commitIncoming(), after every hash and schema check. */
import dgram from 'node:dgram';
import fs from 'node:fs';
import http from 'node:http';
import https from 'node:https';
import net from 'node:net';
import os from 'node:os';
import path from 'node:path';
import {
  buildManifest,
  buildPairUri,
  buildSyncSnapshot,
  buildTranscript,
  isInsideScreenshotsDir,
  isSafeSyncMediaName,
  keyFingerprint,
  mergeSyncVault,
  parsePairUri,
  sanitizeDevice,
  validatePairInvite,
  SYNC_LIMITS,
  type PairInvite,
  type SyncChoices,
  type SyncDevice,
  type SyncDocName,
  type SyncManifest,
  type SyncResultSummary,
  type SyncSnapshot,
} from '../shared/sync';
import { MQTT_BROKERS, MqttGuestChannel, MqttHostLink } from './syncMqtt';
import {
  deriveSessionKey,
  deriveSharedBits,
  deriveTokenKey,
  generateKeyPair,
  isBase64Url,
  isPublicKey,
  randomId,
  randomToken,
  safetyCode,
  sha256Hex,
  tokenProof,
  verifyTokenProof,
  type SyncKeyPair,
} from '../shared/syncCrypto';
import {
  buildSyncIncoming,
  EnvelopeCipher,
  isSyncEnvelope,
  runInitiator,
  SyncResponder,
  SyncRpcError,
  type SyncApplied,
  type SyncApplyInput,
  type SyncChannel,
} from '../shared/syncProtocol';
import {
  initialSyncState,
  reduceSync,
  type SyncEvent,
  type SyncPeer,
  type SyncPeerSummary,
  type SyncProgress,
  type SyncState,
  type SyncVaultUpdate,
} from '../shared/syncState';
import type { JournalStore } from './store';

const DISCOVERY_PORT = 47823;
const BEACON_INTERVAL_MS = 1000;
const PEER_TTL_MS = 5000;
const TICK_INTERVAL_MS = 250;
const WATCHDOG_MS = 60_000;
const RELAY_TIMEOUT_MS = 15_000;

interface PeerCreds {
  device: SyncDevice;
  address: string;
  port: number;
  sessionId: string;
  token: string;
  pub: string;
}

interface Pairing {
  token: string;
  transcript: string;
  peer: PeerCreds;
  exp: number;
}

function sleep(ms: number): Promise<void> {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

/** Rejects with a SyncRpcError when `work` does not settle within `ms`. */
async function withTimeout<T>(work: Promise<T>, ms: number, message: string): Promise<T> {
  let timer: NodeJS.Timeout | null = null;
  try {
    return await Promise.race([
      work,
      new Promise<never>((_, reject) => {
        timer = setTimeout(() => reject(new SyncRpcError(message)), ms);
      }),
    ]);
  } finally {
    if (timer) clearTimeout(timer);
  }
}

function messageOf(error: unknown): string {
  return error instanceof Error ? error.message : String(error);
}

/** Only our own user-facing errors are sent to the other device. */
function safeError(error: unknown): string {
  return error instanceof SyncRpcError ? error.message : 'The sync could not continue.';
}

const NETWORK_ERROR_RE =
  /ECONNREFUSED|ECONNRESET|EHOSTUNREACH|ENETUNREACH|ETIMEDOUT|ENOTFOUND|EAI_AGAIN|socket hang up|timed out|timeout|did not answer|TLS|certificate|reachable|relay connection/i;

/** Maps raw socket and relay failures to a message a trader can act on. */
function describeSyncError(error: unknown): string {
  if (error instanceof SyncRpcError) return error.message;
  const message = messageOf(error);
  if (NETWORK_ERROR_RE.test(message)) {
    return 'Could not reach the other device. Keep Vault Trade open on both devices, check that both have internet, then start a new QR invite.';
  }
  return message;
}

const DIRECT_JOIN_TIMEOUT_MS = 4000;
/** How long a QR guest listens for the host's UDP probe reply on the LAN. */
const QR_PROBE_TIMEOUT_MS = 2500;
/** How long one relay may take to answer the token-encrypted join. */
const BROKER_JOIN_TIMEOUT_MS = 6000;
/** How often the guest re-sends the join while a relay has not answered yet. */
const BROKER_RESEND_MS = 1800;
/** Total time the guest keeps trying relays before it gives up. */
const BROKER_TOTAL_MS = 24_000;

/** Picks the clearest relay failure from the parallel broker attempts. */
function summarizeRelayFailures(failures: string[]): string {
  if (!failures.length) return 'The relay did not answer in time.';
  if (failures.some((failure) => /did not answer in time/i.test(failure))) {
    return 'The relay did not answer in time.';
  }
  const counts = new Map<string, number>();
  for (const failure of failures) counts.set(failure, (counts.get(failure) ?? 0) + 1);
  let best = failures[0];
  let bestCount = 0;
  for (const [message, count] of counts) {
    if (count > bestCount) {
      best = message;
      bestCount = count;
    }
  }
  return best;
}

function normalizeRemoteAddress(raw: string): string {
  if (raw.startsWith('::ffff:')) return raw.slice(7);
  return raw;
}

function formatHost(host: string): string {
  return net.isIPv6(host) ? `[${host}]` : host;
}

/** LAN addresses this computer offers in a QR invite so a phone on the same Wi-Fi joins directly. */
function localLanHosts(port: number): string[] {
  const hosts: string[] = [];
  for (const entries of Object.values(os.networkInterfaces())) {
    for (const entry of entries ?? []) {
      if (entry.family !== 'IPv4' || entry.internal) continue;
      // 169.254.x.x is a link-local address with no route from another device.
      if (entry.address.startsWith('169.254.')) continue;
      const host = `${entry.address}:${port}`;
      if (!hosts.includes(host)) hosts.push(host);
    }
  }
  return hosts.slice(0, 4);
}

function broadcastOf(address: string, netmask: string): string {
  const ip = address.split('.').map(Number);
  const mask = netmask.split('.').map(Number);
  if (ip.length !== 4 || mask.length !== 4 || ip.some((n) => !Number.isInteger(n)) || mask.some((n) => !Number.isInteger(n))) {
    return '255.255.255.255';
  }
  const value = ((ip[0] << 24) | (ip[1] << 16) | (ip[2] << 8) | ip[3]) >>> 0;
  const maskValue = ((mask[0] << 24) | (mask[1] << 16) | (mask[2] << 8) | mask[3]) >>> 0;
  const out = ((value & maskValue) | (~maskValue >>> 0)) >>> 0;
  return [out >>> 24, (out >>> 16) & 255, (out >>> 8) & 255, out & 255].join('.');
}

function readJsonBody(req: http.IncomingMessage, limit: number): Promise<unknown> {
  return new Promise((resolve, reject) => {
    const chunks: Buffer[] = [];
    let total = 0;
    let done = false;
    const finish = (error: Error | null, value?: unknown) => {
      if (done) return;
      done = true;
      clearTimeout(timer);
      if (error) reject(error);
      else resolve(value);
    };
    const timer = setTimeout(() => {
      req.destroy();
      finish(new SyncRpcError('The request timed out.'));
    }, 10_000);
    req.on('data', (chunk: Buffer) => {
      total += chunk.length;
      if (total > limit) {
        req.destroy();
        finish(new SyncRpcError('The request is too large.'));
        return;
      }
      chunks.push(chunk);
    });
    req.on('error', () => finish(new SyncRpcError('The request could not be read.')));
    req.on('end', () => {
      if (done) return;
      if (!total) {
        finish(null, null);
        return;
      }
      try {
        finish(null, JSON.parse(Buffer.concat(chunks).toString('utf8')));
      } catch {
        finish(new SyncRpcError('The request is not valid JSON.'));
      }
    });
  });
}

function httpJson(
  method: 'GET' | 'POST',
  url: string,
  body: unknown,
  timeoutMs: number,
): Promise<unknown> {
  return new Promise((resolve, reject) => {
    let target: URL;
    try {
      target = new URL(url);
    } catch {
      reject(new Error('Invalid sync address.'));
      return;
    }
    if (target.protocol !== 'http:' && target.protocol !== 'https:') {
      reject(new Error('Invalid sync address.'));
      return;
    }
    const data = body === undefined ? null : Buffer.from(JSON.stringify(body));
    if (data && data.length > SYNC_LIMITS.envelopeBytes * 2) {
      reject(new Error('The sync message is too large.'));
      return;
    }
    const client = target.protocol === 'https:' ? https : http;
    const request = client.request(
      target,
      {
        method,
        headers: data
          ? { 'Content-Type': 'application/json', 'Content-Length': data.length }
          : undefined,
        timeout: timeoutMs,
      },
      (res) => {
        const chunks: Buffer[] = [];
        let size = 0;
        res.on('data', (chunk: Buffer) => {
          size += chunk.length;
          if (size > SYNC_LIMITS.envelopeBytes * 3) {
            request.destroy();
            reject(new Error('The reply is too large.'));
            return;
          }
          chunks.push(chunk);
        });
        res.on('end', () => {
          let parsed: unknown = null;
          try {
            parsed = JSON.parse(Buffer.concat(chunks).toString('utf8'));
          } catch {
            reject(new Error('The other device sent an unreadable reply.'));
            return;
          }
          const record = parsed && typeof parsed === 'object' ? (parsed as Record<string, unknown>) : {};
          if (res.statusCode !== 200 || record.ok === false) {
            reject(new Error(typeof record.error === 'string' ? record.error : 'The sync request failed.'));
            return;
          }
          resolve(parsed);
        });
      },
    );
    request.on('timeout', () => request.destroy(new Error('The other device did not answer in time.')));
    request.on('error', (error) => reject(new Error(error.message || 'Could not reach the other device.')));
    if (data) request.write(data);
    request.end();
  });
}

function asRecord(value: unknown): Record<string, unknown> {
  if (!value || typeof value !== 'object' || Array.isArray(value)) {
    throw new SyncRpcError('The other device sent an invalid reply.');
  }
  return value as Record<string, unknown>;
}

/** Loads or creates the stable per-install device identity (not in the vault). */
export function loadSyncDevice(userDataDir: string): SyncDevice {
  const file = path.join(userDataDir, 'sync-device.json');
  try {
    const raw = JSON.parse(fs.readFileSync(file, 'utf8')) as unknown;
    const stored = sanitizeDevice(raw);
    if (stored) return stored;
  } catch {
    /* First run or unreadable file: create a new identity. */
  }
  const platform =
    process.platform === 'win32' ? 'Windows' : process.platform === 'darwin' ? 'macOS' : 'Linux';
  const device: SyncDevice = {
    id: randomId(),
    name: (os.hostname() || 'Vault Trade device').replace(/[^\w .-]/g, '').slice(0, 48) || 'Vault Trade device',
    platform,
  };
  try {
    fs.writeFileSync(file, JSON.stringify(device, null, 2), { mode: 0o600 });
  } catch {
    /* An unwritable userData dir is already reported by the vault itself. */
  }
  return device;
}

class HttpSyncChannel implements SyncChannel {
  constructor(
    private readonly service: SyncService,
    private readonly baseUrl: string,
    private readonly sid: string,
    private readonly tokenCipher: EnvelopeCipher | null,
    private readonly sessionCipher: () => EnvelopeCipher | null,
  ) {}

  async call(
    kind: 't' | 's',
    type: string,
    payload: Record<string, unknown> = {},
  ): Promise<Record<string, unknown>> {
    const cipher = kind === 't' ? this.tokenCipher : this.sessionCipher();
    if (!cipher) throw new SyncRpcError('The sync channel is not ready.');
    const envelope = await cipher.seal(kind, { type, ...payload });
    const reply = asRecord(
      await this.service.postDirect(`${this.baseUrl}/v1/msg`, {
        sid: this.sid,
        envelope,
      }),
    );
    const opened = await cipher.open<Record<string, unknown>>(reply.envelope, kind);
    const record = asRecord(opened);
    if (record.ok === false) throw new SyncRpcError(String(record.error ?? 'The other device refused the request.'));
    return record;
  }
}

class RelayGuestChannel implements SyncChannel {
  private after = 0;

  constructor(
    private readonly service: SyncService,
    private readonly relayUrl: string,
    private readonly sid: string,
    private readonly auth: string,
    private readonly tokenCipher: EnvelopeCipher,
    private readonly sessionCipher: () => EnvelopeCipher | null,
  ) {}

  async call(
    kind: 't' | 's',
    type: string,
    payload: Record<string, unknown> = {},
  ): Promise<Record<string, unknown>> {
    const cipher = kind === 't' ? this.tokenCipher : this.sessionCipher();
    if (!cipher) throw new SyncRpcError('The sync channel is not ready.');
    const envelope = await cipher.seal(kind, { type, ...payload });
    await this.service.relaySendForGuest(this.relayUrl, this.sid, this.auth, 'guest', envelope);
    const deadline = Date.now() + 25_000;
    while (Date.now() < deadline) {
      const poll = await this.service.relayPollForGuest(this.relayUrl, this.sid, this.auth, 'guest', this.after);
      this.after = poll.next;
      for (const message of poll.messages) {
        const opened = await cipher.open<Record<string, unknown>>(message.envelope, kind);
        const record = asRecord(opened);
        if (record.ok === false) throw new SyncRpcError(String(record.error ?? 'The other device refused the request.'));
        return record;
      }
    }
    throw new SyncRpcError('The other device did not answer in time.');
  }
}

export class SyncService {
  private readonly store: JournalStore;
  private readonly device: SyncDevice;
  private readonly onState: (state: SyncState) => void;
  private readonly relayUrl: string | null;
  private state: SyncState;

  private sid = '';
  /** Shared session id both devices encrypt under (Mode 1: initiator's id). */
  private sessionSid = '';
  private token = '';
  private mode: 'lan' | 'qr' | null = null;
  private role: 'peer' | 'host' | 'guest' | null = null;
  private keyPair: SyncKeyPair | null = null;
  private expiresAt: number | null = null;
  private server: http.Server | null = null;
  private serverPort = 0;
  private udp: dgram.Socket | null = null;
  /** UDP responder that tells QR guests this host's LAN address and port. */
  private qrUdp: dgram.Socket | null = null;
  private beaconTimer: NodeJS.Timeout | null = null;
  private tickTimer: NodeJS.Timeout | null = null;
  private pruneTimer: NodeJS.Timeout | null = null;
  private watchdog: NodeJS.Timeout | null = null;
  private finalizeTimer: NodeJS.Timeout | null = null;
  private pendingTeardown: NodeJS.Timeout | null = null;

  private peers = new Map<string, SyncPeer>();
  private incomingWants = new Set<string>();
  private selectedId: string | null = null;
  private peerSelectedUs = false;
  private peerCreds: PeerCreds | null = null;

  private tokenCipher: EnvelopeCipher | null = null;
  private sessionCipher: EnvelopeCipher | null = null;
  private pairing: Pairing | null = null;
  private responder: SyncResponder | null = null;
  private responderCommit: { applied: SyncApplied; vault: SyncVaultUpdate | null } | null = null;
  private lastVaultUpdate: SyncVaultUpdate | null = null;

  private guestChannel: SyncChannel | null = null;
  private mqttLinks: MqttHostLink[] = [];
  private guestStatus: 'pending' | 'confirmed' | 'rejected' | 'cancelled' = 'pending';
  private guestJoined = false;
  private guestConfirm: Record<string, unknown> | null = null;
  private relayActive = false;
  private relayAuth = '';
  private requestCount = 0;
  private selectCount = 0;

  constructor(
    store: JournalStore,
    device: SyncDevice,
    onState: (state: SyncState) => void,
    relayUrl?: string | null,
  ) {
    this.store = store;
    this.device = device;
    this.onState = onState;
    const configured = relayUrl ?? process.env.VT_SYNC_RELAY ?? '';
    this.relayUrl = configured.trim().replace(/\/+$/, '') || null;
    this.state = initialSyncState(device);
  }

  getState(): SyncState {
    return this.state;
  }

  private dispatch(event: SyncEvent): void {
    this.state = reduceSync(this.state, event, Date.now());
    this.onState(this.state);
  }

  private peerList(): SyncPeer[] {
    return [...this.peers.values()]
      .map((peer) => ({
        ...peer,
        selected: this.selectedId === peer.deviceId,
        wantsSync: this.incomingWants.has(peer.deviceId),
      }))
      .sort(
        (a, b) =>
          Number(Boolean(b.wantsSync)) - Number(Boolean(a.wantsSync)) ||
          a.deviceName.localeCompare(b.deviceName),
      );
  }

  private summaryOf(device: SyncDevice, address?: string): SyncPeerSummary {
    return {
      deviceId: device.id,
      deviceName: device.name,
      platform: device.platform,
      ...(address ? { address } : {}),
    };
  }

  /* ── Teardown ────────────────────────────────────────────────────────── */

  private clearTimers(): void {
    for (const timer of [
      this.beaconTimer,
      this.tickTimer,
      this.pruneTimer,
      this.watchdog,
      this.finalizeTimer,
      this.pendingTeardown,
    ]) {
      if (timer) clearTimeout(timer);
      if (timer) clearInterval(timer);
    }
    this.beaconTimer = null;
    this.tickTimer = null;
    this.pruneTimer = null;
    this.watchdog = null;
    this.finalizeTimer = null;
    this.pendingTeardown = null;
  }

  private teardown(): void {
    this.relayActive = false;
    this.clearTimers();
    const server = this.server;
    this.server = null;
    if (server) {
      try {
        server.closeAllConnections?.();
      } catch {
        /* Already closed. */
      }
      try {
        server.close();
      } catch {
        /* Already closed. */
      }
    }
    const udp = this.udp;
    this.udp = null;
    if (udp) {
      try {
        udp.close();
      } catch {
        /* Already closed. */
      }
    }
    const qrUdp = this.qrUdp;
    this.qrUdp = null;
    if (qrUdp) {
      try {
        qrUdp.close();
      } catch {
        /* Already closed. */
      }
    }
    this.responder?.reset();
    this.responder = null;
    // Drop every reference to session secrets and staged data.
    this.sid = '';
    this.sessionSid = '';
    this.token = '';
    this.mode = null;
    this.role = null;
    this.keyPair = null;
    this.expiresAt = null;
    this.tokenCipher = null;
    this.sessionCipher = null;
    this.pairing = null;
    this.peerCreds = null;
    this.selectedId = null;
    this.peerSelectedUs = false;
    this.peers.clear();
    this.incomingWants.clear();
    for (const link of this.mqttLinks) {
      try {
        link.close();
      } catch {
        /* Already closed. */
      }
    }
    this.mqttLinks = [];
    if (this.guestChannel instanceof MqttGuestChannel) {
      try {
        this.guestChannel.close();
      } catch {
        /* Already closed. */
      }
    }
    this.guestChannel = null;
    this.guestStatus = 'pending';
    this.guestJoined = false;
    this.guestConfirm = null;
    this.relayAuth = '';
    this.responderCommit = null;
    this.lastVaultUpdate = null;
    this.serverPort = 0;
    this.requestCount = 0;
    this.selectCount = 0;
  }

  reset(): void {
    this.teardown();
    this.dispatch({ type: 'reset' });
  }

  dispose(): void {
    this.teardown();
  }

  private fail(error: unknown): void {
    const message = messageOf(error);
    if (this.state.phase === 'cancelled' || this.state.phase === 'done' || this.state.phase === 'expired') {
      this.teardown();
      return;
    }
    this.dispatch({ type: 'failed', error: message });
    this.teardown();
  }

  private kickWatchdog(): void {
    if (this.watchdog) clearTimeout(this.watchdog);
    this.watchdog = setTimeout(() => {
      if (this.state.phase === 'transferring') {
        this.fail(new SyncRpcError('The other device stopped answering. The sync was cancelled.'));
      }
    }, WATCHDOG_MS);
  }

  /* ── Snapshot / local vault ──────────────────────────────────────────── */

  private async buildLocal(syncSettings: boolean): Promise<{ snapshot: SyncSnapshot; manifest: SyncManifest }> {
    const root = path.resolve(this.store.screenshotsDir);
    const snapshot = await buildSyncSnapshot({
      journal: this.store.journal,
      strategies: this.store.strategies,
      watchlist: this.store.watchlist,
      settings: this.store.settings,
      resolveMedia: (url) => {
        let name = '';
        if (url.startsWith('vt-media://screenshots/')) name = url.slice('vt-media://screenshots/'.length);
        else if (url.startsWith('screenshots/')) name = url.slice('screenshots/'.length);
        if (!isSafeSyncMediaName(name)) return null;
        const target = path.resolve(root, name);
        if (!isInsideScreenshotsDir(root, target)) return null;
        try {
          const bytes = new Uint8Array(fs.readFileSync(target));
          return { name, bytes };
        } catch {
          return null;
        }
      },
    });
    const manifest = await buildManifest(snapshot, this.device, { syncSettings });
    return { snapshot, manifest };
  }

  private writeIncomingMedia(media: Map<string, Uint8Array>): Array<{ target: string; existed: boolean }> {
    const root = path.resolve(this.store.screenshotsDir);
    const written: Array<{ target: string; existed: boolean }> = [];
    try {
      fs.mkdirSync(root, { recursive: true, mode: 0o700 });
      for (const [name, bytes] of media) {
        if (!isSafeSyncMediaName(name)) throw new SyncRpcError('The other device sent an unsafe screenshot name.');
        if (!bytes.length || bytes.length > SYNC_LIMITS.mediaFile) {
          throw new SyncRpcError('The other device sent a screenshot that is too large.');
        }
        const target = path.resolve(root, name);
        if (!isInsideScreenshotsDir(root, target)) {
          throw new SyncRpcError('The other device sent an unsafe screenshot path.');
        }
        const existed = fs.existsSync(target);
        const temp = path.join(root, `.${randomToken(6)}.part`);
        fs.writeFileSync(temp, bytes, { mode: 0o600 });
        try {
          fs.renameSync(temp, target);
        } catch (error) {
          try {
            fs.unlinkSync(temp);
          } catch {
            /* Temp file already gone. */
          }
          throw error;
        }
        written.push({ target, existed });
      }
    } catch (error) {
      for (const entry of written) {
        if (!entry.existed) {
          try {
            fs.unlinkSync(entry.target);
          } catch {
            /* Best effort rollback of newly written files. */
          }
        }
      }
      if (error instanceof SyncRpcError) throw error;
      throw new SyncRpcError('The incoming screenshots could not be saved.');
    }
    return written;
  }

  private async applyIncomingData(
    docs: Map<SyncDocName, Uint8Array>,
    media: Map<string, Uint8Array>,
    remoteManifest: SyncManifest,
    choices?: SyncChoices,
  ): Promise<{ applied: SyncApplied; vault: SyncVaultUpdate }> {
    const docsObject: Partial<Record<SyncDocName, Uint8Array>> = {};
    for (const [name, bytes] of docs) docsObject[name] = bytes;
    const built = buildSyncIncoming(docsObject);
    if (!built.ok) throw new SyncRpcError(built.error);
    const written = this.writeIncomingMedia(media);
    try {
      const merged = mergeSyncVault(
        {
          journal: this.store.journal,
          strategies: this.store.strategies,
          watchlist: this.store.watchlist,
          settings: this.store.settings,
        },
        built.incoming,
        {
          localDeviceId: this.device.id,
          remoteDeviceId: remoteManifest.device.id,
          localUpdatedAt: this.store.journal.updatedAt,
          remoteUpdatedAt: built.remoteUpdatedAt,
          mediaUrl: (name) => (isSafeSyncMediaName(name) ? `vt-media://screenshots/${name}` : null),
          choices,
        },
      );
      let saved: ReturnType<JournalStore['saveVault']>;
      try {
        saved = this.store.saveVault({
          journal: merged.vault.journal,
          strategies: merged.vault.strategies,
          watchlist: merged.vault.watchlist,
          settings: merged.vault.settings,
        });
      } catch {
        for (const entry of written) {
          if (!entry.existed) {
            try {
              fs.unlinkSync(entry.target);
            } catch {
              /* Best effort rollback. */
            }
          }
        }
        throw new SyncRpcError('The synced data could not be saved on this device.');
      }
      return {
        applied: {
          trades: merged.addedTrades + merged.updatedTrades,
          strategies: merged.addedStrategies + merged.updatedStrategies,
          watchlist: merged.addedWatchlist + merged.updatedWatchlist,
          screenshots: media.size,
          settingsApplied: Boolean(built.incoming.settings),
        },
        vault: {
          journal: saved.journal,
          strategies: saved.strategies,
          watchlist: saved.watchlist,
          settings: saved.settings,
        },
      };
    } catch (error) {
      if (error instanceof SyncRpcError) throw error;
      throw new SyncRpcError('The synced data could not be saved on this device.');
    }
  }

  /* ── HTTP server ─────────────────────────────────────────────────────── */

  private async startServer(): Promise<void> {
    const server = http.createServer((req, res) => {
      void this.handleHttp(req, res);
    });
    server.requestTimeout = 20_000;
    server.headersTimeout = 10_000;
    server.keepAliveTimeout = 5_000;
    await new Promise<void>((resolve, reject) => {
      server.once('error', reject);
      server.listen(0, '0.0.0.0', () => resolve());
    });
    const address = server.address();
    if (!address || typeof address === 'string') {
      server.close();
      throw new Error('The temporary sync listener could not start.');
    }
    this.server = server;
    this.serverPort = address.port;
  }

  private async handleHttp(req: http.IncomingMessage, res: http.ServerResponse): Promise<void> {
    const reply = (status: number, body: unknown) => {
      if (res.writableEnded) return;
      res.statusCode = status;
      res.setHeader('Content-Type', 'application/json; charset=utf-8');
      res.setHeader('Cache-Control', 'no-store');
      res.setHeader('X-Content-Type-Options', 'nosniff');
      res.end(JSON.stringify(body));
    };
    try {
      if (req.method !== 'POST') {
        reply(405, { ok: false, error: 'Method not allowed.' });
        return;
      }
      // Native clients only. A browser page on the same network cannot reach in.
      if (req.headers.origin) {
        reply(403, { ok: false, error: 'Cross-origin requests are not allowed.' });
        return;
      }
      const contentType = String(req.headers['content-type'] ?? '').toLowerCase();
      if (!contentType.startsWith('application/json')) {
        reply(415, { ok: false, error: 'Send application/json.' });
        return;
      }
      const pathname = new URL(req.url ?? '/', 'http://sync.local').pathname;
      const body = await readJsonBody(req, SYNC_LIMITS.envelopeBytes * 2);
      if (pathname === '/v1/select') {
        const result = await this.handleSelect(body, req);
        reply(200, result);
        return;
      }
      if (pathname === '/v1/msg') {
        const record = asRecord(body);
        if (record.sid !== this.sessionSid || !this.sessionSid) throw new SyncRpcError('Invalid sync session.');
        this.requestCount += 1;
        if (this.requestCount > SYNC_LIMITS.maxRequestsPerSession) {
          throw new SyncRpcError('Too many sync requests.');
        }
        const handled = await this.handleEnvelope(record.envelope);
        reply(200, { ok: true, envelope: handled.envelope });
        return;
      }
      reply(404, { ok: false, error: 'Not found.' });
    } catch (error) {
      reply(400, { ok: false, error: safeError(error) });
    }
  }

  private async handleEnvelope(raw: unknown): Promise<{ envelope: unknown }> {
    if (!isSyncEnvelope(raw) || raw.sid !== this.sessionSid) throw new SyncRpcError('Invalid sync message.');
    if (raw.k === 't') {
      const cipher = this.tokenCipher;
      if (!cipher) throw new SyncRpcError('No sync invite is active.');
      let payload: Record<string, unknown>;
      try {
        payload = asRecord(await cipher.open<Record<string, unknown>>(raw, 't'));
      } catch {
        throw new SyncRpcError('The invite token is not valid.');
      }
      let result: Record<string, unknown>;
      try {
        result = await this.handleTokenMessage(payload);
      } catch (error) {
        result = { ok: false, error: safeError(error) };
      }
      return { envelope: await cipher.seal('t', result) };
    }
    const cipher = this.sessionCipher;
    const responder = this.responder;
    if (!cipher || !responder) throw new SyncRpcError('No sync session is active.');
    const payload = asRecord(await cipher.open<Record<string, unknown>>(raw, 's'));
    let result: Record<string, unknown>;
    try {
      this.kickWatchdog();
      const handled = await responder.handle(payload);
      result = { ok: true, ...handled };
    } catch (error) {
      if (!(error instanceof SyncRpcError)) console.error('[vault-trade] sync request failed:', messageOf(error));
      result = { ok: false, error: safeError(error) };
    }
    return { envelope: await cipher.seal('s', result) };
  }

  private async handleTokenMessage(payload: Record<string, unknown>): Promise<Record<string, unknown>> {
    const type = payload.type;
    if (type === 'join') return this.handleJoin(payload);
    if (type === 'join-status') return this.handleJoinStatus();
    if (type === 'cancel') return this.handleGuestCancel();
    throw new SyncRpcError('Unknown sync request.');
  }

  /* ── Mode 1: LAN discovery + mutual selection ────────────────────────── */

  async startLan(syncSettings: boolean): Promise<void> {
    this.teardown();
    this.dispatch({ type: 'reset' });
    try {
      this.mode = 'lan';
      this.role = 'peer';
      this.sid = randomId();
      this.sessionSid = this.sid;
      this.token = randomToken(32);
      this.keyPair = await generateKeyPair();
      await this.startServer();
      this.dispatch({ type: 'lan-start', sessionId: this.sid, syncSettings });
      await this.startDiscovery();
    } catch (error) {
      this.fail(new Error(`Could not start sync: ${messageOf(error)}`));
    }
  }

  private async startDiscovery(): Promise<void> {
    const socket = dgram.createSocket({ type: 'udp4', reuseAddr: true });
    this.udp = socket;
    socket.on('message', (msg, rinfo) => this.onBeacon(msg, rinfo));
    socket.on('error', () => {
      /* Discovery is best effort; the HTTP listener still runs. */
    });
    await new Promise<void>((resolve) => {
      let settled = false;
      const finish = () => {
        if (settled) return;
        settled = true;
        resolve();
      };
      socket.once('error', finish);
      socket.bind(DISCOVERY_PORT, () => finish());
      setTimeout(finish, 1500);
    });
    try {
      socket.setBroadcast(true);
    } catch {
      /* Some networks block broadcast; multicast fallback is not used. */
    }
    if (this.udp !== socket) return;
    this.sendBeacon();
    this.beaconTimer = setInterval(() => this.sendBeacon(), BEACON_INTERVAL_MS);
    this.pruneTimer = setInterval(() => this.prunePeers(), 2000);
  }

  private sendBeacon(): void {
    const socket = this.udp;
    if (!socket || !this.sid || !this.serverPort) return;
    const beacon = JSON.stringify({
      vt: 'vaulttrade-sync',
      v: 1,
      deviceId: this.device.id,
      deviceName: this.device.name,
      platform: this.device.platform,
      sessionId: this.sid,
      port: this.serverPort,
      ts: Date.now(),
    });
    const buffer = Buffer.from(beacon);
    const targets = new Set<string>(['127.0.0.1', '255.255.255.255']);
    for (const list of Object.values(os.networkInterfaces())) {
      for (const item of list ?? []) {
        if (item.family === 'IPv4' && !item.internal) targets.add(broadcastOf(item.address, item.netmask));
      }
    }
    for (const target of targets) {
      try {
        socket.send(buffer, DISCOVERY_PORT, target, () => undefined);
      } catch {
        /* One unreachable broadcast address does not stop the others. */
      }
    }
  }

  private onBeacon(message: Buffer, rinfo: dgram.RemoteInfo): void {
    if (this.state.mode !== 'lan') return;
    if (!['discovering', 'waiting-peer', 'peer-wants'].includes(this.state.phase)) return;
    if (message.length > 1024) return;
    let parsed: unknown;
    try {
      parsed = JSON.parse(message.toString('utf8'));
    } catch {
      return;
    }
    if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) return;
    const beacon = parsed as Record<string, unknown>;
    if (beacon.vt !== 'vaulttrade-sync' || beacon.v !== 1) return;
    const device = sanitizeDevice({
      id: beacon.deviceId,
      name: beacon.deviceName,
      platform: beacon.platform,
    });
    if (!device || device.id === this.device.id) return;
    if (!isBase64Url(beacon.sessionId, 16, 64)) return;
    const port = beacon.port;
    if (typeof port !== 'number' || !Number.isInteger(port) || port < 1 || port > 65535) return;
    const ts = beacon.ts;
    if (typeof ts !== 'number' || Math.abs(Date.now() - ts) > 30_000) return;
    if (!this.peers.has(device.id) && this.peers.size >= SYNC_LIMITS.maxPeers) return;
    // A second copy of the app on this same machine is reached over loopback.
    const ownAddress = Object.values(os.networkInterfaces()).some((list) =>
      (list ?? []).some((item) => item.address === rinfo.address),
    );
    const address = ownAddress ? '127.0.0.1' : rinfo.address;
    this.peers.set(device.id, {
      deviceId: device.id,
      deviceName: device.name,
      platform: device.platform,
      address,
      port,
      sessionId: beacon.sessionId,
      lastSeen: Date.now(),
      selected: this.selectedId === device.id,
      wantsSync: this.incomingWants.has(device.id),
    });
    this.dispatch({ type: 'peers', peers: this.peerList() });
  }

  private prunePeers(): void {
    if (this.state.mode !== 'lan') return;
    const now = Date.now();
    let changed = false;
    for (const [id, peer] of this.peers) {
      if (now - peer.lastSeen > PEER_TTL_MS) {
        this.peers.delete(id);
        this.incomingWants.delete(id);
        changed = true;
        if (this.selectedId === id && !this.pairing) {
          this.selectedId = null;
          this.peerCreds = null;
          this.peerSelectedUs = false;
        }
      }
    }
    if (!changed) return;
    if (
      (this.state.phase === 'waiting-peer' || this.state.phase === 'peer-wants') &&
      this.peers.size === 0 &&
      !this.pairing
    ) {
      this.dispatch({ type: 'lan-start', sessionId: this.sid, syncSettings: this.state.syncSettings });
    } else {
      this.dispatch({ type: 'peers', peers: this.peerList() });
    }
  }

  private async handleSelect(body: unknown, req: http.IncomingMessage): Promise<Record<string, unknown>> {
    if (this.mode !== 'lan' || !this.sid || !this.keyPair) throw new SyncRpcError('This device is not in sync mode.');
    if (this.state.phase === 'transferring' || this.state.phase === 'done' || this.state.phase === 'error') {
      throw new SyncRpcError('This device is busy syncing.');
    }
    this.selectCount += 1;
    if (this.selectCount > 50) throw new SyncRpcError('Too many pairing attempts.');
    const record = asRecord(body);
    if (record.targetSid !== this.sid) throw new SyncRpcError('This pairing request is for another session.');
    if (!isBase64Url(record.sid, 16, 64) || !isBase64Url(record.token, 32, 128)) {
      throw new SyncRpcError('Invalid pairing request.');
    }
    if (!isPublicKey(record.pub)) throw new SyncRpcError('Invalid pairing key.');
    const device = sanitizeDevice(record.device);
    if (!device || device.id === this.device.id) throw new SyncRpcError('Invalid pairing device.');
    const port = record.port;
    if (typeof port !== 'number' || !Number.isInteger(port) || port < 1 || port > 65535) {
      throw new SyncRpcError('Invalid pairing address.');
    }
    const address = normalizeRemoteAddress(req.socket.remoteAddress ?? '');
    if (!address) throw new SyncRpcError('Invalid pairing address.');
    const creds: PeerCreds = {
      device,
      address,
      port,
      sessionId: record.sid,
      token: record.token,
      pub: record.pub,
    };
    this.peers.set(device.id, {
      deviceId: device.id,
      deviceName: device.name,
      platform: device.platform,
      address,
      port,
      sessionId: record.sid,
      lastSeen: Date.now(),
      selected: this.selectedId === device.id,
      wantsSync: true,
    });
    const weSelected = this.selectedId === device.id;
    if (weSelected) {
      this.peerSelectedUs = true;
      this.peerCreds = creds;
      setTimeout(() => void this.beginMutual(), 100);
    } else {
      this.incomingWants.add(device.id);
      this.dispatch({ type: 'peers', peers: this.peerList() });
      if (this.state.phase === 'discovering' || this.state.phase === 'peer-wants') {
        this.dispatch({ type: 'peer-wants', peer: this.summaryOf(device, address) });
      }
    }
    return {
      ok: true,
      sid: this.sid,
      device: this.device,
      token: this.token,
      pub: this.keyPair.publicKey,
      selected: weSelected,
    };
  }

  async selectPeer(deviceId: string): Promise<void> {
    if (this.state.mode !== 'lan' || this.pairing) return;
    const peer = this.peers.get(deviceId);
    if (!peer || !this.keyPair || !this.sid) throw new Error('That device is no longer available.');
    try {
      this.selectedId = deviceId;
      const reply = asRecord(
        await this.postDirect(`http://${formatHost(peer.address)}:${peer.port}/v1/select`, {
          sid: this.sid,
          targetSid: peer.sessionId,
          device: this.device,
          token: this.token,
          pub: this.keyPair.publicKey,
          port: this.serverPort,
        }),
      );
      if (!isBase64Url(reply.sid, 16, 64) || !isBase64Url(reply.token, 32, 128)) {
        throw new Error('The other device sent an invalid pairing reply.');
      }
      if (!isPublicKey(reply.pub)) throw new Error('The other device sent an invalid pairing key.');
      const device = sanitizeDevice(reply.device);
      if (!device) throw new Error('The other device sent invalid device details.');
      this.peerCreds = {
        device,
        address: peer.address,
        port: peer.port,
        sessionId: reply.sid,
        token: reply.token,
        pub: reply.pub,
      };
      this.selectedId = deviceId;
      this.dispatch({ type: 'select-sent', peer: this.summaryOf(device, peer.address) });
      this.dispatch({ type: 'peers', peers: this.peerList() });
      if (reply.selected === true) {
        this.peerSelectedUs = true;
        setTimeout(() => void this.beginMutual(), 80);
      }
    } catch (error) {
      this.fail(new Error(messageOf(error)));
    }
  }

  private async beginMutual(): Promise<void> {
    if (this.pairing || !this.peerCreds || !this.selectedId || !this.keyPair || !this.sid) return;
    if (this.peerCreds.device.id !== this.selectedId || !this.peerSelectedUs) return;
    try {
      const creds = this.peerCreds;
      const initiator = this.device.id < creds.device.id;
      const sessionSid = initiator ? this.sid : creds.sessionId;
      this.sessionSid = sessionSid;
      const combinedToken = [this.token, creds.token].sort().join('|');
      const transcript = buildTranscript(
        sessionSid,
        this.device,
        creds.device,
        this.keyPair.publicKey,
        creds.pub,
        0,
      );
      const shared = await deriveSharedBits(this.keyPair.privateKey, creds.pub);
      const key = await deriveSessionKey(shared, sessionSid, transcript);
      const cipher = new EnvelopeCipher(sessionSid, key);
      const code = await safetyCode(transcript);
      this.pairing = { token: combinedToken, transcript, peer: creds, exp: 0 };
      this.sessionCipher = cipher;
      if (!initiator) {
        this.responder = this.createResponder(combinedToken, transcript);
      }
      this.dispatch({
        type: 'mutual',
        peer: this.summaryOf(creds.device, creds.address),
        safetyCode: code,
      });
      this.dispatch({ type: 'peers', peers: this.peerList() });
      this.kickWatchdog();
      if (initiator) {
        const baseUrl = `http://${formatHost(creds.address)}:${creds.port}`;
        const sid = sessionSid;
        const syncSettings = this.state.syncSettings;
        setTimeout(() => {
          if (!this.pairing || !this.sessionCipher) return;
          void this.runInitiatorFlow(
            this.retryingChannel(new HttpSyncChannel(this, baseUrl, sid, null, () => this.sessionCipher)),
            creds.device.name,
            syncSettings,
            'push',
          );
        }, 350);
      }
    } catch (error) {
      this.fail(new Error(`Pairing failed: ${messageOf(error)}`));
    }
  }

  private retryingChannel(inner: SyncChannel): SyncChannel {
    return {
      call: async (kind, type, payload) => {
        for (let attempt = 0; ; attempt += 1) {
          try {
            return await inner.call(kind, type, payload);
          } catch (error) {
            const message = messageOf(error);
            if (
              type === 'manifest' &&
              attempt < 20 &&
              /No sync session|ECONNREFUSED|socket hang up|not ready/i.test(message)
            ) {
              await sleep(250);
              continue;
            }
            throw error;
          }
        }
      },
    };
  }

  async postDirect(url: string, body: unknown): Promise<unknown> {
    return httpJson('POST', url, body, SYNC_LIMITS.requestTimeoutMs);
  }

  private createResponder(token: string, transcript: string): SyncResponder {
    return new SyncResponder({
      device: this.device,
      token,
      transcript,
      buildLocal: (syncSettings) => this.buildLocal(syncSettings),
      stageDoc: async () => {
        /* SyncResponder already checked the schema; bytes stay in its staged map. */
      },
      stageMedia: async (name) => {
        if (!isSafeSyncMediaName(name)) throw new SyncRpcError('The other device sent an unsafe screenshot name.');
      },
      commit: async (input) => {
        try {
          const result = await this.applyIncomingData(input.docs, input.media, input.remoteManifest, input.choices);
          this.responderCommit = { applied: result.applied, vault: result.vault };
          this.lastVaultUpdate = result.vault;
          if (this.finalizeTimer) clearTimeout(this.finalizeTimer);
          this.finalizeTimer = setTimeout(() => {
            if (this.state.phase === 'transferring') this.finishResponder(null);
          }, 15_000);
          return { received: result.applied };
        } catch (error) {
          // The error reply still goes out; fail this side just after so the UI
          // does not sit on a transfer that can never finish.
          const message = messageOf(error);
          if (this.pendingTeardown) clearTimeout(this.pendingTeardown);
          this.pendingTeardown = setTimeout(() => {
            if (this.state.phase === 'transferring') this.dispatch({ type: 'failed', error: message });
            this.teardown();
          }, 250);
          throw error;
        }
      },
      onProgress: (progress) => {
        this.kickWatchdog();
        this.dispatch({ type: 'transfer-progress', progress });
      },
      onFinalize: (sent) => {
        this.finishResponder(sent);
      },
      onAbort: () => {
        if (this.state.phase === 'transferring') {
          this.dispatch({ type: 'cancelled', message: 'The other device stopped the sync.' });
        }
        this.teardown();
      },
    });
  }

  private finishResponder(sent: { trades: number; strategies: number; watchlist: number; screenshots: number } | null): void {
    if (this.finalizeTimer) {
      clearTimeout(this.finalizeTimer);
      this.finalizeTimer = null;
    }
    const commit = this.responderCommit;
    const peerName = this.state.peer?.deviceName ?? 'the other device';
    const result: SyncResultSummary = {
      peerName,
      receivedTrades: commit?.applied.trades ?? 0,
      receivedStrategies: commit?.applied.strategies ?? 0,
      receivedWatchlist: commit?.applied.watchlist ?? 0,
      receivedScreenshots: commit?.applied.screenshots ?? 0,
      sentTrades: sent?.trades ?? 0,
      sentStrategies: sent?.strategies ?? 0,
      sentWatchlist: sent?.watchlist ?? 0,
      sentScreenshots: sent?.screenshots ?? 0,
      settingsApplied: commit?.applied.settingsApplied ?? false,
    };
    const vault = commit?.vault ?? this.lastVaultUpdate ?? undefined;
    this.dispatch({ type: 'transfer-done', result, ...(vault ? { vault } : {}) });
    // Keep the transport open briefly so the finalize reply can reach the
    // guest over the relay; without this the MQTT link closes before the reply
    // is published and the guest waits for its 18 s request timeout.
    const doneSid = this.sid;
    this.clearTimers();
    this.pendingTeardown = setTimeout(() => {
      if (this.sid === doneSid && this.state.phase === 'done') this.teardown();
    }, 800);
  }

  /* ── Mode 2: QR host ─────────────────────────────────────────────────── */

  async startQrHost(syncSettings: boolean): Promise<void> {
    this.teardown();
    this.dispatch({ type: 'reset' });
    try {
      this.mode = 'qr';
      this.role = 'host';
      this.sid = randomId();
      this.sessionSid = this.sid;
      this.token = randomToken(32);
      this.keyPair = await generateKeyPair();
      this.expiresAt = Date.now() + SYNC_LIMITS.inviteTtlMs;
      const tokenKey = await deriveTokenKey(this.token, this.sid, 'join');
      this.tokenCipher = new EnvelopeCipher(this.sid, tokenKey);
      await this.startServer();
      const fingerprint = await keyFingerprint(this.keyPair.publicKey);

      let relayForQr: string | undefined;
      if (this.relayUrl) {
        const auth = await sha256Hex(this.token);
        try {
          await httpJson(
            'POST',
            `${this.relayUrl}/relay/register`,
            { sid: this.sid, auth, exp: this.expiresAt },
            RELAY_TIMEOUT_MS,
          );
          relayForQr = this.relayUrl;
          this.relayAuth = auth;
          this.relayActive = true;
          const relayUrl = this.relayUrl;
          const sid = this.sid;
          setTimeout(() => void this.relayHostLoop(relayUrl, sid, auth), 50);
        } catch {
          /* Relay unreachable: the QR still works on the local network. */
          relayForQr = undefined;
        }
      }

      // The QR carries this computer's LAN addresses so a phone on the same
      // Wi-Fi joins directly, and the built-in relays cover other networks.
      // Broker links connect in the background, so a slow or blocked broker
      // never delays the QR.
      const invite: PairInvite = {
        sid: this.sid,
        token: this.token,
        exp: this.expiresAt,
        hosts: localLanHosts(this.serverPort),
        fp: fingerprint,
        ...(relayForQr ? { relay: relayForQr } : {}),
      };
      const qrPayload = buildPairUri(invite);
      this.dispatch({
        type: 'qr-start',
        sessionId: this.sid,
        qrPayload,
        expiresAt: this.expiresAt,
        syncSettings,
      });
      this.startTick();
      this.startQrResponder();
      const hostSid = this.sid;
      for (const broker of MQTT_BROKERS) {
        void MqttHostLink.start(broker, hostSid, async (envelope) => {
          if (this.mode !== 'qr' || this.sid !== hostSid) return null;
          try {
            return (await this.handleEnvelope(envelope)).envelope;
          } catch {
            return null;
          }
        })
          .then((link) => {
            if (!link) return;
            if (this.mode !== 'qr' || this.sid !== hostSid) {
              link.close();
              return;
            }
            this.mqttLinks.push(link);
          })
          .catch(() => undefined);
      }
    } catch (error) {
      this.fail(new Error(`Could not start the QR invite: ${messageOf(error)}`));
    }
  }

  /** Answers QR LAN probes on UDP 47823 so a guest learns this host's address. */
  private startQrResponder(): void {
    try {
      const socket = dgram.createSocket({ type: 'udp4', reuseAddr: true });
      this.qrUdp = socket;
      socket.on('message', (msg, rinfo) => {
        if (msg.length > 512 || this.mode !== 'qr' || this.role !== 'host' || !this.sid || !this.serverPort) return;
        let data: unknown;
        try {
          data = JSON.parse(msg.toString('utf8'));
        } catch {
          return;
        }
        if (!data || typeof data !== 'object' || Array.isArray(data)) return;
        const record = data as Record<string, unknown>;
        if (record.vt !== 'vaulttrade-sync' || record.v !== 1 || record.kind !== 'qr-probe' || record.sid !== this.sid) {
          return;
        }
        const reply = Buffer.from(
          JSON.stringify({
            vt: 'vaulttrade-sync',
            v: 1,
            kind: 'qr-host',
            sid: this.sid,
            port: this.serverPort,
            ts: Date.now(),
          }),
        );
        try {
          socket.send(reply, rinfo.port, rinfo.address);
        } catch {
          /* Best effort. */
        }
      });
      socket.on('error', () => undefined);
      socket.bind(DISCOVERY_PORT, () => {
        try {
          socket.setBroadcast(true);
        } catch {
          /* Some networks block broadcast. */
        }
      });
    } catch {
      /* QR LAN discovery is best effort; relays still work. */
    }
  }

  /** Sends QR probes on the local network until the host with this sid answers. */
  private probeQrHost(sid: string, timeoutMs = QR_PROBE_TIMEOUT_MS): Promise<string | null> {
    return new Promise((resolve) => {
      let settled = false;
      let socket: dgram.Socket | null = null;
      let resend: NodeJS.Timeout | null = null;
      let timer: NodeJS.Timeout | null = null;
      const finish = (host: string | null) => {
        if (settled) return;
        settled = true;
        if (resend) clearInterval(resend);
        if (timer) clearTimeout(timer);
        try {
          socket?.close();
        } catch {
          /* Already closed. */
        }
        socket = null;
        resolve(host);
      };
      try {
        socket = dgram.createSocket({ type: 'udp4' });
        socket.on('error', () => finish(null));
        socket.on('message', (msg, rinfo) => {
          if (settled || msg.length > 512) return;
          let data: unknown;
          try {
            data = JSON.parse(msg.toString('utf8'));
          } catch {
            return;
          }
          if (!data || typeof data !== 'object' || Array.isArray(data)) return;
          const record = data as Record<string, unknown>;
          if (record.vt !== 'vaulttrade-sync' || record.v !== 1 || record.kind !== 'qr-host' || record.sid !== sid) {
            return;
          }
          const port = record.port;
          if (typeof port !== 'number' || !Number.isInteger(port) || port < 1 || port > 65535) return;
          const address = normalizeRemoteAddress(rinfo.address);
          if (!address) return;
          finish(`${formatHost(address)}:${port}`);
        });
        socket.bind(0, () => {
          const active = socket;
          if (!active || settled) return;
          try {
            active.setBroadcast(true);
          } catch {
            /* Some networks block broadcast. */
          }
          const probe = Buffer.from(JSON.stringify({ vt: 'vaulttrade-sync', v: 1, kind: 'qr-probe', sid }));
          const send = () => {
            const targets = new Set<string>(['127.0.0.1', '255.255.255.255']);
            for (const list of Object.values(os.networkInterfaces())) {
              for (const item of list ?? []) {
                if (item.family === 'IPv4' && !item.internal) targets.add(broadcastOf(item.address, item.netmask));
              }
            }
            for (const target of targets) {
              try {
                active.send(probe, DISCOVERY_PORT, target, () => undefined);
              } catch {
                /* One unreachable broadcast address does not stop the others. */
              }
            }
          };
          send();
          resend = setInterval(send, 250);
          timer = setTimeout(() => finish(null), timeoutMs);
        });
      } catch {
        finish(null);
      }
    });
  }
  private startTick(): void {
    if (this.tickTimer) clearInterval(this.tickTimer);
    this.tickTimer = setInterval(() => {
      if (this.state.mode !== 'qr') return;
      this.dispatch({ type: 'tick', now: Date.now() });
      if (this.state.phase === 'expired') this.teardown();
    }, TICK_INTERVAL_MS);
  }

  private async handleJoin(payload: Record<string, unknown>): Promise<Record<string, unknown>> {
    if (this.mode !== 'qr' || this.role !== 'host' || !this.expiresAt) {
      throw new SyncRpcError('No invite is waiting.');
    }
    if (Date.now() >= this.expiresAt) throw new SyncRpcError('This invite has expired.');
    if (payload.exp !== this.expiresAt) throw new SyncRpcError('This invite does not belong to this session.');
    const device = sanitizeDevice(payload.device);
    if (!device || device.id === this.device.id) throw new SyncRpcError('Invalid device details.');
    const pub = payload.pub;
    if (!isPublicKey(pub)) throw new SyncRpcError('Invalid pairing key.');
    // A repeated join from the same guest (for example, the first join reached
    // us but its reply was lost on a public relay) is answered as pending again.
    const existing = this.guestJoined ? this.peerCreds : null;
    if (existing && existing.device.id === device.id && existing.pub === pub) {
      return this.handleJoinStatus();
    }
    if (this.state.phase !== 'waiting') {
      throw new SyncRpcError(
        this.guestJoined ? 'This invite was already used.' : 'This invite is no longer waiting.',
      );
    }
    this.guestJoined = true;
    this.guestStatus = 'pending';
    this.peerCreds = {
      device,
      address: '',
      port: 0,
      sessionId: this.sid,
      token: '',
      pub,
    };
    this.dispatch({ type: 'guest-joined', peer: this.summaryOf(device) });
    return { ok: true, status: 'pending' };
  }

  private handleJoinStatus(): Record<string, unknown> {
    if (!this.guestJoined) throw new SyncRpcError('No device joined this invite.');
    if (this.guestStatus === 'confirmed' && this.guestConfirm) {
      return { ok: true, status: 'confirmed', confirm: this.guestConfirm };
    }
    if (this.guestStatus === 'rejected') return { ok: true, status: 'rejected' };
    if (this.guestStatus === 'cancelled') return { ok: true, status: 'cancelled' };
    if (this.expiresAt && Date.now() >= this.expiresAt && !this.state.isTransferring) {
      return { ok: true, status: 'expired' };
    }
    return { ok: true, status: 'pending' };
  }

  private handleGuestCancel(): Record<string, unknown> {
    if (this.state.phase === 'transferring') {
      this.responder?.reset();
    }
    this.dispatch({ type: 'cancelled', message: 'The other device stopped the sync.' });
    this.teardown();
    return { ok: true };
  }

  async confirmGuest(accept: boolean): Promise<void> {
    if (this.state.phase !== 'confirming' || !this.guestJoined || !this.peerCreds || !this.keyPair || !this.expiresAt) {
      return;
    }
    if (!accept) {
      this.guestStatus = 'rejected';
      this.dispatch({ type: 'cancelled', message: 'You rejected the sync request.' });
      if (this.tickTimer) {
        clearInterval(this.tickTimer);
        this.tickTimer = null;
      }
      // Keep the listener up briefly so the guest can read the rejection.
      this.pendingTeardown = setTimeout(() => this.teardown(), 1500);
      return;
    }
    if (Date.now() >= this.expiresAt) {
      this.dispatch({ type: 'expired' });
      this.teardown();
      return;
    }
    try {
      const sip = this.sid;
      const token = this.token;
      const guest = this.peerCreds;
      const transcript = buildTranscript(
        sip,
        this.device,
        guest.device,
        this.keyPair.publicKey,
        guest.pub,
        this.expiresAt,
      );
      const shared = await deriveSharedBits(this.keyPair.privateKey, guest.pub);
      const key = await deriveSessionKey(shared, sip, transcript);
      const cipher = new EnvelopeCipher(sip, key);
      const proof = await tokenProof(token, transcript);
      const code = await safetyCode(transcript);
      this.sessionCipher = cipher;
      this.pairing = { token, transcript, peer: guest, exp: this.expiresAt };
      this.guestStatus = 'confirmed';
      this.guestConfirm = {
        device: this.device,
        pub: this.keyPair.publicKey,
        exp: this.expiresAt,
        proof,
        syncSettings: this.state.syncSettings,
      };
      this.responder = this.createResponder(token, transcript);
      this.dispatch({ type: 'transfer-start', peer: this.summaryOf(guest.device), safetyCode: code });
      this.kickWatchdog();
      void this.extendRelay();
    } catch (error) {
      this.fail(new Error(`Pairing failed: ${messageOf(error)}`));
    }
  }

  /* ── Mode 2: QR guest ────────────────────────────────────────────────── */

  async scanQr(payload: string): Promise<void> {
    const parsed = parsePairUri(payload);
    if ('error' in parsed) throw new Error(parsed.error);
    const invite = parsed.invite;
    const expired = validatePairInvite(invite, Date.now());
    if (expired) throw new Error(expired);
    if (invite.hosts.length > 0 && invite.hosts.every((host) => host === 'preview')) {
      throw new Error('This invite belongs to the browser preview. Open the preview in a second tab to scan it.');
    }
    this.teardown();
    this.dispatch({ type: 'reset' });
    try {
      this.mode = 'qr';
      this.role = 'guest';
      this.sid = invite.sid;
      this.sessionSid = invite.sid;
      this.token = invite.token;
      this.expiresAt = invite.exp;
      this.keyPair = await generateKeyPair();
      const tokenKey = await deriveTokenKey(invite.token, invite.sid, 'join');
      this.tokenCipher = new EnvelopeCipher(invite.sid, tokenKey);
      this.guestStatus = 'pending';
      this.dispatch({
        type: 'guest-connect',
        peer: { deviceId: 'host', deviceName: 'the host device', platform: '' },
        expiresAt: invite.exp,
      });
      this.startTick();
      void this.continueGuest(invite);
    } catch (error) {
      this.fail(new Error(`Could not join the invite: ${messageOf(error)}`));
    }
  }

  private async continueGuest(invite: PairInvite): Promise<void> {
    try {
      if (!this.keyPair) throw new Error('The sync key is missing.');
      let channel: SyncChannel | null = null;
      let joined = false;

      if (invite.relay) {
        try {
          const auth = await sha256Hex(invite.token);
          await httpJson(
            'POST',
            `${invite.relay}/relay/join`,
            { sid: invite.sid, auth },
            RELAY_TIMEOUT_MS,
          );
          channel = new RelayGuestChannel(
            this,
            invite.relay,
            invite.sid,
            auth,
            this.tokenCipher as EnvelopeCipher,
            () => this.sessionCipher,
          );
        } catch {
          channel = null;
        }
      }

      if (!channel) {
        // A new QR carries the host's LAN addresses. Older invites relied on
        // the UDP probe, so probe only when the invite has no addresses.
        const qrHosts = invite.hosts.filter((host) => host !== 'preview');
        let directHosts = qrHosts;
        if (!directHosts.length) {
          const probed = await this.probeQrHost(invite.sid);
          if (probed) directHosts = [probed];
        }
        if (directHosts.length) {
          channel = await this.joinDirect(invite, directHosts);
          joined = channel !== null;
        }
      }

      if (!channel) {
        const deadline = Math.min(invite.exp - 500, Date.now() + BROKER_TOTAL_MS);
        let relayError = '';
        const stillConnecting = () =>
          this.role === 'guest' && ['connecting', 'awaiting-host'].includes(this.state.phase);
        while (!channel && Date.now() < deadline && stillConnecting()) {
          const budget = Math.min(BROKER_JOIN_TIMEOUT_MS, deadline - Date.now());
          if (budget < 1000) break;
          const result = await this.raceBrokerJoins(invite, budget, stillConnecting);
          if (result.channel) {
            channel = result.channel;
            joined = true;
            break;
          }
          if (result.error) relayError = result.error;
          if (Date.now() < deadline && stillConnecting()) await sleep(500);
        }
        if (!channel) {
          const detail = relayError ? ` Relay error: ${relayError}` : '';
          throw new SyncRpcError(
            `Could not reach the other device. Keep Vault Trade open on both devices, check that both have internet, then start a new QR invite.${detail}`,
          );
        }
      }
      if (this.role !== 'guest' || !['connecting', 'awaiting-host'].includes(this.state.phase)) {
        if (channel instanceof MqttGuestChannel) channel.close();
        return;
      }
      this.guestChannel = channel;
      if (!joined) {
        await channel.call('t', 'join', {
          device: this.device,
          pub: this.keyPair.publicKey,
          exp: invite.exp,
        });
      }
      if (this.guestChannel !== channel) return;

      if (this.state.phase === 'connecting') {
        this.dispatch({
          type: 'awaiting-host',
          peer: this.state.peer ?? { deviceId: 'host', deviceName: 'the host device', platform: '' },
        });
      }
      let failures = 0;
      for (;;) {
        if (this.state.role !== 'guest' || !['awaiting-host', 'connecting'].includes(this.state.phase)) {
          return;
        }
        if (Date.now() >= invite.exp) {
          this.dispatch({ type: 'expired', message: 'This invite has expired. Ask the other device for a new QR.' });
          this.teardown();
          return;
        }
        let reply: Record<string, unknown>;
        try {
          reply = await channel.call('t', 'join-status', {});
          failures = 0;
        } catch (error) {
          failures += 1;
          if (failures >= 4) throw error;
          await sleep(400);
          continue;
        }
        const status = reply.status;
        if (status === 'pending') {
          await sleep(350);
          continue;
        }
        if (status === 'rejected') {
          this.dispatch({ type: 'cancelled', message: 'The other device rejected the sync request.' });
          this.teardown();
          return;
        }
        if (status === 'cancelled') {
          this.dispatch({ type: 'cancelled', message: 'The other device stopped the invite.' });
          this.teardown();
          return;
        }
        if (status === 'expired') {
          this.dispatch({ type: 'expired', message: 'This invite has expired. Ask the other device for a new QR.' });
          this.teardown();
          return;
        }
        if (status === 'confirmed') {
          await this.acceptConfirm(reply.confirm, invite, channel);
          return;
        }
        throw new Error('The host sent an unexpected reply.');
      }
    } catch (error) {
      this.fail(new Error(describeSyncError(error)));
    }
  }

  /**
   * Tries every built-in relay at once and resolves with the first channel
   * that receives a reply to the join. Losing channels are closed at once.
   */
  private raceBrokerJoins(
    invite: PairInvite,
    budgetMs: number,
    stillConnecting: () => boolean,
  ): Promise<{ channel: MqttGuestChannel | null; error: string }> {
    const keyPair = this.keyPair;
    const tokenCipher = this.tokenCipher;
    if (!keyPair || !tokenCipher) {
      return Promise.resolve({ channel: null, error: 'The sync key is missing.' });
    }
    return new Promise((resolve) => {
      const active = new Set<MqttGuestChannel>();
      const failures: string[] = [];
      let pending = MQTT_BROKERS.length;
      let settled = false;
      let timer: NodeJS.Timeout | null = null;
      const finish = (channel: MqttGuestChannel | null, error: string) => {
        if (settled) return;
        settled = true;
        if (timer) clearTimeout(timer);
        for (const candidate of active) {
          if (candidate === channel) continue;
          try {
            candidate.close();
          } catch {
            /* Already closed. */
          }
        }
        active.clear();
        resolve({ channel, error });
      };
      timer = setTimeout(() => finish(null, summarizeRelayFailures(failures)), budgetMs + 250);
      for (const broker of MQTT_BROKERS) {
        void (async () => {
          const started = Date.now();
          let candidate: MqttGuestChannel | null = null;
          try {
            candidate = await MqttGuestChannel.connect(broker, invite.sid, tokenCipher, () => this.sessionCipher);
            if (settled) {
              candidate.close();
              return;
            }
            active.add(candidate);
            const left = Math.max(500, budgetMs - (Date.now() - started));
            await withTimeout(
              candidate.call(
                't',
                'join',
                { device: this.device, pub: keyPair.publicKey, exp: invite.exp },
                { resendMs: BROKER_RESEND_MS },
              ),
              left,
              'The relay did not answer in time.',
            );
            if (settled) {
              candidate.close();
              return;
            }
            if (!stillConnecting()) {
              candidate.close();
              finish(null, 'The sync was cancelled.');
              return;
            }
            active.delete(candidate);
            finish(candidate, '');
          } catch (error) {
            if (candidate) {
              try {
                candidate.close();
              } catch {
                /* Already closed. */
              }
              active.delete(candidate);
            }
            if (settled) return;
            failures.push(messageOf(error));
            pending -= 1;
            if (pending <= 0) finish(null, summarizeRelayFailures(failures));
          }
        })();
      }
    });
  }

  /** Tries every direct LAN address in parallel with a short timeout. */
  private joinDirect(invite: PairInvite, directHosts: string[]): Promise<SyncChannel | null> {
    const keyPair = this.keyPair;
    const tokenCipher = this.tokenCipher;
    if (!keyPair || !tokenCipher) return Promise.resolve(null);
    return new Promise<SyncChannel | null>((resolve) => {
      let pending = directHosts.length;
      let settled = false;
      const finish = (channel: SyncChannel | null) => {
        if (settled) return;
        settled = true;
        resolve(channel);
      };
      for (const host of directHosts) {
        const candidate = new HttpSyncChannel(
          this,
          `http://${formatHost(host)}`,
          invite.sid,
          tokenCipher,
          () => this.sessionCipher,
        );
        const attempt = candidate.call('t', 'join', {
          device: this.device,
          pub: keyPair.publicKey,
          exp: invite.exp,
        });
        const timer = setTimeout(() => {
          if (settled) return;
          pending -= 1;
          if (pending <= 0) finish(null);
        }, DIRECT_JOIN_TIMEOUT_MS);
        attempt.then(
          () => {
            clearTimeout(timer);
            finish(candidate);
          },
          () => {
            clearTimeout(timer);
            if (settled) return;
            pending -= 1;
            if (pending <= 0) finish(null);
          },
        );
      }
    });
  }

  private async acceptConfirm(rawConfirm: unknown, invite: PairInvite, channel: SyncChannel): Promise<void> {
    if (!this.keyPair) throw new Error('The sync key is missing.');
    if (Date.now() >= invite.exp) {
      this.dispatch({ type: 'expired', message: 'This invite has expired. Ask the other device for a new QR.' });
      this.teardown();
      return;
    }
    const confirm = asRecord(rawConfirm);
    const hostDevice = sanitizeDevice(confirm.device);
    if (!hostDevice || hostDevice.id === this.device.id) throw new Error('The host sent invalid device details.');
    if (!isPublicKey(confirm.pub)) throw new Error('The host sent an invalid key.');
    if (confirm.exp !== invite.exp) throw new Error('The invite expiry does not match.');
    if ((await keyFingerprint(confirm.pub)) !== invite.fp) {
      throw new Error('The invite key does not match the QR code.');
    }
    const transcript = buildTranscript(
      invite.sid,
      this.device,
      hostDevice,
      this.keyPair.publicKey,
      confirm.pub,
      invite.exp,
    );
    if (!(await verifyTokenProof(invite.token, transcript, confirm.proof))) {
      throw new Error('The host could not prove it holds the invite token.');
    }
    const shared = await deriveSharedBits(this.keyPair.privateKey, confirm.pub);
    const key = await deriveSessionKey(shared, invite.sid, transcript);
    this.sessionCipher = new EnvelopeCipher(invite.sid, key);
    this.pairing = {
      token: invite.token,
      transcript,
      peer: {
        device: hostDevice,
        address: '',
        port: 0,
        sessionId: invite.sid,
        token: '',
        pub: confirm.pub,
      },
      exp: invite.exp,
    };
    const code = await safetyCode(transcript);
    const peer = this.summaryOf(hostDevice);
    const syncSettings = confirm.syncSettings === true;
    this.dispatch({ type: 'transfer-start', peer, safetyCode: code });
    this.kickWatchdog();
    // In QR mode the host owns the settings; the guest receives them.
    await this.runInitiatorFlow(channel, hostDevice.name, syncSettings, 'pull');
  }

  private async runInitiatorFlow(
    channel: SyncChannel,
    peerName: string,
    syncSettings: boolean,
    settingsMode: 'push' | 'pull',
  ): Promise<void> {
    if (!this.pairing) return;
    try {
      const pairing = this.pairing;
      const summary = await runInitiator({
        device: this.device,
        syncSettings,
        settingsMode,
        channel,
        token: pairing.token,
        transcript: pairing.transcript,
        peerName,
        buildLocal: () => this.buildLocal(syncSettings),
        applyIncoming: async (input: SyncApplyInput) => {
          const result = await this.applyIncomingData(
            new Map(Object.entries(input.docs) as Array<[SyncDocName, Uint8Array]>),
            input.media,
            input.remoteManifest,
            input.choices,
          );
          this.lastVaultUpdate = result.vault;
          return result.applied;
        },
        onProgress: (progress: SyncProgress) => {
          this.kickWatchdog();
          this.dispatch({ type: 'transfer-progress', progress });
        },
      });
      const vault = this.lastVaultUpdate ?? undefined;
      this.dispatch({ type: 'transfer-done', result: summary, ...(vault ? { vault } : {}) });
      this.teardown();
    } catch (error) {
      // Tell the other side to stop so it does not wait for a watchdog.
      try {
        await Promise.race([channel.call('s', 'abort', {}).catch(() => undefined), sleep(500)]);
      } catch {
        /* Already closed. */
      }
      this.fail(new Error(messageOf(error)));
    }
  }

  /* ── Relay transport ─────────────────────────────────────────────────── */

  private async relaySend(
    relayUrl: string,
    sid: string,
    auth: string,
    role: 'host' | 'guest',
    envelope: unknown,
  ): Promise<void> {
    await httpJson(
      'POST',
      `${relayUrl}/relay/send`,
      { sid, role, auth, envelope },
      RELAY_TIMEOUT_MS,
    );
  }

  private async relayPoll(
    relayUrl: string,
    sid: string,
    auth: string,
    role: 'host' | 'guest',
    after: number,
  ): Promise<{ messages: Array<{ envelope: unknown }>; next: number }> {
    const url = `${relayUrl}/relay/poll?sid=${encodeURIComponent(sid)}&role=${role}&auth=${encodeURIComponent(auth)}&after=${after}&wait=10000`;
    const raw = asRecord(await httpJson('GET', url, undefined, RELAY_TIMEOUT_MS + 5000));
    const messages = Array.isArray(raw.messages)
      ? raw.messages.map((entry) => ({ envelope: asRecord(entry).envelope }))
      : [];
    return { messages, next: typeof raw.next === 'number' && Number.isInteger(raw.next) ? raw.next : after };
  }

  async relaySendForGuest(
    relayUrl: string,
    sid: string,
    auth: string,
    role: 'host' | 'guest',
    envelope: unknown,
  ): Promise<void> {
    return this.relaySend(relayUrl, sid, auth, role, envelope);
  }

  async relayPollForGuest(
    relayUrl: string,
    sid: string,
    auth: string,
    role: 'host' | 'guest',
    after: number,
  ): Promise<{ messages: Array<{ envelope: unknown }>; next: number }> {
    return this.relayPoll(relayUrl, sid, auth, role, after);
  }

  private async relayHostLoop(relayUrl: string, sid: string, auth: string): Promise<void> {
    let after = 0;
    while (this.relayActive) {
      let poll: { messages: Array<{ envelope: unknown }>; next: number };
      try {
        poll = await this.relayPoll(relayUrl, sid, auth, 'host', after);
      } catch {
        if (!this.relayActive) return;
        await sleep(600);
        continue;
      }
      after = poll.next;
      for (const message of poll.messages) {
        if (!this.relayActive) return;
        try {
          const handled = await this.handleEnvelope(message.envelope);
          await this.relaySend(relayUrl, sid, auth, 'host', handled.envelope);
        } catch {
          /* Malformed or replayed envelope: ignore it and keep the session. */
        }
      }
    }
  }

  private async extendRelay(): Promise<void> {
    if (!this.relayActive || !this.relayUrl || !this.relayAuth || !this.sid) return;
    try {
      await httpJson(
        'POST',
        `${this.relayUrl}/relay/extend`,
        { sid: this.sid, auth: this.relayAuth, exp: Date.now() + 600_000 },
        RELAY_TIMEOUT_MS,
      );
    } catch {
      /* Direct LAN scans do not need the relay; the local hold rule still applies. */
    }
  }

  /* ── Cancel / stop ───────────────────────────────────────────────────── */

  async cancel(): Promise<void> {
    const phase = this.state.phase;
    if (phase === 'idle' || phase === 'done' || phase === 'expired' || phase === 'error' || phase === 'cancelled') {
      this.teardown();
      if (phase === 'idle') this.dispatch({ type: 'reset' });
      return;
    }
    if (this.mode === 'lan' && this.sessionCipher && this.pairing) {
      // Best effort: tell the responder to drop staged files.
      const cipher = this.sessionCipher;
      const peer = this.peerCreds;
      const sid = this.sessionSid;
      if (peer && this.state.role === 'peer' && this.device.id < peer.device.id) {
        void (async () => {
          try {
            const envelope = await cipher.seal('s', { type: 'abort' });
            await this.postDirect(`http://${formatHost(peer.address)}:${peer.port}/v1/msg`, {
              sid,
              envelope,
            });
          } catch {
            /* The other side may already be gone. */
          }
        })();
      }
    }
    if (this.mode === 'qr' && this.role === 'host' && this.guestJoined && this.tokenCipher && !this.state.isTransferring) {
      this.guestStatus = 'cancelled';
      this.dispatch({ type: 'cancelled' });
      this.clearTimers();
      if (this.server) {
        this.pendingTeardown = setTimeout(() => this.teardown(), 900);
      } else {
        this.teardown();
      }
      return;
    }
    if (this.mode === 'qr' && this.role === 'guest' && this.guestChannel) {
      const channel = this.guestChannel;
      const cipher = this.tokenCipher;
      const session = this.sessionCipher;
      void (async () => {
        try {
          if (session && this.state.isTransferring) {
            await channel.call('s', 'abort', {});
          } else if (cipher) {
            await channel.call('t', 'cancel', {});
          }
        } catch {
          /* The host already closed the invite. */
        }
      })();
    }
    this.dispatch({ type: 'cancelled' });
    this.teardown();
  }
}

