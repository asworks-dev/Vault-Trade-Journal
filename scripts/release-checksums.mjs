#!/usr/bin/env node
/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 *
 * Writes release/SHA256SUMS.txt for the EXE installer, MSI installer, portable ZIP and source tarball.
 */
import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const pkg = JSON.parse(fs.readFileSync(path.join(ROOT, 'package.json'), 'utf8'));
const releaseDir = path.join(ROOT, 'release');
const assets = [
  `Vault-Trade-Journal-Setup-${pkg.version}.exe`,
  `Vault-Trade-Journal-${pkg.version}-win-x64.msi`,
  `Vault-Trade-Journal-${pkg.version}-win-x64.zip`,
  `Vault-Trade-Journal-${pkg.version}-source.tar.gz`,
];

const lines = [];
let missing = false;
for (const name of assets) {
  const file = path.join(releaseDir, name);
  if (!fs.existsSync(file)) {
    console.error(`Missing release asset: release/${name}`);
    missing = true;
    continue;
  }
  const hash = crypto.createHash('sha256').update(fs.readFileSync(file)).digest('hex');
  lines.push(`${hash}  ${name}`);
}
if (missing) process.exit(1);

const sumsPath = path.join(releaseDir, 'SHA256SUMS.txt');
fs.writeFileSync(sumsPath, `${lines.join('\n')}\n`);
console.log('Wrote release/SHA256SUMS.txt');
for (const line of lines) console.log(line);
