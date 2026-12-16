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
  protocol,
  shell,
} from 'electron';
import { isCurrencyCode } from '../shared/currencies';
import { normalizeJournal } from '../shared/defaults';
import type { JournalTransferResult } from '../shared/journalTransfer';
import {
  applyJournalImport,
  parseJournalFolderPayload,
  readJournalFolder,
  writeJournalFolder,
  type ImportedPayload,
} from './journalFolder';
import { JournalStore } from './store';
import type {
  Bootstrap,
  JournalData,
  ScreenshotAttachment,
  Settings,
  Trade,
} from '../shared/types';

const SCREENSHOT_SCHEME = 'vt-media';
const SCREENSHOT_FILE_RE = /^[a-f0-9-]+\.(png|jpg|webp)$/i;
const SCREENSHOT_DATA_RE = /^data:image\/(png|jpeg|webp);base64,([A-Za-z0-9+/=]+)$/;
const SCREENSHOT_LIMIT = 8 * 1024 * 1024;
const JOURNAL_TRADE_LIMIT = 5000;
const IMPORT_FILE_LIMIT = 64 * 1024 * 1024;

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
let store: JournalStore;
let lastWindowReload = 0;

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

async function exportJournalToFolder(): Promise<JournalTransferResult> {
  const journal = store.journal;
  if (!journal.trades.length) {
    return {
      ok: false,
      trades: 0,
      screenshots: 0,
      skipped: 0,
      message: 'The journal is empty — there is nothing to export yet.',
    };
  }

  const result = await dialog.showOpenDialog({
    title: 'Choose where to save the journal folder',
    buttonLabel: 'Save here',
    properties: ['openDirectory', 'createDirectory'],
  });
  if (result.canceled || !result.filePaths.length) {
    return {
      ok: false,
      canceled: true,
      trades: 0,
      screenshots: 0,
      skipped: 0,
      message: 'Export canceled.',
    };
  }

  const written = writeJournalFolder(
    result.filePaths[0],
    journal,
    store.settings,
    store.screenshotsDir,
  );
  return {
    ok: true,
    trades: written.trades,
    screenshots: written.screenshots,
    skipped: 0,
    message: `Exported ${written.trades} trade${written.trades === 1 ? '' : 's'} and ${
      written.screenshots
    } screenshot${written.screenshots === 1 ? '' : 's'} to "${path.basename(written.folder)}".`,
    folder: written.folder,
  };
}

async function importJournalFromFolder(): Promise<JournalTransferResult> {
  const result = await dialog.showOpenDialog({
    title: 'Choose an exported journal folder',
    buttonLabel: 'Import folder',
    properties: ['openDirectory'],
  });
  if (result.canceled || !result.filePaths.length) {
    return {
      ok: false,
      canceled: true,
      trades: 0,
      screenshots: 0,
      skipped: 0,
      message: 'Import canceled.',
    };
  }

  const imported = readJournalFolder(result.filePaths[0]);
  if (!imported) {
    return {
      ok: false,
      trades: 0,
      screenshots: 0,
      skipped: 0,
      message: 'That folder is not a Vault Trade journal export — journal.json is missing.',
    };
  }
  return applyJournalImport(imported, store);
}

/** A journal folder dropped onto the window arrives as text plus base64 media. */
function importJournalFromPayload(input: unknown): JournalTransferResult {
  if (!input || typeof input !== 'object') throw new Error('The dropped folder could not be read.');
  const raw = input as Record<string, unknown>;
  if (typeof raw.journalText !== 'string' || raw.journalText.length > 32 * 1024 * 1024) {
    throw new Error('The dropped folder has no readable journal.json.');
  }
  if (raw.settingsText !== null && typeof raw.settingsText !== 'string') {
    throw new Error('The dropped folder has an unreadable settings.json.');
  }
  if (!Array.isArray(raw.media) || raw.media.length > 5000) {
    throw new Error('The dropped folder has too many screenshots.');
  }
  const media: ImportedPayload['media'] = [];
  for (const entry of raw.media) {
    if (!entry || typeof entry !== 'object') continue;
    const item = entry as Record<string, unknown>;
    if (typeof item.name !== 'string' || typeof item.base64 !== 'string') continue;
    if (item.base64.length > 12 * 1024 * 1024) continue;
    media.push({ name: item.name, base64: item.base64 });
  }

  const imported = parseJournalFolderPayload({
    journalText: raw.journalText,
    settingsText: (raw.settingsText as string | null) ?? null,
    media,
  });
  if (!imported) {
    return {
      ok: false,
      trades: 0,
      screenshots: 0,
      skipped: 0,
      message: 'That dropped folder has no readable journal.json.',
    };
  }
  return applyJournalImport(imported, store);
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

  guarded('vt:journal:export', () => {
    return exportJournalToFolder();
  });
  guarded('vt:journal:import', () => {
    return importJournalFromFolder();
  });
  guarded('vt:journal:import-payload', (_event, input) => {
    return importJournalFromPayload(input);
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
    });
  });

  guarded('vt:open-data', async () => {
    const error = await shell.openPath(store.dir);
    if (error) throw new Error(error);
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
    },
  });

  mainWindow.once('ready-to-show', () => mainWindow?.show());
  mainWindow.webContents.setWindowOpenHandler(() => ({ action: 'deny' }));
  mainWindow.webContents.on('will-navigate', (event) => event.preventDefault());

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
  registerScreenshotProtocol();
  registerIpc();

  // No webview can be attached to any window this app creates.
  app.on('web-contents-created', (_event, contents) => {
    contents.on('will-attach-webview', (event) => event.preventDefault());
  });

  createWindow();

  app.on('activate', () => {
    if (BrowserWindow.getAllWindows().length === 0) createWindow();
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

app.on('window-all-closed', () => {
  if (process.platform !== 'darwin') app.quit();
});
