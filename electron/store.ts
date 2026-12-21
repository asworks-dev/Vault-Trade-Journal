/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
import fs from 'node:fs';
import path from 'node:path';
import { isCurrencyCode } from '../shared/currencies';
import { defaultSettings, normalizeJournal, normalizeSavedSymbols } from '../shared/defaults';
import { normalizeStrategies } from '../shared/playbook';
import { normalizeWatchlist } from '../shared/watchlist';
import type { Strategy } from '../shared/playbook';
import type { JournalData, Settings, Trade } from '../shared/types';
import type { WatchItem } from '../shared/watchlist';
import { privateDir, privateFile, writePrivate } from './localFile';

/**
 * Local-only document store for the journal build. Trades, playbook
 * strategies, the watchlist and the display preferences each have their own
 * plain JSON document. Writes are atomic and owner-only; nothing leaves this
 * machine.
 */
export class JournalStore {
  readonly dir: string;
  readonly screenshotsDir: string;
  private journalData: JournalData;
  private settingsData: Settings;
  private strategiesData: Strategy[];
  private watchlistData: WatchItem[];

  constructor(userDataDir: string) {
    this.dir = path.join(userDataDir, 'vault');
    this.screenshotsDir = path.join(this.dir, 'screenshots');
    privateDir(this.dir);
    privateDir(this.screenshotsDir);

    const journal = this.read<JournalData>('journal.json', () => ({
      trades: [],
      updatedAt: new Date().toISOString(),
    }));
    const storedSettings = this.read<Partial<Settings>>('settings.json', defaultSettings);
    const defaults = defaultSettings();

    this.journalData = normalizeJournal(journal);
    this.settingsData = {
      // Both themes are kept: a chosen dark desk must survive a restart.
      theme:
        storedSettings.theme === 'dark' || storedSettings.theme === 'light'
          ? storedSettings.theme
          : defaults.theme,
      currency: isCurrencyCode(storedSettings.currency)
        ? String(storedSettings.currency).toUpperCase()
        : defaults.currency,
      watchlist: storedSettings.watchlist !== false,
      savedSymbols: normalizeSavedSymbols(storedSettings.savedSymbols),
    };
    this.strategiesData = normalizeStrategies(this.read<unknown>('strategies.json', () => []));
    this.watchlistData = normalizeWatchlist(this.read<unknown>('watchlist.json', () => []));
  }

  private read<T>(file: string, fallback: () => T): T {
    const target = path.join(this.dir, file);
    try {
      if (!fs.existsSync(target)) {
        const seeded = fallback();
        this.write(file, seeded);
        return seeded;
      }
      const raw = fs.readFileSync(target, 'utf8');
      privateFile(target);
      return JSON.parse(raw) as T;
    } catch {
      try {
        if (fs.existsSync(target)) fs.renameSync(target, `${target}.corrupt-${Date.now()}`);
      } catch {
        /* Keep booting with a fresh document. */
      }
      const seeded = fallback();
      this.write(file, seeded);
      return seeded;
    }
  }

  private write(file: string, value: unknown): void {
    writePrivate(path.join(this.dir, file), JSON.stringify(value, null, 2));
  }

  get journal(): JournalData {
    return this.journalData;
  }

  get settings(): Settings {
    return this.settingsData;
  }

  get strategies(): Strategy[] {
    return this.strategiesData;
  }

  get watchlist(): WatchItem[] {
    return this.watchlistData;
  }

  saveJournal(trades: Trade[]): JournalData {
    // Losing every trade in a single write is almost always a defect upstream,
    // not a decision, so the replaced document is copied aside first.
    if (!trades.length && this.journalData.trades.length) {
      try {
        const target = path.join(this.dir, 'journal.json');
        if (fs.existsSync(target)) fs.copyFileSync(target, `${target}.bak`);
      } catch {
        /* A failed safety copy must never block the write itself. */
      }
    }
    this.journalData = { trades, updatedAt: new Date().toISOString() };
    this.write('journal.json', this.journalData);
    this.pruneScreenshots();
    return this.journalData;
  }

  saveStrategies(strategies: Strategy[]): Strategy[] {
    this.strategiesData = normalizeStrategies(strategies);
    this.write('strategies.json', this.strategiesData);
    this.pruneScreenshots();
    return this.strategiesData;
  }

  saveWatchlist(items: WatchItem[]): WatchItem[] {
    this.watchlistData = normalizeWatchlist(items);
    this.write('watchlist.json', this.watchlistData);
    this.pruneScreenshots();
    return this.watchlistData;
  }

  /**
   * Removes screenshot files no trade, strategy or watchlist stock points at
   * any more. Deleting an entry or importing a journal that already contained
   * it would otherwise leave the image on disk forever.
   */
  private pruneScreenshots(): void {
    const referenced = new Set<string>();
    const collect = (url: string) => {
      const match = /^vt-media:\/\/screenshots\/([a-f0-9-]+\.(?:png|jpg|webp))$/i.exec(url);
      if (match) referenced.add(match[1]);
    };
    for (const trade of this.journalData.trades) {
      for (const url of trade.screenshots ?? []) collect(url);
    }
    for (const strategy of this.strategiesData) {
      for (const shot of strategy.screenshots) collect(shot.url);
    }
    for (const item of this.watchlistData) {
      for (const url of item.screenshots) collect(url);
    }

    let names: string[];
    try {
      names = fs.readdirSync(this.screenshotsDir);
    } catch {
      return;
    }

    for (const name of names) {
      if (referenced.has(name)) continue;
      if (!/^[a-f0-9-]+\.(?:png|jpg|webp)$/i.test(name)) continue;
      try {
        fs.unlinkSync(path.join(this.screenshotsDir, name));
      } catch {
        /* A file still open elsewhere is retried on the next save. */
      }
    }
  }

  /**
   * Writes every vault document in one step, then prunes screenshots once.
   * A backup import needs this: saving the documents one at a time would prune
   * the freshly restored images of the pages that are not saved yet.
   */
  saveVault(vault: {
    journal: JournalData;
    strategies: Strategy[];
    watchlist: WatchItem[];
    settings: Settings;
  }): { journal: JournalData; strategies: Strategy[]; watchlist: WatchItem[]; settings: Settings } {
    const journal: JournalData = {
      trades: vault.journal.trades,
      updatedAt: vault.journal.updatedAt || new Date().toISOString(),
    };
    if (!journal.trades.length && this.journalData.trades.length) {
      try {
        const target = path.join(this.dir, 'journal.json');
        if (fs.existsSync(target)) fs.copyFileSync(target, `${target}.bak`);
      } catch {
        /* A failed safety copy must never block the write itself. */
      }
    }
    const strategies = normalizeStrategies(vault.strategies);
    const watchlist = normalizeWatchlist(vault.watchlist);
    const defaults = defaultSettings();
    const settings: Settings = {
      theme: vault.settings.theme === 'dark' ? 'dark' : 'light',
      currency: isCurrencyCode(vault.settings.currency)
        ? String(vault.settings.currency).toUpperCase()
        : defaults.currency,
      watchlist: vault.settings.watchlist !== false,
      savedSymbols: normalizeSavedSymbols(vault.settings.savedSymbols),
    };

    this.write('journal.json', journal);
    this.write('strategies.json', strategies);
    this.write('watchlist.json', watchlist);
    this.write('settings.json', settings);
    this.journalData = journal;
    this.strategiesData = strategies;
    this.watchlistData = watchlist;
    this.settingsData = settings;
    this.pruneScreenshots();
    return { journal, strategies, watchlist, settings };
  }

  saveSettings(settings: Settings): Settings {
    this.settingsData = {
      theme: settings.theme,
      currency: settings.currency,
      watchlist: settings.watchlist !== false,
      savedSymbols: normalizeSavedSymbols(settings.savedSymbols),
    };
    this.write('settings.json', this.settingsData);
    return this.settingsData;
  }

  /**
   * Deletes everything kept in the vault folder (documents, screenshots,
   * exports, .bak copies and corrupt leftovers), then writes a fresh empty
   * vault with the default settings. Used by "Delete all data".
   */
  deleteAll(): { journal: JournalData; strategies: Strategy[]; watchlist: WatchItem[]; settings: Settings } {
    if (fs.existsSync(this.dir)) {
      for (const entry of fs.readdirSync(this.dir)) {
        fs.rmSync(path.join(this.dir, entry), { recursive: true, force: true });
      }
    }
    privateDir(this.dir);
    privateDir(this.screenshotsDir);
    const settings = defaultSettings();
    const journal: JournalData = { trades: [], updatedAt: new Date().toISOString() };
    this.journalData = journal;
    this.strategiesData = [];
    this.watchlistData = [];
    this.settingsData = settings;
    this.write('journal.json', journal);
    this.write('strategies.json', []);
    this.write('watchlist.json', []);
    this.write('settings.json', settings);
    return {
      journal: this.journalData,
      strategies: this.strategiesData,
      watchlist: this.watchlistData,
      settings: this.settingsData,
    };
  }
}
