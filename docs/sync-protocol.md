# Vault Trade Sync — protocol and security checklist

This document covers the dual-mode sync system: **Same-Network Mutual Sync** (Mode 1)
and **Temporary QR Invite Sync** (Mode 2). The desktop app (Electron main process)
and the Flutter mobile app both implement the modes for real networks with the same
wire format. The browser preview implements the same protocol between tabs of one
browser over `BroadcastChannel`; it cannot open LAN sockets, so Wi-Fi discovery, the
QR host HTTP server and the relays only run in the desktop and mobile apps.

The wire format below is documented so both apps keep the responder/initiator sides
compatible with each other.

## Data model

- Four JSON documents: `journal.json`, `strategies.json`, `watchlist.json`, and
  `settings.json` (optional per sync).
- `screenshots/` holds images. Inside sync JSON every image URL is relative:
  `"url": "screenshots/<name>"`. Each device resolves that name to its own local
  store (`vt-media://screenshots/...` in Electron, a data URL in the preview) when
  rendering or importing.
- Consistency and All-Time Analysis are derived from `journal.json`, so they are
  not synced separately.
- `settings.json` is restricted to `{ theme, currency, watchlist, savedSymbols }`. Anything else
  (API keys, tokens, paths, hardware ids) is rejected by `normalizeSettingsValue`
  before it can be written.

## Identifiers and limits (`shared/sync.ts`)

| Item | Value |
| --- | --- |
| Sync format | `vault-trade.sync`, version `1` |
| `sessionId` | 128-bit random, base64url (22 chars) |
| `inviteToken` | 256-bit random, base64url (43 chars) |
| QR invite TTL | 300 000 ms (5 minutes) |
| Chunk size | 64 KiB |
| Max envelope | 1 MiB |
| Max screenshot | 8 MiB, 5 000 files, 512 MiB total |
| Max peers on LAN | 32 |
| QR URI | `vaulttrade://pair?sid=…&tok=…&exp=…&fp=…&h=…` (+ optional `r=` self-hosted relay) |
| Built-in relay keys | `emqx`, `hivemq` (MQTT over TLS, IPv4, port 8883; known to both apps, not listed in the QR) |
| QR LAN probe | UDP port 47823 (`qr-probe` → `qr-host` reply, only for invites without `h` addresses) |

`vaulttrade://pair` is an app-only URI. The QR never contains trade data, JSON or
image bytes. External browsers/cameras cannot open it as a web page. Only the
in-app scanner parses it.

## Pairing URI

- `sid`: session id.
- `tok`: single-use invite token (stored as a secret; hashed for the relay).
- `exp`: absolute expiry in milliseconds (`Date.now() + 300 000` at Start).
- `fp`: 32 hex characters of SHA-256 over the host's ECDH P-256 public key.
- `h` (optional): comma-separated host candidates (`<ip>:<port>` or `preview`),
  max 8. New desktop and mobile QR invites carry up to four LAN IPv4
  `address:port` entries here so a guest on the same network connects directly;
  older invites without `h` fall back to the UDP probe. The preview sends
  `h=preview`.
- `r` (optional): self-hosted HTTP relay base URL for cross-network sync.

A new invite carries `sid`, `tok`, `exp`, `fp` and up to four `h` entries (about
150–250 characters). Built-in relays are compiled into both apps, so they are
not listed in the QR.

`parsePairUri` is forward compatible: **unknown query fields are ignored**
(including the old `m` field), so an invite from a newer app still pairs with an
older reader. It rejects any other protocol, hostname, port, hash, duplicate
values of the known fields (`sid`, `tok`, `exp`, `fp`, `h`, `r`), oversized
input, malformed ids/expiry/hosts/fingerprint and non-http(s) relay URLs. An
invite with only `sid`, `tok`, `exp`, `fp` is valid. `validatePairInvite`
enforces `now < exp` and an upper bound on `exp`.

## Cryptography (`shared/syncCrypto.ts`)

- Fresh ECDH P-256 key pair per session (`generateKeyPair`).
- Shared secret → HKDF-SHA-256 → 256-bit AES-GCM session key. The HKDF info binds
  the session id, a canonical transcript and the pairing expiry.
- Transcript: `vaulttrade-sync-v1|<sid>|<sorted device ids>|<sorted public keys>|<exp>`.
- Token key: HKDF over `inviteToken` with info `vaulttrade-sync-token|<sid>|<purpose>`.
- Token proof: HMAC-SHA-256 over the transcript with the token key; the initiator
  verifies it before sending any vault data. The host only accepts `join` messages
  encrypted under the token key.
- Envelopes: `{ v: 1, sid, seq, k: 't' | 's', iv, ct }`, AES-256-GCM with AAD
  `sid|seq|kind`. Sequence numbers are monotonic per peer; any envelope with
  `seq <= lastPeerSeq` is rejected as a replay.
- Safety code: six digits derived from the transcript, shown on both devices
  during a QR transfer so a user can compare them. It is display-only and is not
  shown in Same-Network mode, where both sides already confirm the device.
- All secrets (`sessionId`, token, keys, pairing data) live only in memory and are
  cleared in `teardown()` after completion, cancellation or expiry.

## Mode 1 — Same-Network Mutual Sync

1. User clicks **Sync** → `startLan(syncSettings)` opens a temporary HTTP listener
   on `0.0.0.0:0` (random port) and a UDP discovery socket on port `47823`
   (`reuseAddr`). It broadcasts `{ vt, v, deviceId, deviceName, platform,
   sessionId, port }` every second and listens for beacons. The browser preview
   sends the same fields over `BroadcastChannel`.
2. Each device lists discovered peers. Selecting a peer sends a `select` request to
   `POST /v1/select` containing the initiator's `sessionId`, the target's
   `sessionId`, device info, a per-session random `token`, the ECDH public key and
   the target criteria.
3. Selection is **mutual**: a device only proceeds when it has selected the peer
   *and* the peer's selection names its own session id. A one-sided selection
   shows "selected you" on the other device but never starts a transfer.
4. Mutual pairing derives the shared key over the canonical transcript (both
   devices' session ids are known; the lexicographically smaller device id is the
   initiator, and both sides encrypt under the initiator's session id).
5. Manifest exchange and diff run over encrypted envelopes (`POST /v1/msg`).
   Only missing or newer JSON documents and screenshots are transferred.
6. On success both sides commit atomically and the listener, UDP socket, timers
   and secrets are torn down. One-sided selection, cancellation, timeout or a
   dropped peer also close everything.

## Mode 2 — Temporary QR Invite Sync

1. Opening QR mode only prepares the UI. **Nothing starts until Start is pressed.**
2. `startQrHost(syncSettings)` creates `sessionId`, single-use `inviteToken`,
   `expiresAt = now + 300 000`, a fresh key pair, and a 5-minute idle timer. It
   opens the temporary HTTP listener, binds a UDP responder on port `47823`
   (`reuseAddr`, best effort) and shows the QR **immediately**: the `vaulttrade://pair`
   URI carries `sid`, `tok`, `exp`, `fp`, the host's LAN addresses in `h` (up to
   four IPv4 `address:port` entries, read from the local interfaces without any
   network call) plus `r` when `VT_SYNC_RELAY` is configured and registers in
   time. Built-in relays connect **in the background** after the QR is on
   screen; a link that resolves after the invite was cancelled or replaced is
   closed at once, and a broker that never connects never delays or blocks the
   QR. When `VT_SYNC_RELAY` is configured, that relay registration is still
   awaited (bounded by the relay timeout) so `r` can be put in the invite; it
   never touches the built-in relay path.
3. The guest scans the QR with the in-app scanner (or pastes the invite link on
   desktop). `scanQr` validates the URI, expiry, optional hosts, relay and key
   fingerprint, then picks a transport:
   - the self-hosted relay when `r` is present (falls through on failure);
   - otherwise the `h` LAN addresses from the invite, tried in parallel with a
     4-second timeout. When the invite has no `h` addresses (older invites) the
     guest first sends a UDP probe on port `47823`: `{ vt: 'vaulttrade-sync',
     v: 1, kind: 'qr-probe', sid }` to `127.0.0.1`, `255.255.255.255` and each
     interface's subnet broadcast every 250 ms for up to 2.5 s. The host with
     the same `sid` replies unicast `{ kind: 'qr-host', sid, port, ts }`; the
     guest uses the datagram source IP and that port;
   - otherwise the built-in relays (`emqx`, `hivemq`) in parallel: in each
     round the guest connects to both over IPv4 (A records only; HiveMQ's IPv6
     records do not accept MQTT) and sends the same token-encrypted `join` with
     its device info, public key and expiry on each. The first channel that
     receives a reply wins and the other channel closes at once.
     One round is bounded by a 6-second hard timeout that covers DNS, TCP, TLS,
     CONNACK, SUBACK and the join reply together. While waiting for the join
     reply the guest re-sends the join (as a fresh envelope) every 1.8 s, and it
     repeats the rounds for up to 24 s or until the invite expires, because a
     host's background broker link may still be subscribing and a QoS 0 publish
     can be dropped. The host keeps retrying a broker that failed at start, and
     answers a repeated join from the same guest (same device id and public key)
     with the current status instead of rejecting it, so a lost join reply does
     not burn the invite. If every transport fails, the message names the relay
     error in plain words, for example "Relay error: The relay did not answer in
     time.".
   **The token is single-use**: a second join from a different guest is rejected.
4. The host shows the guest's device name and waits for explicit **Accept** or
   **Reject**. Reject/invalid token/expired invite never reveals vault data.
5. On Accept, the host answers the next `join-status` poll with its device info,
   public key, token proof and `syncSettings` choice. The guest verifies the key
   fingerprint and token proof, derives the session key, and the transfer starts.
   Only the host's double-checked `Accept` unlocks the session key.
6. **Timer and hold rule:** while `isTransferring` is false, reaching `expiresAt`
   tears down the server, invalidates the token and marks the session `expired`.
   Once a transfer starts (`isTransferring = true`), expiry is held: even if the
   5-minute mark passes, the session stays up. The timer is shown as held/paused.
   Only after the transfer completes and is acknowledged (or is cancelled) does
   `isTransferring` become false, and the server/socket/tokens are torn down and
   wiped. After `finalize` the host tears its transport down 800 ms later (guarded
   by the session id) so the finalize reply can still be published over MQTT.
7. In QR mode the **host's** settings win: the guest pulls `settings.json` from
   the host (when the host enabled "Include settings") and never overwrites the
   host's settings. In Mode 1 the initiator's settings win and the responder
   applies them.

## Transfer protocol (`shared/syncProtocol.ts`)

Both modes use the same encrypted RPC layer:

- Initiator: `manifest` (sends its manifest + token proof + `syncSettings`), reads
  the responder's manifest, validates limits and schema, computes the diff, then
  pulls/pushes changed documents and screenshots in 64 KiB chunks:
  `get-doc-chunk`, `get-media-chunk`, `put-doc-chunk`, `put-media-chunk`, then
  `commit`, then `finalize`.
- Responder: validates every request, rejects unknown/oversized chunks, replay or
  schema-invalid documents, invalid screenshot names, SHA-256 mismatches, total
  size limits and malformed JSON. Documents are staged and validated before
  `commit`; `commit` runs the atomic apply callback; `finalize` returns sent
  counts and ends the session. `abort` cancels.
- Every chunk carries its index and SHA-256 verification happens over the
  reassembled file before it can be committed.
- **Path safety:** `isSafeSyncMediaName` requires a strict filename pattern
  (`^[A-Za-z0-9][A-Za-z0-9._-]{0,119}\.(png|jpe?g|webp)$`, no `..`, no
  separators). `path.basename(name) === name` and the resolved target must stay
  inside `<dataDir>/screenshots/` (`isInsideScreenshotsDir`). Unsafe names are
  rejected, never sanitized silently.
- **Atomic writes (Electron):** screenshots are written to a temp file inside
  `screenshots/` and renamed into place; JSON files are written atomically by
  `JournalStore.saveVault` (temp + rename). The vault is rolled back in memory and
  on disk if the commit fails. Preview commits to `localStorage` and restores the
  previous state if storage is full.
- **Deduplication:** the manifest maps each screenshot name to size + SHA-256.
  A screenshot is transferred only when it is missing locally or its hash/size
  differs, even when several JSON documents reference it.
- **Merge rules:** trades with the same id use the newer `journal.updatedAt`
  (tie → smaller device id wins) so both devices converge. Strategies and
  watchlist items keep the local copy on an id conflict; new ids are added.
  The mobile initiator can ask the user which side wins a differing section
  (`journal`, `strategies`, `watchlist`) and sends `choices` with `commit`
  (`local` or `remote`); the desktop responder and both merge
  implementations honour `remote` by replacing existing rows and `local` by
  keeping them. A watchlist stock that exists on both devices always merges
  its reminder fields (pending beats none, two pending keep the earlier slot,
  then the later fired slot) so a reminder set on one device reaches the same
  stock on the other device without depending on the conflict choice.
  Settings are whitelisted as above.

## Transport and relay hygiene

- Desktop Mode 1 uses direct HTTP on the LAN, but every sync message is encrypted
  end to end with AES-256-GCM; an eavesdropper sees only sizes and sequence
  numbers. HTTP requests without `Content-Type: application/json`, with an
  `Origin` header (browser cross-site request) or over the size cap are rejected.
  Requests time out after 20 s and connections are capped.
- QR Mode 2 works across networks through two options. A self-hosted relay
  (`scripts/sync-relay.mjs` or any HTTPS deployment of it) is a store-and-forward
  queue keyed by `sid`; it only sees `sid`, the SHA-256 of the invite token (not
  the token), and opaque ciphertext envelopes addressed to host/guest. The host
  extends the relay TTL when a transfer starts so the hold rule also applies
  remotely. When no self-hosted relay is configured, the built-in MQTT-over-TLS
  relays (`broker.emqx.io` and `broker.hivemq.com`, port 8883, IPv4 only) carry the same
  token-encrypted and session-encrypted envelopes: the host subscribes to
  `vaulttrade/sync/v1/<sid>/host`, the guest to `vaulttrade/sync/v1/<sid>/guest`,
  with QoS 0, clean sessions and 60-second keepalive over a 25-second ping. The
  broker sees the random session id, topic, envelope sizes and ciphertext, and can
  drop or delay messages, but it never receives the invite token, the ECDH keys,
  the vault data or any plaintext. Both brokers are public test services without
  an uptime or privacy guarantee; for sensitive data use the self-hosted relay.
  The host link reconnects with a short backoff while the invite is open and every
  link is closed in `teardown()`. Every relay connect has one hard 6-second
  deadline that covers TCP, TLS, CONNACK and SUBACK, so a stalled TLS handshake
  can never hang QR pairing. On the guest both brokers are tried in parallel in each round and the first
  join reply wins.
- The QR code/URI contains no vault JSON or screenshot bytes.
- Same-network QR sync uses the host's LAN addresses carried in the invite (HTTP
  on a random port) and still encrypts every message end to end. Older invites
  without addresses use a best-effort UDP probe on port 47823; it carries only
  the random `sid`, works only on the same network, and never replaces encryption.
  If the network blocks the direct connection or broadcasts, the guest falls
  back to the built-in relays.
- Electron camera access is granted only to the app's own window through
  `session.defaultSession` permission handlers.

## Security checklist

- [x] Cryptographically random `sessionId` and `inviteToken` per session
  (`crypto.getRandomValues`), fresh ECDH P-256 key pair per session.
- [x] Token-encrypted `join` handshake; no vault data is exchanged before token
  proof and explicit host acceptance.
- [x] Mutual selection with matching session ids in Mode 1; one-sided selection
  never transfers.
- [x] `Date.now() < expiresAt` enforced on host and guest; expiry validated on
  scan; invite TTL capped at 5 minutes.
- [x] Invite token single-use (second join rejected once a guest has joined).
- [x] Expired/rejected/cancelled/completed sessions tear down listeners, sockets,
  timers, relay queues where possible, and wipe tokens/keys/pairing data.
- [x] Active-transfer hold: expiry cannot cut off a running transfer; teardown
  waits for completion acknowledgement (or explicit cancel).
- [x] AES-256-GCM transport encryption with AAD and per-peer monotonic sequence
  numbers; replay and tampering rejected.
- [x] QR is an app-only `vaulttrade://pair` URI; no trade data or image bytes in
  the QR/URL; parser ignores unknown fields (forward compatible), rejects
  duplicate known fields and non-http(s) relays; an invite holding only `sid`,
  `tok`, `exp`, `fp` is accepted.
- [x] Built-in MQTT-over-TLS relays receive only a random session topic and
  end-to-end encrypted envelopes; the token proof and every vault byte stay inside
  the encrypted envelopes. Public brokers are disclosed in the UI, README and
  here as best-effort test services; a self-hosted relay takes priority when set.
- [x] Screenshot names validated (basename, no `..`/separators, strict extension
  whitelist); resolved path verified inside `screenshots/`; 64 KiB chunk limit,
  8 MiB file limit, 5 000 file limit, 512 MiB total limit; SHA-256 checked before
  commit.
- [x] JSON documents limited per type, parsed and schema-validated before atomic
  swap; invalid payloads abort the commit.
- [x] `settings.json` restricted to `{ theme, currency, watchlist, savedSymbols }` via
  `normalizeSettingsValue`; no API keys, auth tokens, paths or hardware ids.
- [x] Browser preview limits stated in the UI; preview tabs only pair with
  preview tabs.
