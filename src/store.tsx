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
import type { JournalTransferResult } from '../shared/journalTransfer';
import type {
  Bootstrap,
  FolderImportPayload,
  JournalData,
  RuntimeMode,
  Settings,
  Trade,
} from '../shared/types';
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
  exportJournal: () => Promise<void>;
  importJournal: () => Promise<void>;
  importJournalPayload: (payload: FolderImportPayload) => Promise<void>;
  attachScreenshots: (dataUrls: string[]) => Promise<string[] | null>;
  updateSettings: (patch: Partial<Settings>) => Promise<boolean>;
  openDataFolder: () => Promise<void>;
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

  /** Applies the authoritative journal and settings a transfer returned. */
  const applyTransfer = useCallback(
    (result: JournalTransferResult) => {
      if (result.journal) {
        journalRef.current = result.journal;
        setJournal(result.journal);
      }
      if (result.settings) {
        settingsRef.current = result.settings;
        setSettings(result.settings);
      }
      if (result.ok) notify(result.message, 'success');
      else if (!result.canceled) notify(result.message, 'info');
    },
    [notify],
  );

  const exportJournal = useCallback(async () => {
    try {
      applyTransfer(await getApi().exportJournal());
    } catch (exportError) {
      notify(messageOf(exportError), 'error');
    }
  }, [applyTransfer, notify]);

  const importJournal = useCallback(async () => {
    try {
      applyTransfer(await getApi().importJournal());
    } catch (importError) {
      notify(messageOf(importError), 'error');
    }
  }, [applyTransfer, notify]);

  const importJournalPayload = useCallback(
    async (payload: FolderImportPayload) => {
      try {
        applyTransfer(await getApi().importJournalPayload(payload));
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

  const actions = useMemo<VaultActions>(
    () => ({
      saveTrades,
      exportJournal,
      importJournal,
      importJournalPayload,
      attachScreenshots,
      updateSettings,
      openDataFolder,
      notify,
    }),
    [
      saveTrades,
      exportJournal,
      importJournal,
      importJournalPayload,
      attachScreenshots,
      updateSettings,
      openDataFolder,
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
