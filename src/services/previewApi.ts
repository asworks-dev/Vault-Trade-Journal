/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
import { base64ToBytes, bytesToBase64 } from '../../shared/base64';
import { isCurrencyCode } from '../../shared/currencies';
import { buildDemoRows, demoCountSummary } from '../../shared/demoData';
import type { ReminderFiredEvent } from '../../shared/reminders';
import { isSafeImageUrl, normalizeJournal, normalizeSavedSymbols } from '../../shared/defaults';
import { normalizeStrategies } from '../../shared/playbook';
import {
  buildFolderFileMap,
  buildVaultArchive,
  emptyVaultResult,
  mergeVaultData,
  normalizeSettingsValue,
  parseVaultArchive,
  readVaultZip,
  VAULT_LIMITS,
  vaultCountsSummary,
  vaultImportMessage,
  type ParsedVault,
  type VaultFolderPayload,
  type VaultTransferResult,
} from '../../shared/vaultTransfer';
import type {
  Bootstrap,
  JournalData,
  PdfSaveResult,
  ScreenshotAttachment,
  Settings,
  Trade,
  VaultApi,
} from '../../shared/types';
import type { Strategy } from '../../shared/playbook';
import type { SyncState } from '../../shared/syncState';
import type { WatchItem } from '../../shared/watchlist';
import { normalizeWatchlist } from '../../shared/watchlist';
import { PREVIEW_DEMO_STATE } from './previewDemo';
import { PreviewSyncService } from './previewSync';
import { playNotificationSound } from './notificationSound';

const STORAGE_KEY = 'vt122.journal';
const DEFAULT_SETTINGS: Settings = { theme: 'light', currency: 'USD', watchlist: true, savedSymbols: [] };
const DATA_URL_RE = /^data:image\/(png|jpeg|webp);base64,([A-Za-z0-9+/=]+)$/;

interface PreviewState {
  journal: JournalData;
  settings: Settings;
  strategies: Strategy[];
  watchlist: WatchItem[];
}

function wait(ms: number): Promise<void> {
  return new Promise((resolve) => window.setTimeout(resolve, ms));
}

function emptyJournal(): JournalData {
  return { trades: [], updatedAt: new Date().toISOString() };
}

/** First-run preview content so every page can be reviewed with real numbers. */
function demoState(): PreviewState {
  const demo = PREVIEW_DEMO_STATE;
  return {
    journal: normalizeJournal(demo.journal as JournalData),
    settings: {
      theme: demo.settings.theme === 'light' ? 'light' : 'dark',
      currency: isCurrencyCode(demo.settings.currency) ? demo.settings.currency : 'USD',
      watchlist: demo.settings.watchlist !== false,
      savedSymbols: normalizeSavedSymbols(demo.settings.savedSymbols),
    },
    strategies: normalizeStrategies(demo.strategies),
    watchlist: normalizeWatchlist(demo.watchlist),
  };
}

function load(): PreviewState {
  try {
    const raw = window.localStorage.getItem(STORAGE_KEY);
    if (!raw) return demoState();
    const parsed = JSON.parse(raw) as Partial<PreviewState>;
    return {
      journal: normalizeJournal(parsed.journal ?? emptyJournal()),
      settings: {
        theme:
          parsed.settings?.theme === 'dark' || parsed.settings?.theme === 'light'
            ? parsed.settings.theme
            : DEFAULT_SETTINGS.theme,
        currency: isCurrencyCode(parsed.settings?.currency)
          ? String(parsed.settings?.currency).toUpperCase()
          : DEFAULT_SETTINGS.currency,
        watchlist: parsed.settings?.watchlist !== false,
        savedSymbols: normalizeSavedSymbols(parsed.settings?.savedSymbols),
      },
      strategies: normalizeStrategies(parsed.strategies),
      watchlist: normalizeWatchlist(parsed.watchlist),
    };
  } catch {
    return {
      journal: emptyJournal(),
      settings: { ...DEFAULT_SETTINGS },
      strategies: [],
      watchlist: [],
    };
  }
}

function pickZipFile(): Promise<File | null> {
  return new Promise((resolve) => {
    const input = document.createElement('input');
    input.type = 'file';
    input.accept = '.zip,application/zip';
    input.onchange = () => resolve(input.files?.[0] ?? null);
    input.oncancel = () => resolve(null);
    input.click();
  });
}

function downloadBytes(fileName: string, bytes: Uint8Array, mime: string): void {
  const blob = new Blob([bytes as BlobPart], { type: mime });
  const url = URL.createObjectURL(blob);
  const link = document.createElement('a');
  link.href = url;
  link.download = fileName;
  link.click();
  window.setTimeout(() => URL.revokeObjectURL(url), 4000);
}

function mimeForName(name: string): string {
  const lower = name.toLowerCase();
  if (lower.endsWith('.png')) return 'image/png';
  if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return 'image/jpeg';
  return 'image/webp';
}

/**
 * Browser preview keeps the journal in localStorage so the layout can be
 * reviewed without the desktop build. The packaged app never uses this path.
 */
class PreviewApi implements VaultApi {
  private state: PreviewState = load();
  private sync: PreviewSyncService;

  constructor() {
    this.sync = new PreviewSyncService({
      getVault: () => ({
        journal: this.state.journal,
        strategies: this.state.strategies,
        watchlist: this.state.watchlist,
        settings: this.state.settings,
      }),
      commitVault: (vault) => {
        const prior = this.state;
        this.state = {
          journal: normalizeJournal(vault.journal),
          settings: normalizeSettingsValue(vault.settings) ?? this.state.settings,
          strategies: normalizeStrategies(vault.strategies),
          watchlist: normalizeWatchlist(vault.watchlist),
        };
        if (!this.commit()) {
          this.state = prior;
          return false;
        }
        return true;
      },
    });
  }

  /** Returns false when localStorage is full; callers that must not lose data check it. */
  private commit(): boolean {
    try {
      window.localStorage.setItem(STORAGE_KEY, JSON.stringify(this.state));
      return true;
    } catch {
      return false;
    }
  }

  async bootstrap(): Promise<Bootstrap> {
    await wait(120);
    return {
      mode: 'preview',
      appVersion: __APP_VERSION__,
      dataDir: 'Browser localStorage · preview mode',
      journal: this.state.journal,
      settings: this.state.settings,
      strategies: this.state.strategies,
      watchlist: this.state.watchlist,
    };
  }

  async saveJournal(trades: Trade[]): Promise<JournalData> {
    this.state.journal = { trades, updatedAt: new Date().toISOString() };
    this.commit();
    return this.state.journal;
  }

  async attachScreenshots(dataUrls: string[]): Promise<ScreenshotAttachment[]> {
    if (!Array.isArray(dataUrls) || !dataUrls.length) {
      throw new Error('The screenshot payload is missing.');
    }
    for (const dataUrl of dataUrls) {
      if (!/^data:image\/(png|jpeg|webp);base64,/.test(dataUrl)) {
        throw new Error('Screenshots must be PNG, JPEG, or WebP images.');
      }
    }
    return dataUrls.map((url) => ({ url }));
  }

  async saveSettings(settings: Settings): Promise<Settings> {
    this.state.settings = {
      ...settings,
      watchlist: settings.watchlist !== false,
      savedSymbols: normalizeSavedSymbols(settings.savedSymbols),
    };
    this.commit();
    return this.state.settings;
  }

  async saveStrategies(strategies: Strategy[]): Promise<Strategy[]> {
    this.state.strategies = normalizeStrategies(strategies);
    this.commit();
    return this.state.strategies;
  }

  async saveWatchlist(items: WatchItem[]): Promise<WatchItem[]> {
    this.state.watchlist = normalizeWatchlist(items);
    this.commit();
    return this.state.watchlist;
  }

  async savePdf(fileName: string, data: Uint8Array): Promise<PdfSaveResult> {
    downloadBytes(fileName, data, 'application/pdf');
    return { saved: true, path: fileName };
  }

  async readImage(url: string): Promise<string> {
    if (!isSafeImageUrl(url)) throw new Error('That image is not a stored vault image.');
    return url;
  }

  async exportVault(): Promise<VaultTransferResult> {
    const { journal, settings, strategies, watchlist } = this.state;
    if (!journal.trades.length && !strategies.length && !watchlist.length) {
      return emptyVaultResult('This vault is empty — there is nothing to export yet.');
    }
    let counter = 0;
    const named = new Map<string, { name: string; bytes: Uint8Array }>();
    const resolveMedia = (url: string): { name: string; bytes: Uint8Array } | null => {
      const cached = named.get(url);
      if (cached) return cached;
      const match = DATA_URL_RE.exec(url);
      if (!match) return null;
      const bytes = base64ToBytes(match[2]);
      if (!bytes || !bytes.length || bytes.length > VAULT_LIMITS.mediaFile) return null;
      const ext = match[1] === 'jpeg' ? 'jpg' : match[1];
      counter += 1;
      const entry = { name: `shot-${String(counter).padStart(3, '0')}.${ext}`, bytes };
      named.set(url, entry);
      return entry;
    };

    const built = buildVaultArchive({
      journal,
      settings,
      strategies,
      watchlist,
      resolveMedia,
      appVersion: __APP_VERSION__,
    });
    downloadBytes(built.fileName, built.bytes, 'application/zip');
    const counts = built.manifest.counts;
    return {
      ok: true,
      message: `Backup ZIP downloaded: ${built.fileName} (${vaultCountsSummary(counts)}).${
        built.missingMedia
          ? ` ${built.missingMedia} screenshot${built.missingMedia === 1 ? '' : 's'} could not be read and were left out.`
          : ''
      }`,
      trades: counts.trades,
      strategies: counts.strategies,
      watchlist: counts.watchlist,
      screenshots: counts.screenshots,
      skippedTrades: 0,
      skippedStrategies: 0,
      skippedWatchlist: 0,
      path: built.fileName,
    };
  }

  async importVault(): Promise<VaultTransferResult> {
    const file = await pickZipFile();
    if (!file) return emptyVaultResult('Import canceled.', true);
    try {
      if (file.size <= 0) return emptyVaultResult('That backup ZIP is empty.');
      if (file.size > VAULT_LIMITS.zipBytes) {
        return emptyVaultResult('That backup ZIP is too large to import.');
      }
      const bytes = new Uint8Array(await file.arrayBuffer());
      return await this.importVaultZipBytes(bytes);
    } catch (error) {
      return emptyVaultResult(
        error instanceof Error ? error.message : 'That backup ZIP could not be read.',
      );
    }
  }

  async importVaultZip(base64: string): Promise<VaultTransferResult> {
    const bytes = base64ToBytes(base64);
    if (!bytes || !bytes.length) return emptyVaultResult('The dropped ZIP could not be read.');
    return this.importVaultZipBytes(bytes);
  }

  private async importVaultZipBytes(bytes: Uint8Array): Promise<VaultTransferResult> {
    if (bytes.length > VAULT_LIMITS.zipBytes) {
      return emptyVaultResult('That backup ZIP is too large to import.');
    }
    const parsed = await readVaultZip(bytes);
    if (!parsed.vault) return emptyVaultResult(parsed.error);
    return this.applyParsedVault(parsed.vault);
  }

  async importVaultFolder(payload: VaultFolderPayload): Promise<VaultTransferResult> {
    const built = buildFolderFileMap(payload);
    if (!built.files) return emptyVaultResult(built.error);
    const parsed = parseVaultArchive(built.files);
    if (!parsed.vault) return emptyVaultResult(parsed.error);
    return this.applyParsedVault(parsed.vault);
  }

  private applyParsedVault(vault: ParsedVault): VaultTransferResult {
    const merged = mergeVaultData(
      {
        journal: this.state.journal,
        strategies: this.state.strategies,
        watchlist: this.state.watchlist,
      },
      vault,
      (name, bytes) => `data:${mimeForName(name)};base64,${bytesToBase64(bytes)}`,
    );
    const settingsRestored = Boolean(merged.settings);
    const next: PreviewState = {
      journal: normalizeJournal(merged.journal),
      settings: merged.settings ?? this.state.settings,
      strategies: normalizeStrategies(merged.strategies),
      watchlist: normalizeWatchlist(merged.watchlist),
    };
    const prior = this.state;
    this.state = next;
    if (!this.commit()) {
      this.state = prior;
      return emptyVaultResult(
        'This backup is too large for browser preview storage (localStorage limit). Nothing was imported.',
      );
    }
    const { ok, message } = vaultImportMessage(merged, settingsRestored);
    return {
      ok,
      message,
      trades: merged.addedTrades,
      strategies: merged.addedStrategies,
      watchlist: merged.addedWatchlist,
      screenshots: merged.screenshots,
      skippedTrades: merged.skippedTrades,
      skippedStrategies: merged.skippedStrategies,
      skippedWatchlist: merged.skippedWatchlist,
      journal: next.journal,
      settings: settingsRestored ? next.settings : undefined,
      strategiesData: next.strategies,
      watchlistData: next.watchlist,
    };
  }

  async openDataFolder(): Promise<void> {
    throw new Error('The local vault folder is only available in the desktop build.');
  }

  async syncStartLan(syncSettings: boolean): Promise<SyncState> {
    await this.sync.startLan(syncSettings);
    return this.sync.getState();
  }

  async syncSelectPeer(deviceId: string): Promise<void> {
    await this.sync.selectPeer(deviceId);
  }

  async syncStartQrHost(syncSettings: boolean): Promise<SyncState> {
    await this.sync.startQrHost(syncSettings);
    return this.sync.getState();
  }

  async syncConfirmGuest(accept: boolean): Promise<void> {
    await this.sync.confirmGuest(accept);
  }

  async syncScanQr(payload: string): Promise<void> {
    await this.sync.scanQr(payload);
  }

  async syncCancel(): Promise<void> {
    await this.sync.cancel();
  }

  async syncReset(): Promise<void> {
    this.sync.reset();
  }

  async syncGetState(): Promise<SyncState> {
    return this.sync.getState();
  }

  onSyncState(listener: (state: SyncState) => void): () => void {
    return this.sync.onState(listener);
  }

  onReminderFired(_listener: (event: ReminderFiredEvent) => void): () => void {
    // The preview runs its reminder clock in ReminderHost while the tab is open.
    return () => undefined;
  }

  onNotificationSound(_listener: () => void): () => void {
    // The preview plays the sound directly when its reminder or test alert fires.
    return () => undefined;
  }

  async deleteAllData(): Promise<VaultTransferResult> {
    await this.sync.cancel();
    const prior = this.state;
    this.state = {
      journal: { trades: [], updatedAt: new Date().toISOString() },
      settings: { ...DEFAULT_SETTINGS },
      strategies: [],
      watchlist: [],
    };
    if (!this.commit()) {
      this.state = prior;
      return emptyVaultResult('All data could not be deleted: browser storage is full.');
    }
    return {
      ok: true,
      message: 'All data was deleted. Vault Trade is starting fresh.',
      trades: 0,
      strategies: 0,
      watchlist: 0,
      screenshots: 0,
      skippedTrades: 0,
      skippedStrategies: 0,
      skippedWatchlist: 0,
      journal: this.state.journal,
      settings: this.state.settings,
      strategiesData: this.state.strategies,
      watchlistData: this.state.watchlist,
    };
  }

  async showTestReminder(): Promise<{ ok: boolean; error?: string }> {
    if (typeof Notification === 'undefined') {
      return { ok: false, error: 'This browser cannot show notifications.' };
    }
    try {
      if (Notification.permission !== 'granted') {
        const asked = await Notification.requestPermission();
        if (asked !== 'granted') return { ok: false, error: 'Notifications are blocked in this browser.' };
      }
      new Notification('Vault Trade test reminder', {
        body: 'Watchlist alerts are working in the preview. A real reminder shows the stock, levels and your note.',
      });
      playNotificationSound();
      return { ok: true };
    } catch (error) {
      return { ok: false, error: error instanceof Error ? error.message : String(error) };
    }
  }

  async loadDemoData(): Promise<VaultTransferResult> {
    const demo = buildDemoRows(new Date());
    const tradeIds = new Set(this.state.journal.trades.map((trade) => trade.id));
    const strategyIds = new Set(this.state.strategies.map((strategy) => strategy.id));
    const watchIds = new Set(this.state.watchlist.map((item) => item.id));
    const watchSymbols = new Set(this.state.watchlist.map((item) => item.symbol));
    const trades = demo.trades.filter((trade) => !tradeIds.has(trade.id));
    const strategies = demo.strategies.filter((strategy) => !strategyIds.has(strategy.id));
    const watchlist = demo.watchlist.filter(
      (item) => !watchIds.has(item.id) && !watchSymbols.has(item.symbol),
    );
    if (!trades.length && !strategies.length && !watchlist.length) {
      return emptyVaultResult('The sample vault is already loaded.');
    }
    const prior = this.state;
    this.state = {
      journal: { trades: [...prior.journal.trades, ...trades], updatedAt: new Date().toISOString() },
      settings: prior.settings,
      strategies: [...prior.strategies, ...strategies],
      watchlist: [...prior.watchlist, ...watchlist],
    };
    if (!this.commit()) {
      this.state = prior;
      return emptyVaultResult('The sample data could not be saved: browser storage is full.');
    }
    return {
      ok: true,
      message: `Loaded sample data: ${demoCountSummary({
        trades: trades.length,
        strategies: strategies.length,
        watchlist: watchlist.length,
      })} for December 2026.`,
      trades: trades.length,
      strategies: strategies.length,
      watchlist: watchlist.length,
      screenshots: 0,
      skippedTrades: 0,
      skippedStrategies: 0,
      skippedWatchlist: 0,
      journal: this.state.journal,
      strategiesData: this.state.strategies,
      watchlistData: this.state.watchlist,
    };
  }
}

export function createPreviewApi(): VaultApi {
  return new PreviewApi();
}
