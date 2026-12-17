/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
/* Browser preview sync. Tabs of the same browser profile find each other over
   BroadcastChannel and run the exact same state machine, crypto, manifest
   diff and merge code as the desktop app. Real LAN discovery, the QR host
   HTTP server and the relay only exist in Electron. */
import { base64ToBytes, bytesToBase64 } from '../../shared/base64';
import {
  buildManifest,
  buildPairUri,
  buildSyncSnapshot,
  buildTranscript,
  isSafeSyncMediaName,
  keyFingerprint,
  mergeSyncVault,
  parsePairUri,
  sanitizeDevice,
  validatePairInvite,
  SYNC_LIMITS,
  type PairInvite,
  type SyncDevice,
  type SyncDocName,
  type SyncManifest,
  type SyncResultSummary,
  type SyncSnapshot,
  type SyncVaultData,
} from '../../shared/sync';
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
} from '../../shared/syncCrypto';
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
} from '../../shared/syncProtocol';
import {
  initialSyncState,
  reduceSync,
  type SyncEvent,
  type SyncPeer,
  type SyncPeerSummary,
  type SyncProgress,
  type SyncState,
  type SyncVaultUpdate,
} from '../../shared/syncState';
import { mimeForMediaName } from '../../shared/vaultTransfer';

const CHANNEL_NAME = 'vt-sync-preview-v1';
const BEACON_INTERVAL_MS = 1000;
const PEER_TTL_MS = 5000;
const TICK_INTERVAL_MS = 250;
const WATCHDOG_MS = 60_000;
const DATA_URL_RE = /^data:image\/(png|jpeg|webp);base64,([A-Za-z0-9+/=]+)$/;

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

interface PendingCall {
  resolve: (envelope: unknown) => void;
  reject: (error: Error) => void;
  timer: number;
}

interface PreviewMediaEntry {
  name: string;
  bytes: Uint8Array;
  dataUrl: string;
}

export interface PreviewSyncOptions {
  getVault: () => SyncVaultData;
  /** Writes the merged vault to storage; returns false when storage is full. */
  commitVault: (vault: SyncVaultData) => boolean;
}

function sleep(ms: number): Promise<void> {
  return new Promise((resolve) => window.setTimeout(resolve, ms));
}

function messageOf(error: unknown): string {
  return error instanceof Error ? error.message : String(error);
}

function safeError(error: unknown): string {
  return error instanceof SyncRpcError ? error.message : 'The sync could not continue.';
}

function asRecord(value: unknown): Record<string, unknown> {
  if (!value || typeof value !== 'object' || Array.isArray(value)) {
    throw new SyncRpcError('The other device sent an invalid reply.');
  }
  return value as Record<string, unknown>;
}

class PreviewChannel implements SyncChannel {
  constructor(
    private readonly service: PreviewSyncService,
    private readonly sid: string,
    private readonly to: string,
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
    const replyEnvelope = await this.service.sendEnvelope(this.sid, this.to, envelope);
    const opened = await cipher.open<Record<string, unknown>>(replyEnvelope, kind);
    const record = asRecord(opened);
    if (record.ok === false) throw new SyncRpcError(String(record.error ?? 'The other device refused the request.'));
    return record;
  }
}

export class PreviewSyncService {
  private readonly device: SyncDevice;
  private state: SyncState;
  private readonly listeners = new Set<(state: SyncState) => void>();
  private channel: BroadcastChannel | null = null;

  private sid = '';
  private sessionSid = '';
  private token = '';
  private mode: 'lan' | 'qr' | null = null;
  private role: 'peer' | 'host' | 'guest' | null = null;
  private keyPair: SyncKeyPair | null = null;
  private expiresAt: number | null = null;
  private beaconTimer: number | null = null;
  private tickTimer: number | null = null;
  private pruneTimer: number | null = null;
  private watchdog: number | null = null;
  private finalizeTimer: number | null = null;
  private pendingTeardown: number | null = null;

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

  private guestStatus: 'pending' | 'confirmed' | 'rejected' | 'cancelled' = 'pending';
  private guestJoined = false;
  private guestConfirm: Record<string, unknown> | null = null;

  private pendingCalls = new Map<string, PendingCall>();
  private pendingSelects = new Map<string, PendingCall>();

  constructor(private readonly options: PreviewSyncOptions) {
    this.device = {
      id: randomId(),
      name: `Preview tab ${randomToken(2).slice(0, 4).toUpperCase()}`,
      platform: 'Web preview',
    };
    this.state = initialSyncState(this.device, true);
  }

  getState(): SyncState {
    return this.state;
  }

  onState(listener: (state: SyncState) => void): () => void {
    this.listeners.add(listener);
    return () => this.listeners.delete(listener);
  }

  private dispatch(event: SyncEvent): void {
    this.state = reduceSync(this.state, event, Date.now());
    for (const listener of this.listeners) listener(this.state);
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

  private summaryOf(device: SyncDevice): SyncPeerSummary {
    return { deviceId: device.id, deviceName: device.name, platform: device.platform };
  }

  /* ── Channel helpers ─────────────────────────────────────────────────── */

  private ensureChannel(): void {
    if (this.channel) return;
    if (typeof BroadcastChannel === 'undefined') {
      throw new Error('This browser cannot sync preview tabs (BroadcastChannel is missing).');
    }
    const channel = new BroadcastChannel(CHANNEL_NAME);
    channel.onmessage = (event: MessageEvent) => {
      void this.onChannelMessage(event.data);
    };
    this.channel = channel;
  }

  private post(message: Record<string, unknown>): void {
    try {
      this.channel?.postMessage(message);
    } catch {
      /* A closed channel means the session already ended. */
    }
  }

  private clearTimer(timer: number | null): void {
    if (timer === null) return;
    window.clearTimeout(timer);
    window.clearInterval(timer);
  }

  private teardown(): void {
    for (const timer of [
      this.beaconTimer,
      this.tickTimer,
      this.pruneTimer,
      this.watchdog,
      this.finalizeTimer,
      this.pendingTeardown,
    ]) {
      this.clearTimer(timer);
    }
    this.beaconTimer = null;
    this.tickTimer = null;
    this.pruneTimer = null;
    this.watchdog = null;
    this.finalizeTimer = null;
    this.pendingTeardown = null;
    for (const pending of [...this.pendingCalls.values(), ...this.pendingSelects.values()]) {
      window.clearTimeout(pending.timer);
      pending.reject(new Error('Sync stopped.'));
    }
    this.pendingCalls.clear();
    this.pendingSelects.clear();
    const channel = this.channel;
    this.channel = null;
    if (channel) {
      try {
        channel.close();
      } catch {
        /* Already closed. */
      }
    }
    this.responder?.reset();
    this.responder = null;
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
    this.guestStatus = 'pending';
    this.guestJoined = false;
    this.guestConfirm = null;
    this.responderCommit = null;
    this.lastVaultUpdate = null;
  }

  reset(): void {
    this.teardown();
    this.dispatch({ type: 'reset' });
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
    if (this.watchdog !== null) window.clearTimeout(this.watchdog);
    this.watchdog = window.setTimeout(() => {
      if (this.state.phase === 'transferring') {
        this.fail(new SyncRpcError('The other tab stopped answering. The sync was cancelled.'));
      }
    }, WATCHDOG_MS);
  }

  sendEnvelope(sid: string, to: string, envelope: unknown): Promise<unknown> {
    return new Promise((resolve, reject) => {
      const reqId = randomToken(12);
      const timer = window.setTimeout(() => {
        this.pendingCalls.delete(reqId);
        reject(new Error('The other device did not answer in time.'));
      }, 20_000);
      this.pendingCalls.set(reqId, { resolve, reject, timer });
      this.post({ kind: 'msg', from: this.device.id, to, sid, reqId, envelope });
    });
  }

  private requestSelect(to: string, body: Record<string, unknown>): Promise<Record<string, unknown>> {
    return new Promise((resolve, reject) => {
      const reqId = randomToken(12);
      const timer = window.setTimeout(() => {
        this.pendingSelects.delete(reqId);
        reject(new Error('The other tab did not answer in time.'));
      }, 6000);
      this.pendingSelects.set(reqId, {
        resolve: (value) => resolve(asRecord(value)),
        reject,
        timer,
      });
      this.post({ kind: 'select', from: this.device.id, to, reqId, body });
    });
  }

  /* ── Channel messages ────────────────────────────────────────────────── */

  private async onChannelMessage(raw: unknown): Promise<void> {
    if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return;
    const msg = raw as Record<string, unknown>;
    const kind = msg.kind;
    if (kind === 'beacon') {
      this.onBeacon(msg);
      return;
    }
    if (kind === 'select') {
      if (msg.to !== this.device.id) return;
      const reqId = msg.reqId;
      if (typeof reqId !== 'string') return;
      try {
        const response = await this.handleSelectBody(msg.body);
        this.post({ kind: 'select-res', from: this.device.id, to: msg.from, reqId, ok: true, body: response });
      } catch (error) {
        this.post({ kind: 'select-res', from: this.device.id, to: msg.from, reqId, ok: false, error: safeError(error) });
      }
      return;
    }
    if (kind === 'select-res') {
      if (msg.to !== this.device.id || typeof msg.reqId !== 'string') return;
      const pending = this.pendingSelects.get(msg.reqId);
      if (!pending) return;
      this.pendingSelects.delete(msg.reqId);
      window.clearTimeout(pending.timer);
      if (msg.ok === true) pending.resolve(msg.body);
      else pending.reject(new Error(typeof msg.error === 'string' ? msg.error : 'The other tab refused the pairing.'));
      return;
    }
    if (kind === 'msg') {
      if (msg.sid !== this.sessionSid || !this.sessionSid) return;
      if (typeof msg.to === 'string' && msg.to && msg.to !== this.device.id) return;
      if (typeof msg.reqId !== 'string' || typeof msg.from !== 'string') return;
      if (!this.sessionCipher && !this.tokenCipher) return;
      try {
        const handled = await this.handleEnvelope(msg.envelope);
        this.post({ kind: 'msg-res', from: this.device.id, to: msg.from, sid: msg.sid, reqId: msg.reqId, envelope: handled.envelope });
      } catch (error) {
        this.post({ kind: 'msg-res', from: this.device.id, to: msg.from, sid: msg.sid, reqId: msg.reqId, ok: false, error: safeError(error) });
      }
      return;
    }
    if (kind === 'msg-res') {
      if (msg.to !== this.device.id || typeof msg.reqId !== 'string') return;
      const pending = this.pendingCalls.get(msg.reqId);
      if (!pending) return;
      this.pendingCalls.delete(msg.reqId);
      window.clearTimeout(pending.timer);
      if (msg.ok === false) pending.reject(new Error(typeof msg.error === 'string' ? msg.error : 'The other tab refused the request.'));
      else pending.resolve(msg.envelope);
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

  /* ── Vault snapshot / apply ──────────────────────────────────────────── */

  private async collectMedia(vault: SyncVaultData): Promise<Map<string, PreviewMediaEntry | null>> {
    const urls = new Set<string>();
    for (const trade of vault.journal.trades) for (const url of trade.screenshots ?? []) urls.add(url);
    for (const strategy of vault.strategies) for (const shot of strategy.screenshots) if (shot.url) urls.add(shot.url);
    for (const item of vault.watchlist) for (const url of item.screenshots) urls.add(url);
    const map = new Map<string, PreviewMediaEntry | null>();
    for (const url of urls) {
      const match = DATA_URL_RE.exec(url);
      if (!match) {
        map.set(url, null);
        continue;
      }
      const bytes = base64ToBytes(match[2]);
      if (!bytes || !bytes.length || bytes.length > SYNC_LIMITS.mediaFile) {
        map.set(url, null);
        continue;
      }
      const ext = match[1] === 'jpeg' ? 'jpg' : match[1];
      const digest = await sha256Hex(bytes);
      map.set(url, { name: `shot-${digest.slice(0, 12)}.${ext}`, bytes, dataUrl: url });
    }
    return map;
  }

  private async buildLocal(syncSettings: boolean): Promise<{ snapshot: SyncSnapshot; manifest: SyncManifest }> {
    const vault = this.options.getVault();
    const media = await this.collectMedia(vault);
    const snapshot = await buildSyncSnapshot({
      journal: vault.journal,
      strategies: vault.strategies,
      watchlist: vault.watchlist,
      settings: vault.settings,
      resolveMedia: (url) => {
        const entry = media.get(url);
        return entry ? { name: entry.name, bytes: entry.bytes } : null;
      },
    });
    const manifest = await buildManifest(snapshot, this.device, { syncSettings });
    return { snapshot, manifest };
  }

  private async applyIncomingData(
    docs: Map<SyncDocName, Uint8Array>,
    media: Map<string, Uint8Array>,
    remoteManifest: SyncManifest,
  ): Promise<{ applied: SyncApplied; vault: SyncVaultUpdate }> {
    const docsObject: Partial<Record<SyncDocName, Uint8Array>> = {};
    for (const [name, bytes] of docs) docsObject[name] = bytes;
    const built = buildSyncIncoming(docsObject);
    if (!built.ok) throw new SyncRpcError(built.error);
    const incomingUrls = new Map<string, string>();
    for (const [name, bytes] of media) {
      if (!isSafeSyncMediaName(name)) throw new SyncRpcError('The other device sent an unsafe screenshot name.');
      incomingUrls.set(name, `data:${mimeForMediaName(name)};base64,${bytesToBase64(bytes)}`);
    }
    const local = this.options.getVault();
    const localMedia = await this.collectMedia(local);
    const localByName = new Map<string, string>();
    for (const entry of localMedia.values()) {
      if (entry) localByName.set(entry.name, entry.dataUrl);
    }
    const merged = mergeSyncVault(
      { journal: local.journal, strategies: local.strategies, watchlist: local.watchlist, settings: local.settings },
      built.incoming,
      {
        localDeviceId: this.device.id,
        remoteDeviceId: remoteManifest.device.id,
        localUpdatedAt: local.journal.updatedAt,
        remoteUpdatedAt: built.remoteUpdatedAt,
        mediaUrl: (name) => incomingUrls.get(name) ?? localByName.get(name) ?? null,
      },
    );
    const next: SyncVaultData = {
      journal: merged.vault.journal,
      strategies: merged.vault.strategies,
      watchlist: merged.vault.watchlist,
      settings: merged.vault.settings,
    };
    if (!this.options.commitVault(next)) {
      throw new SyncRpcError(
        'This sync is too large for browser preview storage (localStorage limit). Nothing was changed.',
      );
    }
    return {
      applied: {
        trades: merged.addedTrades + merged.updatedTrades,
        strategies: merged.addedStrategies,
        watchlist: merged.addedWatchlist,
        screenshots: media.size,
        settingsApplied: Boolean(built.incoming.settings),
      },
      vault: next,
    };
  }

  /* ── Mode 1: preview LAN over BroadcastChannel ───────────────────────── */

  async startLan(syncSettings: boolean): Promise<void> {
    this.teardown();
    this.dispatch({ type: 'reset' });
    try {
      this.mode = 'lan';
      this.role = 'peer';
      this.ensureChannel();
      this.sid = randomId();
      this.sessionSid = this.sid;
      this.token = randomToken(32);
      this.keyPair = await generateKeyPair();
      this.dispatch({ type: 'lan-start', sessionId: this.sid, syncSettings });
      this.sendBeacon();
      this.beaconTimer = window.setInterval(() => this.sendBeacon(), BEACON_INTERVAL_MS);
      this.pruneTimer = window.setInterval(() => this.prunePeers(), 2000);
    } catch (error) {
      this.fail(new Error(`Could not start sync: ${messageOf(error)}`));
    }
  }

  private sendBeacon(): void {
    if (!this.sid || this.state.mode !== 'lan') return;
    this.post({
      kind: 'beacon',
      from: this.device.id,
      device: this.device,
      sessionId: this.sid,
      ts: Date.now(),
    });
  }

  private onBeacon(message: Record<string, unknown>): void {
    if (this.state.mode !== 'lan') return;
    if (!['discovering', 'waiting-peer', 'peer-wants'].includes(this.state.phase)) return;
    if (typeof message.from !== 'string' || !message.device || typeof message.device !== 'object') return;
    const device = sanitizeDevice(message.device);
    if (!device || device.id !== message.from || device.id === this.device.id) return;
    if (!isBase64Url(message.sessionId, 16, 64)) return;
    const ts = message.ts;
    if (typeof ts !== 'number' || Math.abs(Date.now() - ts) > 30_000) return;
    if (!this.peers.has(device.id) && this.peers.size >= SYNC_LIMITS.maxPeers) return;
    this.peers.set(device.id, {
      deviceId: device.id,
      deviceName: device.name,
      platform: device.platform,
      address: 'preview',
      port: 0,
      sessionId: message.sessionId,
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

  private async handleSelectBody(body: unknown): Promise<Record<string, unknown>> {
    if (this.mode !== 'lan' || !this.sid || !this.keyPair) throw new SyncRpcError('This tab is not in sync mode.');
    if (this.state.phase === 'transferring' || this.state.phase === 'done' || this.state.phase === 'error') {
      throw new SyncRpcError('This tab is busy syncing.');
    }
    const record = asRecord(body);
    if (record.targetSid !== this.sid) throw new SyncRpcError('This pairing request is for another session.');
    if (!isBase64Url(record.sid, 16, 64) || !isBase64Url(record.token, 32, 128)) {
      throw new SyncRpcError('Invalid pairing request.');
    }
    if (!isPublicKey(record.pub)) throw new SyncRpcError('Invalid pairing key.');
    const device = sanitizeDevice(record.device);
    if (!device || device.id === this.device.id) throw new SyncRpcError('Invalid pairing device.');
    const creds: PeerCreds = {
      device,
      address: 'preview',
      port: 0,
      sessionId: record.sid,
      token: record.token,
      pub: record.pub,
    };
    this.peers.set(device.id, {
      deviceId: device.id,
      deviceName: device.name,
      platform: device.platform,
      address: 'preview',
      port: 0,
      sessionId: record.sid,
      lastSeen: Date.now(),
      selected: this.selectedId === device.id,
      wantsSync: true,
    });
    const weSelected = this.selectedId === device.id;
    if (weSelected) {
      this.peerSelectedUs = true;
      this.peerCreds = creds;
      window.setTimeout(() => void this.beginMutual(), 100);
    } else {
      this.incomingWants.add(device.id);
      this.dispatch({ type: 'peers', peers: this.peerList() });
      if (this.state.phase === 'discovering' || this.state.phase === 'peer-wants') {
        this.dispatch({ type: 'peer-wants', peer: this.summaryOf(device) });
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
    if (!peer || !this.keyPair || !this.sid) throw new Error('That tab is no longer available.');
    try {
      this.selectedId = deviceId;
      const reply = await this.requestSelect(peer.deviceId, {
        sid: this.sid,
        targetSid: peer.sessionId,
        device: this.device,
        token: this.token,
        pub: this.keyPair.publicKey,
      });
      if (!isBase64Url(reply.sid, 16, 64) || !isBase64Url(reply.token, 32, 128)) {
        throw new Error('The other tab sent an invalid pairing reply.');
      }
      if (!isPublicKey(reply.pub)) throw new Error('The other tab sent an invalid pairing key.');
      const device = sanitizeDevice(reply.device);
      if (!device) throw new Error('The other tab sent invalid device details.');
      this.peerCreds = {
        device,
        address: 'preview',
        port: 0,
        sessionId: reply.sid,
        token: reply.token,
        pub: reply.pub,
      };
      this.selectedId = deviceId;
      this.dispatch({ type: 'select-sent', peer: this.summaryOf(device) });
      this.dispatch({ type: 'peers', peers: this.peerList() });
      if (reply.selected === true) {
        this.peerSelectedUs = true;
        window.setTimeout(() => void this.beginMutual(), 80);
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
      if (!initiator) this.responder = this.createResponder(combinedToken, transcript);
      this.dispatch({ type: 'mutual', peer: this.summaryOf(creds.device), safetyCode: code });
      this.dispatch({ type: 'peers', peers: this.peerList() });
      this.kickWatchdog();
      if (initiator) {
        const syncSettings = this.state.syncSettings;
        window.setTimeout(() => {
          if (!this.pairing || !this.sessionCipher) return;
          void this.runInitiatorFlow(
            new PreviewChannel(this, sessionSid, creds.device.id, null, () => this.sessionCipher),
            creds.device.name,
            syncSettings,
            'push',
          );
        }, 250);
      }
    } catch (error) {
      this.fail(new Error(`Pairing failed: ${messageOf(error)}`));
    }
  }

  private createResponder(token: string, transcript: string): SyncResponder {
    return new SyncResponder({
      device: this.device,
      token,
      transcript,
      buildLocal: (syncSettings) => this.buildLocal(syncSettings),
      stageDoc: async () => {
        /* SyncResponder already validated the schema; bytes stay in its staged map. */
      },
      stageMedia: async (name) => {
        if (!isSafeSyncMediaName(name)) throw new SyncRpcError('The other device sent an unsafe screenshot name.');
      },
      commit: async (input) => {
        try {
          const result = await this.applyIncomingData(input.docs, input.media, input.remoteManifest);
          this.responderCommit = { applied: result.applied, vault: result.vault };
          this.lastVaultUpdate = result.vault;
          if (this.finalizeTimer !== null) window.clearTimeout(this.finalizeTimer);
          this.finalizeTimer = window.setTimeout(() => {
            if (this.state.phase === 'transferring') this.finishResponder(null);
          }, 15_000);
          return { received: result.applied };
        } catch (error) {
          // The error reply still goes out; fail this side just after so the UI
          // does not sit on a transfer that can never finish.
          const message = messageOf(error);
          if (this.pendingTeardown !== null) window.clearTimeout(this.pendingTeardown);
          this.pendingTeardown = window.setTimeout(() => {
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
      onFinalize: (sent) => this.finishResponder(sent),
      onAbort: () => {
        if (this.state.phase === 'transferring') {
          this.dispatch({ type: 'cancelled', message: 'The other tab stopped the sync.' });
        }
        this.teardown();
      },
    });
  }

  private finishResponder(sent: { trades: number; strategies: number; watchlist: number; screenshots: number } | null): void {
    if (this.finalizeTimer !== null) {
      window.clearTimeout(this.finalizeTimer);
      this.finalizeTimer = null;
    }
    const commit = this.responderCommit;
    const peerName = this.state.peer?.deviceName ?? 'the other tab';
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
    // Keep the channel open briefly so the finalize reply reaches the other tab.
    if (this.pendingTeardown !== null) window.clearTimeout(this.pendingTeardown);
    this.pendingTeardown = window.setTimeout(() => this.teardown(), 150);
  }

  /* ── Mode 2: preview QR host/guest ───────────────────────────────────── */

  async startQrHost(syncSettings: boolean): Promise<void> {
    this.teardown();
    this.dispatch({ type: 'reset' });
    try {
      this.mode = 'qr';
      this.role = 'host';
      this.ensureChannel();
      this.sid = randomId();
      this.sessionSid = this.sid;
      this.token = randomToken(32);
      this.keyPair = await generateKeyPair();
      this.expiresAt = Date.now() + SYNC_LIMITS.inviteTtlMs;
      const tokenKey = await deriveTokenKey(this.token, this.sid, 'join');
      this.tokenCipher = new EnvelopeCipher(this.sid, tokenKey);
      const fingerprint = await keyFingerprint(this.keyPair.publicKey);
      const invite: PairInvite = {
        sid: this.sid,
        token: this.token,
        exp: this.expiresAt,
        hosts: ['preview'],
        fp: fingerprint,
      };
      this.dispatch({
        type: 'qr-start',
        sessionId: this.sid,
        qrPayload: buildPairUri(invite),
        expiresAt: this.expiresAt,
        syncSettings,
      });
      this.startTick();
    } catch (error) {
      this.fail(new Error(`Could not start the QR invite: ${messageOf(error)}`));
    }
  }

  private startTick(): void {
    if (this.tickTimer !== null) window.clearInterval(this.tickTimer);
    this.tickTimer = window.setInterval(() => {
      if (this.state.mode !== 'qr') return;
      this.dispatch({ type: 'tick', now: Date.now() });
      if (this.state.phase === 'expired') this.teardown();
    }, TICK_INTERVAL_MS);
  }

  private handleJoin(payload: Record<string, unknown>): Record<string, unknown> {
    if (this.mode !== 'qr' || this.role !== 'host' || !this.expiresAt) {
      throw new SyncRpcError('No invite is waiting.');
    }
    if (this.state.phase !== 'waiting') {
      throw new SyncRpcError(
        this.guestJoined ? 'This invite was already used.' : 'This invite is no longer waiting.',
      );
    }
    if (Date.now() >= this.expiresAt) throw new SyncRpcError('This invite has expired.');
    if (payload.exp !== this.expiresAt) throw new SyncRpcError('This invite does not belong to this session.');
    const device = sanitizeDevice(payload.device);
    if (!device || device.id === this.device.id) throw new SyncRpcError('Invalid device details.');
    if (!isPublicKey(payload.pub)) throw new SyncRpcError('Invalid pairing key.');
    this.guestJoined = true;
    this.guestStatus = 'pending';
    this.peerCreds = {
      device,
      address: 'preview',
      port: 0,
      sessionId: this.sid,
      token: '',
      pub: payload.pub,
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
    if (this.state.phase === 'transferring') this.responder?.reset();
    this.dispatch({ type: 'cancelled', message: 'The other tab stopped the sync.' });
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
      if (this.tickTimer !== null) {
        window.clearInterval(this.tickTimer);
        this.tickTimer = null;
      }
      this.pendingTeardown = window.setTimeout(() => this.teardown(), 1500);
      return;
    }
    if (Date.now() >= this.expiresAt) {
      this.dispatch({ type: 'expired' });
      this.teardown();
      return;
    }
    try {
      const sid = this.sid;
      const token = this.token;
      const guest = this.peerCreds;
      const transcript = buildTranscript(
        sid,
        this.device,
        guest.device,
        this.keyPair.publicKey,
        guest.pub,
        this.expiresAt,
      );
      const shared = await deriveSharedBits(this.keyPair.privateKey, guest.pub);
      const key = await deriveSessionKey(shared, sid, transcript);
      const cipher = new EnvelopeCipher(sid, key);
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
    } catch (error) {
      this.fail(new Error(`Pairing failed: ${messageOf(error)}`));
    }
  }

  async scanQr(payload: string): Promise<void> {
    const parsed = parsePairUri(payload);
    if ('error' in parsed) throw new Error(parsed.error);
    const invite = parsed.invite;
    const expired = validatePairInvite(invite, Date.now());
    if (expired) throw new Error(expired);
    if (!invite.hosts.includes('preview')) {
      throw new Error('This QR belongs to the desktop app. Browser preview can only pair with another preview tab.');
    }
    this.teardown();
    this.dispatch({ type: 'reset' });
    try {
      this.mode = 'qr';
      this.role = 'guest';
      this.ensureChannel();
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
        peer: { deviceId: 'host', deviceName: 'the host tab', platform: '' },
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
      const channel = new PreviewChannel(
        this,
        invite.sid,
        '',
        this.tokenCipher as EnvelopeCipher,
        () => this.sessionCipher,
      );
      await channel.call('t', 'join', {
        device: this.device,
        pub: this.keyPair.publicKey,
        exp: invite.exp,
      });
      if (this.state.phase === 'connecting') {
        this.dispatch({
          type: 'awaiting-host',
          peer: this.state.peer ?? { deviceId: 'host', deviceName: 'the host tab', platform: '' },
        });
      }
      let failures = 0;
      for (;;) {
        if (this.state.role !== 'guest' || !['awaiting-host', 'connecting'].includes(this.state.phase)) {
          return;
        }
        if (Date.now() >= invite.exp) {
          this.dispatch({ type: 'expired', message: 'This invite has expired. Ask the other tab for a new QR.' });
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
          await sleep(350);
          continue;
        }
        const status = reply.status;
        if (status === 'pending') {
          await sleep(350);
          continue;
        }
        if (status === 'rejected') {
          this.dispatch({ type: 'cancelled', message: 'The other tab rejected the sync request.' });
          this.teardown();
          return;
        }
        if (status === 'cancelled') {
          this.dispatch({ type: 'cancelled', message: 'The other tab stopped the invite.' });
          this.teardown();
          return;
        }
        if (status === 'expired') {
          this.dispatch({ type: 'expired', message: 'This invite has expired. Ask the other tab for a new QR.' });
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
      this.fail(new Error(messageOf(error)));
    }
  }

  private async acceptConfirm(rawConfirm: unknown, invite: PairInvite, channel: SyncChannel): Promise<void> {
    if (!this.keyPair) throw new Error('The sync key is missing.');
    if (Date.now() >= invite.exp) {
      this.dispatch({ type: 'expired', message: 'This invite has expired. Ask the other tab for a new QR.' });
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
        address: 'preview',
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
      // Tell the other tab to stop so it does not wait for a watchdog.
      try {
        await Promise.race([channel.call('s', 'abort', {}).catch(() => undefined), sleep(500)]);
      } catch {
        /* Already closed. */
      }
      this.fail(new Error(messageOf(error)));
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
    if (this.mode === 'qr' && this.role === 'host' && this.guestJoined && this.tokenCipher && !this.state.isTransferring) {
      this.guestStatus = 'cancelled';
      this.dispatch({ type: 'cancelled' });
      if (this.tickTimer !== null) {
        window.clearInterval(this.tickTimer);
        this.tickTimer = null;
      }
      this.pendingTeardown = window.setTimeout(() => this.teardown(), 900);
      return;
    }
    const guestCancel = this.mode === 'qr' && this.role === 'guest' && Boolean(this.tokenCipher);
    if (guestCancel) {
      try {
        const kind = this.sessionCipher && this.state.isTransferring ? 's' : 't';
        const cipher = kind === 's' ? this.sessionCipher : this.tokenCipher;
        if (cipher) {
          const envelope = await cipher.seal(kind, { type: kind === 's' ? 'abort' : 'cancel' });
          this.post({ kind: 'msg', from: this.device.id, to: '', sid: this.sessionSid, reqId: randomToken(12), envelope });
          await sleep(80);
        }
      } catch {
        /* The host tab already closed the invite. */
      }
    }
    this.dispatch({ type: 'cancelled' });
    this.teardown();
  }
}
