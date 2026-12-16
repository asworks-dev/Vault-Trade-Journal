/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
import { isCurrencyCode } from '../../shared/currencies';
import { normalizeJournal, normalizeTrade } from '../../shared/defaults';
import { mergeJournalTrades, type JournalTransferResult } from '../../shared/journalTransfer';
import type {
  Bootstrap,
  FolderImportPayload,
  JournalData,
  ScreenshotAttachment,
  Settings,
  Trade,
  VaultApi,
} from '../../shared/types';
import { payloadFromFiles } from './folderDrop';

const STORAGE_KEY = 'vt122.journal';
const DEFAULT_SETTINGS: Settings = { theme: 'light', currency: 'USD' };

interface PreviewState {
  journal: JournalData;
  settings: Settings;
}

function wait(ms: number): Promise<void> {
  return new Promise((resolve) => window.setTimeout(resolve, ms));
}

function emptyJournal(): JournalData {
  return { trades: [], updatedAt: new Date().toISOString() };
}

function load(): PreviewState {
  try {
    const raw = window.localStorage.getItem(STORAGE_KEY);
    if (!raw) return { journal: emptyJournal(), settings: { ...DEFAULT_SETTINGS } };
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
      },
    };
  } catch {
    return { journal: emptyJournal(), settings: { ...DEFAULT_SETTINGS } };
  }
}

function pickDirectoryFiles(): Promise<File[]> {
  return new Promise((resolve) => {
    const input = document.createElement('input');
    input.type = 'file';
    input.multiple = true;
    (input as HTMLInputElement & { webkitdirectory: boolean }).webkitdirectory = true;
    input.onchange = () => resolve(Array.from(input.files ?? []));
    input.oncancel = () => resolve([]);
    input.click();
  });
}

function settingsFrom(text: string | null): Settings | null {
  if (!text) return null;
  try {
    const raw = JSON.parse(text) as Record<string, unknown>;
    if (raw.theme !== 'dark' && raw.theme !== 'light') return null;
    if (!isCurrencyCode(raw.currency)) return null;
    return { theme: raw.theme, currency: String(raw.currency).toUpperCase() };
  } catch {
    return null;
  }
}

const EXT_MIME: Record<string, string> = { png: 'png', jpg: 'jpeg', jpeg: 'jpeg', webp: 'webp' };

/**
 * Browser preview keeps the journal in localStorage so the layout can be
 * reviewed without the desktop build. The packaged app never uses this path.
 */
class PreviewApi implements VaultApi {
  private state: PreviewState = load();

  private commit(): void {
    try {
      window.localStorage.setItem(STORAGE_KEY, JSON.stringify(this.state));
    } catch {
      /* A full quota must not break the running journal. */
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
    this.state.settings = settings;
    this.commit();
    return settings;
  }

  async exportJournal(): Promise<JournalTransferResult> {
    const trades = this.state.journal.trades;
    if (!trades.length) {
      return {
        ok: false,
        trades: 0,
        screenshots: 0,
        skipped: 0,
        message: 'The journal is empty — there is nothing to export yet.',
      };
    }
    // The browser cannot create a folder, so it downloads journal.json with the
    // same document shape the desktop folder uses.
    const doc = {
      format: 'vault-trade.journal.folder',
      version: 1,
      exportedAt: new Date().toISOString(),
      updatedAt: this.state.journal.updatedAt,
      trades,
      settings: this.state.settings,
    };
    const blob = new Blob([JSON.stringify(doc, null, 2)], { type: 'application/json' });
    const url = URL.createObjectURL(blob);
    const link = document.createElement('a');
    link.href = url;
    link.download = 'journal.json';
    link.click();
    window.setTimeout(() => URL.revokeObjectURL(url), 4000);
    return {
      ok: true,
      trades: trades.length,
      screenshots: 0,
      skipped: 0,
      message: `Preview: downloaded journal.json with ${trades.length} trade${
        trades.length === 1 ? '' : 's'
      }. The desktop build writes the full folder.`,
    };
  }

  async importJournal(): Promise<JournalTransferResult> {
    const files = await pickDirectoryFiles();
    if (!files.length) {
      return {
        ok: false,
        canceled: true,
        trades: 0,
        screenshots: 0,
        skipped: 0,
        message: 'Import canceled.',
      };
    }
    const payload = await payloadFromFiles(files);
    if (!payload) {
      return {
        ok: false,
        trades: 0,
        screenshots: 0,
        skipped: 0,
        message: 'That folder has no journal.json at its root.',
      };
    }
    return this.importJournalPayload(payload);
  }

  async importJournalPayload(payload: FolderImportPayload): Promise<JournalTransferResult> {
    let document: Record<string, unknown>;
    try {
      document = JSON.parse(payload.journalText) as Record<string, unknown>;
    } catch {
      return {
        ok: false,
        trades: 0,
        screenshots: 0,
        skipped: 0,
        message: 'That folder has an unreadable journal.json.',
      };
    }

    const source = Array.isArray(document.trades)
      ? document.trades
      : document.journal && typeof document.journal === 'object'
        ? (document.journal as Record<string, unknown>).trades
        : null;
    if (!Array.isArray(source)) {
      return {
        ok: false,
        trades: 0,
        screenshots: 0,
        skipped: 0,
        message: 'That folder has no readable trades in journal.json.',
      };
    }

    const media = new Map(
      payload.media.map((entry) => {
        const ext = entry.name.slice(entry.name.lastIndexOf('.') + 1).toLowerCase();
        return [entry.name, `data:image/${EXT_MIME[ext] ?? 'png'};base64,${entry.base64}`];
      }),
    );

    let screenshots = 0;
    const incoming: Trade[] = [];
    for (const raw of source) {
      const trade = normalizeTrade(raw as Trade);
      if (!trade) continue;
      if (trade.screenshots?.length) {
        const restored: string[] = [];
        for (const url of trade.screenshots) {
          const name = url.slice(url.lastIndexOf('/') + 1);
          const dataUrl = media.get(name);
          if (!dataUrl) continue;
          restored.push(dataUrl);
          screenshots += 1;
        }
        trade.screenshots = restored.length ? restored : undefined;
      }
      incoming.push(trade);
    }

    const merged = mergeJournalTrades(this.state.journal.trades, incoming);
    if (!merged.added) {
      return {
        ok: false,
        trades: 0,
        screenshots,
        skipped: merged.skipped,
        message:
          merged.skipped > 0
            ? `All ${merged.skipped} trade${merged.skipped === 1 ? ' is' : 's are'} already in this journal.`
            : 'That folder had no readable trades.',
        journal: this.state.journal,
      };
    }

    this.state.journal = normalizeJournal({
      trades: merged.trades,
      updatedAt: new Date().toISOString(),
    });
    const settings =
      settingsFrom(payload.settingsText) ??
      (document.settings ? settingsFrom(JSON.stringify(document.settings)) : null);
    if (settings) this.state.settings = settings;
    this.commit();

    return {
      ok: true,
      trades: merged.added,
      screenshots,
      skipped: merged.skipped,
      message: `Imported ${merged.added} trade${merged.added === 1 ? '' : 's'}${
        screenshots ? ` with ${screenshots} screenshot${screenshots === 1 ? '' : 's'}` : ''
      }${settings ? ' · settings restored' : ''}.`,
      journal: this.state.journal,
      settings: settings ?? undefined,
    };
  }

  async openDataFolder(): Promise<void> {
    throw new Error('The local vault folder is only available in the desktop build.');
  }
}

export function createPreviewApi(): VaultApi {
  return new PreviewApi();
}
