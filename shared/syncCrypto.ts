/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
/* Sync cryptography built on WebCrypto so the same code runs in the Electron
   main process (Node) and in the browser preview. Nothing here is a secret at
   rest: keys and tokens live only in memory for one sync session. */
import type { webcrypto } from 'node:crypto';
import { base64ToBytes, bytesToBase64 } from './base64';

/** WebCrypto key type shared by the DOM and Node typings. */
export type SyncCryptoKey = webcrypto.CryptoKey;

const encoder = new TextEncoder();
const decoder = new TextDecoder();

export function utf8(text: string): Uint8Array {
  return encoder.encode(text);
}

export function fromUtf8(bytes: Uint8Array): string {
  return decoder.decode(bytes);
}

/** Copies bytes into a plain ArrayBuffer accepted by WebCrypto in every runtime. */
function arrayBuffer(data: Uint8Array): ArrayBuffer {
  const copy = new ArrayBuffer(data.byteLength);
  new Uint8Array(copy).set(data);
  return copy;
}

export function toBase64Url(bytes: Uint8Array): string {
  return bytesToBase64(bytes).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

export function fromBase64Url(text: string): Uint8Array | null {
  if (typeof text !== 'string' || !text || !/^[A-Za-z0-9_-]+$/.test(text)) return null;
  const padded = text.replace(/-/g, '+').replace(/_/g, '/') + '='.repeat((4 - (text.length % 4)) % 4);
  try {
    return base64ToBytes(padded);
  } catch {
    return null;
  }
}

export function isBase64Url(text: unknown, minLength = 16, maxLength = 128): text is string {
  return (
    typeof text === 'string' &&
    text.length >= minLength &&
    text.length <= maxLength &&
    /^[A-Za-z0-9_-]+$/.test(text)
  );
}

/** Cryptographically random, URL-safe text (default 256 bits). */
export function randomToken(bytes = 32): string {
  const buffer = new Uint8Array(bytes);
  crypto.getRandomValues(buffer);
  return toBase64Url(buffer);
}

/** 128-bit random session or device id. */
export function randomId(): string {
  return randomToken(16);
}

export function bytesToHex(bytes: Uint8Array): string {
  let out = '';
  for (const byte of bytes) out += byte.toString(16).padStart(2, '0');
  return out;
}

export async function sha256Bytes(data: Uint8Array): Promise<Uint8Array> {
  const digest = await crypto.subtle.digest('SHA-256', arrayBuffer(data));
  return new Uint8Array(digest);
}

export async function sha256Hex(data: Uint8Array | string): Promise<string> {
  return bytesToHex(await sha256Bytes(typeof data === 'string' ? utf8(data) : data));
}

/** Compares two hex strings without an early exit on the first difference. */
export function timingSafeEqualHex(a: string, b: string): boolean {
  if (typeof a !== 'string' || typeof b !== 'string') return false;
  if (!/^[a-f0-9]+$/i.test(a) || !/^[a-f0-9]+$/i.test(b)) return false;
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i += 1) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}

export interface SyncKeyPair {
  publicKey: string;
  privateKey: SyncCryptoKey;
}

export async function generateKeyPair(): Promise<SyncKeyPair> {
  const pair = (await crypto.subtle.generateKey(
    { name: 'ECDH', namedCurve: 'P-256' },
    true,
    ['deriveBits'],
  )) as unknown as webcrypto.CryptoKeyPair;
  const raw = new Uint8Array(await crypto.subtle.exportKey('raw', pair.publicKey));
  return { publicKey: toBase64Url(raw), privateKey: pair.privateKey };
}

export function isPublicKey(value: unknown): value is string {
  if (!isBase64Url(value, 80, 100)) return false;
  const raw = fromBase64Url(value);
  return Boolean(raw && raw.length === 65 && raw[0] === 4);
}

export async function deriveSharedBits(privateKey: SyncCryptoKey, peerPublicKey: string): Promise<Uint8Array> {
  const raw = fromBase64Url(peerPublicKey);
  if (!raw || raw.length !== 65 || raw[0] !== 4) throw new Error('The other device sent an invalid key.');
  const peer = await crypto.subtle.importKey(
    'raw',
    arrayBuffer(raw),
    { name: 'ECDH', namedCurve: 'P-256' },
    false,
    [],
  );
  const bits = await crypto.subtle.deriveBits({ name: 'ECDH', public: peer }, privateKey, 256);
  return new Uint8Array(bits);
}

async function hkdfAesKey(
  material: Uint8Array,
  salt: string,
  info: string,
): Promise<SyncCryptoKey> {
  const base = await crypto.subtle.importKey('raw', arrayBuffer(material), 'HKDF', false, ['deriveKey']);
  return crypto.subtle.deriveKey(
    { name: 'HKDF', hash: 'SHA-256', salt: arrayBuffer(utf8(salt)), info: arrayBuffer(utf8(info)) },
    base,
    { name: 'AES-GCM', length: 256 },
    false,
    ['encrypt', 'decrypt'],
  );
}

/** Session key from the ECDH secret, bound to the session id and handshake transcript. */
export async function deriveSessionKey(
  sharedBits: Uint8Array,
  sid: string,
  transcript: string,
): Promise<SyncCryptoKey> {
  return hkdfAesKey(sharedBits, sid, `vaulttrade-sync-session-v1|${transcript}`);
}

/** Key derived from the invite token, used before the ECDH handshake completes. */
export async function deriveTokenKey(
  token: string,
  sid: string,
  purpose: 'join' | 'auth',
): Promise<SyncCryptoKey> {
  return hkdfAesKey(utf8(token), sid, `vaulttrade-sync-${purpose}-v1`);
}

/** HMAC-SHA256 proof that the sender knows the invite/pairing token. */
export async function tokenProof(token: string, transcript: string): Promise<string> {
  const key = await crypto.subtle.importKey(
    'raw',
    arrayBuffer(utf8(token)),
    { name: 'HMAC', hash: 'SHA-256' },
    false,
    ['sign'],
  );
  const signature = await crypto.subtle.sign('HMAC', key, arrayBuffer(utf8(transcript)));
  return bytesToHex(new Uint8Array(signature));
}

export async function verifyTokenProof(
  token: string,
  transcript: string,
  proof: unknown,
): Promise<boolean> {
  if (typeof proof !== 'string') return false;
  const expected = await tokenProof(token, transcript);
  return timingSafeEqualHex(expected, proof);
}

export interface SealedBox {
  iv: string;
  ct: string;
}

/** AES-256-GCM encrypts a JSON value with a fresh 96-bit IV and binds the AAD. */
export async function sealJson(key: SyncCryptoKey, value: unknown, aad: string): Promise<SealedBox> {
  const iv = new Uint8Array(12);
  crypto.getRandomValues(iv);
  const plain = utf8(JSON.stringify(value));
  const sealed = await crypto.subtle.encrypt(
    { name: 'AES-GCM', iv: arrayBuffer(iv), additionalData: arrayBuffer(utf8(aad)) },
    key,
    arrayBuffer(plain),
  );
  return { iv: toBase64Url(iv), ct: toBase64Url(new Uint8Array(sealed)) };
}

export async function openJson<T>(key: SyncCryptoKey, box: SealedBox, aad: string): Promise<T> {
  if (!box || typeof box !== 'object') throw new Error('Malformed encrypted message.');
  const iv = fromBase64Url(box.iv);
  const ct = fromBase64Url(box.ct);
  if (!iv || iv.length !== 12 || !ct || ct.length < 16) {
    throw new Error('Malformed encrypted message.');
  }
  const plain = await crypto.subtle.decrypt(
    { name: 'AES-GCM', iv: arrayBuffer(iv), additionalData: arrayBuffer(utf8(aad)) },
    key,
    arrayBuffer(ct),
  );
  return JSON.parse(fromUtf8(new Uint8Array(plain))) as T;
}

/** Six digits both devices can compare after pairing. */
export async function safetyCode(transcript: string): Promise<string> {
  const digest = await sha256Bytes(utf8(transcript));
  const value =
    ((digest[0] << 24) | (digest[1] << 16) | (digest[2] << 8) | digest[3]) >>> 0;
  return String(value % 1_000_000).padStart(6, '0');
}
