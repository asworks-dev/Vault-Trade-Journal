/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
/* Shared sync format: what leaves the device, how two vaults are compared,
   how invite URIs are checked and how an incoming sync is merged. The
   electron and preview transports both use this file, so the rules cannot
   drift between them. */
import { normalizeJournal, normalizeTrade } from './defaults';
import { mergeReminderFields } from './reminders';
import { normalizeStrategies } from './playbook';
import type { Strategy } from './playbook';
import { normalizeWatchlist } from './watchlist';
import type { WatchItem } from './watchlist';
import type { JournalData, Settings, Trade } from './types';
import {
  isSafeMediaName,
  normalizeSettingsValue,
  VAULT_JOURNAL_FORMAT,
  VAULT_JOURNAL_VERSION,
} from './vaultTransfer';
import { isBase64Url, sha256Hex } from './syncCrypto';

export const SYNC_FORMAT = 'vault-trade.sync';
export const SYNC_VERSION = 1;
export const SYNC_URI_PREFIX = 'vaulttrade://pair';
/** Public MQTT relays built into the apps for QR sync across networks. */
export const SYNC_BROKER_KEYS = ['emqx', 'hivemq'] as const;
export type SyncBrokerKey = (typeof SYNC_BROKER_KEYS)[number];

export const SYNC_LIMITS = {
  journalJson: 32 * 1024 * 1024,
  strategiesJson: 16 * 1024 * 1024,
  watchlistJson: 16 * 1024 * 1024,
  settingsJson: 64 * 1024,
  mediaFile: 8 * 1024 * 1024,
  mediaTotal: 512 * 1024 * 1024,
  mediaCount: 5000,
  chunkBytes: 64 * 1024,
  envelopeBytes: 1024 * 1024,
  qrBytes: 2048,
  inviteTtlMs: 300_000,
  discoveryTtlMs: 5_000,
  requestTimeoutMs: 15_000,
  maxRequestsPerSession: 20_000,
  maxPeers: 32,
} as const;

export type SyncDocName = 'journal' | 'strategies' | 'watchlist' | 'settings';
export const SYNC_DOCS: SyncDocName[] = ['journal', 'strategies', 'watchlist', 'settings'];
export const SYNC_DOC_LIMITS: Record<SyncDocName, number> = {
  journal: SYNC_LIMITS.journalJson,
  strategies: SYNC_LIMITS.strategiesJson,
  watchlist: SYNC_LIMITS.watchlistJson,
  settings: SYNC_LIMITS.settingsJson,
};

export interface SyncDevice {
  id: string;
  name: string;
  platform: string;
}

export interface SyncDocEntry {
  sha256: string;
  bytes: number;
}

export interface SyncMediaEntry {
  name: string;
  sha256: string;
  bytes: number;
}

export interface SyncManifest {
  format: typeof SYNC_FORMAT;
  version: typeof SYNC_VERSION;
  device: SyncDevice;
  generatedAt: string;
  docs: Partial<Record<SyncDocName, SyncDocEntry>>;
  media: SyncMediaEntry[];
}

export interface SyncVaultData {
  journal: JournalData;
  strategies: Strategy[];
  watchlist: WatchItem[];
  settings: Settings;
}

export interface SyncMediaInput {
  name: string;
  bytes: Uint8Array;
}

export interface SyncSnapshotInput extends SyncVaultData {
  resolveMedia: (url: string) => SyncMediaInput | null;
  now?: Date;
}

export interface SyncSnapshot {
  docs: Record<SyncDocName, Uint8Array>;
  media: Map<string, { bytes: Uint8Array; sha256: string }>;
  journalUpdatedAt: string;
  settings: Settings;
  missingMedia: number;
}

export interface SyncDiff {
  docsToPull: SyncDocName[];
  docsToPush: SyncDocName[];
  mediaToPull: SyncMediaEntry[];
  mediaToPush: SyncMediaEntry[];
}

export interface SyncResultSummary {
  peerName: string;
  receivedTrades: number;
  receivedStrategies: number;
  receivedWatchlist: number;
  receivedScreenshots: number;
  sentTrades: number;
  sentStrategies: number;
  sentWatchlist: number;
  sentScreenshots: number;
  settingsApplied: boolean;
}

export interface SyncMergeOutcome {
  vault: SyncVaultData;
  addedTrades: number;
  updatedTrades: number;
  addedStrategies: number;
  updatedStrategies: number;
  addedWatchlist: number;
  /** Same-id stocks whose reminder fields were filled in or replaced. */
  updatedWatchlist: number;
  missingScreenshots: number;
}

const SHA256_RE = /^[a-f0-9]{64}$/i;
const MEDIA_NAME_RE = /^[A-Za-z0-9][A-Za-z0-9._-]{0,119}\.(png|jpe?g|webp)$/i;
const DEVICE_ID_RE = /^[A-Za-z0-9_-]{8,64}$/;
const HOST_PORT_RE =
  /^(?:(?:25[0-5]|2[0-4]\d|1?\d?\d)(?:\.(?:25[0-5]|2[0-4]\d|1?\d?\d)){3}|[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?(?:\.[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?)*|\[[0-9a-fA-F:]+\]):(\d{1,5})$/;

export function sanitizeDevice(raw: unknown): SyncDevice | null {
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return null;
  const value = raw as Record<string, unknown>;
  if (typeof value.id !== 'string' || !DEVICE_ID_RE.test(value.id)) return null;
  if (typeof value.name !== 'string') return null;
  const name = value.name.replace(/[\u0000-\u001f\u007f]/g, '').trim().slice(0, 64);
  const platform =
    typeof value.platform === 'string'
      ? value.platform.replace(/[^A-Za-z0-9 ._-]/g, '').trim().slice(0, 32)
      : '';
  if (!name || !platform) return null;
  return { id: value.id, name, platform };
}

/** Screenshot file names that may enter `<dataDir>/screenshots/`. */
export function isSafeSyncMediaName(name: unknown): name is string {
  return (
    typeof name === 'string' &&
    name.length <= 128 &&
    MEDIA_NAME_RE.test(name) &&
    !name.includes('..') &&
    !name.includes('/') &&
    !name.includes('\\') &&
    name === name.split(/[\\/]/).pop()
  );
}

/** Checks that a resolved path is a direct child of the screenshots folder. */
export function isInsideScreenshotsDir(root: string, target: string): boolean {
  const cleanRoot = root.replace(/[\\/]+$/, '');
  const sep = root.includes('\\') ? '\\' : '/';
  return target.startsWith(`${cleanRoot}${sep}`) && !target.slice(cleanRoot.length + 1).includes(sep);
}

function encodeJson(value: unknown): Uint8Array {
  return new TextEncoder().encode(JSON.stringify(value, null, 2));
}

function parseJson(bytes: Uint8Array): { ok: true; value: unknown } | { ok: false } {
  try {
    return { ok: true, value: JSON.parse(new TextDecoder().decode(bytes)) };
  } catch {
    return { ok: false };
  }
}

/**
 * Builds the canonical, relative-path documents and the deduplicated media map
 * for one device. The same bytes are hashed into the manifest and sent on the
 * wire, so both sides compare identical content.
 */
export async function buildSyncSnapshot(input: SyncSnapshotInput): Promise<SyncSnapshot> {
  const exportedAt = input.now ?? new Date();
  const iso = exportedAt.toISOString();
  const rawMedia = new Map<string, Uint8Array>();
  const urlToRef = new Map<string, string>();
  let missingMedia = 0;

  const relativeFor = (url: string): string | null => {
    if (!url) return null;
    const known = urlToRef.get(url);
    if (known) return known;
    const resolved = input.resolveMedia(url);
    let name = resolved?.name ?? '';
    if (!resolved && url.startsWith('screenshots/')) name = url.slice('screenshots/'.length);
    if (!isSafeSyncMediaName(name)) {
      missingMedia += 1;
      return null;
    }
    if (resolved) {
      if (!resolved.bytes.length || resolved.bytes.length > SYNC_LIMITS.mediaFile) {
        missingMedia += 1;
        return null;
      }
      if (!rawMedia.has(name)) {
        if (rawMedia.size >= SYNC_LIMITS.mediaCount) {
          missingMedia += 1;
          return null;
        }
        rawMedia.set(name, resolved.bytes);
      }
    }
    const ref = `screenshots/${name}`;
    urlToRef.set(url, ref);
    return ref;
  };

  const trades: Trade[] = input.journal.trades.map((trade) => {
    const shots = (trade.screenshots ?? [])
      .map((url) => relativeFor(url))
      .filter((url): url is string => url !== null);
    const next: Trade = { ...trade };
    if (shots.length) next.screenshots = shots;
    else delete next.screenshots;
    return next;
  });

  const strategies: Strategy[] = input.strategies.map((strategy) => ({
    ...strategy,
    profile: strategy.profile.map((row) => ({ ...row })),
    checklist: [...strategy.checklist],
    entry: [...strategy.entry],
    exit: [...strategy.exit],
    risk: [...strategy.risk],
    manage: [...strategy.manage],
    nogo: [...strategy.nogo],
    mind: [...strategy.mind],
    review: [...strategy.review],
    screenshots: strategy.screenshots.map((shot) => {
      if (!shot.url) return { url: '', caption: shot.caption };
      return { url: relativeFor(shot.url) ?? '', caption: shot.caption };
    }),
  }));

  const watchlist: WatchItem[] = input.watchlist.map((item) => ({
    ...item,
    triggers: item.triggers.map((trigger) => ({ ...trigger })),
    notes: item.notes.map((note) => ({ ...note })),
    screenshots: item.screenshots
      .map((url) => relativeFor(url))
      .filter((url): url is string => url !== null),
  }));

  const settings: Settings = normalizeSettingsValue(input.settings) ?? {
    theme: 'light',
    currency: 'USD',
    watchlist: true,
  };

  const journalDoc = {
    format: VAULT_JOURNAL_FORMAT,
    version: VAULT_JOURNAL_VERSION,
    exportedAt: iso,
    updatedAt: input.journal.updatedAt,
    trades,
  };

  const docs: Record<SyncDocName, Uint8Array> = {
    journal: encodeJson(journalDoc),
    strategies: encodeJson(strategies),
    watchlist: encodeJson(watchlist),
    settings: encodeJson(settings),
  };

  const media = new Map<string, { bytes: Uint8Array; sha256: string }>();
  let total = 0;
  for (const name of [...rawMedia.keys()].sort()) {
    const bytes = rawMedia.get(name) as Uint8Array;
    total += bytes.length;
    if (total > SYNC_LIMITS.mediaTotal) {
      missingMedia += 1;
      continue;
    }
    media.set(name, { bytes, sha256: await sha256Hex(bytes) });
  }

  return {
    docs,
    media,
    journalUpdatedAt: input.journal.updatedAt,
    settings,
    missingMedia,
  };
}

export async function buildManifest(
  snapshot: SyncSnapshot,
  device: SyncDevice,
  options: { syncSettings: boolean; now?: Date },
): Promise<SyncManifest> {
  const docs: Partial<Record<SyncDocName, SyncDocEntry>> = {};
  for (const name of SYNC_DOCS) {
    if (name === 'settings' && !options.syncSettings) continue;
    const bytes = snapshot.docs[name];
    docs[name] = { sha256: await sha256Hex(bytes), bytes: bytes.length };
  }
  const media: SyncMediaEntry[] = [...snapshot.media.entries()]
    .map(([name, entry]) => ({ name, sha256: entry.sha256, bytes: entry.bytes.length }))
    .sort((a, b) => a.name.localeCompare(b.name));
  return {
    format: SYNC_FORMAT,
    version: SYNC_VERSION,
    device: {
      id: device.id,
      name: device.name,
      platform: device.platform,
    },
    generatedAt: (options.now ?? new Date()).toISOString(),
    docs,
    media,
  };
}

export function validateManifest(raw: unknown): { manifest: SyncManifest } | { error: string } {
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return { error: 'Invalid sync manifest.' };
  const doc = raw as Record<string, unknown>;
  if (doc.format !== SYNC_FORMAT) return { error: 'Not a Vault Trade sync manifest.' };
  if (doc.version !== SYNC_VERSION) return { error: 'This sync uses an unsupported version.' };
  const device = sanitizeDevice(doc.device);
  if (!device) return { error: 'The other device sent invalid device details.' };
  if (!doc.docs || typeof doc.docs !== 'object' || Array.isArray(doc.docs)) {
    return { error: 'The sync manifest has no documents.' };
  }
  const docs: Partial<Record<SyncDocName, SyncDocEntry>> = {};
  for (const name of SYNC_DOCS) {
    const entry = (doc.docs as Record<string, unknown>)[name];
    if (entry === undefined) continue;
    if (!entry || typeof entry !== 'object' || Array.isArray(entry)) {
      return { error: 'The sync manifest has an invalid document entry.' };
    }
    const value = entry as Record<string, unknown>;
    if (typeof value.sha256 !== 'string' || !SHA256_RE.test(value.sha256)) {
      return { error: 'The sync manifest has an invalid document hash.' };
    }
    if (
      typeof value.bytes !== 'number' ||
      !Number.isInteger(value.bytes) ||
      value.bytes < 0 ||
      value.bytes > SYNC_DOC_LIMITS[name]
    ) {
      return { error: 'The sync manifest has an invalid document size.' };
    }
    docs[name] = { sha256: value.sha256.toLowerCase(), bytes: value.bytes };
  }
  if (!docs.journal || !docs.strategies || !docs.watchlist) {
    return { error: 'The sync manifest is missing vault documents.' };
  }
  if (!Array.isArray(doc.media) || doc.media.length > SYNC_LIMITS.mediaCount) {
    return { error: 'The sync manifest has too many screenshots.' };
  }
  const media: SyncMediaEntry[] = [];
  const seen = new Set<string>();
  let total = 0;
  for (const item of doc.media) {
    if (!item || typeof item !== 'object' || Array.isArray(item)) {
      return { error: 'The sync manifest has an invalid screenshot entry.' };
    }
    const entry = item as Record<string, unknown>;
    if (!isSafeSyncMediaName(entry.name)) {
      return { error: 'The sync manifest has an unsafe screenshot name.' };
    }
    if (seen.has(entry.name)) return { error: 'The sync manifest lists a screenshot twice.' };
    if (typeof entry.sha256 !== 'string' || !SHA256_RE.test(entry.sha256)) {
      return { error: 'The sync manifest has an invalid screenshot hash.' };
    }
    if (
      typeof entry.bytes !== 'number' ||
      !Number.isInteger(entry.bytes) ||
      entry.bytes <= 0 ||
      entry.bytes > SYNC_LIMITS.mediaFile
    ) {
      return { error: 'The sync manifest has an invalid screenshot size.' };
    }
    total += entry.bytes;
    if (total > SYNC_LIMITS.mediaTotal) {
      return { error: 'The other device has too many screenshots to sync.' };
    }
    seen.add(entry.name);
    media.push({ name: entry.name, sha256: entry.sha256.toLowerCase(), bytes: entry.bytes });
  }
  return {
    manifest: {
      format: SYNC_FORMAT,
      version: SYNC_VERSION,
      device,
      generatedAt: typeof doc.generatedAt === 'string' ? doc.generatedAt : new Date().toISOString(),
      docs,
      media,
    },
  };
}

/**
 * The initiator (the device that drives the transfer) pulls docs the other
 * device has that differ from its own, pushes its own changed docs, and both
 * sides move only the screenshots the other side lacks or holds a different
 * copy of. Settings travel one way only: initiator -> responder.
 */
export function diffManifests(
  local: SyncManifest,
  remote: SyncManifest,
  syncSettings: boolean,
  settingsMode: 'push' | 'pull' = 'push',
): SyncDiff {
  const sharedDocs: SyncDocName[] = ['journal', 'strategies', 'watchlist'];
  const docsToPull = sharedDocs.filter(
    (name) => Boolean(remote.docs[name]) && local.docs[name]?.sha256 !== remote.docs[name]?.sha256,
  );
  const docsToPush = sharedDocs.filter(
    (name) => Boolean(local.docs[name]) && remote.docs[name]?.sha256 !== local.docs[name]?.sha256,
  );
  if (syncSettings && settingsMode === 'push') {
    if (local.docs.settings && remote.docs.settings?.sha256 !== local.docs.settings.sha256) {
      docsToPush.push('settings');
    }
  } else if (syncSettings && settingsMode === 'pull') {
    if (remote.docs.settings && local.docs.settings?.sha256 !== remote.docs.settings.sha256) {
      docsToPull.push('settings');
    }
  }

  const localMedia = new Map(local.media.map((entry) => [entry.name, entry.sha256]));
  const remoteMedia = new Map(remote.media.map((entry) => [entry.name, entry.sha256]));
  const mediaToPull = remote.media.filter((entry) => localMedia.get(entry.name) !== entry.sha256);
  const mediaToPush = local.media.filter((entry) => remoteMedia.get(entry.name) !== entry.sha256);
  return { docsToPull, docsToPush, mediaToPull, mediaToPush };
}

export function chunkCount(bytes: number): number {
  return bytes <= 0 ? 0 : Math.ceil(bytes / SYNC_LIMITS.chunkBytes);
}

export function buildTranscript(
  sid: string,
  deviceA: SyncDevice,
  deviceB: SyncDevice,
  pubA: string,
  pubB: string,
  exp: number,
): string {
  const devices = [deviceA, deviceB].sort((a, b) => a.id.localeCompare(b.id));
  const pubs = [pubA, pubB].sort();
  return [
    'vaulttrade-sync-v1',
    sid,
    `${devices[0].id}:${devices[1].id}`,
    `${pubs[0]}:${pubs[1]}`,
    String(exp),
  ].join('|');
}

/* ── Invite URI ────────────────────────────────────────────────────────── */

export interface PairInvite {
  sid: string;
  token: string;
  exp: number;
  hosts: string[];
  fp: string;
  relay?: string;
  brokers?: SyncBrokerKey[];
}

export function buildPairUri(invite: PairInvite): string {
  const params = new URLSearchParams();
  params.set('sid', invite.sid);
  params.set('tok', invite.token);
  params.set('exp', String(invite.exp));
  params.set('h', invite.hosts.join(','));
  params.set('fp', invite.fp);
  if (invite.relay) params.set('r', invite.relay);
  if (invite.brokers?.length) params.set('m', invite.brokers.join(','));
  return `${SYNC_URI_PREFIX}?${params.toString()}`;
}

function validHostEntry(host: string): boolean {
  if (host === 'preview') return true;
  const match = HOST_PORT_RE.exec(host);
  if (!match) return false;
  const port = Number(match[1]);
  return Number.isInteger(port) && port > 0 && port <= 65535;
}

export function parsePairUri(raw: string): { invite: PairInvite } | { error: string } {
  if (typeof raw !== 'string') return { error: 'That is not a Vault Trade invite.' };
  const text = raw.trim();
  if (!text || text.length > SYNC_LIMITS.qrBytes) {
    return { error: 'That QR code is not a Vault Trade invite.' };
  }
  let url: URL;
  try {
    url = new URL(text);
  } catch {
    return { error: 'That is not a Vault Trade invite.' };
  }
  if (
    url.protocol !== 'vaulttrade:' ||
    url.hostname !== 'pair' ||
    url.username ||
    url.password ||
    url.port ||
    url.hash
  ) {
    return { error: 'That is not a Vault Trade invite.' };
  }
  const allowed = new Set(['sid', 'tok', 'exp', 'h', 'fp', 'r', 'm']);
  for (const key of url.searchParams.keys()) {
    if (!allowed.has(key)) return { error: 'That invite has unknown fields.' };
  }
  const sid = url.searchParams.get('sid') ?? '';
  const token = url.searchParams.get('tok') ?? '';
  const expText = url.searchParams.get('exp') ?? '';
  const hostText = url.searchParams.get('h') ?? '';
  const fp = (url.searchParams.get('fp') ?? '').toLowerCase();
  const relay = url.searchParams.get('r') ?? undefined;
  const brokerText = url.searchParams.get('m');
  if (!isBase64Url(sid, 16, 64) || !isBase64Url(token, 32, 128)) {
    return { error: 'That invite is missing its session or token.' };
  }
  if (!/^\d{13,16}$/.test(expText)) return { error: 'That invite has an invalid expiry.' };
  const exp = Number(expText);
  if (!Number.isSafeInteger(exp)) return { error: 'That invite has an invalid expiry.' };
  const hosts = hostText.split(',').filter(Boolean);
  if (hosts.length > 8 || !hosts.every(validHostEntry)) {
    return { error: 'That invite has an invalid address.' };
  }
  const brokers: SyncBrokerKey[] = [];
  if (brokerText !== null) {
    for (const key of brokerText.split(',').filter(Boolean)) {
      if (!(SYNC_BROKER_KEYS as readonly string[]).includes(key) || brokers.includes(key as SyncBrokerKey)) {
        return { error: 'That invite has an invalid relay.' };
      }
      brokers.push(key as SyncBrokerKey);
    }
    if (!brokers.length) return { error: 'That invite has an invalid relay.' };
  }
  if (!/^[a-f0-9]{16,64}$/.test(fp)) return { error: 'That invite has an invalid key fingerprint.' };
  if (relay !== undefined) {
    let relayUrl: URL;
    try {
      relayUrl = new URL(relay);
    } catch {
      return { error: 'That invite has an invalid relay address.' };
    }
    if (
      (relayUrl.protocol !== 'http:' && relayUrl.protocol !== 'https:') ||
      relayUrl.username ||
      relayUrl.password ||
      relay.length > 300
    ) {
      return { error: 'That invite has an invalid relay address.' };
    }
  }
  if (!hosts.length && !brokers.length && !relay) {
    return { error: 'That invite has an invalid address.' };
  }
  return {
    invite: {
      sid,
      token,
      exp,
      hosts,
      fp,
      ...(relay ? { relay: relay.replace(/\/+$/, '') } : {}),
      ...(brokers.length ? { brokers } : {}),
    },
  };
}

export function validatePairInvite(invite: PairInvite, now = Date.now()): string | null {
  if (!invite || typeof invite.exp !== 'number') return 'That invite is not valid.';
  if (now >= invite.exp) return 'This invite has expired. Start a new one on the other device.';
  if (invite.exp - now > SYNC_LIMITS.inviteTtlMs + 5_000) {
    return 'This invite has an invalid expiry.';
  }
  return null;
}

/** Sixteen hex characters of SHA-256 over the host public key. */
export async function keyFingerprint(publicKey: string): Promise<string> {
  return (await sha256Hex(publicKey)).slice(0, 32);
}

/* ── Incoming document validation ──────────────────────────────────────── */

export function parseSyncJournal(bytes: Uint8Array): { ok: true; journal: JournalData } | { ok: false; error: string } {
  if (bytes.length > SYNC_DOC_LIMITS.journal) return { ok: false, error: 'journal.json is too large.' };
  const parsed = parseJson(bytes);
  if (!parsed.ok) return { ok: false, error: 'journal.json is not readable JSON.' };
  const raw = parsed.value;
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) {
    return { ok: false, error: 'journal.json has no readable trades.' };
  }
  const doc = raw as Record<string, unknown>;
  const source = Array.isArray(doc.trades) ? doc.trades : null;
  if (!source) return { ok: false, error: 'journal.json has no readable trades.' };
  const trades = source
    .map((trade) => normalizeTrade(trade as Trade))
    .filter((trade): trade is Trade => trade !== null);
  return {
    ok: true,
    journal: normalizeJournal({
      trades,
      updatedAt: typeof doc.updatedAt === 'string' ? doc.updatedAt : new Date().toISOString(),
    }),
  };
}

export function parseSyncStrategies(bytes: Uint8Array): { ok: true; strategies: Strategy[] } | { ok: false; error: string } {
  if (bytes.length > SYNC_DOC_LIMITS.strategies) return { ok: false, error: 'strategies.json is too large.' };
  const parsed = parseJson(bytes);
  if (!parsed.ok) return { ok: false, error: 'strategies.json is not readable JSON.' };
  const raw = parsed.value;
  const source = Array.isArray(raw)
    ? raw
    : raw && typeof raw === 'object' && Array.isArray((raw as Record<string, unknown>).strategies)
      ? ((raw as Record<string, unknown>).strategies as unknown[])
      : null;
  if (!source) return { ok: false, error: 'strategies.json is not readable.' };
  return { ok: true, strategies: normalizeStrategies(source) };
}

export function parseSyncWatchlist(bytes: Uint8Array): { ok: true; watchlist: WatchItem[] } | { ok: false; error: string } {
  if (bytes.length > SYNC_DOC_LIMITS.watchlist) return { ok: false, error: 'watchlist.json is too large.' };
  const parsed = parseJson(bytes);
  if (!parsed.ok) return { ok: false, error: 'watchlist.json is not readable JSON.' };
  const raw = parsed.value;
  const source = Array.isArray(raw)
    ? raw
    : raw && typeof raw === 'object'
      ? Array.isArray((raw as Record<string, unknown>).items)
        ? ((raw as Record<string, unknown>).items as unknown[])
        : Array.isArray((raw as Record<string, unknown>).watchlist)
          ? ((raw as Record<string, unknown>).watchlist as unknown[])
          : null
      : null;
  if (!source) return { ok: false, error: 'watchlist.json is not readable.' };
  return { ok: true, watchlist: normalizeWatchlist(source) };
}

export function parseSyncSettings(bytes: Uint8Array): { ok: true; settings: Settings } | { ok: false; error: string } {
  if (bytes.length > SYNC_DOC_LIMITS.settings) return { ok: false, error: 'settings.json is too large.' };
  const parsed = parseJson(bytes);
  if (!parsed.ok) return { ok: false, error: 'settings.json is not readable JSON.' };
  const settings = normalizeSettingsValue(parsed.value);
  if (!settings) return { ok: false, error: 'settings.json has invalid settings.' };
  return { ok: true, settings };
}

export interface SyncIncoming {
  journal: JournalData | null;
  strategies: Strategy[] | null;
  watchlist: WatchItem[] | null;
  settings: Settings | null;
}

export type SyncChoice = 'local' | 'remote';

/** Per-section conflict choices the initiator asked the user to make. */
export interface SyncChoices {
  journal?: SyncChoice;
  strategies?: SyncChoice;
  watchlist?: SyncChoice;
}

export interface SyncMergeOptions {
  localDeviceId: string;
  remoteDeviceId: string;
  localUpdatedAt: string;
  remoteUpdatedAt: string;
  /** Maps a media file name to the local URL that resolves it (or null when missing). */
  mediaUrl: (name: string) => string | null;
  /** Set when the initiator asked which side wins a differing section. */
  choices?: SyncChoices;
}

/**
 * Merges an incoming sync into the local vault. Trades with the same id follow
 * the newer journal.updatedAt (tie -> smaller device id), so both devices pick
 * the same winner. Strategies and watchlist stocks keep the local copy on an
 * id conflict unless the initiator sent a `remote` choice for that section;
 * either way a reminder that exists on one side is filled in on the same-id
 * stock on the other side. Settings are applied only when the initiator sent them.
 */
export function mergeSyncVault(
  local: SyncVaultData,
  incoming: SyncIncoming,
  options: SyncMergeOptions,
): SyncMergeOutcome {
  let missingScreenshots = 0;
  const restoreRef = (ref: string): string | null => {
    if (!ref) return null;
    if (ref.startsWith('data:')) return ref;
    const name = ref.startsWith('screenshots/') ? ref.slice('screenshots/'.length) : ref;
    if (!isSafeMediaName(name)) {
      missingScreenshots += 1;
      return null;
    }
    const url = options.mediaUrl(name);
    if (!url) {
      missingScreenshots += 1;
      return null;
    }
    return url;
  };
  const restoreShots = (shots: string[] | undefined): string[] => {
    const out = (shots ?? [])
      .map((url) => restoreRef(url))
      .filter((url): url is string => url !== null);
    return out;
  };

  const journalChoice = options.choices?.journal;
  const preferRemoteTrade =
    journalChoice === 'remote'
      ? true
      : journalChoice === 'local'
        ? false
        : options.remoteUpdatedAt > options.localUpdatedAt ||
          (options.remoteUpdatedAt === options.localUpdatedAt &&
            options.remoteDeviceId < options.localDeviceId);
  const preferRemoteStrategy = options.choices?.strategies === 'remote';
  const preferRemoteWatchlist = options.choices?.watchlist === 'remote';

  const trades: Trade[] = [...local.journal.trades];
  const tradeIndex = new Map<string, number>();
  trades.forEach((trade, index) => tradeIndex.set(trade.id, index));
  let addedTrades = 0;
  let updatedTrades = 0;
  for (const incomingTrade of incoming.journal?.trades ?? []) {
    const shots = restoreShots(incomingTrade.screenshots);
    const next: Trade = { ...incomingTrade };
    if (shots.length) next.screenshots = shots;
    else delete next.screenshots;
    const existingIndex = tradeIndex.get(incomingTrade.id);
    if (existingIndex === undefined) {
      tradeIndex.set(incomingTrade.id, trades.length);
      trades.push(next);
      addedTrades += 1;
    } else if (preferRemoteTrade) {
      const current = trades[existingIndex];
      if (JSON.stringify(current) !== JSON.stringify(next)) {
        trades[existingIndex] = next;
        updatedTrades += 1;
      }
    }
  }
  trades.sort((a, b) => (a.date === b.date ? 0 : a.date < b.date ? -1 : 1));

  const strategies: Strategy[] = [...local.strategies];
  const strategyIndex = new Map(strategies.map((strategy, index) => [strategy.id, index]));
  let addedStrategies = 0;
  let updatedStrategies = 0;
  for (const strategy of incoming.strategies ?? []) {
    const next: Strategy = {
      ...strategy,
      screenshots: strategy.screenshots.map((shot) => {
        if (!shot.url) return { url: '', caption: shot.caption };
        return { url: restoreRef(shot.url) ?? '', caption: shot.caption };
      }),
    };
    const existingIndex = strategyIndex.get(strategy.id);
    if (existingIndex === undefined) {
      strategyIndex.set(strategy.id, strategies.length);
      strategies.push(next);
      addedStrategies += 1;
    } else if (preferRemoteStrategy) {
      const current = strategies[existingIndex];
      if (JSON.stringify(current) !== JSON.stringify(next)) {
        strategies[existingIndex] = next;
        updatedStrategies += 1;
      }
    }
  }

  const watchlist: WatchItem[] = [...local.watchlist];
  const watchIndex = new Map(watchlist.map((item, index) => [item.id, index]));
  let addedWatchlist = 0;
  let updatedWatchlist = 0;
  for (const item of incoming.watchlist ?? []) {
    const existingIndex = watchIndex.get(item.id);
    if (existingIndex === undefined) {
      watchIndex.set(item.id, watchlist.length);
      watchlist.push({ ...item, screenshots: restoreShots(item.screenshots) });
      addedWatchlist += 1;
      continue;
    }
    const current = watchlist[existingIndex];
    const next = preferRemoteWatchlist
      ? { ...item, screenshots: restoreShots(item.screenshots) }
      : mergeReminderFields(current, item);
    if (next !== current && JSON.stringify(current) !== JSON.stringify(next)) {
      watchlist[existingIndex] = next;
      updatedWatchlist += 1;
    }
  }

  const changed =
    addedTrades + updatedTrades + addedStrategies + updatedStrategies + addedWatchlist + updatedWatchlist > 0;
  return {
    vault: {
      journal: {
        trades,
        updatedAt: changed ? new Date().toISOString() : local.journal.updatedAt,
      },
      strategies,
      watchlist,
      settings: incoming.settings ?? local.settings,
    },
    addedTrades,
    updatedTrades,
    addedStrategies,
    updatedStrategies,
    addedWatchlist,
    updatedWatchlist,
    missingScreenshots,
  };
}
