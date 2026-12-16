#!/usr/bin/env node
/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 *
 * Prepares electron-builder's Windows tooling so `npm run make` can package the
 * app on a normal (non-elevated) Windows account.
 *
 * Why this exists
 * ---------------
 * To stamp the icon and version info onto Vault Trade.exe, electron-builder
 * downloads `winCodeSign-2.6.0.7z` and unpacks it with its bundled 7-Zip. That
 * archive also ships macOS and Linux tooling, and the macOS libraries inside it
 * are stored as symbolic links. Creating a symbolic link on Windows requires
 * SeCreateSymbolicLinkPrivilege (Developer Mode or an elevated shell), so 7-Zip
 * aborts with:
 *
 *     ERROR: Cannot create symbolic link : A required privilege is not held by
 *     the client. : ...\darwin\10.12\lib\libcrypto.dylib
 *
 * Nothing on Windows uses those files, so this script extracts the same archive
 * without the `darwin/` and `linux/` trees and leaves the result in the exact
 * cache directory electron-builder looks for. When electron-builder finds it, it
 * skips its own download/extract step entirely and packaging continues.
 *
 * The script is idempotent: if the tools are already in place it does nothing.
 * It never fails a build on its own — if preparation is not possible it warns
 * and lets electron-builder use its normal path.
 */

import { spawnSync } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import https from 'node:https';
import { fileURLToPath } from 'node:url';

const VENDOR = 'winCodeSign';
const VERSION = '2.6.0';
const ARCHIVE_URL = `https://github.com/electron-userland/electron-builder-binaries/releases/download/${VENDOR}-${VERSION}/${VENDOR}-${VERSION}.7z`;

/** Files that must exist before electron-builder will reuse the folder. */
const REQUIRED = [
  'rcedit-x64.exe',
  path.join('windows-10', 'x64', 'signtool.exe'),
  path.join('windows-10', 'ia32', 'signtool.exe'),
];

const projectRoot = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');

function log(message) {
  console.log(`[builder-tools] ${message}`);
}

function isPrepared(dir) {
  return REQUIRED.every((relative) => fs.existsSync(path.join(dir, relative)));
}

function cacheRoot() {
  if (process.env.ELECTRON_BUILDER_CACHE) return process.env.ELECTRON_BUILDER_CACHE;
  const appData =
    process.env.LOCALAPPDATA || path.join(os.homedir(), 'AppData', 'Local');
  return path.join(appData, 'electron-builder', 'Cache');
}

function sevenZip() {
  const candidates = [
    path.join(projectRoot, 'node_modules', '7zip-bin', 'win', 'x64', '7za.exe'),
    path.join(projectRoot, 'node_modules', '7zip-bin', 'win', 'ia32', '7za.exe'),
  ];
  return candidates.find((candidate) => fs.existsSync(candidate)) ?? null;
}

function download(url, destination) {
  return new Promise((resolve, reject) => {
    const request = https.get(
      url,
      { headers: { 'user-agent': 'vault-trade-build' } },
      (response) => {
        if (response.statusCode === 301 || response.statusCode === 302 || response.statusCode === 307) {
          response.resume();
          const location = response.headers.location;
          if (!location) {
            reject(new Error(`Redirect without a location (HTTP ${response.statusCode})`));
            return;
          }
          download(location, destination).then(resolve, reject);
          return;
        }
        if (response.statusCode !== 200) {
          response.resume();
          reject(new Error(`HTTP ${response.statusCode} for ${url}`));
          return;
        }
        const file = fs.createWriteStream(destination);
        response.pipe(file);
        file.on('finish', () => file.close(() => resolve(destination)));
        file.on('error', reject);
      },
    );
    request.setTimeout(60_000, () => request.destroy(new Error('download timed out')));
    request.on('error', reject);
  });
}

/** Reuses an archive a previous electron-builder attempt already downloaded. */
function existingArchive(vendorDir) {
  if (!fs.existsSync(vendorDir)) return null;
  for (const entry of fs.readdirSync(vendorDir)) {
    if (!entry.endsWith('.7z')) continue;
    const candidate = path.join(vendorDir, entry);
    try {
      // The winCodeSign archive is ~5.5 MB; anything wildly smaller is a leftover.
      if (fs.statSync(candidate).size > 4 * 1024 * 1024) return candidate;
    } catch {
      /* ignore unreadable leftovers */
    }
  }
  return null;
}

async function archive(vendorDir) {
  const cached = existingArchive(vendorDir);
  if (cached) {
    log(`reusing cached archive ${cached}`);
    return cached;
  }
  const destination = path.join(
    fs.mkdtempSync(path.join(os.tmpdir(), 'vault-trade-tools-')),
    `${VENDOR}-${VERSION}.7z`,
  );
  log(`downloading ${ARCHIVE_URL}`);
  await download(ARCHIVE_URL, destination);
  return destination;
}

function extract(archivePath, destination) {
  const zip = sevenZip();
  if (!zip) throw new Error('7-Zip from node_modules/7zip-bin is missing; run npm install');
  fs.mkdirSync(destination, { recursive: true });
  const result = spawnSync(
    zip,
    [
      'x',
      archivePath,
      `-o${destination}`,
      '-xr!darwin',
      '-xr!linux',
      '-snld',
      '-bd',
      '-y',
    ],
    { stdio: ['ignore', 'pipe', 'pipe'], windowsHide: true },
  );
  if (result.status !== 0) {
    const detail = `${result.stderr ?? ''}${result.stdout ?? ''}`.trim().split('\n').slice(-3).join(' ');
    throw new Error(`7-Zip exited with ${result.status}${detail ? `: ${detail}` : ''}`);
  }
}

async function main() {
  if (process.platform !== 'win32') {
    log('not Windows — nothing to prepare');
    return;
  }

  const vendorDir = path.join(cacheRoot(), VENDOR);
  const target = path.join(vendorDir, `${VENDOR}-${VERSION}`);

  if (isPrepared(target)) {
    log(`toolkit already in place at ${target}`);
    return;
  }

  const staging = fs.mkdtempSync(path.join(os.tmpdir(), 'vault-trade-wincodesign-'));
  try {
    const archivePath = await archive(vendorDir);
    log('extracting Windows tooling (skipping macOS/Linux symlinks)');
    extract(archivePath, staging);
    if (!isPrepared(staging)) {
      throw new Error('the extracted archive is missing the Windows tools');
    }
    fs.rmSync(target, { recursive: true, force: true });
    fs.mkdirSync(vendorDir, { recursive: true });
    fs.cpSync(staging, target, { recursive: true });
    log(`toolkit ready at ${target}`);
  } finally {
    fs.rmSync(staging, { recursive: true, force: true });
  }
}

main().catch((error) => {
  console.warn(`[builder-tools] could not pre-seed the Windows toolkit: ${error.message}`);
  console.warn(
    '[builder-tools] letting electron-builder fetch it normally — if that fails with ' +
      '"Cannot create symbolic link", enable Windows Developer Mode and run the build again.',
  );
});
