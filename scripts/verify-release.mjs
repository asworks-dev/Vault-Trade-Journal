#!/usr/bin/env node
/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 *
 * Release verification gates for Vault Trade Journal 2.3.7.
 *
 * Usage:
 *   node scripts/verify-release.mjs source
 *   node scripts/verify-release.mjs docs
 *   node scripts/verify-release.mjs build
 *   node scripts/verify-release.mjs assets
 *   node scripts/verify-release.mjs runtime
 *   node scripts/verify-release.mjs live-data
 */
import { spawn, spawnSync } from 'node:child_process';
import crypto from 'node:crypto';
import fs from 'node:fs';
import { createRequire } from 'node:module';
import net from 'node:net';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { inflateRawSync } from 'node:zlib';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const VERSION = '2.3.7';
const MOBILE_VERSION = '3.1.9';
const MOBILE_VERSION_CODE = 13;
const INSTALLER = `Vault-Trade-Journal-Setup-${VERSION}.exe`;
const MSI = `Vault-Trade-Journal-${VERSION}-win-x64.msi`;
const PORTABLE = `Vault-Trade-Journal-${VERSION}-win-x64.zip`;
const SOURCE_TAR = `Vault-Trade-Journal-${VERSION}-source.tar.gz`;
const SUMS = 'SHA256SUMS.txt';
const RELEASE_ASSETS = [INSTALLER, MSI, PORTABLE, SOURCE_TAR];
// Curated desktop documentation photos (github photos/) embedded in README.md.
const PHOTOS = [
  'hero.png',
  'trading-journal.png',
  'all-time-analysis.png',
  'consistency.png',
  'playbook.png',
  'watchlist.png',
  'sync.png',
  'settings.png',
];
// Curated mobile documentation photos embedded in both READMEs.
const MOBILE_PHOTOS = [
  'hero.png',
  'journal.png',
  'analysis.png',
  'consistency.png',
  'playbook.png',
  'watchlist.png',
  'sync.png',
];
const EXCLUDED_DIRS = new Set([
  'node_modules',
  'dist',
  'dist-electron',
  'release',
  'release-tmp',
]);
const SUCCESS = {
  source: 'source verification passed',
  docs: 'documentation verification passed',
  build: 'build verification passed',
  assets: 'release asset verification passed',
  runtime: 'desktop runtime verification passed',
  'live-data': 'live data verification passed',
};

const errors = [];
const notes = [];

function check(condition, message) {
  if (!condition) errors.push(message);
  return Boolean(condition);
}

function abs(relative) {
  return path.join(ROOT, relative);
}

function exists(relative) {
  return fs.existsSync(abs(relative));
}

function read(relative) {
  return fs.readFileSync(abs(relative), 'utf8');
}

function rel(file) {
  return path.relative(ROOT, file).split(path.sep).join('/');
}

function sha256File(file) {
  return crypto.createHash('sha256').update(fs.readFileSync(file)).digest('hex');
}

function walk(dir, { skipDirs = EXCLUDED_DIRS } = {}) {
  const out = [];
  if (!fs.existsSync(dir)) return out;
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    if (entry.isDirectory()) {
      if (skipDirs.has(entry.name) || entry.name.startsWith('.')) continue;
      out.push(...walk(path.join(dir, entry.name), { skipDirs }));
    } else if (entry.isFile()) {
      out.push(path.join(dir, entry.name));
    }
  }
  return out;
}

function repositoryFiles() {
  const listing = spawnSync('git', ['ls-files', '-co', '--exclude-standard', '-z'], {
    cwd: ROOT,
    encoding: 'utf8',
    maxBuffer: 32 * 1024 * 1024,
  });
  if (listing.error || listing.status !== 0) return walk(ROOT);
  return listing.stdout
    .split('\0')
    .filter(Boolean)
    .map((relative) => path.join(ROOT, relative))
    .filter((file) => fs.existsSync(file));
}

const RUNTIME_FORBIDDEN = [
  ['Gumroad reference', /gumroad/i],
  ['license gate', /license[\s_-]?gate/i],
  ['license key', /licen[cs]e[\s_-]?key/i],
  ['license config', /licen[cs]econfig/i],
  ['license activation', /(?:activate|activation|deactivate)[\s_-]*licen[cs]e|licen[cs]e[\s_-]*(?:activate|activation|deactivate)/i],
  ['license IPC channel', /vt:licen[cs]e/i],
  ['license data file', /licen[cs]e\.json/i],
  ['Gumroad API endpoint', /api\.gumroad\.com/i],
  ['proprietary notice', /proprietary software|all rights reserved|unauthorised copying/i],
  ['British licence spelling', /licence/i],
  ['locked license UI class', /is-locked/i],
];

const BUILD_FORBIDDEN = [
  ['Gumroad reference', /gumroad/i],
  ['license gate', /license[\s_-]?gate/i],
  ['license key', /licen[cs]e[\s_-]?key/i],
  ['license config', /licen[cs]econfig/i],
  ['license IPC channel', /vt:licen[cs]e/i],
  ['license data file', /licen[cs]e\.json/i],
  ['proprietary notice', /proprietary software|all rights reserved|unauthorised copying/i],
  ['locked license UI class', /is-locked/i],
];

const OWN_FORBIDDEN = [
  ['Gumroad reference', /gumroad/i],
  ['proprietary notice', /proprietary software|all rights reserved|unauthorised copying/i],
];

function verifySource() {
  const runtimeFiles = [
    ...walk(abs('src')),
    ...walk(abs('electron')),
    ...walk(abs('shared')),
    abs('index.html'),
    abs('vite.config.ts'),
  ].filter((file) => fs.existsSync(file) && !/\.(png|jpe?g|webp|gif|ico)$/i.test(file));

  for (const file of runtimeFiles) {
    const text = fs.readFileSync(file, 'utf8');
    for (const [label, pattern] of RUNTIME_FORBIDDEN) {
      if (pattern.test(text)) errors.push(`${rel(file)}: contains forbidden ${label}`);
    }
  }
  notes.push(`Scanned ${runtimeFiles.length} runtime source files for license, activation and proprietary markers.`);

  for (const file of [...walk(abs('src')), ...walk(abs('electron')), ...walk(abs('shared'))]) {
    if (/licen[cs]e|gumroad/i.test(path.basename(file))) {
      errors.push(`Forbidden license-related file: ${rel(file)}`);
    }
  }

  const headerFiles = [
    ...walk(abs('src')),
    ...walk(abs('electron')),
    ...walk(abs('shared')),
    ...walk(abs('scripts')),
    abs('vite.config.ts'),
  ].filter((file) => /\.(ts|tsx|css|mjs|js)$/.test(file));
  for (const file of headerFiles) {
    const head = fs.readFileSync(file, 'utf8').slice(0, 700);
    if (!head.includes('GNU General Public License v3.0 only')) {
      errors.push(`${rel(file)}: missing GPL-3.0-only source header`);
    }
  }
  notes.push(`Checked GPL-3.0-only headers on ${headerFiles.length} source files.`);

  let pkg = null;
  try {
    pkg = JSON.parse(read('package.json'));
  } catch (error) {
    errors.push(`package.json is not valid JSON: ${error.message}`);
  }
  if (pkg) {
    check(pkg.version === VERSION, `package.json version must be ${VERSION}, got ${pkg.version}`);
    check(pkg.license === 'GPL-3.0-only', `package.json license must be GPL-3.0-only, got ${pkg.license}`);
    check(
      pkg.repository?.url === 'https://github.com/asworks-dev/Vault-Trade-Journal.git',
      'package.json repository URL is not the GitHub repository',
    );
    check(
      !Object.prototype.hasOwnProperty.call(pkg, 'productName'),
      'Top-level productName must stay absent so Electron keeps the existing userData folder',
    );
    const targets = (pkg.build?.win?.target ?? []).map((target) =>
      typeof target === 'string' ? target : target.target,
    );
    check(targets.includes('nsis'), 'package.json must build the Windows NSIS installer');
    check(targets.includes('msi'), 'package.json must build the Windows MSI installer');
    check(targets.includes('zip'), 'package.json must build the Windows portable ZIP');
    check(
      pkg.build?.msi?.oneClick === false,
      'MSI must build an assisted installer wizard (msi.oneClick = false)',
    );
    check(
      pkg.build?.msi?.perMachine === false,
      'MSI must install per user (msi.perMachine = false)',
    );
    check(
      pkg.build?.nsis?.artifactName === 'Vault-Trade-Journal-Setup-${version}.${ext}',
      'NSIS artifactName must be Vault-Trade-Journal-Setup-${version}.${ext}',
    );
    check(
      pkg.build?.win?.artifactName === 'Vault-Trade-Journal-${version}-win-${arch}.${ext}',
      'Windows artifactName must be Vault-Trade-Journal-${version}-win-${arch}.${ext}',
    );
    const extra = JSON.stringify(pkg.build?.extraResources ?? []);
    for (const name of [
      'LICENSE',
      'NOTICE',
      'THIRD-PARTY-NOTICES.md',
      'licenses',
      'LICENSE.electron.txt',
      'LICENSES.chromium.html',
    ]) {
      check(extra.includes(name), `package.json extraResources must ship ${name}`);
    }
  }

  const settings = read('src/views/SettingsView.tsx');
  check(settings.includes('GPL-3.0-only'), 'SettingsView must show the GPL-3.0-only license fact');
  check(settings.includes('Open source on GitHub'), 'SettingsView must show the open source fact');
  check(!settings.includes('Private on GitHub'), 'SettingsView must not claim the repository is private');
  check(read('index.html').includes('<title>Vault Trade Journal</title>'), 'index.html title must be Vault Trade Journal');

  const repoFiles = repositoryFiles();
  const dataFile = /^(journal|settings|licen[cs]e)\.json$|\.bak$|\.corrupt-/i;
  const allowedImage =
    /^(build\/icon\.png|public\/favicon\.png|src\/assets\/monogram-(dark|light)\.png|docs\/screenshots\/[a-z0-9-]+\.png|docs\/photos\/[a-z0-9-]+\.png|vault-trade-flutter\/.+\.png)$/i;
  for (const file of repoFiles) {
    const relative = rel(file);
    const base = path.basename(file);
    if (dataFile.test(base)) errors.push(`Journal or local data file must not be in the repository: ${relative}`);
    if (/\.(png|jpe?g|webp|gif)$/i.test(base) && !allowedImage.test(relative)) {
      errors.push(`Unexpected image file in the repository: ${relative}`);
    }
  }
  notes.push(`Checked ${repoFiles.length} repository files for journal data and unexpected images.`);
}

function verifyDocs() {
  const requiredDocs = [
    'README.md',
    'LICENSE',
    'NOTICE',
    'THIRD-PARTY-NOTICES.md',
    'licenses/Electron-MIT.txt',
    'licenses/React-MIT.txt',
    'licenses/React-DOM-MIT.txt',
    'licenses/Scheduler-MIT.txt',
    'licenses/Lucide-ISC.txt',
    'licenses/TypeScript-Apache-2.0.txt',
    'licenses/jsqr-Apache-2.0.txt',
    'licenses/qrcode-generator-MIT.txt',
    'docs/sync-protocol.md',
    'docs/reminders.md',
    'licenses/Roboto-Apache-2.0.txt',
    'licenses/Roboto-Mono-OFL-1.1.txt',
  ];
  for (const file of requiredDocs) check(exists(file), `Missing required documentation file: ${file}`);

  if (exists('LICENSE')) {
    const license = read('LICENSE');
    check(license.length > 30000, 'LICENSE is too short to be the full GPL-3.0 text');
    for (const phrase of [
      'GNU GENERAL PUBLIC LICENSE',
      'Version 3, 29 June 2007',
      'TERMS AND CONDITIONS',
      'END OF TERMS AND CONDITIONS',
      'How to Apply These Terms to Your New Programs',
    ]) {
      check(license.includes(phrase), `LICENSE is missing GPL-3.0 text: ${phrase}`);
    }
  }

  if (exists('NOTICE')) {
    const notice = read('NOTICE');
    for (const phrase of [
      'Vault Trade Journal',
      'Copyright (C) 2026 AS Works',
      'GNU General Public License',
      'version 3 only',
      'WITHOUT ANY WARRANTY',
      'LICENSE',
    ]) {
      check(notice.includes(phrase), `NOTICE is missing: ${phrase}`);
    }
  }

  if (exists('README.md')) {
    const readme = read('README.md');
    const required = [
      ['project name', 'Vault Trade Journal'],
      ['GPL-3.0-only license', 'GPL-3.0-only'],
      ['license-free promise', 'No license key'],
      ['installer asset', INSTALLER],
      ['msi installer asset', MSI],
      ['portable asset', PORTABLE],
      ['source asset', SOURCE_TAR],
      ['checksum asset', SUMS],
      ['download section', '## Download'],
      ['features section', '## Features'],
      ['data section', '## Your data'],
      ['build section', '## Build from source'],
      ['license section', '## License'],
      ['install command', 'npm ci'],
      ['package command', 'npm run make'],
      ['data folder', '%APPDATA%\\vault-trade-journal\\vault'],
      ['repository URL', 'https://github.com/asworks-dev/Vault-Trade-Journal'],
      ['playbook feature', 'Playbook & Rules'],
      ['all-time analysis feature', 'All-Time Analysis'],
      ['watchlist feature', 'Watchlist'],
      ['zip backup feature', 'Export ZIP'],
      ['sync feature', 'QR invite'],
      ['sync protocol doc', 'docs/sync-protocol.md'],
      ['sync relay script', 'scripts/sync-relay.mjs'],
      ['watchlist reminders feature', 'Watchlist reminders'],
      ['reminders doc', 'docs/reminders.md'],
      ['saved symbols feature', 'Saved symbols'],
    ];
    for (const [label, needle] of required) {
      check(readme.includes(needle), `README.md is missing ${label}: ${needle}`);
    }
    check(
      readme.trimStart().startsWith('<p align="center">\n  <img src="docs/photos/hero.png"'),
      'README.md must open with the desktop hero photo',
    );
    const removedShots = [
      ...new Set(
        [
          ...readme.matchAll(/(?:!\[[^\]]*\]\(|src=["']|srcset=["'])(docs\/screenshots\/[^)"'\s]+)/g),
        ].map((m) => m[1]),
      ),
    ];
    check(removedShots.length === 0, 'README.md must not reference the removed docs/screenshots images');
    check(!exists('docs/screenshots'), 'docs/screenshots should not exist in the repository');
    check(!exists('vault-trade-flutter/docs/screenshots'), 'vault-trade-flutter/docs/screenshots should not exist in the repository');
    const desktopPhotoFiles = fs.existsSync(abs('docs/photos'))
      ? fs.readdirSync(abs('docs/photos')).filter((name) => !name.startsWith('.')).sort()
      : [];
    check(
      JSON.stringify(desktopPhotoFiles) === JSON.stringify([...PHOTOS].sort()),
      `docs/photos must contain exactly the ${PHOTOS.length} curated desktop photos (found: ${desktopPhotoFiles.join(', ')})`,
    );
    const mobilePhotoFiles = fs.existsSync(abs('vault-trade-flutter/docs/photos'))
      ? fs.readdirSync(abs('vault-trade-flutter/docs/photos')).filter((name) => !name.startsWith('.')).sort()
      : [];
    check(
      JSON.stringify(mobilePhotoFiles) === JSON.stringify([...MOBILE_PHOTOS].sort()),
      `vault-trade-flutter/docs/photos must contain exactly the ${MOBILE_PHOTOS.length} curated mobile photos (found: ${mobilePhotoFiles.join(', ')})`,
    );
    const photoLinks = [
      ...new Set(
        [...readme.matchAll(/(?:!\[[^\]]*\]\(|src=["']|srcset=["'])(docs\/photos\/[^)"'\s]+)/g)].map((m) => m[1]),
      ),
    ];
    check(photoLinks.length >= PHOTOS.length, 'README.md must reference all uploaded documentation photos');
    check(
      photoLinks.every((link) => PHOTOS.some((name) => link === `docs/photos/${name}`)),
      'README.md must reference only the approved documentation photos',
    );
    for (const name of PHOTOS) {
      const link = `docs/photos/${name}`;
      check(photoLinks.includes(link), `README.md does not reference ${link}`);
      check(exists(link), `Missing README photo: ${link}`);
      if (exists(link)) check(fs.statSync(abs(link)).size > 10_000, `README photo is unexpectedly small: ${link}`);
    }
    check(readme.includes(`Vault-Trade-Journal-Mobile-${MOBILE_VERSION}.apk`), 'README.md is missing the mobile APK asset');
    check(readme.includes(`Vault-Trade-Journal-Mobile-${MOBILE_VERSION}-source.tar.gz`), 'README.md is missing the mobile source tar asset');
    check(readme.includes(`Vault-Trade-Journal-Mobile-${MOBILE_VERSION}-source.zip`), 'README.md is missing the mobile source zip asset');
    const mobilePhotoLinks = [
      ...new Set(
        [
          ...readme.matchAll(
            /(?:!\[[^\]]*\]\(|src=["']|srcset=["'])(vault-trade-flutter\/docs\/photos\/[^)"'\s]+)/g,
          ),
        ].map((m) => m[1]),
      ),
    ];
    check(mobilePhotoLinks.length >= MOBILE_PHOTOS.length, 'README.md must reference all mobile photos');
    check(
      mobilePhotoLinks.every((link) =>
        MOBILE_PHOTOS.some((name) => link === `vault-trade-flutter/docs/photos/${name}`),
      ),
      'README.md must reference only the approved mobile photos',
    );
    for (const name of MOBILE_PHOTOS) {
      const link = `vault-trade-flutter/docs/photos/${name}`;
      check(mobilePhotoLinks.includes(link), `README.md does not reference ${link}`);
    }
  }

  if (exists('vault-trade-flutter/README.md')) {
    const mobileReadme = read('vault-trade-flutter/README.md');
    const mobileRequired = [
      ['project name', 'Vault Trade Journal'],
      ['desktop version', VERSION],
      ['mobile version', `${MOBILE_VERSION}+${MOBILE_VERSION_CODE}`],
      ['license', 'GPL-3.0-only'],
      ['apk asset', `Vault-Trade-Journal-Mobile-${MOBILE_VERSION}.apk`],
      ['source tar asset', `Vault-Trade-Journal-Mobile-${MOBILE_VERSION}-source.tar.gz`],
      ['source zip asset', `Vault-Trade-Journal-Mobile-${MOBILE_VERSION}-source.zip`],
      ['checksum asset', SUMS],
      ['download section', '## Download'],
      ['screenshots section', '## Screenshots'],
      ['feature section', '## Pages and features'],
      ['saved symbols feature', 'Saved symbols'],
      ['build command', 'flutter build apk --release'],
    ];
    for (const [label, needle] of mobileRequired) {
      check(mobileReadme.includes(needle), `vault-trade-flutter/README.md is missing ${label}: ${needle}`);
    }
    const mobilePhotoLinks = [
      ...new Set(
        [...mobileReadme.matchAll(/(?:!\[[^\]]*\]\(|src=["']|srcset=["'])(docs\/photos\/[^)"'\s]+)/g)].map((m) => m[1]),
      ),
    ];
    check(mobilePhotoLinks.length >= MOBILE_PHOTOS.length, 'Mobile README.md must reference all uploaded photos');
    check(
      mobilePhotoLinks.every((link) => MOBILE_PHOTOS.some((name) => link === `docs/photos/${name}`)),
      'Mobile README.md must reference only the approved photos',
    );
    for (const name of MOBILE_PHOTOS) {
      const link = `docs/photos/${name}`;
      check(mobilePhotoLinks.includes(link), `Mobile README.md does not reference ${link}`);
      check(exists(`vault-trade-flutter/${link}`), `Missing mobile README photo: vault-trade-flutter/${link}`);
      if (exists(`vault-trade-flutter/${link}`)) {
        check(fs.statSync(abs(`vault-trade-flutter/${link}`)).size > 10_000, `Mobile README photo is unexpectedly small: ${link}`);
      }
    }
  }

  if (exists('THIRD-PARTY-NOTICES.md')) {
    const notices = read('THIRD-PARTY-NOTICES.md');
    for (const needle of ['Electron', 'React', 'lucide-react', 'jsQR', 'qrcode-generator', 'Roboto', 'Roboto Mono', 'OFL-1.1', 'Apache-2.0', 'MIT', 'ISC', 'licenses/']) {
      check(notices.includes(needle), `THIRD-PARTY-NOTICES.md is missing: ${needle}`);
    }
  }

  const licenseExpectations = [
    ['licenses/Electron-MIT.txt', 'Permission is hereby granted, free of charge'],
    ['licenses/React-MIT.txt', 'MIT License'],
    ['licenses/React-DOM-MIT.txt', 'MIT License'],
    ['licenses/Scheduler-MIT.txt', 'MIT License'],
    ['licenses/Lucide-ISC.txt', 'ISC License'],
    ['licenses/TypeScript-Apache-2.0.txt', 'Apache License'],
    ['licenses/jsqr-Apache-2.0.txt', 'Apache License'],
    ['licenses/qrcode-generator-MIT.txt', 'MIT License'],
    ['licenses/Roboto-Apache-2.0.txt', 'Apache License'],
    ['licenses/Roboto-Mono-OFL-1.1.txt', 'SIL Open Font License'],
  ];
  for (const [file, phrase] of licenseExpectations) {
    if (exists(file)) check(read(file).includes(phrase), `${file} does not contain the expected license text`);
  }

  if (exists('.gitignore')) {
    const ignore = read('.gitignore');
    for (const needle of [
      'node_modules/',
      'dist/',
      'dist-electron/',
      'release/',
      '.env',
      'journal.json',
      'settings.json',
      '*.log',
    ]) {
      check(ignore.includes(needle), `.gitignore is missing: ${needle}`);
    }
  }

  const ownFiles = [
    abs('README.md'),
    abs('NOTICE'),
    abs('THIRD-PARTY-NOTICES.md'),
    abs('package.json'),
    abs('index.html'),
    abs('vite.config.ts'),
    ...walk(abs('src')),
    ...walk(abs('electron')),
    ...walk(abs('shared')),
    abs('scripts/prepare-builder-tools.mjs'),
    abs('scripts/make-source-archive.mjs'),
    abs('scripts/release-checksums.mjs'),
  ].filter((file) => fs.existsSync(file) && !/\.(png|jpe?g|webp|gif|ico)$/i.test(file));
  for (const file of ownFiles) {
    const text = fs.readFileSync(file, 'utf8');
    for (const [label, pattern] of OWN_FORBIDDEN) {
      if (pattern.test(text)) errors.push(`${rel(file)}: contains forbidden ${label}`);
    }
  }
  notes.push(`Checked ${ownFiles.length} project documents and source files for proprietary or Gumroad claims.`);
}

function verifyBuild() {
  const required = [
    'dist/index.html',
    'dist-electron/electron/main.js',
    'dist-electron/electron/preload.js',
    'dist-electron/electron/store.js',
    'dist-electron/shared/defaults.js',
  ];
  for (const file of required) check(exists(file), `Missing build output: ${file} (run npm run build)`);

  if (exists('dist/index.html')) {
    const html = read('dist/index.html');
    check(html.includes("default-src 'none'"), 'Production index.html must use the strict default-src none CSP');
    check(!/127\.0\.0\.1:5174|unsafe-eval|https?:\/\//i.test(html), 'Production index.html still references dev or network URLs');
    check(html.includes('Vault Trade Journal'), 'Production index.html is missing the app title');
    check(html.includes("media-src 'self'"), 'Production index.html must allow the bundled notification sound (media-src self)');
  }
  check(exists('dist/sounds/notification.mp3'), 'Missing bundled notification sound: dist/sounds/notification.mp3');
  if (exists('dist/sounds/notification.mp3')) {
    const soundSize = fs.statSync(abs('dist/sounds/notification.mp3')).size;
    check(soundSize > 5_000, `Bundled notification sound is unexpectedly small (${soundSize} bytes)`);
  }

  const distAssets = walk(abs('dist/assets'), { skipDirs: new Set() });
  const jsAssets = distAssets.filter((file) => file.endsWith('.js'));
  const cssAssets = distAssets.filter((file) => file.endsWith('.css'));
  check(jsAssets.length > 0, 'No renderer JavaScript bundle found in dist/assets');
  check(cssAssets.length > 0, 'No renderer CSS bundle found in dist/assets');
  for (const file of [...jsAssets, ...cssAssets]) {
    check(fs.statSync(file).size > 1000, `Build asset is unexpectedly small: ${rel(file)}`);
  }

  const buildFiles = [
    ...walk(abs('dist'), { skipDirs: new Set() }),
    ...walk(abs('dist-electron'), { skipDirs: new Set() }),
  ].filter((file) => /\.(js|css|html|json|map)$/i.test(file));
  for (const file of buildFiles) {
    const text = fs.readFileSync(file, 'utf8');
    for (const [label, pattern] of BUILD_FORBIDDEN) {
      if (pattern.test(text)) errors.push(`${rel(file)}: built output contains forbidden ${label}`);
    }
  }
  notes.push(
    `Renderer bundles: ${jsAssets.map((f) => `${path.basename(f)} (${(fs.statSync(f).size / 1024).toFixed(1)} KB)`).join(', ')}`,
  );
  notes.push(
    `Stylesheets: ${cssAssets.map((f) => `${path.basename(f)} (${(fs.statSync(f).size / 1024).toFixed(1)} KB)`).join(', ')}`,
  );
  notes.push(`Scanned ${buildFiles.length} build files for license-gate and proprietary markers.`);
}

function runTar(args, options = {}) {
  const spawnOptions = { encoding: 'utf8', maxBuffer: 64 * 1024 * 1024, ...options };
  let result = spawnSync('tar', args, spawnOptions);
  if (result.error && result.error.code === 'ENOENT' && process.platform === 'win32') {
    const systemTar = path.join(process.env.SystemRoot || 'C:\\Windows', 'System32', 'tar.exe');
    result = spawnSync(systemTar, args, spawnOptions);
  }
  return result;
}

function listZipEntries(filePath) {
  const buffer = fs.readFileSync(filePath);
  let eocd = -1;
  for (let i = buffer.length - 22; i >= Math.max(0, buffer.length - 65557); i -= 1) {
    if (buffer.readUInt32LE(i) === 0x06054b50) {
      eocd = i;
      break;
    }
  }
  if (eocd < 0) throw new Error('ZIP end-of-central-directory record not found');
  const count = buffer.readUInt16LE(eocd + 10);
  const centralOffset = buffer.readUInt32LE(eocd + 16);
  const names = [];
  let pointer = centralOffset;
  for (let i = 0; i < count; i += 1) {
    if (buffer.readUInt32LE(pointer) !== 0x02014b50) throw new Error('Invalid ZIP central directory entry');
    const nameLength = buffer.readUInt16LE(pointer + 28);
    const extraLength = buffer.readUInt16LE(pointer + 30);
    const commentLength = buffer.readUInt16LE(pointer + 32);
    const name = buffer.toString('utf8', pointer + 46, pointer + 46 + nameLength).replace(/\\/g, '/');
    names.push(name);
    pointer += 46 + nameLength + extraLength + commentLength;
  }
  return names;
}

function verifyAssets() {
  const releaseDir = abs('release');
  for (const name of [...RELEASE_ASSETS, SUMS]) {
    check(fs.existsSync(path.join(releaseDir, name)), `Missing release asset: release/${name}`);
  }
  if (errors.length) return;

  const sumsPath = path.join(releaseDir, SUMS);
  const sums = new Map();
  for (const rawLine of fs.readFileSync(sumsPath, 'utf8').split(/\r?\n/)) {
    const line = rawLine.trim();
    if (!line) continue;
    const match = /^([a-f0-9]{64}) [ *](.+)$/.exec(line);
    if (!match) {
      errors.push(`Malformed line in ${SUMS}: ${line}`);
      continue;
    }
    sums.set(match[2], match[1]);
  }
  check(sums.size === RELEASE_ASSETS.length, `${SUMS} must list exactly ${RELEASE_ASSETS.length} release assets`);
  for (const name of RELEASE_ASSETS) {
    check(sums.has(name), `${SUMS} does not list ${name}`);
    const file = path.join(releaseDir, name);
    const actual = sha256File(file);
    if (sums.has(name)) check(sums.get(name) === actual, `Checksum mismatch for ${name}`);
    notes.push(`${name} · ${(fs.statSync(file).size / 1048576).toFixed(1)} MB · sha256 ${actual}`);
  }
  for (const name of sums.keys()) {
    check(RELEASE_ASSETS.includes(name), `${SUMS} lists an unexpected asset: ${name}`);
  }

  const installerPath = path.join(releaseDir, INSTALLER);
  if (fs.existsSync(installerPath)) {
    const stat = fs.statSync(installerPath);
    check(stat.size > 30 * 1024 * 1024, `${INSTALLER} is unexpectedly small (${stat.size} bytes)`);
    const header = Buffer.alloc(2);
    const fd = fs.openSync(installerPath, 'r');
    fs.readSync(fd, header, 0, 2, 0);
    fs.closeSync(fd);
    check(header.toString('latin1') === 'MZ', `${INSTALLER} is not a Windows executable`);
  }

  const msiPath = path.join(releaseDir, MSI);
  if (fs.existsSync(msiPath)) {
    const stat = fs.statSync(msiPath);
    check(stat.size > 30 * 1024 * 1024, `${MSI} is unexpectedly small (${stat.size} bytes)`);
    const header = Buffer.alloc(8);
    const fd = fs.openSync(msiPath, 'r');
    fs.readSync(fd, header, 0, 8, 0);
    fs.closeSync(fd);
    check(
      header.toString('hex') === 'd0cf11e0a1b11ae1',
      `${MSI} does not have the Windows Installer OLE signature`,
    );
    notes.push(`${MSI}: Windows Installer package`);
  }

  const zipPath = path.join(releaseDir, PORTABLE);
  if (fs.existsSync(zipPath)) {
    try {
      const names = listZipEntries(zipPath);
      check(names.length > 20, `Portable ZIP has too few entries (${names.length})`);
      const has = (suffix) => names.some((name) => name === suffix || name.endsWith(`/${suffix}`));
      for (const required of [
        'Vault Trade Journal.exe',
        'resources/app.asar',
        'resources/LICENSE',
        'resources/NOTICE',
        'resources/THIRD-PARTY-NOTICES.md',
        'resources/licenses/Electron-MIT.txt',
        'resources/licenses/React-MIT.txt',
        'resources/licenses/Lucide-ISC.txt',
        'resources/licenses/jsqr-Apache-2.0.txt',
        'resources/licenses/qrcode-generator-MIT.txt',
        'resources/LICENSE.electron.txt',
        'resources/LICENSES.chromium.html',
      ]) {
        check(has(required), `Portable ZIP is missing ${required}`);
      }
      for (const name of names) {
        if (/(^|\/)(journal|settings|licen[cs]e)\.json$/i.test(name) || /(^|\/)vault\//i.test(name)) {
          errors.push(`Portable ZIP contains journal or local data: ${name}`);
        }
        if (/(^|\/)node_modules\//i.test(name)) {
          errors.push(`Portable ZIP contains unexpected development files: ${name}`);
        }
      }
      notes.push(`Portable ZIP entries: ${names.length}`);
    } catch (error) {
      errors.push(`Could not inspect ${PORTABLE}: ${error.message}`);
    }
  }

  const tarPath = path.join(releaseDir, SOURCE_TAR);
  if (fs.existsSync(tarPath)) {
    const listing = runTar(['-tzf', SOURCE_TAR], { cwd: releaseDir });
    if (listing.error || listing.status !== 0) {
      errors.push(`Could not list ${SOURCE_TAR}: ${listing.error?.message || listing.stderr || 'tar failed'}`);
    } else {
      const prefix = `Vault-Trade-Journal-${VERSION}/`;
      const entries = listing.stdout
        .split(/\r?\n/)
        .map((line) => line.trim())
        .filter(Boolean);
      const files = new Set();
      for (const entry of entries) {
        if (!entry.startsWith(prefix)) {
          errors.push(`Source archive entry is outside ${prefix}: ${entry}`);
          continue;
        }
        const relative = entry.slice(prefix.length).replace(/\/$/, '');
        if (!relative) continue;
        files.add(relative);
        if (/(^|\/)(node_modules|dist|dist-electron|release|\.git)(\/|$)/i.test(relative)) {
          errors.push(`Source archive contains excluded path: ${relative}`);
        }
        if (/(^|\/)\.[^/]+\//.test(relative)) {
          errors.push(`Source archive contains a hidden directory path: ${relative}`);
        }
        if (/(^|\/)(journal|settings|licen[cs]e)\.json$/i.test(relative) || /(^|\/)vault(\/|$)/i.test(relative)) {
          errors.push(`Source archive contains journal or local data: ${relative}`);
        }
        if (/\.log$/i.test(relative)) errors.push(`Source archive contains a log file: ${relative}`);
        if (/\.(png|jpe?g|webp|gif)$/i.test(relative)) {
          const allowed =
            /^docs\/photos\/[a-z0-9-]+\.png$/.test(relative) ||
            /^vault-trade-flutter\/.+\.png$/.test(relative) ||
            ['build/icon.png', 'public/favicon.png', 'src/assets/monogram-dark.png', 'src/assets/monogram-light.png'].includes(relative);
          if (!allowed) errors.push(`Source archive contains an unexpected image: ${relative}`);
        }
      }
      const required = [
        'README.md',
        'LICENSE',
        'NOTICE',
        'THIRD-PARTY-NOTICES.md',
        'package.json',
        'package-lock.json',
        'electron/main.ts',
        'electron/preload.ts',
        'electron/syncService.ts',
        'shared/sync.ts',
        'shared/syncCrypto.ts',
        'shared/syncProtocol.ts',
        'shared/syncState.ts',
        'src/App.tsx',
        'src/main.tsx',
        'src/views/PlaybookView.tsx',
        'src/views/AllTimeAnalysisView.tsx',
        'src/views/WatchlistView.tsx',
        'src/components/SyncModal.tsx',
        'scripts/sync-relay.mjs',
        'docs/sync-protocol.md',
        'docs/reminders.md',
        'shared/watchlist.ts',
        'shared/reminders.ts',
        'shared/demoData.ts',
        'electron/reminders.ts',
        'src/services/reminders.ts',
        'src/components/ReminderHost.tsx',
        'licenses/Roboto-Apache-2.0.txt',
        'licenses/Roboto-Mono-OFL-1.1.txt',
        'vite.config.ts',
        'scripts/verify-release.mjs',
        'scripts/make-source-archive.mjs',
        'scripts/release-checksums.mjs',
        'build/icon.png',
        'licenses/Electron-MIT.txt',
        'licenses/React-MIT.txt',
        'licenses/React-DOM-MIT.txt',
        'licenses/Scheduler-MIT.txt',
        'licenses/Lucide-ISC.txt',
        'licenses/TypeScript-Apache-2.0.txt',
        'licenses/jsqr-Apache-2.0.txt',
        'licenses/qrcode-generator-MIT.txt',
        ...PHOTOS.map((name) => `docs/photos/${name}`),
        ...MOBILE_PHOTOS.map((name) => `vault-trade-flutter/docs/photos/${name}`),
        'src/services/notificationSound.ts',
        'public/sounds/notification.mp3',
        'vault-trade-flutter/android/app/src/main/res/raw/notification.mp3',
      ];
      for (const file of required) check(files.has(file), `Source archive is missing ${file}`);
      for (const forbidden of [
        'electron/license.ts',
        'shared/licenseConfig.ts',
        'shared/licenseKey.ts',
        'src/components/LicenseGate.tsx',
        'src/styles-license.css',
      ]) {
        check(!files.has(forbidden), `Source archive still contains ${forbidden}`);
      }
      notes.push(`Source archive entries: ${entries.length}`);

      const tempDir = fs.mkdtempSync(path.join(releaseDir, '.source-check-'));
      try {
        const extracted = runTar(['-xzf', SOURCE_TAR, '-C', path.basename(tempDir)], { cwd: releaseDir });
        if (extracted.error || extracted.status !== 0) {
          errors.push(`Could not extract ${SOURCE_TAR}: ${extracted.error?.message || extracted.stderr || 'tar failed'}`);
        } else {
          const base = path.join(tempDir, `Vault-Trade-Journal-${VERSION}`);
          const extractedPkg = JSON.parse(fs.readFileSync(path.join(base, 'package.json'), 'utf8'));
          check(extractedPkg.version === VERSION, 'Source archive package.json version is wrong');
          check(extractedPkg.license === 'GPL-3.0-only', 'Source archive package.json license is wrong');
          check(
            fs.readFileSync(path.join(base, 'LICENSE'), 'utf8').includes('GNU GENERAL PUBLIC LICENSE'),
            'Source archive LICENSE is not the GPL-3.0 text',
          );
          const extractedRuntime = [
            ...walk(path.join(base, 'src'), { skipDirs: new Set() }),
            ...walk(path.join(base, 'electron'), { skipDirs: new Set() }),
            ...walk(path.join(base, 'shared'), { skipDirs: new Set() }),
            path.join(base, 'index.html'),
            path.join(base, 'vite.config.ts'),
          ].filter((file) => fs.existsSync(file) && !/\.(png|jpe?g|webp|gif|ico)$/i.test(file));
          for (const file of extractedRuntime) {
            const text = fs.readFileSync(file, 'utf8');
            for (const [label, pattern] of RUNTIME_FORBIDDEN) {
              if (pattern.test(text)) {
                errors.push(`Source archive ${path.relative(base, file).split(path.sep).join('/')}: contains forbidden ${label}`);
              }
            }
          }
        }
      } finally {
        fs.rmSync(tempDir, { recursive: true, force: true });
      }
    }
  }
}

function sleep(ms) {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

async function waitFor(fn, timeoutMs, intervalMs = 150) {
  const start = Date.now();
  let lastError = null;
  while (Date.now() - start < timeoutMs) {
    try {
      const value = await fn();
      if (value) return value;
    } catch (error) {
      lastError = error;
    }
    await sleep(intervalMs);
  }
  throw new Error(`Timed out after ${timeoutMs} ms${lastError ? `: ${lastError.message}` : ''}`);
}

function getFreePort() {
  return new Promise((resolve, reject) => {
    const server = net.createServer();
    server.unref();
    server.on('error', reject);
    server.listen(0, '127.0.0.1', () => {
      const address = server.address();
      const port = typeof address === 'object' && address ? address.port : 0;
      server.close(() => resolve(port));
    });
  });
}

class CdpClient {
  constructor(url) {
    this.url = url;
    this.nextId = 1;
    this.pending = new Map();
    this.ws = null;
  }

  connect() {
    return new Promise((resolve, reject) => {
      this.ws = new WebSocket(this.url);
      const timer = setTimeout(() => reject(new Error('CDP WebSocket open timed out')), 10_000);
      this.ws.addEventListener('open', () => {
        clearTimeout(timer);
        resolve();
      });
      this.ws.addEventListener('error', () => {
        clearTimeout(timer);
        reject(new Error('CDP WebSocket connection failed'));
      });
      this.ws.addEventListener('message', (event) => {
        let message;
        try {
          message = JSON.parse(String(event.data));
        } catch {
          return;
        }
        if (!message.id || !this.pending.has(message.id)) return;
        const pending = this.pending.get(message.id);
        this.pending.delete(message.id);
        clearTimeout(pending.timer);
        if (message.error) pending.reject(new Error(message.error.message || JSON.stringify(message.error)));
        else pending.resolve(message.result);
      });
      this.ws.addEventListener('close', () => {
        for (const pending of this.pending.values()) {
          clearTimeout(pending.timer);
          pending.reject(new Error('CDP connection closed'));
        }
        this.pending.clear();
      });
    });
  }

  send(method, params = {}) {
    const id = this.nextId;
    this.nextId += 1;
    return new Promise((resolve, reject) => {
      const timer = setTimeout(() => {
        if (this.pending.has(id)) {
          this.pending.delete(id);
          reject(new Error(`CDP ${method} timed out`));
        }
      }, 15_000);
      this.pending.set(id, { resolve, reject, timer });
      this.ws.send(JSON.stringify({ id, method, params }));
    });
  }

  async evaluate(expression) {
    const result = await this.send('Runtime.evaluate', {
      expression,
      awaitPromise: true,
      returnByValue: true,
    });
    if (result.exceptionDetails) {
      throw new Error(
        result.exceptionDetails.exception?.description ||
          result.exceptionDetails.text ||
          'Runtime evaluation failed',
      );
    }
    return result.result?.value;
  }

  close() {
    try {
      this.ws?.close();
    } catch {
      /* already closed */
    }
  }
}

/**
 * Saved symbols are part of settings.json, so they must survive a ZIP backup
 * and the encrypted sync settings document (sent when Include settings is on
 * and left out when it is off).
 */
async function verifySavedSymbolTransport() {
  const requireShared = createRequire(import.meta.url);
  const vaultTransfer = requireShared(abs('dist-electron/shared/vaultTransfer.js'));
  const sync = requireShared(abs('dist-electron/shared/sync.js'));
  const saved = ['AAPL', 'NVDA'];
  const same = (value) => JSON.stringify(value) === JSON.stringify(saved);
  const emptyJournal = () => ({ trades: [], updatedAt: '2026-12-01T00:00:00.000Z' });

  try {
    const archive = vaultTransfer.buildVaultArchive({
      journal: emptyJournal(),
      settings: { theme: 'light', currency: 'EUR', watchlist: false, savedSymbols: saved },
      strategies: [],
      watchlist: [],
      resolveMedia: () => null,
      appVersion: VERSION,
      exportedAt: new Date('2026-12-01T00:00:00.000Z'),
    });
    const read = await vaultTransfer.readVaultZip(archive.bytes, (data) => new Uint8Array(inflateRawSync(data)));
    check(Boolean(read.vault), `ZIP backup could not be read: ${read.error ?? 'unknown error'}`);
    if (read.vault) {
      check(same(read.vault.settings?.savedSymbols), 'ZIP backup settings.json did not keep saved symbols');
      const merged = vaultTransfer.mergeVaultData(
        { journal: emptyJournal(), strategies: [], watchlist: [] },
        read.vault,
        () => null,
      );
      check(same(merged.settings?.savedSymbols), 'ZIP import merge did not restore saved symbols');
    }
  } catch (error) {
    errors.push(`ZIP saved-symbol transport check failed: ${error.message}`);
  }

  try {
    const snapshot = await sync.buildSyncSnapshot({
      journal: emptyJournal(),
      strategies: [],
      watchlist: [],
      settings: { theme: 'light', currency: 'USD', watchlist: true, savedSymbols: saved },
      resolveMedia: () => null,
    });
    const parsed = sync.parseSyncSettings(snapshot.docs.settings);
    check(parsed.ok === true && same(parsed.settings?.savedSymbols), 'Sync settings document did not keep saved symbols');
    const device = { id: 'dev_local_0001', name: 'Test PC', platform: 'win32' };
    const withSettings = await sync.buildManifest(snapshot, device, { syncSettings: true });
    check(Boolean(withSettings.docs.settings), 'Sync manifest leaves settings out when Include settings is on');
    const withoutSettings = await sync.buildManifest(snapshot, device, { syncSettings: false });
    check(!withoutSettings.docs.settings, 'Sync manifest includes settings when Include settings is off');
    if (parsed.ok) {
      const merged = sync.mergeSyncVault(
        {
          journal: emptyJournal(),
          strategies: [],
          watchlist: [],
          settings: { theme: 'dark', currency: 'GBP', watchlist: true, savedSymbols: [] },
        },
        { journal: null, strategies: null, watchlist: null, settings: parsed.settings },
        {
          localDeviceId: 'dev_local_0001',
          remoteDeviceId: 'dev_remote_0002',
          localUpdatedAt: '2026-12-01T00:00:00.000Z',
          remoteUpdatedAt: '2026-12-02T00:00:00.000Z',
          mediaUrl: () => null,
        },
      );
      check(
        same(merged.vault.settings.savedSymbols),
        'Sync merge did not apply saved symbols from the remote settings document',
      );
    }
  } catch (error) {
    errors.push(`Sync saved-symbol transport check failed: ${error.message}`);
  }
  notes.push('Saved symbols survive ZIP export/import and the sync settings document (Include settings on/off checked).');
}

async function verifyRuntime() {
  if (process.platform !== 'win32') {
    errors.push('Runtime verification is implemented for the Windows x64 build only');
    return;
  }
  if (typeof WebSocket === 'undefined') {
    errors.push('Runtime verification needs Node.js 22 or newer (global WebSocket)');
    return;
  }
  await verifySavedSymbolTransport();
  const exePath = abs('release/win-unpacked/Vault Trade Journal.exe');
  if (!fs.existsSync(exePath)) {
    errors.push('Packaged app not found at release/win-unpacked/Vault Trade Journal.exe (run npm run make first)');
    return;
  }

  const tempRoot = fs.mkdtempSync(path.join(os.tmpdir(), 'vtj-runtime-'));
  const userDataDir = path.join(tempRoot, 'user-data');
  const shotsDir = tempRoot;
  fs.mkdirSync(shotsDir, { recursive: true });
  const port = await getFreePort();
  let child = null;
  let cdp = null;
  let stderr = '';

  try {
    child = spawn(
      exePath,
      [`--remote-debugging-port=${port}`, `--user-data-dir=${userDataDir}`, '--no-first-run'],
      {
        cwd: path.dirname(exePath),
        env: { ...process.env, ELECTRON_ENABLE_LOGGING: '1' },
        stdio: ['ignore', 'ignore', 'pipe'],
        windowsHide: false,
      },
    );
    child.stderr.on('data', (chunk) => {
      stderr = `${stderr}${chunk.toString()}`.slice(-8000);
    });
    let exited = null;
    child.on('exit', (code, signal) => {
      exited = { code, signal };
    });

    const target = await waitFor(
      async () => {
        if (exited) throw new Error(`app exited early (code ${exited.code}, signal ${exited.signal})`);
        const response = await fetch(`http://127.0.0.1:${port}/json/list`);
        if (!response.ok) return null;
        const list = await response.json();
        return (
          list.find(
            (item) =>
              item.type === 'page' &&
              typeof item.webSocketDebuggerUrl === 'string' &&
              (String(item.url).startsWith('file:') || String(item.title).includes('Vault Trade')),
          ) ?? null
        );
      },
      30_000,
      250,
    );

    cdp = new CdpClient(target.webSocketDebuggerUrl);
    await cdp.connect();
    await cdp.send('Runtime.enable');
    await cdp.send('Page.enable');
    await waitFor(
      async () =>
        await cdp.evaluate(
          `Boolean(window.vaultTrade && document.querySelector('h1') && document.body.innerText.includes('Your first trade starts here.'))`,
        ),
      20_000,
      200,
    );

    const boot = await cdp.evaluate(`(async () => {
      const b = await window.vaultTrade.bootstrap();
      return {
        mode: b.mode,
        appVersion: b.appVersion,
        dataDir: b.dataDir,
        tradeCount: b.journal.trades.length,
        settings: b.settings,
        bodyText: document.body.innerText,
      };
    })()`);

    const tempResolved = path.resolve(tempRoot).toLowerCase();
    const dataResolved = path.resolve(String(boot.dataDir)).toLowerCase();
    const isolated = dataResolved === tempResolved || dataResolved.startsWith(`${tempResolved}${path.sep}`);
    if (!isolated) {
      errors.push(
        `Runtime test refused to continue: app dataDir (${boot.dataDir}) is outside the isolated temp folder (${tempRoot}).`,
      );
      return;
    }

    check(boot.mode === 'native', `Expected native runtime mode, got ${boot.mode}`);
    check(boot.appVersion === VERSION, `Expected app version ${VERSION}, got ${boot.appVersion}`);
    check(boot.tradeCount === 0, `Expected an empty journal on first launch, got ${boot.tradeCount} trades`);
    check(boot.settings?.theme === 'light', `Expected default light theme, got ${boot.settings?.theme}`);
    check(/Your first trade starts here\./.test(boot.bodyText), 'Empty-state call to action is missing on first launch');
    check(/0 trades/.test(boot.bodyText), 'Status bar does not report 0 trades on first launch');
    check(
      !/gumroad|licen[cs]e key|activation|enter (your )?key|deactivate|licence/i.test(boot.bodyText),
      'First-launch screen contains license or activation text',
    );

    const emptyShot = await cdp.send('Page.captureScreenshot', { format: 'png' });
    const emptyPath = path.join(shotsDir, 'runtime-empty.png');
    fs.writeFileSync(emptyPath, Buffer.from(emptyShot.data, 'base64'));
    notes.push(`Runtime screenshot: ${emptyPath.startsWith(ROOT) ? rel(emptyPath) : emptyPath}`);

    const clicked = await cdp.evaluate(`(() => {
      const button = [...document.querySelectorAll('button')].find(
        (b) =>
          b.getAttribute('aria-label') === 'Settings' ||
          b.getAttribute('title') === 'Settings' ||
          b.textContent.trim() === 'Settings',
      );
      if (!button) return false;
      button.click();
      return true;
    })()`);
    check(clicked === true, 'Could not find the Settings button in the packaged app');

    if (clicked) {
      await waitFor(
        async () =>
          await cdp.evaluate(
            `document.body.innerText.includes('GPL-3.0-only') && document.body.innerText.includes('Local-first by design.')`,
          ),
        8000,
        150,
      );
      const settingsInfo = await cdp.evaluate(`(() => {
        const text = document.body.innerText;
        const licenseNodes = [...document.querySelectorAll('[class*="license" i], [id*="license" i]')]
          .map((el) => el.tagName + '.' + String(el.className));
        return { text, licenseNodes };
      })()`);
      check(settingsInfo.text.includes('GPL-3.0-only'), 'Settings does not show the GPL-3.0-only license fact');
      check(settingsInfo.text.includes('Open source on GitHub'), 'Settings does not show the open source fact');
      check(settingsInfo.text.includes(VERSION), `Settings does not show version ${VERSION}`);
      check(
        !/gumroad|licen[cs]e key|activation|deactivate|licence/i.test(settingsInfo.text),
        'Settings contains license-key, activation or licence text',
      );
      check(
        settingsInfo.licenseNodes.length === 0,
        `Settings still has license-styled elements: ${settingsInfo.licenseNodes.join(', ')}`,
      );

      const darkClicked = await cdp.evaluate(`(() => {
        const button = [...document.querySelectorAll('button')].find((b) => b.textContent.trim() === 'Dark');
        if (!button) return false;
        button.click();
        return true;
      })()`);
      check(darkClicked === true, 'Could not find the Dark theme button in Settings');
      await sleep(400);
      const darkInfo = await cdp.evaluate(`(() => ({
        theme: document.documentElement.dataset.theme,
        hasLicenseNode: document.querySelectorAll('[class*="license" i], [id*="license" i]').length > 0,
      }))()`);
      check(darkInfo.theme === 'dark', `Dark theme did not apply in Settings (theme=${darkInfo.theme})`);
      check(!darkInfo.hasLicenseNode, 'A license-styled element appeared after switching to dark mode');

      const scrolled = await cdp.evaluate(`(() => {
        const heading = [...document.querySelectorAll('h2')].find((h) =>
          h.textContent.includes('Local-first by design.'),
        );
        if (!heading) return false;
        heading.scrollIntoView({ block: 'center' });
        return true;
      })()`);
      check(scrolled === true, 'Could not scroll to the About card in Settings');
      await sleep(350);

      const settingsShot = await cdp.send('Page.captureScreenshot', { format: 'png' });
      const settingsPath = path.join(shotsDir, 'runtime-settings.png');
      fs.writeFileSync(settingsPath, Buffer.from(settingsShot.data, 'base64'));
      notes.push(`Runtime screenshot: ${settingsPath.startsWith(ROOT) ? rel(settingsPath) : settingsPath}`);
    }

    const pageChecks = [
      ['Playbook', 'Playbook & Rules'],
      ['All-Time Analysis', 'Every trade you have ever recorded'],
      ['Watchlist', 'The names you are stalking, trading or holding.'],
      ['Consistency', 'Every trading day of the year'],
    ];
    for (const [label, marker] of pageChecks) {
      const navClicked = await cdp.evaluate(`(() => {
        const button = [...document.querySelectorAll('button')].find((b) => b.textContent.trim() === ${JSON.stringify(label)});
        if (!button) return false;
        button.click();
        return true;
      })()`);
      check(navClicked === true, `Could not open the ${label} page from the sidebar`);
      if (navClicked) {
        await waitFor(
          async () => await cdp.evaluate(`document.body.innerText.includes(${JSON.stringify(marker)})`),
          8000,
          150,
        );
        check(
          await cdp.evaluate(`document.body.innerText.includes(${JSON.stringify(marker)})`),
          `The ${label} page did not render its content`,
        );
      }
    }

    // Saved symbols: save three symbols, confirm the trigger is icon-only,
    // hold to enter removal mode, delete two, then import a ZIP that carries
    // saved symbols and confirm the ticket and settings.json pick them up.
    const journalClicked = await cdp.evaluate(`(() => {
      const button = [...document.querySelectorAll('button')].find((b) => b.textContent.trim() === 'Trading Journal');
      if (!button) return false;
      button.click();
      return true;
    })()`);
    check(journalClicked === true, 'Could not open the Trading Journal page from the sidebar');
    await sleep(350);
    const ticketOpened = await cdp.evaluate(`(() => {
      const button = [...document.querySelectorAll('button')].find((b) => b.textContent.trim() === 'Record your first trade');
      if (!button) return false;
      button.click();
      return true;
    })()`);
    check(ticketOpened === true, 'Could not open the trade ticket from the empty journal');
    const ticketReady = ticketOpened
      ? await waitFor(
          async () => await cdp.evaluate(`Boolean(document.querySelector('input[aria-label="Trade symbol"]'))`),
          6000,
          150,
        )
      : false;
    check(ticketReady === true, 'The trade ticket did not render the Symbol field');

    const setSymbol = (symbol) =>
      cdp.evaluate(`(() => {
        const input = document.querySelector('input[aria-label="Trade symbol"]');
        if (!input) return false;
        const setter = Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set;
        setter.call(input, ${JSON.stringify(symbol)});
        input.dispatchEvent(new Event('input', { bubbles: true }));
        return true;
      })()`);
    const clickAt = async (point) => {
      await cdp.send('Input.dispatchMouseEvent', { type: 'mouseMoved', x: point.x, y: point.y });
      await cdp.send('Input.dispatchMouseEvent', { type: 'mousePressed', x: point.x, y: point.y, button: 'left', clickCount: 1 });
      await cdp.send('Input.dispatchMouseEvent', { type: 'mouseReleased', x: point.x, y: point.y, button: 'left', clickCount: 1 });
    };
    if (ticketReady) {
      for (const symbol of ['nvda', 'aapl', 'msft']) {
        const typed = await setSymbol(symbol);
        await sleep(150);
        const clickedSave = await cdp.evaluate(`(() => {
          const button = document.querySelector('.symbol-save');
          if (!button || button.disabled) return false;
          button.click();
          return true;
        })()`);
        check(
          typed === true && clickedSave === true,
          `Could not save the symbol ${symbol.toUpperCase()} from the trade ticket`,
        );
        await sleep(300);
      }
      // Clear the Symbol field so the picker counts every saved symbol.
      await setSymbol('');
      await waitFor(
        async () => await cdp.evaluate(`document.querySelector('.symbol-save-hint')?.textContent.trim() === '3 saved'`),
        4000,
        150,
      );
      const hintText = await cdp.evaluate(`document.querySelector('.symbol-save-hint')?.textContent.trim() ?? ''`);
      check(hintText === '3 saved', `Expected the ticket to report 3 saved symbols, got "${hintText}"`);
      const triggerInfo = await cdp.evaluate(`(() => {
        const trigger = document.querySelector('.symbol-select');
        return trigger ? { text: trigger.textContent.trim(), label: trigger.getAttribute('aria-label') } : null;
      })()`);
      check(triggerInfo !== null, 'The saved-symbol dropdown trigger is missing from the trade ticket');
      check(
        triggerInfo?.text === '',
        `The saved-symbol dropdown must be icon-only; its text is "${triggerInfo?.text}"`,
      );
      check(
        triggerInfo?.label === 'Saved symbols, 3 saved',
        `Unexpected saved-symbol trigger label: ${triggerInfo?.label}`,
      );
      const optionPoint = (symbol) =>
        cdp.evaluate(`(() => {
          const option = [...document.querySelectorAll('.vt-menu-option')].find(
            (b) => b.textContent.trim() === ${JSON.stringify(symbol)},
          );
          if (!option) return null;
          const r = option.getBoundingClientRect();
          return { x: r.left + r.width / 2, y: r.top + r.height / 2 };
        })()`);
      const centerOf = (selector) =>
        cdp.evaluate(`(() => {
          const el = document.querySelector(${JSON.stringify(selector)});
          if (!el) return null;
          const r = el.getBoundingClientRect();
          return { x: r.left + r.width / 2, y: r.top + r.height / 2 };
        })()`);

      const triggerPoint = await centerOf('.symbol-select');
      if (triggerPoint) await clickAt(triggerPoint);
      await waitFor(
        async () => await cdp.evaluate(`document.querySelectorAll('.vt-menu-option').length === 3`),
        4000,
        150,
      );
      const menuInfo = await cdp.evaluate(`(() => ({
        options: [...document.querySelectorAll('.vt-menu-option')].map((b) => b.textContent.trim()),
        hint: document.querySelector('.vt-menu-hint')?.textContent.trim() ?? '',
      }))()`);
      check(
        ['AAPL', 'MSFT', 'NVDA'].every((symbol) => menuInfo.options.includes(symbol)),
        `Saved-symbol menu does not list AAPL, MSFT and NVDA: ${menuInfo.options.join(', ')}`,
      );
      check(/hold/i.test(menuInfo.hint), `Saved-symbol menu is missing the hold-to-remove hint: "${menuInfo.hint}"`);

      // Hold AAPL for longer than the hold delay to enter selection mode.
      const aaplPoint = await optionPoint('AAPL');
      check(aaplPoint !== null, 'Could not find AAPL in the saved-symbol menu');
      if (aaplPoint) {
        await cdp.send('Input.dispatchMouseEvent', { type: 'mouseMoved', x: aaplPoint.x, y: aaplPoint.y });
        await cdp.send('Input.dispatchMouseEvent', {
          type: 'mousePressed',
          x: aaplPoint.x,
          y: aaplPoint.y,
          button: 'left',
          clickCount: 1,
        });
        await sleep(700);
        await cdp.send('Input.dispatchMouseEvent', {
          type: 'mouseReleased',
          x: aaplPoint.x,
          y: aaplPoint.y,
          button: 'left',
          clickCount: 1,
        });
        await sleep(250);
      }
      const heldInfo = await cdp.evaluate(`(() => ({
        selecting: Boolean(document.querySelector('.vt-menu-manage')),
        checked: [...document.querySelectorAll('.vt-menu-option.is-checked')].map((b) => b.textContent.trim()),
        removeLabel: document.querySelector('.vt-menu-remove')?.textContent.trim() ?? '',
        stillOpen: Boolean(document.querySelector('.vt-menu')),
      }))()`);
      check(heldInfo.stillOpen, 'Holding a saved symbol closed the saved-symbol menu');
      check(heldInfo.selecting, 'Holding a saved symbol did not open removal mode');
      check(
        heldInfo.checked.length === 1 && heldInfo.checked[0] === 'AAPL',
        `Holding AAPL should check only AAPL, checked: ${heldInfo.checked.join(', ')}`,
      );
      check(heldInfo.removeLabel === 'Remove 1', `Expected "Remove 1", got "${heldInfo.removeLabel}"`);

      const nvdaPoint = await optionPoint('NVDA');
      if (nvdaPoint) await clickAt(nvdaPoint);
      await sleep(200);
      const multiInfo = await cdp.evaluate(`(() => ({
        checked: [...document.querySelectorAll('.vt-menu-option.is-checked')].map((b) => b.textContent.trim()),
        removeLabel: document.querySelector('.vt-menu-remove')?.textContent.trim() ?? '',
      }))()`);
      check(
        multiInfo.checked.length === 2 && multiInfo.checked.includes('NVDA'),
        `Selecting NVDA should check two symbols, checked: ${multiInfo.checked.join(', ')}`,
      );
      check(multiInfo.removeLabel === 'Remove 2', `Expected "Remove 2", got "${multiInfo.removeLabel}"`);

      const removePoint = await centerOf('.vt-menu-remove');
      if (removePoint) await clickAt(removePoint);
      await waitFor(async () => await cdp.evaluate(`!document.querySelector('.vt-menu')`), 4000, 150);
      await sleep(250);
      const afterRemove = await cdp.evaluate(`(() => ({
        menuOpen: Boolean(document.querySelector('.vt-menu')),
        hint: document.querySelector('.symbol-save-hint')?.textContent.trim() ?? '',
        triggerLabel: document.querySelector('.symbol-select')?.getAttribute('aria-label') ?? '',
        toast: document.body.innerText.includes('2 symbols removed from saved symbols.'),
      }))()`);
      check(!afterRemove.menuOpen, 'The saved-symbol menu stayed open after Remove');
      check(/1 saved/.test(afterRemove.hint), `Saved-symbol hint after removal should report 1 saved, got "${afterRemove.hint}"`);
      check(
        afterRemove.triggerLabel === 'Saved symbols, 1 saved',
        `Saved-symbol trigger after removal should report 1 saved, got "${afterRemove.triggerLabel}"`,
      );
      check(afterRemove.toast, 'Removal toast did not appear after removing two saved symbols');

      // A ZIP backup that carries saved symbols fills the ticket and settings.json.
      try {
        const requireShared = createRequire(import.meta.url);
        const vaultTransfer = requireShared(abs('dist-electron/shared/vaultTransfer.js'));
        const archive = vaultTransfer.buildVaultArchive({
          journal: {
            trades: [
              {
                id: 'import_tsla',
                date: '2026-12-01',
                symbol: 'TSLA',
                entryPrice: 100,
                stopLoss: 95,
                takeProfits: [110],
                exitPrice: 110,
                result: 10,
                notes: '',
              },
            ],
            updatedAt: '2026-12-01T12:00:00.000Z',
          },
          settings: { theme: 'dark', currency: 'USD', watchlist: true, savedSymbols: ['AMZN', 'TSLA'] },
          strategies: [],
          watchlist: [],
          resolveMedia: () => null,
          appVersion: VERSION,
          exportedAt: new Date('2026-12-01T12:00:00.000Z'),
        });
        const importResult = await cdp.evaluate(
          `window.vaultTrade.importVaultZip(${JSON.stringify(Buffer.from(archive.bytes).toString('base64'))})`,
        );
        check(importResult?.ok === true, `ZIP import in the packaged app failed: ${importResult?.message}`);
        check(
          JSON.stringify(importResult?.settings?.savedSymbols) === JSON.stringify(['AMZN', 'TSLA']),
          `ZIP import did not return saved symbols: ${JSON.stringify(importResult?.settings?.savedSymbols)}`,
        );
        // The import above called the IPC bridge directly, so reload the window
        // to read the saved vault back through the normal boot path.
        await cdp.send('Page.reload', { ignoreCache: true });
        const reloaded = await waitFor(
          async () =>
            await cdp.evaluate(
              `Boolean(window.vaultTrade) && document.body.innerText.includes('Trading Journal') && !document.body.innerText.includes('Your first trade starts here.')`,
            ),
          15000,
          250,
        );
        check(reloaded === true, 'The app did not boot into the imported journal after reload');
        const afterReload = await cdp.evaluate(`(async () => {
          const b = await window.vaultTrade.bootstrap();
          return {
            trades: b.journal.trades.map((t) => t.symbol),
            saved: b.settings.savedSymbols,
          };
        })()`);
        check(
          JSON.stringify(afterReload.trades) === JSON.stringify(['TSLA']),
          `The imported TSLA trade was not persisted: ${JSON.stringify(afterReload.trades)}`,
        );
        check(
          JSON.stringify(afterReload.saved) === JSON.stringify(['AMZN', 'TSLA']),
          `The imported saved symbols were not persisted: ${JSON.stringify(afterReload.saved)}`,
        );
        const addClicked = await cdp.evaluate(`(() => {
          const button = [...document.querySelectorAll('button')].find((b) => b.textContent.trim() === 'Add trade');
          if (!button) return false;
          button.click();
          return true;
        })()`);
        check(addClicked === true, 'Could not open the trade ticket after ZIP import');
        await waitFor(async () => await cdp.evaluate(`Boolean(document.querySelector('.symbol-select'))`), 6000, 150);
        const importedLabel = await cdp.evaluate(
          `document.querySelector('.symbol-select')?.getAttribute('aria-label') ?? ''`,
        );
        check(
          importedLabel === 'Saved symbols, 2 saved',
          `The saved-symbol picker did not show the imported saved symbols: "${importedLabel}"`,
        );
        const importedTrigger = await centerOf('.symbol-select');
        if (importedTrigger) await clickAt(importedTrigger);
        await waitFor(
          async () => await cdp.evaluate(`document.querySelectorAll('.vt-menu-option').length === 2`),
          4000,
          150,
        );
        const importedOptions = await cdp.evaluate(
          `[...document.querySelectorAll('.vt-menu-option')].map((b) => b.textContent.trim())`,
        );
        check(
          ['AMZN', 'TSLA'].every((symbol) => importedOptions.includes(symbol)),
          `The saved-symbol menu does not list the imported symbols: ${importedOptions.join(', ')}`,
        );
        notes.push(`ZIP import in the packaged app: ${importResult?.message} · picker now shows ${importedOptions.join(', ')}`);
      } catch (error) {
        errors.push(`ZIP import in the packaged app failed: ${error.message}`);
      }

      // Close the saved-symbol menu (if open) and the ticket drawer before sync.
      const menuClosed = await cdp.evaluate(`(() => {
        if (!document.querySelector('.vt-menu')) return true;
        const trigger = document.querySelector('.symbol-select');
        if (!trigger) return false;
        trigger.click();
        return true;
      })()`);
      check(menuClosed === true, 'Could not close the saved-symbol menu');
      await sleep(200);
      const drawerClosed = await cdp.evaluate(`(() => {
        const button = document.querySelector('button[aria-label="Close"]');
        if (!button) return false;
        button.click();
        return true;
      })()`);
      check(drawerClosed === true, 'Could not close the trade ticket drawer');
      await sleep(350);
    }

    const syncOpened = await cdp.evaluate(`(() => {
      const button = [...document.querySelectorAll('button')].find((b) => b.getAttribute('aria-label') === 'Sync with a QR invite');
      if (!button) return false;
      button.click();
      return true;
    })()`);
    check(syncOpened === true, 'Could not open the QR sync screen from the header');
    if (syncOpened) {
      await waitFor(
        async () => await cdp.evaluate(`document.body.innerText.includes('Show my QR') && document.body.innerText.includes('Same network')`),
        8000,
        150,
      );
      check(
        await cdp.evaluate(`document.body.innerText.includes('Show my QR') && document.body.innerText.includes('Same network')`),
        'QR sync screen did not render',
      );
      const startClicked = await cdp.evaluate(`(() => {
        const button = [...document.querySelectorAll('[role="dialog"] button')].find((b) => b.textContent.trim() === 'Start');
        if (!button) return false;
        button.click();
        return true;
      })()`);
      check(startClicked === true, 'Could not start a QR invite in the packaged app');
      if (startClicked) {
        await waitFor(
          async () =>
            await cdp.evaluate(
              `Boolean(document.querySelector('.sync-qr-canvas')) && document.body.innerText.includes('Expires in')`,
            ),
          12000,
          200,
        );
        const qrInfo = await cdp.evaluate(`(() => {
          const canvas = document.querySelector('.sync-qr-canvas');
          return canvas ? { width: canvas.width, height: canvas.height } : null;
        })()`);
        check(
          Boolean(qrInfo) && qrInfo.width > 100 && qrInfo.height > 100,
          'QR invite did not draw a QR code in the packaged app',
        );
        check(
          await cdp.evaluate(`document.body.innerText.includes('Expires in')`),
          'QR invite countdown did not appear in the packaged app',
        );
      }
      const syncClosed = await cdp.evaluate(`(() => {
        const button =
          document.querySelector('[role="dialog"] button[aria-label="Close"]') ||
          [...document.querySelectorAll('[role="dialog"] button')].find((b) => b.textContent.trim() === 'Close');
        if (!button) return false;
        button.click();
        return true;
      })()`);
      check(syncClosed === true, 'Could not close the QR sync screen');
    }

    const dataDir = String(boot.dataDir);
    const journalFile = path.join(dataDir, 'journal.json');
    const settingsFile = path.join(dataDir, 'settings.json');
    check(fs.existsSync(journalFile), 'journal.json was not created in the isolated data folder');
    check(fs.existsSync(settingsFile), 'settings.json was not created in the isolated data folder');
    if (fs.existsSync(journalFile)) {
      const doc = JSON.parse(fs.readFileSync(journalFile, 'utf8'));
      check(
        Array.isArray(doc.trades) && doc.trades.length === 1 && doc.trades[0].symbol === 'TSLA',
        'ZIP import did not add the TSLA trade to the isolated journal.json',
      );
    }
    if (fs.existsSync(settingsFile)) {
      const saved = JSON.parse(fs.readFileSync(settingsFile, 'utf8'));
      check(saved.theme === 'dark', 'Theme change was not saved to the isolated settings.json');
      check(
        JSON.stringify(saved.savedSymbols) === JSON.stringify(['AMZN', 'TSLA']),
        `Isolated settings.json does not hold the imported saved symbols: ${JSON.stringify(saved.savedSymbols)}`,
      );
    }
    const stray = fs.readdirSync(dataDir).filter((name) => /licen[cs]e/i.test(name));
    check(stray.length === 0, `Unexpected license file in data folder: ${stray.join(', ')}`);

    notes.push(`Packaged app: ${rel(exePath)} · version ${boot.appVersion} · dataDir ${dataDir}`);
    notes.push('First launch: empty journal, no activation screen; Settings: GPL-3.0-only, open source on GitHub, no license card; Playbook, All-Time Analysis, Watchlist, Consistency and QR sync screens render; QR invite starts and draws a live QR with countdown.');
    notes.push('Saved symbols: icon-only trigger, hold-to-select removal of two symbols, ZIP import restores saved symbols in the ticket and settings.json.');
  } catch (error) {
    const tail = stderr.trim().split(/\r?\n/).slice(-3).join(' | ');
    errors.push(`Runtime check error: ${error.message}${tail ? ` · app stderr: ${tail}` : ''}`);
  } finally {
    try {
      cdp?.close();
    } catch {
      /* already closed */
    }
    if (child && child.exitCode === null) {
      if (process.platform === 'win32') {
        spawnSync('taskkill', ['/pid', String(child.pid), '/T', '/F'], { stdio: 'ignore' });
      } else {
        child.kill('SIGTERM');
      }
    }
    await sleep(600);
    try {
      fs.rmSync(tempRoot, { recursive: true, force: true });
    } catch {
      /* best effort cleanup */
    }
  }
}

function verifyLiveData() {
  const guardFile = abs('release-tmp/live-data-guard.json');
  if (!fs.existsSync(guardFile)) {
    errors.push('Missing release-tmp/live-data-guard.json; capture the live journal baseline before building or testing');
    return;
  }
  const guard = JSON.parse(fs.readFileSync(guardFile, 'utf8'));
  check(Array.isArray(guard.files) && guard.files.length > 0, 'Live-data guard has no files');
  for (const item of guard.files ?? []) {
    if (!fs.existsSync(item.path)) {
      errors.push(`Live journal is missing: ${item.path}`);
      continue;
    }
    const stat = fs.statSync(item.path);
    const hash = sha256File(item.path);
    check(hash === item.sha256, `Live journal hash changed: ${item.path}`);
    check(stat.size === item.size, `Live journal size changed: ${item.path}`);
    check(Math.abs(stat.mtimeMs - item.mtimeMs) < 2, `Live journal mtime changed: ${item.path}`);
    notes.push(`${item.path} · ${stat.size} bytes · sha256 ${hash.slice(0, 16)}… · untouched`);
  }
  const repoFiles = repositoryFiles();
  const data = repoFiles.filter((file) => /^(journal|settings|licen[cs]e)\.json$/i.test(path.basename(file)));
  check(data.length === 0, `Journal data found inside the repository: ${data.map(rel).join(', ')}`);
}

const MODES = {
  source: verifySource,
  docs: verifyDocs,
  build: verifyBuild,
  assets: verifyAssets,
  runtime: verifyRuntime,
  'live-data': verifyLiveData,
};

const mode = process.argv[2] ?? '';
if (!MODES[mode]) {
  console.error('Usage: node scripts/verify-release.mjs <source|docs|build|assets|runtime|live-data>');
  process.exit(2);
}

await MODES[mode]();

if (errors.length) {
  console.error(`\n${mode} verification failed:`);
  for (const error of errors) console.error(`  - ${error}`);
  process.exit(1);
}
for (const note of notes) console.log(note);
console.log(SUCCESS[mode]);
