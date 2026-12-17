/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
/* One state machine for both sync modes. The Electron service and the browser
   preview service send the same events, so expiry, the active-transfer hold
   and teardown behave the same everywhere. */
import type { Strategy } from './playbook';
import type { JournalData, Settings } from './types';
import type { WatchItem } from './watchlist';
import { SYNC_LIMITS } from './sync';
import type { SyncDevice, SyncResultSummary } from './sync';

export type SyncMode = 'lan' | 'qr';
export type SyncRole = 'host' | 'guest' | 'peer';
export type SyncPhase =
  | 'idle'
  | 'discovering'
  | 'waiting-peer'
  | 'peer-wants'
  | 'waiting'
  | 'confirming'
  | 'connecting'
  | 'awaiting-host'
  | 'transferring'
  | 'done'
  | 'expired'
  | 'cancelled'
  | 'error';

export interface SyncPeer {
  deviceId: string;
  deviceName: string;
  platform: string;
  address: string;
  port: number;
  sessionId: string;
  lastSeen: number;
  selected?: boolean;
  wantsSync?: boolean;
}

export interface SyncPeerSummary {
  deviceId: string;
  deviceName: string;
  platform: string;
  address?: string;
}

export interface SyncProgress {
  label: string;
  done: number;
  total: number;
  bytesDone: number;
  bytesTotal: number;
}

export interface SyncVaultUpdate {
  journal: JournalData;
  settings: Settings;
  strategies: Strategy[];
  watchlist: WatchItem[];
}

export interface SyncState {
  revision: number;
  mode: SyncMode | null;
  role: SyncRole | null;
  phase: SyncPhase;
  device: SyncDevice;
  /** True when the transport is BroadcastChannel (browser preview). */
  preview: boolean;
  sessionId: string | null;
  peers: SyncPeer[];
  peer: SyncPeerSummary | null;
  qrPayload: string | null;
  expiresAt: number | null;
  now: number;
  isTransferring: boolean;
  /** True when the invite time ran out but the active transfer was allowed to continue. */
  held: boolean;
  safetyCode: string | null;
  syncSettings: boolean;
  progress: SyncProgress | null;
  result: SyncResultSummary | null;
  message: string | null;
  error: string | null;
  vault: SyncVaultUpdate | null;
  vaultNonce: number;
}

export type SyncEvent =
  | { type: 'reset' }
  | { type: 'lan-start'; sessionId: string; syncSettings: boolean }
  | { type: 'peers'; peers: SyncPeer[] }
  | { type: 'select-sent'; peer: SyncPeerSummary }
  | { type: 'peer-wants'; peer: SyncPeerSummary }
  | { type: 'mutual'; peer: SyncPeerSummary; safetyCode: string }
  | { type: 'qr-start'; sessionId: string; qrPayload: string; expiresAt: number; syncSettings: boolean }
  | { type: 'guest-joined'; peer: SyncPeerSummary }
  | { type: 'guest-connect'; peer: SyncPeerSummary; expiresAt: number }
  | { type: 'awaiting-host'; peer: SyncPeerSummary }
  | { type: 'transfer-start'; peer?: SyncPeerSummary; safetyCode?: string }
  | { type: 'transfer-progress'; progress: SyncProgress }
  | { type: 'transfer-done'; result: SyncResultSummary; vault?: SyncVaultUpdate }
  | { type: 'expired'; message?: string }
  | { type: 'cancelled'; message?: string }
  | { type: 'failed'; error: string }
  | { type: 'tick'; now: number };

export function initialSyncState(device: SyncDevice, preview = false): SyncState {
  return {
    revision: 0,
    mode: null,
    role: null,
    phase: 'idle',
    device,
    preview,
    sessionId: null,
    peers: [],
    peer: null,
    qrPayload: null,
    expiresAt: null,
    now: Date.now(),
    isTransferring: false,
    held: false,
    safetyCode: null,
    syncSettings: true,
    progress: null,
    result: null,
    message: null,
    error: null,
    vault: null,
    vaultNonce: 0,
  };
}

function withExpiryCleared(base: SyncState): SyncState {
  return {
    ...base,
    qrPayload: null,
    expiresAt: null,
    sessionId: null,
    isTransferring: false,
    held: false,
  };
}

export function reduceSync(state: SyncState, event: SyncEvent, now = Date.now()): SyncState {
  const base: SyncState = { ...state, now, revision: state.revision + 1 };

  switch (event.type) {
    case 'reset':
      return initialSyncState(state.device, state.preview);

    case 'lan-start':
      return {
        ...base,
        mode: 'lan',
        role: 'peer',
        phase: 'discovering',
        sessionId: event.sessionId,
        syncSettings: event.syncSettings,
        peers: [],
        peer: null,
        qrPayload: null,
        expiresAt: null,
        isTransferring: false,
        held: false,
        safetyCode: null,
        progress: null,
        result: null,
        error: null,
        message: 'Looking for Vault Trade devices on this network…',
        vault: null,
      };

    case 'peers':
      return { ...base, peers: event.peers.slice(0, SYNC_LIMITS.maxPeers) };

    case 'select-sent':
      return {
        ...base,
        phase: 'waiting-peer',
        peer: event.peer,
        message: `Selected ${event.peer.deviceName}. Waiting for it to select you too…`,
      };

    case 'peer-wants':
      return {
        ...base,
        phase: 'peer-wants',
        peer: event.peer,
        message: `${event.peer.deviceName} selected you. Select it to start the sync.`,
      };

    case 'mutual':
      return {
        ...base,
        phase: 'transferring',
        peer: event.peer,
        safetyCode: event.safetyCode,
        isTransferring: true,
        held: false,
        error: null,
        progress: { label: 'Handshake', done: 0, total: 0, bytesDone: 0, bytesTotal: 0 },
        message: `Paired with ${event.peer.deviceName}. Starting the transfer…`,
      };

    case 'qr-start':
      return {
        ...base,
        mode: 'qr',
        role: 'host',
        phase: 'waiting',
        sessionId: event.sessionId,
        qrPayload: event.qrPayload,
        expiresAt: event.expiresAt,
        syncSettings: event.syncSettings,
        peers: [],
        peer: null,
        isTransferring: false,
        held: false,
        safetyCode: null,
        progress: null,
        result: null,
        error: null,
        message: 'Waiting for a device to scan the QR…',
        vault: null,
      };

    case 'guest-joined':
      return {
        ...base,
        phase: 'confirming',
        peer: event.peer,
        message: `${event.peer.deviceName} wants to sync with this vault.`,
      };

    case 'guest-connect':
      return {
        ...base,
        mode: 'qr',
        role: 'guest',
        phase: 'connecting',
        peer: event.peer,
        expiresAt: event.expiresAt,
        syncSettings: false,
        qrPayload: null,
        isTransferring: false,
        held: false,
        safetyCode: null,
        progress: null,
        result: null,
        error: null,
        message: `Connecting to ${event.peer.deviceName}…`,
        vault: null,
      };

    case 'awaiting-host':
      return {
        ...base,
        phase: 'awaiting-host',
        peer: event.peer,
        message: `Waiting for ${event.peer.deviceName} to confirm…`,
      };

    case 'transfer-start':
      return {
        ...base,
        phase: 'transferring',
        peer: event.peer ?? state.peer,
        safetyCode: event.safetyCode ?? state.safetyCode,
        isTransferring: true,
        // A connected session burns its QR: the token is single-use.
        qrPayload: null,
        held: false,
        error: null,
        progress: { label: 'Handshake', done: 0, total: 0, bytesDone: 0, bytesTotal: 0 },
        message: 'Transfer in progress…',
      };

    case 'transfer-progress':
      return { ...base, progress: event.progress };

    case 'transfer-done':
      return {
        ...withExpiryCleared(base),
        phase: 'done',
        safetyCode: null,
        progress: null,
        result: event.result,
        vault: event.vault ?? state.vault,
        vaultNonce: event.vault ? state.vaultNonce + 1 : state.vaultNonce,
        error: null,
        message: 'Sync complete.',
      };

    case 'expired':
      return {
        ...withExpiryCleared(base),
        phase: 'expired',
        safetyCode: null,
        progress: null,
        message: event.message ?? 'The invite expired. Start a new one to try again.',
      };

    case 'cancelled':
      return {
        ...withExpiryCleared(base),
        phase: 'cancelled',
        peer: null,
        safetyCode: null,
        progress: null,
        message: event.message ?? 'Sync stopped.',
      };

    case 'failed':
      return {
        ...withExpiryCleared(base),
        phase: 'error',
        safetyCode: null,
        progress: null,
        error: event.error,
        message: null,
      };

    case 'tick': {
      if (base.mode !== 'qr') return base;
      if (base.isTransferring) {
        // Active transfer hold: the invite clock may pass 0:00, the session stays up.
        const held = Boolean(base.expiresAt && event.now >= base.expiresAt);
        return { ...base, held };
      }
      if (
        base.expiresAt &&
        (base.phase === 'waiting' ||
          base.phase === 'confirming' ||
          base.phase === 'connecting' ||
          base.phase === 'awaiting-host') &&
        event.now >= base.expiresAt
      ) {
        return {
          ...withExpiryCleared(base),
          phase: 'expired',
          safetyCode: null,
          progress: null,
          message:
            base.role === 'guest'
              ? 'This invite has expired. Ask the other device for a new QR.'
              : 'The invite expired. Start a new one to try again.',
        };
      }
      return base;
    }

    default:
      return base;
  }
}

/** Milliseconds left on the QR invite; null when no invite is running. */
export function inviteRemainingMs(state: SyncState): number | null {
  if (state.expiresAt === null) return null;
  if (state.isTransferring) return null;
  return Math.max(0, state.expiresAt - state.now);
}

export function formatCountdown(ms: number): string {
  const total = Math.max(0, Math.ceil(ms / 1000));
  const minutes = Math.floor(total / 60);
  const seconds = total % 60;
  return `${String(minutes).padStart(2, '0')}:${String(seconds).padStart(2, '0')}`;
}

function plural(count: number, one: string, many = `${one}s`): string {
  return `${count} ${count === 1 ? one : many}`;
}

export function syncSummaryMessage(result: SyncResultSummary): string {
  const received = [
    result.receivedTrades ? plural(result.receivedTrades, 'trade') : '',
    result.receivedStrategies ? plural(result.receivedStrategies, 'strategy', 'strategies') : '',
    result.receivedWatchlist ? plural(result.receivedWatchlist, 'stock') : '',
    result.receivedScreenshots ? plural(result.receivedScreenshots, 'screenshot') : '',
  ]
    .filter(Boolean)
    .join(', ');
  const sent = [
    result.sentTrades ? plural(result.sentTrades, 'trade') : '',
    result.sentStrategies ? plural(result.sentStrategies, 'strategy', 'strategies') : '',
    result.sentWatchlist ? plural(result.sentWatchlist, 'stock') : '',
    result.sentScreenshots ? plural(result.sentScreenshots, 'screenshot') : '',
  ]
    .filter(Boolean)
    .join(', ');
  const parts: string[] = [];
  if (received) parts.push(`received ${received}`);
  if (sent) parts.push(`sent ${sent}`);
  if (result.settingsApplied) parts.push('settings synced');
  if (!parts.length) return `Synced with ${result.peerName}. Both vaults were already up to date.`;
  return `Synced with ${result.peerName}: ${parts.join(' · ')}.`;
}
