/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
import {
  createContext,
  useCallback,
  useContext,
  useEffect,
  useMemo,
  useRef,
  useState,
  type ReactNode,
} from 'react';
import { defaultSettings, normalizeJournal, uid } from '../shared/defaults';
import { normalizeStrategies } from '../shared/playbook';
import type { Strategy } from '../shared/playbook';
import type {
  Bootstrap,
  JournalData,
  PdfSaveResult,
  RuntimeMode,
  Settings,
  Trade,
} from '../shared/types';
import type { SyncVaultUpdate } from '../shared/syncState';
import type { VaultFolderPayload, VaultTransferResult } from '../shared/vaultTransfer';
import { normalizeWatchlist } from '../shared/watchlist';
import type { WatchItem } from '../shared/watchlist';
import { getApi } from './services/api';
import { setDisplayCurrency } from './services/format';

export type ToastTone = 'success' | 'error' | 'info';

export interface ToastState {
  id: string;
  message: string;
  tone: ToastTone;
}

export interface VaultActions {
  /** Boolean results mean "it is on disk"; the caller must not claim success otherwise. */
  saveTrades: (trades: Trade[]) => Promise<boolean>;
  exportVault: () => Promise<void>;
  importVault: () => Promise<void>;
  importVaultZip: (base64: string) => Promise<void>;
  importVaultFolder: (payload: VaultFolderPayload) => Promise<void>;
  attachScreenshots: (dataUrls: string[]) => Promise<string[] | null>;
  updateSettings: (patch: Partial<Settings>) => Promise<boolean>;
  openDataFolder: () => Promise<void>;
  saveStrategies: (strategies: Strategy[]) => Promise<boolean>;
  saveWatchlist: (items: WatchItem[]) => Promise<boolean>;
  savePdf: (fileName: string, data: Uint8Array) => Promise<PdfSaveResult | null>;
  readImage: (url: string) => Promise<string | null>;
  /** Applies the merged vault a finished sync returned to the screen. */
  applySyncVault: (vault: SyncVaultUpdate) => void;
  /** Applies the watchlist the main process saved after a reminder fired. */
  applyWatchlist: (items: WatchItem[]) => void;
  /** Loads the built-in December 2026 sample vault. */
  loadDemoData: () => Promise<void>;
  /** Deletes every trade, strategy, watchlist stock, screenshot and preference. */
  deleteAllData: () => Promise<boolean>;
  notify: (message: string, tone?: ToastTone) => void;
}

interface VaultContextValue {
  ready: boolean;
  error: string | null;
  mode: RuntimeMode;
  appVersion: string;
  dataDir: string;
  journal: JournalData;
  settings: Settings;
  strategies: Strategy[];
  watchlist: WatchItem[];
  toast: ToastState | null;
  actions: VaultActions;
}

function messageOf(error: unknown): string {
  const raw = error instanceof Error ? error.message : String(error);
  return raw.replace(/^Error invoking remote method '[^']+': (Error: )?/, '');
}

const VaultContext = createContext<VaultContextValue | null>(null);

export function VaultProvider({ children }: { children: ReactNode }) {
  const [journal, setJournal] = useState<JournalData>({
    trades: [],
    updatedAt: new Date().toISOString(),
  });
  const [settings, setSettings] = useState<Settings>(defaultSettings);
  const [strategies, setStrategies] = useState<Strategy[]>([]);
  const [watchlist, setWatchlist] = useState<WatchItem[]>([]);
  const [ready, setReady] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [mode, setMode] = useState<RuntimeMode>('preview');
  const [appVersion, setAppVersion] = useState('');
  const [dataDir, setDataDir] = useState('');
  const [toast, setToast] = useState<ToastState | null>(null);

  const journalRef = useRef(journal);
  journalRef.current = journal;
  const settingsRef = useRef(settings);
  settingsRef.current = settings;
  const strategiesRef = useRef(strategies);
  strategiesRef.current = strategies;
  const watchlistRef = useRef(watchlist);
  watchlistRef.current = watchlist;
  // Money is formatted from the account currency the user picked.
  setDisplayCurrency(settings.currency);
  const toastTimer = useRef<number | null>(null);

  const notify = useCallback((message: string, tone: ToastTone = 'info') => {
    if (toastTimer.current) window.clearTimeout(toastTimer.current);
    setToast({ id: uid('toast'), message, tone });
    toastTimer.current = window.setTimeout(() => setToast(null), 3400);
  }, []);

  const hydrate = useCallback((bootstrap: Bootstrap) => {
    journalRef.current = normalizeJournal(bootstrap.journal);
    setJournal(journalRef.current);
    const nextSettings = { ...defaultSettings(), ...bootstrap.settings };
    settingsRef.current = nextSettings;
    setSettings(nextSettings);
    strategiesRef.current = normalizeStrategies(bootstrap.strategies);
    setStrategies(strategiesRef.current);
    watchlistRef.current = normalizeWatchlist(bootstrap.watchlist);
    setWatchlist(watchlistRef.current);
    setMode(bootstrap.mode);
    setAppVersion(bootstrap.appVersion);
    setDataDir(bootstrap.dataDir);
    setReady(true);
  }, []);

  useEffect(() => {
    let cancelled = false;
    getApi()
      .bootstrap()
      .then((bootstrap) => {
        if (!cancelled) hydrate(bootstrap);
      })
      .catch((bootstrapError) => {
        if (!cancelled) setError(messageOf(bootstrapError));
      });
    return () => {
      cancelled = true;
      if (toastTimer.current) window.clearTimeout(toastTimer.current);
    };
  }, [hydrate]);

  const saveTrades = useCallback(
    async (trades: Trade[]): Promise<boolean> => {
      const prior = journalRef.current;
      const local: JournalData = { trades, updatedAt: new Date().toISOString() };
      journalRef.current = local;
      setJournal(local);
      try {
        const saved = await getApi().saveJournal(trades);
        journalRef.current = saved;
        setJournal(saved);
        return true;
      } catch (saveError) {
        // A write that failed must not leave the new list on screen as if it
        // had been saved; it would vanish at the next launch.
        journalRef.current = prior;
        setJournal((current) => (current.updatedAt === local.updatedAt ? prior : current));
        notify(messageOf(saveError), 'error');
        return false;
      }
    },
    [notify],
  );

  const updateSettings = useCallback(
    async (patch: Partial<Settings>): Promise<boolean> => {
      const prior = settingsRef.current;
      const next: Settings = { ...prior, ...patch };
      settingsRef.current = next;
      setSettings(next);
      try {
        const saved = await getApi().saveSettings(next);
        settingsRef.current = saved;
        setSettings(saved);
        return true;
      } catch (saveError) {
        settingsRef.current = prior;
        setSettings((current) => (current === next ? prior : current));
        notify(messageOf(saveError), 'error');
        return false;
      }
    },
    [notify],
  );

  /** Applies the authoritative vault a transfer returned (all pages). */
  const applyTransfer = useCallback(
    (result: VaultTransferResult) => {
      if (result.journal) {
        journalRef.current = result.journal;
        setJournal(result.journal);
      }
      if (result.settings) {
        settingsRef.current = result.settings;
        setSettings(result.settings);
      }
      if (result.strategiesData) {
        strategiesRef.current = result.strategiesData;
        setStrategies(result.strategiesData);
      }
      if (result.watchlistData) {
        watchlistRef.current = result.watchlistData;
        setWatchlist(result.watchlistData);
      }
      if (result.ok) notify(result.message, 'success');
      else if (!result.canceled) notify(result.message, 'info');
    },
    [notify],
  );

  const exportVault = useCallback(async () => {
    try {
      applyTransfer(await getApi().exportVault());
    } catch (exportError) {
      notify(messageOf(exportError), 'error');
    }
  }, [applyTransfer, notify]);

  const importVault = useCallback(async () => {
    try {
      applyTransfer(await getApi().importVault());
    } catch (importError) {
      notify(messageOf(importError), 'error');
    }
  }, [applyTransfer, notify]);

  const importVaultZip = useCallback(
    async (base64: string) => {
      try {
        applyTransfer(await getApi().importVaultZip(base64));
      } catch (importError) {
        notify(messageOf(importError), 'error');
      }
    },
    [applyTransfer, notify],
  );

  const importVaultFolder = useCallback(
    async (payload: VaultFolderPayload) => {
      try {
        applyTransfer(await getApi().importVaultFolder(payload));
      } catch (importError) {
        notify(messageOf(importError), 'error');
      }
    },
    [applyTransfer, notify],
  );

  const attachScreenshots = useCallback(
    async (dataUrls: string[]) => {
      try {
        const saved = await getApi().attachScreenshots(dataUrls);
        return saved.map((entry) => entry.url);
      } catch (saveError) {
        notify(messageOf(saveError), 'error');
        return null;
      }
    },
    [notify],
  );

  const openDataFolder = useCallback(async () => {
    try {
      await getApi().openDataFolder();
    } catch (openError) {
      notify(messageOf(openError), 'error');
    }
  }, [notify]);

  const saveStrategies = useCallback(
    async (next: Strategy[]): Promise<boolean> => {
      const prior = strategiesRef.current;
      strategiesRef.current = next;
      setStrategies(next);
      try {
        const saved = await getApi().saveStrategies(next);
        strategiesRef.current = saved;
        setStrategies(saved);
        return true;
      } catch (saveError) {
        // A failed write rolls the playbook back, so nothing on screen was lost.
        strategiesRef.current = prior;
        setStrategies(prior);
        notify(messageOf(saveError), 'error');
        return false;
      }
    },
    [notify],
  );

  const saveWatchlist = useCallback(
    async (next: WatchItem[]): Promise<boolean> => {
      const prior = watchlistRef.current;
      watchlistRef.current = next;
      setWatchlist(next);
      try {
        const saved = await getApi().saveWatchlist(next);
        watchlistRef.current = saved;
        setWatchlist(saved);
        return true;
      } catch (saveError) {
        watchlistRef.current = prior;
        setWatchlist(prior);
        notify(messageOf(saveError), 'error');
        return false;
      }
    },
    [notify],
  );

  const savePdf = useCallback(
    async (fileName: string, data: Uint8Array): Promise<PdfSaveResult | null> => {
      try {
        return await getApi().savePdf(fileName, data);
      } catch (saveError) {
        notify(messageOf(saveError), 'error');
        return null;
      }
    },
    [notify],
  );

  const readImage = useCallback(async (url: string): Promise<string | null> => {
    try {
      return await getApi().readImage(url);
    } catch {
      return null;
    }
  }, []);

  const applySyncVault = useCallback((vault: SyncVaultUpdate) => {
    journalRef.current = vault.journal;
    setJournal(vault.journal);
    settingsRef.current = vault.settings;
    setSettings(vault.settings);
    strategiesRef.current = vault.strategies;
    setStrategies(vault.strategies);
    watchlistRef.current = vault.watchlist;
    setWatchlist(vault.watchlist);
  }, []);

  const applyWatchlist = useCallback((items: WatchItem[]) => {
    const next = normalizeWatchlist(items);
    watchlistRef.current = next;
    setWatchlist(next);
  }, []);

  const loadDemoData = useCallback(async () => {
    try {
      applyTransfer(await getApi().loadDemoData());
    } catch (demoError) {
      notify(messageOf(demoError), 'error');
    }
  }, [applyTransfer, notify]);

  const deleteAllData = useCallback(async (): Promise<boolean> => {
    try {
      const result = await getApi().deleteAllData();
      applyTransfer(result);
      return result.ok;
    } catch (deleteError) {
      notify(messageOf(deleteError), 'error');
      return false;
    }
  }, [applyTransfer, notify]);

  const actions = useMemo<VaultActions>(
    () => ({
      saveTrades,
      exportVault,
      importVault,
      importVaultZip,
      importVaultFolder,
      attachScreenshots,
      updateSettings,
      openDataFolder,
      saveStrategies,
      saveWatchlist,
      savePdf,
      readImage,
      applySyncVault,
      applyWatchlist,
      loadDemoData,
      deleteAllData,
      notify,
    }),
    [
      saveTrades,
      exportVault,
      importVault,
      importVaultZip,
      importVaultFolder,
      attachScreenshots,
      updateSettings,
      openDataFolder,
      saveStrategies,
      saveWatchlist,
      savePdf,
      readImage,
      applySyncVault,
      applyWatchlist,
      loadDemoData,
      deleteAllData,
      notify,
    ],
  );

  const value: VaultContextValue = {
    ready,
    error,
    mode,
    appVersion,
    dataDir,
    journal,
    settings,
    strategies,
    watchlist,
    toast,
    actions,
  };

  return <VaultContext.Provider value={value}>{children}</VaultContext.Provider>;
}

export function useVault(): VaultContextValue {
  const context = useContext(VaultContext);
  if (!context) throw new Error('useVault must be used within VaultProvider');
  return context;
}
