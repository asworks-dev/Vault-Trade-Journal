/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
/* Minimal MQTT 3.1.1 over TLS for the built-in cross-network QR relay.
   The broker only sees a random session topic and end-to-end encrypted
   sync envelopes; every payload still goes through EnvelopeCipher. */
import tls from 'node:tls';
import { lookup } from 'node:dns/promises';
import { SYNC_LIMITS, type SyncBrokerKey } from '../shared/sync';
import { EnvelopeCipher, SyncRpcError, type SyncChannel } from '../shared/syncProtocol';

export interface MqttBroker {
  key: SyncBrokerKey;
  host: string;
  port: number;
}

export const MQTT_BROKERS: readonly MqttBroker[] = [
  { key: 'emqx', host: 'broker.emqx.io', port: 8883 },
  { key: 'hivemq', host: 'broker.hivemq.com', port: 8883 },
];

export function findMqttBroker(key: string): MqttBroker | null {
  return MQTT_BROKERS.find((broker) => broker.key === key) ?? null;
}

const TOPIC_PREFIX = 'vaulttrade/sync/v1';
const MAX_PACKET_BYTES = 2 * 1024 * 1024;
const PING_INTERVAL_MS = 25_000;
const CONNECT_TIMEOUT_MS = 6000;
const REQUEST_TIMEOUT_MS = 18_000;

function sleep(ms: number): Promise<void> {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

function encodeVarint(value: number): Buffer {
  const out: number[] = [];
  let rest = value;
  do {
    let byte = rest % 128;
    rest = Math.floor(rest / 128);
    if (rest > 0) byte |= 128;
    out.push(byte);
  } while (rest > 0);
  return Buffer.from(out);
}

function encodeString(value: string): Buffer {
  const data = Buffer.from(value, 'utf8');
  const len = Buffer.alloc(2);
  len.writeUInt16BE(data.length, 0);
  return Buffer.concat([len, data]);
}

function buildPacket(type: number, flags: number, body: Buffer): Buffer {
  return Buffer.concat([Buffer.from([(type << 4) | flags]), encodeVarint(body.length), body]);
}

function buildConnectPacket(clientId: string): Buffer {
  const body = Buffer.concat([
    encodeString('MQTT'),
    Buffer.from([4, 2, 0, 60]),
    encodeString(clientId),
  ]);
  return buildPacket(1, 0, body);
}

function buildSubscribePacket(packetId: number, topic: string): Buffer {
  const body = Buffer.concat([
    Buffer.from([(packetId >> 8) & 0xff, packetId & 0xff]),
    encodeString(topic),
    Buffer.from([0]),
  ]);
  return buildPacket(8, 2, body);
}

function buildPublishPacket(topic: string, payload: Buffer): Buffer {
  return buildPacket(3, 0, Buffer.concat([encodeString(topic), payload]));
}

interface ParsedPacket {
  type: number;
  flags: number;
  body: Buffer;
}

class MqttConnection {
  private buffer: Buffer = Buffer.alloc(0);
  private closed = false;
  private pingTimer: NodeJS.Timeout | null = null;
  private connackResolve: (() => void) | null = null;
  private connackReject: ((error: Error) => void) | null = null;
  private connackTimer: NodeJS.Timeout | null = null;
  private readonly subWaiters = new Map<number, { resolve: () => void; reject: (error: Error) => void; timer: NodeJS.Timeout }>();
  private nextPacketId = 1;
  private closeNotified = false;
  private readonly onClose: (() => void) | null = null;
  /** One hard deadline covers TCP, TLS, CONNACK and SUBACK together. */
  private readonly deadline: number;

  private constructor(
    private readonly socket: tls.TLSSocket,
    private readonly onMessage: (topic: string, payload: Buffer) => void,
    onClose: (() => void) | null,
    deadline: number,
  ) {
    this.onClose = onClose;
    this.deadline = deadline;
    socket.on('data', (chunk: Buffer) => this.onData(chunk));
    socket.on('error', () => this.handleClosed());
    socket.on('close', () => this.handleClosed());
  }

  private remainingMs(): number {
    return Math.max(1, this.deadline - Date.now());
  }

  static async connect(
    host: string,
    port: number,
    onMessage: (topic: string, payload: Buffer) => void,
    onClose: (() => void) | null = null,
  ): Promise<MqttConnection> {
    const deadline = Date.now() + CONNECT_TIMEOUT_MS;
    // The public relays are IPv4-only in practice (HiveMQ publishes AAAA
    // records that do not accept MQTT), so resolve the A records first and
    // connect to each IPv4 address directly, keeping the host name for TLS
    // SNI and certificate checks.
    let addresses: string[] = [];
    let lookupTimer: NodeJS.Timeout | null = null;
    try {
      const found = await Promise.race([
        lookup(host, { family: 4, all: true }),
        new Promise<never>((_, reject) => {
          lookupTimer = setTimeout(() => reject(new Error('The relay did not answer in time.')), Math.max(1, deadline - Date.now()));
        }),
      ]);
      addresses = found.map((entry) => entry.address);
    } catch (error) {
      throw error instanceof Error && /did not answer/.test(error.message)
        ? error
        : new Error('The relay is not reachable.');
    } finally {
      if (lookupTimer) clearTimeout(lookupTimer);
    }
    if (!addresses.length) throw new Error('The relay is not reachable.');
    let socket: tls.TLSSocket | null = null;
    let lastError: Error = new Error('The relay is not reachable.');
    for (const address of addresses) {
      const left = deadline - Date.now();
      if (left <= 0) {
        lastError = new Error('The relay did not answer in time.');
        break;
      }
      const candidate = tls.connect({ host: address, port, servername: host });
      try {
        await new Promise<void>((resolve, reject) => {
          const timer = setTimeout(() => {
            candidate.destroy();
            reject(new Error('The relay did not answer in time.'));
          }, left);
          candidate.once('secureConnect', () => {
            clearTimeout(timer);
            resolve();
          });
          candidate.once('error', () => {
            clearTimeout(timer);
            reject(new Error('The relay is not reachable.'));
          });
        });
        socket = candidate;
        break;
      } catch (error) {
        lastError = error instanceof Error ? error : new Error('The relay is not reachable.');
        candidate.destroy();
      }
    }
    if (!socket) throw lastError;
    const conn = new MqttConnection(socket, onMessage, onClose, deadline);
    try {
      await conn.handshake();
    } catch (error) {
      conn.close();
      throw error;
    }
    return conn;
  }

  private async handshake(): Promise<void> {
    const clientId = `vt-${Date.now().toString(36)}-${Math.random().toString(36).slice(2, 10)}`;
    await new Promise<void>((resolve, reject) => {
      this.connackResolve = resolve;
      this.connackReject = reject;
      this.connackTimer = setTimeout(() => this.failHandshake(new Error('The relay did not answer in time.')), this.remainingMs());
      this.write(buildConnectPacket(clientId));
    });
    this.pingTimer = setInterval(() => {
      try {
        this.write(Buffer.from([0xc0, 0x00]));
      } catch {
        /* The close handler reconnects the host link. */
      }
    }, PING_INTERVAL_MS);
  }

  private failHandshake(error: Error): void {
    if (this.connackTimer) {
      clearTimeout(this.connackTimer);
      this.connackTimer = null;
    }
    const reject = this.connackReject;
    this.connackResolve = null;
    this.connackReject = null;
    if (reject) reject(error);
  }

  private write(data: Buffer): void {
    if (this.closed) throw new Error('The relay connection is closed.');
    this.socket.write(data);
  }

  async subscribe(topic: string): Promise<void> {
    const packetId = this.nextPacketId;
    this.nextPacketId = this.nextPacketId >= 65535 ? 1 : this.nextPacketId + 1;
    await new Promise<void>((resolve, reject) => {
      // SUBACK has its own window; the connect deadline may already be spent on
      // a slow TLS handshake and must not starve the subscription.
      const timer = setTimeout(() => {
        this.subWaiters.delete(packetId);
        reject(new Error('The relay did not confirm the subscription.'));
      }, CONNECT_TIMEOUT_MS);
      this.subWaiters.set(packetId, { resolve, reject, timer });
      try {
        this.write(buildSubscribePacket(packetId, topic));
      } catch (error) {
        clearTimeout(timer);
        this.subWaiters.delete(packetId);
        reject(error instanceof Error ? error : new Error('The relay connection is closed.'));
      }
    });
  }

  publish(topic: string, payload: Buffer): void {
    if (payload.length > SYNC_LIMITS.envelopeBytes) throw new SyncRpcError('This sync message is too large for the relay.');
    this.write(buildPublishPacket(topic, payload));
  }

  close(): void {
    if (this.closed) return;
    this.closed = true;
    if (this.pingTimer) {
      clearInterval(this.pingTimer);
      this.pingTimer = null;
    }
    this.rejectWaiters(new Error('The relay connection was closed.'));
    try {
      this.socket.write(Buffer.from([0xe0, 0x00]));
    } catch {
      /* Already closed. */
    }
    try {
      this.socket.end();
    } catch {
      /* Already closed. */
    }
    try {
      this.socket.destroy();
    } catch {
      /* Already closed. */
    }
    this.notifyClosed();
  }

  private rejectWaiters(error: Error): void {
    if (this.connackTimer) {
      clearTimeout(this.connackTimer);
      this.connackTimer = null;
    }
    const rejectConnack = this.connackReject;
    this.connackResolve = null;
    this.connackReject = null;
    if (rejectConnack) rejectConnack(error);
    for (const [packetId, waiter] of this.subWaiters) {
      clearTimeout(waiter.timer);
      this.subWaiters.delete(packetId);
      waiter.reject(error);
    }
  }

  private handleClosed(): void {
    if (!this.closed) {
      this.closed = true;
      if (this.pingTimer) {
        clearInterval(this.pingTimer);
        this.pingTimer = null;
      }
      this.rejectWaiters(new Error('The relay connection was closed.'));
    }
    this.notifyClosed();
  }

  private notifyClosed(): void {
    if (this.closeNotified) return;
    this.closeNotified = true;
    this.onClose?.();
  }

  private onData(chunk: Buffer): void {
    this.buffer = this.buffer.length ? Buffer.concat([this.buffer, chunk]) : chunk;
    for (;;) {
      const header = this.buffer[0];
      if (header === undefined) return;
      let multiplier = 1;
      let length = 0;
      let pos = 1;
      let digit = 0;
      do {
        if (pos >= this.buffer.length) return;
        digit = this.buffer[pos];
        pos += 1;
        length += (digit & 127) * multiplier;
        multiplier *= 128;
        if (pos > 5) {
          this.handleClosed();
          return;
        }
      } while (digit & 128);
      if (length > MAX_PACKET_BYTES) {
        this.handleClosed();
        return;
      }
      if (this.buffer.length < pos + length) return;
      const packet: ParsedPacket = {
        type: header >> 4,
        flags: header & 0x0f,
        body: this.buffer.subarray(pos, pos + length),
      };
      this.buffer = this.buffer.subarray(pos + length);
      try {
        this.handlePacket(packet);
      } catch {
        this.handleClosed();
        return;
      }
    }
  }

  private handlePacket(packet: ParsedPacket): void {
    if (packet.type === 2) {
      if (packet.body.length < 2) throw new Error('Invalid relay reply.');
      if (this.connackTimer) {
        clearTimeout(this.connackTimer);
        this.connackTimer = null;
      }
      if (packet.body[1] !== 0) throw new Error('The relay refused the connection.');
      const resolve = this.connackResolve;
      this.connackResolve = null;
      this.connackReject = null;
      resolve?.();
      return;
    }
    if (packet.type === 3) {
      const topicLength = packet.body.readUInt16BE(0);
      if (packet.body.length < 2 + topicLength) return;
      const topic = packet.body.toString('utf8', 2, 2 + topicLength);
      const qos = (packet.flags >> 1) & 3;
      const offset = 2 + topicLength + (qos > 0 ? 2 : 0);
      if (offset > packet.body.length) return;
      const payload = Buffer.from(packet.body.subarray(offset));
      this.onMessage(topic, payload);
      return;
    }
    if (packet.type === 9) {
      if (packet.body.length < 2) return;
      const packetId = packet.body.readUInt16BE(0);
      const waiter = this.subWaiters.get(packetId);
      if (!waiter) return;
      clearTimeout(waiter.timer);
      this.subWaiters.delete(packetId);
      if (packet.body[2] === 0x80) waiter.reject(new Error('The relay refused the subscription.'));
      else waiter.resolve();
    }
  }
}

function parsePayload(payload: Buffer): unknown {
  try {
    return JSON.parse(payload.toString('utf8'));
  } catch {
    return null;
  }
}

/** Host side: listens on the broker and answers encrypted envelopes. */
export class MqttHostLink {
  private conn: MqttConnection | null = null;
  private stopped = false;
  private chain: Promise<void> = Promise.resolve();

  private constructor(
    private readonly broker: MqttBroker,
    private readonly sid: string,
    private readonly handle: (envelope: unknown) => Promise<unknown>,
  ) {}

  static async start(
    broker: MqttBroker,
    sid: string,
    handle: (envelope: unknown) => Promise<unknown>,
  ): Promise<MqttHostLink> {
    const link = new MqttHostLink(broker, sid, handle);
    try {
      await link.open();
      return link;
    } catch {
      // A slow or busy broker must not leave this invite without a relay:
      // keep retrying in the background until the invite is torn down.
      link.conn?.close();
      link.conn = null;
      setTimeout(() => void link.reconnect(), 1200);
      return link;
    }
  }

  private async open(): Promise<void> {
    let conn: MqttConnection | null = null;
    conn = await MqttConnection.connect(
      this.broker.host,
      this.broker.port,
      (_topic, payload) => {
        this.chain = this.chain
          .then(() => this.onPayload(payload))
          .catch(() => undefined);
      },
      () => {
        if (this.conn === conn) {
          this.conn = null;
          if (!this.stopped) setTimeout(() => void this.reconnect(), 800);
        }
      },
    );
    try {
      await conn.subscribe(`${TOPIC_PREFIX}/${this.sid}/host`);
    } catch (error) {
      conn.close();
      throw error;
    }
    if (this.stopped) {
      conn.close();
      throw new Error('The relay link was stopped.');
    }
    this.conn = conn;
  }

  private async reconnect(): Promise<void> {
    while (!this.stopped) {
      try {
        await this.open();
        return;
      } catch {
        await sleep(1000);
      }
    }
  }

  private async onPayload(payload: Buffer): Promise<void> {
    if (!this.conn) return;
    const envelope = parsePayload(payload);
    if (envelope === null) return;
    const reply = await this.handle(envelope);
    if (reply !== null && reply !== undefined && this.conn) {
      this.conn.publish(`${TOPIC_PREFIX}/${this.sid}/guest`, Buffer.from(JSON.stringify(reply), 'utf8'));
    }
  }

  close(): void {
    this.stopped = true;
    const conn = this.conn;
    this.conn = null;
    conn?.close();
  }
}

/** Guest side: publishes to the host topic and waits for the encrypted reply. */
export class MqttGuestChannel implements SyncChannel {
  private inbox: Buffer[] = [];
  private closedError: Error | null = null;
  private waiter: { resolve: (payload: Buffer) => void; reject: (error: Error) => void; timer: NodeJS.Timeout } | null = null;

  private constructor(
    private readonly conn: MqttConnection,
    private readonly sid: string,
    private readonly tokenCipher: EnvelopeCipher,
    private readonly sessionCipher: () => EnvelopeCipher | null,
  ) {}

  static async connect(
    broker: MqttBroker,
    sid: string,
    tokenCipher: EnvelopeCipher,
    sessionCipher: () => EnvelopeCipher | null,
  ): Promise<MqttGuestChannel> {
    let channel: MqttGuestChannel | null = null;
    const conn = await MqttConnection.connect(
      broker.host,
      broker.port,
      (_topic, payload) => channel?.onMessage(payload),
      () => channel?.onClosed(),
    );
    channel = new MqttGuestChannel(conn, sid, tokenCipher, sessionCipher);
    try {
      await conn.subscribe(`${TOPIC_PREFIX}/${sid}/guest`);
    } catch (error) {
      conn.close();
      throw error;
    }
    return channel;
  }

  private onMessage(payload: Buffer): void {
    const waiter = this.waiter;
    if (waiter) {
      this.waiter = null;
      clearTimeout(waiter.timer);
      waiter.resolve(payload);
    } else {
      this.inbox.push(payload);
    }
  }

  private onClosed(): void {
    this.closedError = new SyncRpcError('The relay connection dropped. Start a new QR invite and try again.');
    const waiter = this.waiter;
    if (waiter) {
      this.waiter = null;
      clearTimeout(waiter.timer);
      waiter.reject(this.closedError);
    }
  }

  private nextMessage(timeoutMs: number): Promise<Buffer> {
    const queued = this.inbox.shift();
    if (queued) return Promise.resolve(queued);
    if (this.closedError) return Promise.reject(this.closedError);
    return new Promise<Buffer>((resolve, reject) => {
      const timer = setTimeout(() => {
        if (this.waiter) this.waiter = null;
        reject(new SyncRpcError('The other device did not answer in time.'));
      }, Math.max(1, timeoutMs));
      this.waiter = { resolve, reject, timer };
    });
  }

  async call(
    kind: 't' | 's',
    type: string,
    payload: Record<string, unknown> = {},
    options: { resendMs?: number } = {},
  ): Promise<Record<string, unknown>> {
    const cipher = kind === 't' ? this.tokenCipher : this.sessionCipher();
    if (!cipher) throw new SyncRpcError('The sync channel is not ready.');
    const topic = `${TOPIC_PREFIX}/${this.sid}/host`;
    const resendMs = options.resendMs ?? 0;
    const publish = async () => {
      const envelope = await cipher.seal(kind, { type, ...payload });
      this.conn.publish(topic, Buffer.from(JSON.stringify(envelope), 'utf8'));
    };
    await publish();
    const deadline = Date.now() + REQUEST_TIMEOUT_MS;
    while (Date.now() < deadline) {
      const remaining = deadline - Date.now();
      let raw: Buffer;
      try {
        raw = await this.nextMessage(resendMs > 0 ? Math.min(resendMs, remaining) : remaining);
      } catch (error) {
        // QoS 0 on a public broker can drop the request, or the host can still
        // be subscribing. Re-seal (new sequence number) and send it again.
        if (resendMs > 0 && !this.closedError && Date.now() < deadline) {
          await publish();
          continue;
        }
        throw error;
      }
      const inbox = parsePayload(raw);
      let opened: Record<string, unknown>;
      try {
        opened = asRecord(await cipher.open<Record<string, unknown>>(inbox, kind));
      } catch {
        continue;
      }
      if (opened.ok === false) {
        throw new SyncRpcError(String(opened.error ?? 'The other device refused the request.'));
      }
      return opened;
    }
    throw new SyncRpcError('The other device did not answer in time.');
  }

  close(): void {
    this.conn.close();
  }
}

function asRecord(value: unknown): Record<string, unknown> {
  if (!value || typeof value !== 'object' || Array.isArray(value)) {
    throw new SyncRpcError('The other device sent an invalid reply.');
  }
  return value as Record<string, unknown>;
}
