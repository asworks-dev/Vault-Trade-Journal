/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
import fs from 'node:fs';
import path from 'node:path';
import { isCurrencyCode } from '../shared/currencies';
import { defaultSettings, normalizeJournal } from '../shared/defaults';
import type { JournalData, Settings, Trade } from '../shared/types';
import { privateDir, privateFile, writePrivate } from './localFile';

/**
 * Local-only document store for the journal build. Two files: trades and the
 * two display preferences. Writes are atomic and owner-only; nothing leaves
 * this machine.
 */
export class JournalStore {
  readonly dir: string;
  readonly screenshotsDir: string;
  private journalData: JournalData;
  private settingsData: Settings;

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
    };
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

  /**
   * Removes screenshot files no trade points at any more. Deleting a trade or
   * importing a journal that already contained it would otherwise leave the
   * image on disk forever.
   */
  private pruneScreenshots(): void {
    const referenced = new Set<string>();
    for (const trade of this.journalData.trades) {
      for (const url of trade.screenshots ?? []) {
        const match = /^vt-media:\/\/screenshots\/([a-f0-9-]+\.(?:png|jpg|webp))$/i.exec(url);
        if (match) referenced.add(match[1]);
      }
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

  saveSettings(settings: Settings): Settings {
    this.settingsData = settings;
    this.write('settings.json', this.settingsData);
    return this.settingsData;
  }
}
