/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
import fs from 'node:fs';
import { randomUUID } from 'node:crypto';
import path from 'node:path';
import {
  app,
  BrowserWindow,
  dialog,
  ipcMain,
  Menu,
  nativeImage,
  protocol,
  session,
  shell,
  Tray,
} from 'electron';
import { isCurrencyCode } from '../shared/currencies';
import { normalizeJournal, normalizeSavedSymbols } from '../shared/defaults';
import {
  emptyVaultResult,
  vaultArchiveFileName,
  vaultCountsSummary,
  type VaultTransferResult,
} from '../shared/vaultTransfer';
import { normalizeStrategies } from '../shared/playbook';
import { normalizeWatchlist } from '../shared/watchlist';
import { buildDemoRows, demoCountSummary } from '../shared/demoData';
import {
  applyVaultImport,
  importVaultFolderPayload,
  importVaultZipBase64,
  readVaultZipFile,
  writeVaultZip,
} from './vaultArchive';
import { JournalStore } from './store';
import { ReminderService } from './reminders';
import { SyncService, loadSyncDevice } from './syncService';
import type { SyncState } from '../shared/syncState';
import type {
  Bootstrap,
  JournalData,
  PdfSaveResult,
  ScreenshotAttachment,
  Settings,
  Trade,
} from '../shared/types';

const SCREENSHOT_SCHEME = 'vt-media';
const SCREENSHOT_FILE_RE = /^[a-f0-9-]+\.(png|jpg|webp)$/i;
const SCREENSHOT_DATA_RE = /^data:image\/(png|jpeg|webp);base64,([A-Za-z0-9+/=]+)$/;
const SCREENSHOT_LIMIT = 8 * 1024 * 1024;
const JOURNAL_TRADE_LIMIT = 5000;

// One journal per machine: a second copy would write the same documents.
const singleInstance = app.requestSingleInstanceLock();
if (!singleInstance) {
  app.quit();
} else {
  app.on('second-instance', () => {
    if (!mainWindow) return;
    if (mainWindow.isMinimized()) mainWindow.restore();
    mainWindow.show();
    mainWindow.focus();
  });
}

protocol.registerSchemesAsPrivileged([
  {
    scheme: SCREENSHOT_SCHEME,
    privileges: { standard: true, secure: true, supportFetchAPI: true },
  },
]);

let mainWindow: BrowserWindow | null = null;
let tray: Tray | null = null;
let store: JournalStore;
let syncService: SyncService | null = null;
let reminderService: ReminderService | null = null;
let isQuitting = false;
let lastSyncPhase = '';
let lastWindowReload = 0;

// Windows shows toasts for a packaged app only when the process carries the
// same AppUserModelId as its Start Menu shortcut (electron-builder uses appId).
if (process.platform === 'win32') {
  app.setAppUserModelId(app.isPackaged ? 'com.vaulttrade.journal' : process.execPath);
}

// Notification sounds are played by the renderer, also while the window sits
// hidden in the tray, so the page must not wait for a click before playing.
app.commandLine.appendSwitch('autoplay-policy', 'no-user-gesture-required');

function appIconPath(): string {
  return app.isPackaged
    ? path.join(process.resourcesPath, 'icon.png')
    : path.join(__dirname, '../../build/icon.png');
}

/** Brings the journal window back from the tray, minimised or behind other windows. */
function showMainWindow(): void {
  if (!mainWindow || mainWindow.isDestroyed()) {
    createWindow();
    return;
  }
  if (mainWindow.isMinimized()) mainWindow.restore();
  mainWindow.show();
  mainWindow.focus();
  mainWindow.flashFrame(false);
}

/** Tray icon keeps the app (and the reminder clock) alive after the window closes. */
function createTray(): void {
  if (tray) return;
  try {
    const iconPath = appIconPath();
    if (!fs.existsSync(iconPath)) return;
    tray = new Tray(nativeImage.createFromPath(iconPath).resize({ width: 32, height: 32 }));
    tray.setToolTip('Vault Trade Journal — watchlist reminders are on');
    tray.setContextMenu(
      Menu.buildFromTemplate([
        { label: 'Open Vault Trade Journal', click: () => showMainWindow() },
        { type: 'separator' },
        {
          label: 'Quit',
          click: () => {
            isQuitting = true;
            app.quit();
          },
        },
      ]),
    );
    tray.on('click', () => showMainWindow());
    tray.on('double-click', () => showMainWindow());
  } catch (error) {
    console.error('[vault-trade] tray icon could not be created:', error);
    tray = null;
  }
}

/**
 * Only this window's own document may call the main process. The renderer is
 * sandboxed and cannot navigate, but an injected document must not inherit the
 * bridge and reach the journal on disk.
 */
const DEV_SERVER_URL = process.env.VITE_DEV_SERVER_URL ?? '';

function isLoopbackDevUrl(value: string): boolean {
  try {
    const url = new URL(value);
    if (url.protocol !== 'http:' && url.protocol !== 'https:') return false;
    return url.hostname === '127.0.0.1' || url.hostname === 'localhost' || url.hostname === '[::1]';
  } catch {
    return false;
  }
}

function isTrustedRendererDocument(url: string): boolean {
  if (!url) return false;
  if (url.startsWith('file://')) return true;
  if (!DEV_SERVER_URL || !isLoopbackDevUrl(DEV_SERVER_URL)) return false;
  try {
    return new URL(url).origin === new URL(DEV_SERVER_URL).origin;
  } catch {
    return false;
  }
}

/** Null when the call came from our own window, otherwise why it did not. */
function senderProblem(event: Electron.IpcMainInvokeEvent): string | null {
  const contents = mainWindow?.webContents;
  if (!contents || contents.isDestroyed()) return 'the window is not available';
  if (event.sender !== contents) return 'the sender is not this window';
  const frame = event.senderFrame;
  if (!frame) return null;
  if (frame !== contents.mainFrame) return 'the sender is a subframe';
  if (!isTrustedRendererDocument(frame.url)) {
    return `the document was loaded from ${frame.url.slice(0, 80) || 'an unknown URL'}`;
  }
  return null;
}

function screenshotMime(name: string): string {
  return name.toLowerCase().endsWith('.png') ? 'image/png' : 'image/webp';
}

function registerScreenshotProtocol(): void {
  protocol.handle(SCREENSHOT_SCHEME, (request) => {
    try {
      const url = new URL(request.url);
      if (url.hostname !== 'screenshots') return new Response('Not found', { status: 404 });
      const name = path.basename(url.pathname);
      if (!SCREENSHOT_FILE_RE.test(name)) return new Response('Not found', { status: 404 });
      const target = path.join(store.screenshotsDir, name);
      const file = fs.readFileSync(target);
      return new Response(new Uint8Array(file), {
        headers: { 'Content-Type': screenshotMime(name), 'Cache-Control': 'no-store' },
      });
    } catch {
      return new Response('Not found', { status: 404 });
    }
  });
}

async function exportVaultBackup(): Promise<VaultTransferResult> {
  const hasData =
    store.journal.trades.length > 0 || store.strategies.length > 0 || store.watchlist.length > 0;
  if (!hasData) {
    return emptyVaultResult('This vault is empty — there is nothing to export yet.');
  }

  const options: Electron.SaveDialogOptions = {
    title: 'Save vault backup',
    defaultPath: path.join(app.getPath('documents'), vaultArchiveFileName()),
    buttonLabel: 'Save backup',
    filters: [{ name: 'Vault Trade backup (ZIP)', extensions: ['zip'] }],
  };
  const result = mainWindow
    ? await dialog.showSaveDialog(mainWindow, options)
    : await dialog.showSaveDialog(options);
  if (result.canceled || !result.filePath) return emptyVaultResult('Export canceled.', true);

  let target = result.filePath;
  if (!target.toLowerCase().endsWith('.zip')) target = `${target}.zip`;
  try {
    const written = writeVaultZip(store, target, app.getVersion());
    const counts = written.manifest.counts;
    return {
      ok: true,
      message: `Exported ${vaultCountsSummary(counts)} to "${path.basename(target)}".${
        written.missingMedia
          ? ` ${written.missingMedia} screenshot${written.missingMedia === 1 ? '' : 's'} could not be read and were left out.`
          : ''
      }`,
      trades: counts.trades,
      strategies: counts.strategies,
      watchlist: counts.watchlist,
      screenshots: counts.screenshots,
      skippedTrades: 0,
      skippedStrategies: 0,
      skippedWatchlist: 0,
      path: target,
    };
  } catch (error) {
    return emptyVaultResult(
      `The backup could not be saved: ${error instanceof Error ? error.message : String(error)}`,
    );
  }
}

async function importVaultBackup(): Promise<VaultTransferResult> {
  const options: Electron.OpenDialogOptions = {
    title: 'Choose a Vault Trade backup',
    buttonLabel: 'Import backup',
    properties: ['openFile'],
    filters: [{ name: 'Vault Trade backup (ZIP)', extensions: ['zip'] }],
  };
  const result = mainWindow
    ? await dialog.showOpenDialog(mainWindow, options)
    : await dialog.showOpenDialog(options);
  if (result.canceled || !result.filePaths.length) return emptyVaultResult('Import canceled.', true);
  const parsed = await readVaultZipFile(result.filePaths[0]);
  if (!parsed.vault) return emptyVaultResult(parsed.error);
  return applyVaultImport(parsed.vault, store);
}

function registerIpc(): void {
  const nativeHandle = ipcMain.handle.bind(ipcMain);
  const guarded = (
    channel: string,
    handler: (event: Electron.IpcMainInvokeEvent, ...args: unknown[]) => unknown,
  ) => {
    nativeHandle(channel, async (event, ...args) => {
      const problem = senderProblem(event);
      if (problem) throw new Error(`Refused ${channel}: ${problem}.`);
      return handler(event, ...args);
    });
  };

  guarded('vt:bootstrap', (): Bootstrap => {
    return {
      mode: 'native',
      appVersion: app.getVersion(),
      dataDir: store.dir,
      journal: store.journal,
      settings: store.settings,
      strategies: store.strategies,
      watchlist: store.watchlist,
    };
  });

  guarded('vt:journal:save', (_event, input): JournalData => {
    if (!Array.isArray(input)) throw new Error('The journal must be a list of trades.');
    if (input.length > JOURNAL_TRADE_LIMIT) {
      throw new Error(`A journal holds at most ${JOURNAL_TRADE_LIMIT} trades.`);
    }
    const journal = normalizeJournal({
      trades: input as Trade[],
      updatedAt: new Date().toISOString(),
    });
    return store.saveJournal(journal.trades);
  });

  guarded('vt:journal:screenshots', (_event, input): ScreenshotAttachment[] => {
    if (!Array.isArray(input) || !input.length) {
      throw new Error('The screenshot payload is missing.');
    }
    if (input.length > 100) throw new Error('Too many screenshots in one save.');

    // Validate every image before touching the vault, so one bad entry cannot
    // leave the earlier files of a rejected set behind.
    const prepared: Array<{ buffer: Buffer; ext: string }> = [];
    for (const item of input) {
      if (typeof item !== 'string') throw new Error('The screenshot payload is missing.');
      const match = SCREENSHOT_DATA_RE.exec(item);
      if (!match) throw new Error('Screenshots must be PNG, JPEG, or WebP images.');
      const buffer = Buffer.from(match[2], 'base64');
      if (!buffer.length || buffer.length > SCREENSHOT_LIMIT) {
        throw new Error('One of those screenshots is too large to store.');
      }
      prepared.push({ buffer, ext: match[1] === 'jpeg' ? 'jpg' : match[1] });
    }

    const written: string[] = [];
    try {
      for (const image of prepared) {
        const name = `${randomUUID()}.${image.ext}`;
        fs.writeFileSync(path.join(store.screenshotsDir, name), image.buffer, { mode: 0o600 });
        written.push(name);
      }
    } catch (error) {
      for (const name of written) {
        try {
          fs.unlinkSync(path.join(store.screenshotsDir, name));
        } catch {
          /* Best effort; the next journal save prunes what remains. */
        }
      }
      throw error;
    }

    return written.map((name) => ({ url: `vt-media://screenshots/${name}` }));
  });

  guarded('vt:vault:export', () => {
    return exportVaultBackup();
  });
  guarded('vt:vault:import', () => {
    return importVaultBackup();
  });
  guarded('vt:vault:import-zip', (_event, input) => {
    return importVaultZipBase64(input, store);
  });
  guarded('vt:vault:import-folder', (_event, input) => {
    return importVaultFolderPayload(input, store);
  });

  guarded('vt:settings:save', (_event, input): Settings => {
    if (!input || typeof input !== 'object') throw new Error('Settings are missing.');
    const raw = input as Record<string, unknown>;
    if (raw.theme !== 'dark' && raw.theme !== 'light') {
      throw new Error('Theme must be dark or light.');
    }
    if (!isCurrencyCode(raw.currency)) throw new Error('That display currency is not supported.');
    return store.saveSettings({
      theme: raw.theme,
      currency: String(raw.currency).toUpperCase(),
      watchlist: raw.watchlist !== false,
      savedSymbols: normalizeSavedSymbols(raw.savedSymbols),
    });
  });

  guarded('vt:strategies:save', (_event, input) => {
    if (!Array.isArray(input)) throw new Error('The playbook must be a list of strategies.');
    return store.saveStrategies(normalizeStrategies(input));
  });

  guarded('vt:watchlist:save', (_event, input) => {
    if (!Array.isArray(input)) throw new Error('The watchlist must be a list of stocks.');
    return store.saveWatchlist(normalizeWatchlist(input));
  });

  guarded('vt:pdf:save', async (_event, name, data): Promise<PdfSaveResult> => {
    const base = typeof name === 'string' ? path.basename(name).replace(/[^a-z0-9._ -]/gi, '') : '';
    const fileName = base.toLowerCase().endsWith('.pdf') ? base.slice(0, 120) : `${base.slice(0, 116)}.pdf`;
    if (!fileName || fileName === '.pdf') throw new Error('The PDF file name is missing.');
    const view =
      data instanceof Uint8Array
        ? data
        : ArrayBuffer.isView(data)
          ? new Uint8Array(data.buffer, data.byteOffset, data.byteLength)
          : null;
    if (!view || !view.length) throw new Error('The PDF document is empty.');
    if (view.length > 128 * 1024 * 1024) throw new Error('That PDF is too large to save.');
    const options: Electron.SaveDialogOptions = {
      title: 'Save PDF',
      defaultPath: fileName,
      buttonLabel: 'Save PDF',
      filters: [{ name: 'PDF document', extensions: ['pdf'] }],
    };
    const result = mainWindow
      ? await dialog.showSaveDialog(mainWindow, options)
      : await dialog.showSaveDialog(options);
    if (result.canceled || !result.filePath) return { saved: false, canceled: true };
    fs.writeFileSync(result.filePath, Buffer.from(view));
    return { saved: true, path: result.filePath };
  });

  guarded('vt:image:read', (_event, url): string => {
    if (typeof url !== 'string') throw new Error('The image reference is missing.');
    if (/^data:image\/(png|jpeg|webp);base64,[A-Za-z0-9+/=]+$/.test(url)) return url;
    const match = /^vt-media:\/\/screenshots\/([a-f0-9-]+\.(png|jpg|webp))$/i.exec(url);
    if (!match) throw new Error('That image is not a stored vault image.');
    const file = fs.readFileSync(path.join(store.screenshotsDir, match[1]));
    const mime = screenshotMime(match[1]);
    return `data:${mime};base64,${file.toString('base64')}`;
  });

  guarded('vt:open-data', async () => {
    const error = await shell.openPath(store.dir);
    if (error) throw new Error(error);
  });

  guarded('vt:reminder:test', () => {
    if (!reminderService) return { ok: false, error: 'Reminders are not ready yet.' };
    return reminderService.test();
  });

  guarded('vt:demo:load', (): VaultTransferResult => {
    const base = new Date();
    const demo = buildDemoRows(base);
    const tradeIds = new Set(store.journal.trades.map((trade) => trade.id));
    const strategyIds = new Set(store.strategies.map((strategy) => strategy.id));
    const watchIds = new Set(store.watchlist.map((item) => item.id));
    const watchSymbols = new Set(store.watchlist.map((item) => item.symbol));
    const trades = demo.trades.filter((trade) => !tradeIds.has(trade.id));
    const strategies = demo.strategies.filter((strategy) => !strategyIds.has(strategy.id));
    const watchlist = demo.watchlist.filter(
      (item) => !watchIds.has(item.id) && !watchSymbols.has(item.symbol),
    );
    if (!trades.length && !strategies.length && !watchlist.length) {
      return emptyVaultResult('The sample vault is already loaded.');
    }
    try {
      const saved = store.saveVault({
        journal: { trades: [...store.journal.trades, ...trades], updatedAt: new Date().toISOString() },
        strategies: [...store.strategies, ...strategies],
        watchlist: [...store.watchlist, ...watchlist],
        settings: store.settings,
      });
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
        journal: saved.journal,
        strategiesData: saved.strategies,
        watchlistData: saved.watchlist,
      };
    } catch (error) {
      return emptyVaultResult(
        `The sample data could not be saved: ${error instanceof Error ? error.message : String(error)}`
      );
    }
  });

  guarded('vt:vault:delete-all', async (): Promise<VaultTransferResult> => {
    try {
      // Stop any running sync first so a transfer cannot write data back in.
      if (syncService) await syncService.cancel();
      const fresh = store.deleteAll();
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
        journal: fresh.journal,
        settings: fresh.settings,
        strategiesData: fresh.strategies,
        watchlistData: fresh.watchlist,
      };
    } catch (error) {
      return emptyVaultResult(
        `All data could not be deleted: ${error instanceof Error ? error.message : String(error)}`,
      );
    }
  });

  const getSync = (): SyncService => {
    if (!syncService) throw new Error('Sync is not ready yet.');
    return syncService;
  };
  guarded('vt:sync:state', () => getSync().getState());
  guarded('vt:sync:start-lan', async (_event, input) => {
    const service = getSync();
    await service.startLan(input !== false);
    return service.getState();
  });
  guarded('vt:sync:select', async (_event, input) => {
    if (typeof input !== 'string' || !input) throw new Error('Choose a device to sync with.');
    await getSync().selectPeer(input);
  });
  guarded('vt:sync:start-qr', async (_event, input) => {
    const service = getSync();
    await service.startQrHost(input !== false);
    return service.getState();
  });
  guarded('vt:sync:confirm-guest', async (_event, input) => {
    await getSync().confirmGuest(input === true);
  });
  guarded('vt:sync:scan-qr', async (_event, input) => {
    if (typeof input !== 'string' || !input || input.length > 4096) {
      throw new Error('That QR code is not a Vault Trade invite.');
    }
    await getSync().scanQr(input);
  });
  guarded('vt:sync:cancel', async () => {
    await getSync().cancel();
  });
  guarded('vt:sync:reset', async () => {
    getSync().reset();
  });
}

function createWindow(): void {
  // The packaged app takes its icon from electron-builder; this is what the
  // taskbar and window switcher show when running from the source tree.
  const iconPath = path.join(__dirname, '../../build/icon.png');
  mainWindow = new BrowserWindow({
    width: 1440,
    height: 920,
    minWidth: 1040,
    minHeight: 700,
    show: false,
    backgroundColor: store.settings.theme === 'light' ? '#F8FAFC' : '#0A0D12',
    title: 'Vault Trade Journal',
    ...(fs.existsSync(iconPath) ? { icon: iconPath } : {}),
    autoHideMenuBar: true,
    webPreferences: {
      preload: path.join(__dirname, 'preload.js'),
      contextIsolation: true,
      nodeIntegration: false,
      sandbox: true,
      webSecurity: true,
      // Keep timers and audio running while the window is hidden in the tray.
      backgroundThrottling: false,
    },
  });

  mainWindow.once('ready-to-show', () => mainWindow?.show());
  mainWindow.webContents.setWindowOpenHandler(() => ({ action: 'deny' }));
  mainWindow.webContents.on('will-navigate', (event) => event.preventDefault());
  // Closing the window hides it to the tray so reminders keep firing; Quit
  // from the tray menu (or the OS) really exits. Without a tray icon the app
  // closes normally, so the window can never get lost.
  mainWindow.on('close', (event) => {
    if (isQuitting || !tray) return;
    event.preventDefault();
    mainWindow?.hide();
  });
  mainWindow.on('focus', () => mainWindow?.flashFrame(false));

  const devUrl = process.env.VITE_DEV_SERVER_URL;
  if (devUrl && isLoopbackDevUrl(devUrl)) {
    void mainWindow.loadURL(devUrl);
  } else {
    void mainWindow.loadFile(path.join(__dirname, '../../dist/index.html'));
  }

  mainWindow.on('closed', () => {
    mainWindow = null;
  });
}

app.whenReady().then(() => {
  if (!singleInstance) return;
  Menu.setApplicationMenu(null);
  store = new JournalStore(app.getPath('userData'));
  reminderService = new ReminderService({
    store,
    onFired: (event) => {
      if (mainWindow && !mainWindow.isDestroyed()) mainWindow.webContents.send('vt:reminder:fired', event);
    },
    onOpen: () => showMainWindow(),
    onSound: () => {
      if (mainWindow && !mainWindow.isDestroyed()) mainWindow.webContents.send('vt:notification:sound');
    },
  });
  syncService = new SyncService(
    store,
    loadSyncDevice(app.getPath('userData')),
    (state: SyncState) => {
      if (mainWindow && !mainWindow.isDestroyed()) mainWindow.webContents.send('vt:sync:state', state);
      // Another device asked to sync: never leave the request waiting unseen
      // in a minimised or hidden window.
      if (state.phase === 'confirming' && lastSyncPhase !== 'confirming') {
        showMainWindow();
        mainWindow?.flashFrame(true);
        const who = state.peer?.deviceName || 'Another device';
        reminderService?.announceSyncRequest(
          'Sync request',
          `${who} wants to sync with this vault. Choose Accept & sync in Vault Trade.`,
        );
      }
      lastSyncPhase = state.phase;
    },
  );
  // The camera scanner needs media access, but only for this window.
  session.defaultSession.setPermissionCheckHandler((webContents, permission) => {
    return permission === 'media' && Boolean(mainWindow) && webContents === mainWindow?.webContents;
  });
  session.defaultSession.setPermissionRequestHandler((webContents, permission, callback) => {
    callback(permission === 'media' && Boolean(mainWindow) && webContents === mainWindow?.webContents);
  });
  registerScreenshotProtocol();
  registerIpc();

  // No webview can be attached to any window this app creates.
  app.on('web-contents-created', (_event, contents) => {
    contents.on('will-attach-webview', (event) => event.preventDefault());
  });

  createWindow();
  createTray();
  reminderService.start();

  app.on('activate', () => {
    showMainWindow();
  });
});

// A render crash must not leave the window blank: record nothing sensitive,
// reload once, and keep the journal on disk untouched.
app.on('render-process-gone', () => {
  if (Date.now() - lastWindowReload > 15_000) {
    lastWindowReload = Date.now();
    setTimeout(() => {
      if (mainWindow && !mainWindow.isDestroyed()) mainWindow.reload();
    }, 600);
  }
});

process.on('unhandledRejection', (reason) => {
  console.error('[vault-trade] unhandled rejection:', reason);
});

process.on('uncaughtException', (error) => {
  console.error('[vault-trade] uncaught exception:', error);
});

app.on('before-quit', () => {
  isQuitting = true;
  reminderService?.stop();
  syncService?.dispose();
});

app.on('window-all-closed', () => {
  // With a tray icon the app keeps running (hidden) so reminders still fire;
  // without one it exits like before so the process cannot get stuck.
  if (process.platform === 'darwin' || tray) return;
  syncService?.dispose();
  reminderService?.stop();
  app.quit();
});
