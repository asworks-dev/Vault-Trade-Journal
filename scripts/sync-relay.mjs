#!/usr/bin/env node
/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 *
 * Small store-and-forward relay for QR sync between two different internet
 * connections. It only sees session ids, token hashes (SHA-256), sizes and
 * ciphertext envelopes: the invite token never reaches it and every payload is
 * encrypted end to end by the two apps. Run it behind HTTPS in production:
 *
 *   PORT=8787 HOST=0.0.0.0 node scripts/sync-relay.mjs
 *
 * and start the desktop app with VT_SYNC_RELAY=https://relay.example.com
 */
import crypto from 'node:crypto';
import http from 'node:http';

const PORT = Number(process.env.PORT || 8787);
const HOST = process.env.HOST || '127.0.0.1';
const BODY_LIMIT = 2 * 1024 * 1024;
const ENVELOPE_LIMIT = 1_400_000;
const MAX_EXPIRY_MS = 15 * 60 * 1000;
const MAX_QUEUE = 1000;
const MAX_POLL_MS = 15_000;
const MAX_REQUESTS_PER_SESSION = 60_000;
const SID_RE = /^[A-Za-z0-9_-]{16,64}$/;
const AUTH_RE = /^[a-f0-9]{64}$/;
const ROLES = new Set(['host', 'guest']);

/** @type {Map<string, any>} */
const sessions = new Map();

function now() {
  return Date.now();
}

function reply(res, status, body) {
  if (res.writableEnded) return;
  res.statusCode = status;
  res.setHeader('Content-Type', 'application/json; charset=utf-8');
  res.setHeader('Cache-Control', 'no-store');
  res.setHeader('X-Content-Type-Options', 'nosniff');
  res.end(JSON.stringify(body));
}

function sameHex(a, b) {
  if (typeof a !== 'string' || typeof b !== 'string' || a.length !== b.length) return false;
  if (!/^[a-f0-9]+$/.test(a) || !/^[a-f0-9]+$/.test(b)) return false;
  return crypto.timingSafeEqual(Buffer.from(a, 'hex'), Buffer.from(b, 'hex'));
}

function readBody(req) {
  return new Promise((resolve, reject) => {
    const chunks = [];
    let total = 0;
    let done = false;
    const finish = (error, value) => {
      if (done) return;
      done = true;
      clearTimeout(timer);
      if (error) reject(error);
      else resolve(value);
    };
    const timer = setTimeout(() => {
      req.destroy();
      finish(Object.assign(new Error('Request timed out.'), { status: 408 }));
    }, 15_000);
    req.on('data', (chunk) => {
      total += chunk.length;
      if (total > BODY_LIMIT) {
        req.destroy();
        finish(Object.assign(new Error('Request too large.'), { status: 413 }));
        return;
      }
      chunks.push(chunk);
    });
    req.on('error', () => finish(Object.assign(new Error('Bad request.'), { status: 400 })));
    req.on('end', () => {
      if (done) return;
      if (!total) {
        finish(null, null);
        return;
      }
      try {
        finish(null, JSON.parse(Buffer.concat(chunks).toString('utf8')));
      } catch {
        finish(Object.assign(new Error('Invalid JSON.'), { status: 400 }));
      }
    });
  });
}

function wake(session, role) {
  const queue = role === 'host' ? session.hostWaiters : session.guestWaiters;
  for (const waiter of queue.splice(0)) waiter();
}

function cleanup() {
  const t = now();
  for (const [sid, session] of sessions) {
    if (session.exp <= t) {
      sessions.delete(sid);
      wake(session, 'host');
      wake(session, 'guest');
    }
  }
}
setInterval(cleanup, 15_000).unref();

function findSession(sid, auth, res) {
  if (typeof sid !== 'string' || !SID_RE.test(sid)) {
    reply(res, 400, { ok: false, error: 'Invalid session id.' });
    return null;
  }
  if (typeof auth !== 'string' || !AUTH_RE.test(auth)) {
    reply(res, 401, { ok: false, error: 'Invalid relay credentials.' });
    return null;
  }
  const session = sessions.get(sid);
  if (!session) {
    reply(res, 404, { ok: false, error: 'Session not found.' });
    return null;
  }
  if (!sameHex(session.auth, auth)) {
    reply(res, 401, { ok: false, error: 'Invalid relay credentials.' });
    return null;
  }
  if (session.exp <= now()) {
    sessions.delete(sid);
    reply(res, 410, { ok: false, error: 'Session expired.' });
    return null;
  }
  session.requests += 1;
  if (session.requests > MAX_REQUESTS_PER_SESSION) {
    reply(res, 429, { ok: false, error: 'Too many requests.' });
    return null;
  }
  return session;
}

async function handle(req, res) {
  try {
    if (req.headers.origin) {
      reply(res, 403, { ok: false, error: 'Browser origins are not allowed.' });
      return;
    }
    const url = new URL(req.url || '/', 'http://relay.local');
    if (req.method === 'GET' && url.pathname === '/relay/health') {
      reply(res, 200, { ok: true, sessions: sessions.size });
      return;
    }
    if (req.method !== 'POST' && !(req.method === 'GET' && url.pathname === '/relay/poll')) {
      reply(res, 405, { ok: false, error: 'Method not allowed.' });
      return;
    }
    if (req.method === 'POST') {
      const type = String(req.headers['content-type'] || '').toLowerCase();
      if (!type.startsWith('application/json')) {
        reply(res, 415, { ok: false, error: 'Send application/json.' });
        return;
      }
    }
    const body = req.method === 'POST' ? await readBody(req) : null;

    if (url.pathname === '/relay/register' && req.method === 'POST') {
      const { sid, auth, exp } = body || {};
      if (typeof sid !== 'string' || !SID_RE.test(sid)) {
        reply(res, 400, { ok: false, error: 'Invalid session id.' });
        return;
      }
      if (typeof auth !== 'string' || !AUTH_RE.test(auth)) {
        reply(res, 400, { ok: false, error: 'Invalid relay credentials.' });
        return;
      }
      if (typeof exp !== 'number' || !Number.isFinite(exp) || exp <= now() || exp > now() + MAX_EXPIRY_MS) {
        reply(res, 400, { ok: false, error: 'Invalid session expiry.' });
        return;
      }
      const existing = sessions.get(sid);
      if (existing && !sameHex(existing.auth, auth)) {
        reply(res, 409, { ok: false, error: 'Session id already in use.' });
        return;
      }
      if (!existing && sessions.size >= 5000) {
        reply(res, 503, { ok: false, error: 'Relay is busy.' });
        return;
      }
      if (existing) {
        existing.exp = Math.max(existing.exp, exp);
      } else {
        sessions.set(sid, {
          sid,
          auth,
          exp,
          joined: false,
          hostQueue: [],
          guestQueue: [],
          hostIndex: 0,
          guestIndex: 0,
          hostWaiters: [],
          guestWaiters: [],
          requests: 0,
        });
      }
      reply(res, 200, { ok: true });
      return;
    }

    if (url.pathname === '/relay/join' && req.method === 'POST') {
      const { sid, auth } = body || {};
      const session = findSession(sid, auth, res);
      if (!session) return;
      session.joined = true;
      reply(res, 200, { ok: true });
      return;
    }

    if (url.pathname === '/relay/send' && req.method === 'POST') {
      const { sid, role, auth, envelope } = body || {};
      const session = findSession(sid, auth, res);
      if (!session) return;
      if (!ROLES.has(role)) {
        reply(res, 400, { ok: false, error: 'Invalid role.' });
        return;
      }
      if (role === 'guest' && !session.joined) {
        reply(res, 403, { ok: false, error: 'Join the session first.' });
        return;
      }
      if (!envelope || typeof envelope !== 'object' || Array.isArray(envelope)) {
        reply(res, 400, { ok: false, error: 'Missing envelope.' });
        return;
      }
      if (Buffer.byteLength(JSON.stringify(envelope)) > ENVELOPE_LIMIT) {
        reply(res, 413, { ok: false, error: 'Envelope too large.' });
        return;
      }
      const toRole = role === 'host' ? 'guest' : 'host';
      const queue = toRole === 'host' ? session.hostQueue : session.guestQueue;
      if (queue.length >= MAX_QUEUE) {
        reply(res, 429, { ok: false, error: 'Mailbox is full.' });
        return;
      }
      const index = toRole === 'host' ? ++session.hostIndex : ++session.guestIndex;
      queue.push({ index, envelope });
      wake(session, toRole);
      reply(res, 200, { ok: true, index });
      return;
    }

    if (url.pathname === '/relay/poll' && req.method === 'GET') {
      const sid = url.searchParams.get('sid') || '';
      const role = url.searchParams.get('role') || '';
      const auth = url.searchParams.get('auth') || '';
      const afterRaw = Number(url.searchParams.get('after') || '0');
      const after = Number.isFinite(afterRaw) && afterRaw >= 0 ? Math.floor(afterRaw) : 0;
      const waitRaw = Number(url.searchParams.get('wait') || '0');
      const wait = Math.min(MAX_POLL_MS, Math.max(0, Number.isFinite(waitRaw) ? waitRaw : 0));
      const session = findSession(sid, auth, res);
      if (!session) return;
      if (!ROLES.has(role)) {
        reply(res, 400, { ok: false, error: 'Invalid role.' });
        return;
      }
      const queue = role === 'host' ? session.hostQueue : session.guestQueue;
      const waiters = role === 'host' ? session.hostWaiters : session.guestWaiters;
      const collect = () => queue.filter((entry) => entry.index > after).slice(0, 64);
      let messages = collect();
      if (!messages.length && wait > 0) {
        await new Promise((resolve) => {
          let settled = false;
          const finish = () => {
            if (settled) return;
            settled = true;
            clearTimeout(timer);
            const at = waiters.indexOf(finish);
            if (at >= 0) waiters.splice(at, 1);
            resolve();
          };
          const timer = setTimeout(finish, wait);
          waiters.push(finish);
        });
        messages = collect();
      }
      if (!session || session.exp <= now()) {
        reply(res, 410, { ok: false, error: 'Session expired.' });
        return;
      }
      // Drop messages that were already read by this role to keep memory bounded.
      if (messages.length) {
        const last = messages[messages.length - 1].index;
        const keep = (entry) => entry.index > last;
        if (role === 'host') session.hostQueue = session.hostQueue.filter(keep);
        else session.guestQueue = session.guestQueue.filter(keep);
        reply(res, 200, {
          ok: true,
          messages: messages.map((entry) => ({ index: entry.index, envelope: entry.envelope })),
          next: last,
        });
        return;
      }
      reply(res, 200, { ok: true, messages: [], next: after });
      return;
    }

    if (url.pathname === '/relay/extend' && req.method === 'POST') {
      const { sid, auth, exp } = body || {};
      const session = findSession(sid, auth, res);
      if (!session) return;
      if (typeof exp !== 'number' || !Number.isFinite(exp)) {
        reply(res, 400, { ok: false, error: 'Invalid expiry.' });
        return;
      }
      session.exp = Math.min(Math.max(session.exp, exp), now() + MAX_EXPIRY_MS);
      reply(res, 200, { ok: true, exp: session.exp });
      return;
    }

    reply(res, 404, { ok: false, error: 'Not found.' });
  } catch (error) {
    const status = typeof error?.status === 'number' ? error.status : 500;
    if (status === 500) console.error('[sync-relay] request error:', error instanceof Error ? error.message : String(error));
    reply(res, status, { ok: false, error: status === 500 ? 'Relay error.' : error.message });
  }
}

const server = http.createServer((req, res) => {
  void handle(req, res);
});
server.requestTimeout = 30_000;
server.headersTimeout = 10_000;
server.keepAliveTimeout = 5_000;
server.on('clientError', (_error, socket) => {
  try {
    socket.end('HTTP/1.1 400 Bad Request\r\n\r\n');
  } catch {
    /* Socket already closed. */
  }
});
server.listen(PORT, HOST, () => {
  const address = server.address();
  const port = typeof address === 'object' && address ? address.port : PORT;
  console.log(`[sync-relay] listening on http://${HOST}:${port}`);
});
for (const signal of ['SIGINT', 'SIGTERM']) {
  process.on(signal, () => {
    server.close(() => process.exit(0));
    setTimeout(() => process.exit(0), 500).unref();
  });
}
