#!/usr/bin/env node
/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 *
 * Creates release/Vault-Trade-Journal-<version>-source.tar.gz from git HEAD.
 * The working tree must be clean so the archive always matches the tagged commit.
 */
import { spawnSync } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const pkg = JSON.parse(fs.readFileSync(path.join(ROOT, 'package.json'), 'utf8'));
const releaseDir = path.join(ROOT, 'release');
const outFile = path.join(releaseDir, `Vault-Trade-Journal-${pkg.version}-source.tar.gz`);

const status = spawnSync('git', ['status', '--porcelain'], { cwd: ROOT, encoding: 'utf8' });
if (status.error || status.status !== 0) {
  console.error('git is required to create the source archive.');
  process.exit(1);
}
if (status.stdout.trim()) {
  console.error('Working tree is not clean. Commit your changes before creating the source archive.');
  console.error(status.stdout.trim());
  process.exit(1);
}

fs.mkdirSync(releaseDir, { recursive: true });
fs.rmSync(outFile, { force: true });

const archive = spawnSync(
  'git',
  [
    'archive',
    '--format=tar.gz',
    `--prefix=Vault-Trade-Journal-${pkg.version}/`,
    '-o',
    outFile,
    'HEAD',
  ],
  { cwd: ROOT, encoding: 'utf8' },
);
if (archive.error || archive.status !== 0) {
  console.error(archive.error?.message || archive.stderr || archive.stdout || 'git archive failed');
  process.exit(1);
}

const size = fs.statSync(outFile).size;
console.log(`Created release/${path.basename(outFile)} (${(size / 1024).toFixed(1)} KB) from HEAD.`);
