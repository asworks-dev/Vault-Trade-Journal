/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
import { useCallback, useEffect, useRef, useState } from 'react';
import {
  AlertTriangle,
  Check,
  CheckCircle2,
  Copy,
  Loader2,
  Monitor,
  QrCode,
  RefreshCw,
  ScanLine,
  ShieldCheck,
  Smartphone,
  Timer,
  Wifi,
  X,
} from 'lucide-react';
import { Modal } from './Overlay';
import { QrScanner } from './QrScanner';
import { renderQr } from '../services/qr';
import { getApi } from '../services/api';
import { useVault } from '../store';
import {
  formatCountdown,
  inviteRemainingMs,
  syncSummaryMessage,
  type SyncPeer,
  type SyncState,
} from '../../shared/syncState';

type SyncTab = 'lan' | 'qr';

interface SyncModalProps {
  initialTab: SyncTab;
  onClose: () => void;
}

function messageOf(error: unknown): string {
  const raw = error instanceof Error ? error.message : String(error);
  return raw.replace(/^Error invoking remote method '[^']+': (Error: )?/, '');
}

function formatSafetyCode(code: string): string {
  return code.length === 6 ? `${code.slice(0, 3)} ${code.slice(3)}` : code;
}

function deviceIcon(platform: string) {
  return /iphone|ipad|android|ios|mobile/i.test(platform) ? (
    <Smartphone size={16} />
  ) : (
    <Monitor size={16} />
  );
}

function bytesLabel(bytes: number): string {
  if (bytes < 1024) return `${bytes} B`;
  if (bytes < 1024 * 1024) return `${(bytes / 1024).toFixed(1)} KB`;
  return `${(bytes / (1024 * 1024)).toFixed(1)} MB`;
}

function QrCanvas({ text }: { text: string }) {
  const canvasRef = useRef<HTMLCanvasElement | null>(null);
  const [failed, setFailed] = useState(false);

  useEffect(() => {
    const canvas = canvasRef.current;
    if (!canvas) return;
    try {
      renderQr(canvas, text, 460);
      setFailed(false);
    } catch {
      setFailed(true);
    }
  }, [text]);

  if (failed) {
    return <p className="sync-error-text">The QR code could not be drawn. Start a new invite.</p>;
  }
  return <canvas ref={canvasRef} className="sync-qr-canvas" role="img" aria-label="Vault Trade sync QR code" />;
}

function PeerList({
  peers,
  busy,
  onSelect,
}: {
  peers: SyncPeer[];
  busy: boolean;
  onSelect: (deviceId: string) => void;
}) {
  if (!peers.length) {
    return (
      <div className="sync-empty" role="status">
        <Loader2 className="spin" size={15} />
        <span>No devices yet. Keep Vault Trade open on Sync on the other device.</span>
      </div>
    );
  }
  return (
    <div className="sync-peer-list" role="list">
      {peers.map((peer) => {
        const wants = Boolean(peer.wantsSync);
        return (
          <div
            key={peer.deviceId}
            className={`sync-peer${wants ? ' is-wants' : ''}`}
            role="listitem"
          >
            <span className="sync-peer-icon">{deviceIcon(peer.platform)}</span>
            <div className="sync-peer-copy">
              <strong>{peer.deviceName}</strong>
              <span>
                {peer.platform || 'Device'}
                {wants ? <em className="sync-badge">Selected you</em> : null}
              </span>
            </div>
            {peer.selected ? (
              <span className="sync-peer-state">
                {wants ? (
                  <>
                    <Loader2 className="spin" size={13} /> Pairing…
                  </>
                ) : (
                  'Waiting for them…'
                )}
              </span>
            ) : (
              <button
                type="button"
                className={`btn btn-sm ${wants ? 'btn-primary' : 'btn-secondary'}`}
                disabled={busy}
                onClick={() => onSelect(peer.deviceId)}
              >
                {wants ? 'Select device' : 'Select'}
              </button>
            )}
          </div>
        );
      })}
    </div>
  );
}

export function SyncModal({ initialTab, onClose }: SyncModalProps) {
  const { mode, actions } = useVault();
  const preview = mode === 'preview';
  const [tab, setTab] = useState<SyncTab>(initialTab);
  const [state, setState] = useState<SyncState | null>(null);
  const [busy, setBusy] = useState(false);
  const [includeSettings, setIncludeSettings] = useState(true);
  const [scanning, setScanning] = useState(false);
  const [scanError, setScanError] = useState<string | null>(null);
  const [actionError, setActionError] = useState<string | null>(null);
  const [inviteLink, setInviteLink] = useState<string | null>(null);
  const [pasteLink, setPasteLink] = useState('');
  const [copied, setCopied] = useState(false);
  const appliedNonce = useRef(0);

  useEffect(() => {
    const api = getApi();
    let alive = true;
    api
      .syncGetState()
      .then((next) => {
        if (alive) setState(next);
      })
      .catch(() => undefined);
    const unsubscribe = api.onSyncState((next) => {
      if (alive) setState(next);
    });
    return () => {
      alive = false;
      unsubscribe();
      // Closing the sync screen always stops a live session and wipes its secrets.
      void getApi()
        .syncCancel()
        .catch(() => undefined)
        .finally(() =>
          getApi()
            .syncReset()
            .catch(() => undefined),
        );
    };
  }, []);

  useEffect(() => {
    if (!state) return;
    if (state.vaultNonce === 0) {
      appliedNonce.current = 0;
      return;
    }
    if (!state.vault || state.vaultNonce === appliedNonce.current) return;
    appliedNonce.current = state.vaultNonce;
    actions.applySyncVault(state.vault);
  }, [state, actions]);

  useEffect(() => {
    if (state?.qrPayload) {
      setInviteLink(state.qrPayload);
      setCopied(false);
    }
  }, [state?.qrPayload]);

  const run = useCallback(async (work: () => Promise<unknown>) => {
    setActionError(null);
    setBusy(true);
    try {
      await work();
    } catch (error) {
      setActionError(messageOf(error));
    } finally {
      setBusy(false);
    }
  }, []);

  const switchTab = (next: SyncTab) => {
    if (next === tab || busy) return;
    setScanning(false);
    setScanError(null);
    setActionError(null);
    setCopied(false);
    setTab(next);
    void (async () => {
      try {
        await getApi().syncCancel();
        await getApi().syncReset();
      } catch {
        /* Nothing was running. */
      }
    })();
  };

  const again = async () => {
    setActionError(null);
    setScanning(false);
    setScanError(null);
    setInviteLink(null);
    setCopied(false);
    try {
      await getApi().syncCancel();
      await getApi().syncReset();
    } catch (error) {
      setActionError(messageOf(error));
    }
  };

  const startLan = () =>
    run(async () => {
      const next = await getApi().syncStartLan(includeSettings);
      setState(next);
    });

  const startQrHost = () =>
    run(async () => {
      const next = await getApi().syncStartQrHost(includeSettings);
      setState(next);
    });

  const selectPeer = (deviceId: string) => run(() => getApi().syncSelectPeer(deviceId));

  const confirmGuest = (accept: boolean) => run(() => getApi().syncConfirmGuest(accept));

  const cancel = () => run(() => getApi().syncCancel());

  const handleScan = async (text: string): Promise<boolean> => {
    setScanError(null);
    setActionError(null);
    setBusy(true);
    try {
      await getApi().syncScanQr(text);
      setScanning(false);
      return true;
    } catch (error) {
      setScanError(messageOf(error));
      return false;
    } finally {
      setBusy(false);
    }
  };

  const copyInvite = async () => {
    if (!inviteLink) return;
    let ok = false;
    try {
      await navigator.clipboard.writeText(inviteLink);
      ok = true;
    } catch {
      ok = false;
    }
    if (!ok) {
      const area = document.createElement('textarea');
      area.value = inviteLink;
      area.setAttribute('readonly', '');
      area.style.position = 'fixed';
      area.style.opacity = '0';
      document.body.appendChild(area);
      area.select();
      try {
        ok = document.execCommand('copy');
      } catch {
        ok = false;
      }
      document.body.removeChild(area);
    }
    if (ok) {
      setActionError(null);
      setCopied(true);
      setTimeout(() => setCopied(false), 2000);
    } else {
      setActionError('Could not copy the invite link to the clipboard.');
    }
  };

  const handlePaste = () => {
    const text = pasteLink.trim();
    if (!text) {
      setScanError('Paste a Vault Trade invite link first.');
      return;
    }
    setScanError(null);
    setActionError(null);
    setBusy(true);
    void getApi()
      .syncScanQr(text)
      .catch((error) => setScanError(messageOf(error)))
      .finally(() => setBusy(false));
  };

  const phase = state?.phase ?? 'idle';
  const active = Boolean(state && !['idle', 'done', 'expired', 'error', 'cancelled'].includes(state.phase));
  const countdownSource = state ? inviteRemainingMs(state) : null;
  const countdown = countdownSource !== null ? formatCountdown(countdownSource) : '00:00';
  const title = tab === 'lan' ? 'Sync on this network' : 'Sync with QR';
  const subtitle =
    tab === 'lan'
      ? 'Find another Vault Trade device on the same Wi-Fi, confirm both sides and merge only what changed.'
      : 'Scan an invite or show a single-use 5-minute QR. Nothing starts until you press Start or scan.';

  const includeSettingsToggle = (
    <div className="toggle-row sync-toggle">
      <span className="toggle-copy">
        <span className="toggle-label">Include settings</span>
        <span className="toggle-desc">
          Theme, display currency and the Watchlist toggle. Device paths, keys and credentials are
          never sent.
        </span>
      </span>
      <button
        type="button"
        role="switch"
        aria-checked={includeSettings}
        aria-label="Include settings in sync"
        className={`switch${includeSettings ? ' is-on' : ''}`}
        onClick={() => setIncludeSettings((value) => !value)}
      >
        <span className="switch-thumb" />
      </button>
    </div>
  );

  const resultView = () => {
    if (!state) return null;
    if (phase === 'done') {
      return (
        <div className="sync-result">
          <span className="sync-result-icon">
            <CheckCircle2 size={28} />
          </span>
          <h3>Sync complete</h3>
          <p>{state.result ? syncSummaryMessage(state.result) : 'Sync complete.'}</p>
          <p className="sync-hint">
            JSON and screenshots were verified and written atomically. The temporary server and
            session keys are closed.
          </p>
          <div className="sync-actions">
            <button type="button" className="btn btn-secondary" onClick={() => void again()}>
              <RefreshCw size={13} /> Sync again
            </button>
            <button type="button" className="btn btn-primary" onClick={onClose}>
              Done
            </button>
          </div>
        </div>
      );
    }
    const heading =
      phase === 'expired'
        ? 'Invite expired'
        : phase === 'error'
          ? 'Sync could not finish'
          : phase === 'cancelled'
            ? 'Sync stopped'
            : '';
    const text =
      phase === 'error' ? (state.error ?? 'Something went wrong.') : (state.message ?? '');
    return (
      <div className="sync-result">
        <span className={`sync-result-icon${phase === 'error' || phase === 'expired' ? ' is-warn' : ''}`}>
          {phase === 'error' || phase === 'expired' ? (
            <AlertTriangle size={26} />
          ) : (
            <X size={26} />
          )}
        </span>
        <h3>{heading}</h3>
        <p role={phase === 'error' ? 'alert' : undefined}>{text}</p>
        <div className="sync-actions">
          <button type="button" className="btn btn-secondary" onClick={() => void again()}>
            {phase === 'expired' && tab === 'qr' ? 'Create a new invite' : 'Try again'}
          </button>
        </div>
      </div>
    );
  };

  const transferView = (current: SyncState) => {
    const progress = current.progress;
    const percent =
      progress && progress.total > 0
        ? Math.min(100, Math.round((progress.done / progress.total) * 100))
        : 0;
    const held = current.held && current.mode === 'qr';
    return (
      <div className="sync-transfer">
        <div className="sync-transfer-head">
          <Loader2 className="spin" size={18} />
          <div>
            <h3>Syncing with {current.peer?.deviceName ?? 'device'}</h3>
            <p>{current.message ?? 'Transfer in progress…'}</p>
          </div>
        </div>
        {current.mode === 'qr' && current.safetyCode ? (
          <div className="sync-safety">
            <span>Safety code — check it matches on both devices</span>
            <strong className="mono">{formatSafetyCode(current.safetyCode)}</strong>
          </div>
        ) : null}
        <div className="sync-progress-wrap">
          <div className="sync-progress-labels">
            <span>{progress?.label ?? 'Preparing…'}</span>
            <span>{progress && progress.total > 0 ? `${progress.done} / ${progress.total}` : ''}</span>
          </div>
          <div
            className="sync-progress"
            role="progressbar"
            aria-valuemin={0}
            aria-valuemax={100}
            aria-valuenow={percent}
            aria-label="Sync progress"
          >
            <span style={{ width: `${percent}%` }} />
          </div>
          {progress && progress.bytesTotal > 0 ? (
            <span className="sync-progress-bytes">
              {bytesLabel(progress.bytesDone)} of {bytesLabel(progress.bytesTotal)}
            </span>
          ) : null}
        </div>
        {current.mode === 'qr' ? (
          <p className="sync-hold-note">
            <Timer size={13} />
            {held
              ? 'The 5-minute timer passed, but the invite is held while data is still transferring.'
              : 'The invite is on hold and will not expire while data is transferring.'}
          </p>
        ) : null}
        <p className="sync-hint">
          Keep both devices open. The temporary listener and session keys are wiped when the
          transfer finishes.
        </p>
        <div className="sync-actions">
          <button type="button" className="btn btn-ghost btn-sm" onClick={() => void cancel()} disabled={busy}>
            Cancel sync
          </button>
        </div>
      </div>
    );
  };

  const lanView = () => {
    if (!state) return null;
    if (phase === 'idle') {
      return (
        <div className="sync-intro">
          <div className="sync-points">
            <p>
              <strong>1.</strong> Press Start sync on both devices.
            </p>
            <p>
              <strong>2.</strong> Select each other&apos;s device to confirm.
            </p>
            <p>
              <strong>3.</strong> Only missing or newer data moves, over an encrypted connection.
            </p>
          </div>
          {includeSettingsToggle}
          <button
            type="button"
            className="btn btn-primary sync-main-btn"
            onClick={() => void startLan()}
            disabled={busy}
          >
            {busy ? <Loader2 className="spin" size={14} /> : <RefreshCw size={14} />} Start sync
          </button>
          <p className="sync-hint">
            This device: <strong>{state.device.name}</strong>
          </p>
        </div>
      );
    }
    if (phase === 'discovering' || phase === 'waiting-peer' || phase === 'peer-wants') {
      return (
        <div className="sync-discover">
          <div className="sync-status-line" role="status">
            {phase === 'peer-wants' ? (
              <ShieldCheck size={15} />
            ) : (
              <Loader2 className="spin" size={15} />
            )}
            <span>{state.message ?? 'Looking for devices…'}</span>
          </div>
          <PeerList peers={state.peers} busy={busy} onSelect={(id) => void selectPeer(id)} />
          <div className="sync-actions">
            <button type="button" className="btn btn-secondary" onClick={() => void cancel()} disabled={busy}>
              <X size={13} /> Stop looking
            </button>
          </div>
          <p className="sync-hint">
            This device: <strong>{state.device.name}</strong> · Temporary listener closes when the
            sync finishes.
          </p>
        </div>
      );
    }
    if (phase === 'transferring') return transferView(state);
    return resultView();
  };

  const qrView = () => {
    if (!state) return null;
    if (phase === 'idle') {
      if (scanning) {
        return (
          <div className="sync-scan">
            <div className="sync-scan-head">
              <button
                type="button"
                className="btn btn-ghost btn-sm"
                onClick={() => {
                  setScanning(false);
                  setScanError(null);
                }}
              >
                Back
              </button>
              <h3>Scan the QR code</h3>
            </div>
            {scanError ? (
              <p className="sync-error-text" role="alert">
                {scanError}
              </p>
            ) : null}
            <QrScanner onResult={handleScan} />
            <p className="sync-hint">
              Only Vault Trade invite codes are accepted. Expiry and the single-use token are
              checked before pairing starts.
            </p>
          </div>
        );
      }
      return (
        <div className="sync-qr-options">
          <section className="sync-option">
            <span className="sync-option-icon">
              <ScanLine size={18} />
            </span>
            <div className="sync-option-copy">
              <h3>Scan someone&apos;s QR</h3>
              <p>Scan the QR shown on the other device, or paste its invite link below.</p>
            </div>
            <button
              type="button"
              className="btn btn-primary"
              onClick={() => {
                setScanError(null);
                setActionError(null);
                setScanning(true);
              }}
              disabled={busy}
            >
              <QrCode size={14} /> Scan a QR code
            </button>
          </section>
          <section className="sync-option">
            <span className="sync-option-icon">
              <QrCode size={18} />
            </span>
            <div className="sync-option-copy">
              <h3>Show my QR</h3>
              <p>
                A single-use invite appears only after you press Start. Nothing runs before that,
                and the invite expires after 5 minutes unless a transfer is active.
              </p>
            </div>
            {includeSettingsToggle}
            <button
              type="button"
              className="btn btn-primary"
              onClick={() => void startQrHost()}
              disabled={busy}
            >
              {busy ? <Loader2 className="spin" size={14} /> : <QrCode size={14} />} Start
            </button>
          </section>
          <section className="sync-option sync-paste">
            <div className="sync-option-copy">
              <h3>Paste an invite link</h3>
              <p>No camera? Copy the invite link on the other device and paste it here.</p>
            </div>
            <div className="sync-paste-row">
              <input
                type="text"
                className="text-input sync-paste-input mono"
                value={pasteLink}
                onChange={(event) => setPasteLink(event.target.value)}
                onKeyDown={(event) => {
                  if (event.key === 'Enter') handlePaste();
                }}
                placeholder="vaulttrade://pair?sid=..."
                aria-label="Invite link"
                spellCheck={false}
                autoCapitalize="off"
                autoCorrect="off"
                disabled={busy}
              />
              <button type="button" className="btn btn-primary" onClick={handlePaste} disabled={busy || !pasteLink.trim()}>
                Use invite link
              </button>
            </div>
            {scanError ? (
              <p className="sync-error-text" role="alert">
                {scanError}
              </p>
            ) : null}
          </section>
          <p className="sync-hint">
            Works on the same Wi-Fi or across networks. Pairing and transfer are end-to-end
            encrypted; the QR holds only the short invite.
          </p>
        </div>
      );
    }
    if (phase === 'waiting' && state.qrPayload) {
      return (
        <div className="sync-qr-host">
          <div className="sync-qr-frame">
            <QrCanvas text={state.qrPayload} />
          </div>
          <div className="sync-qr-info">
            <span className="sync-count-pill" role="timer" aria-live="off">
              <Timer size={13} /> Expires in {countdown}
            </span>
            <h3>Scan this with Vault Trade</h3>
            <p>
              Open QR on the other device and scan this code. It works once and closes when the
              sync finishes.
            </p>
            <p className="sync-hint">
              This device: <strong>{state.device.name}</strong>
              {state.syncSettings ? ' · Settings included' : ' · Settings not included'}
            </p>
            <p className="sync-hint">
              Same Wi-Fi works with just the scan. On different networks, send the invite link to
              the other device and paste it there.
            </p>
            <div className="sync-actions">
              <button
                type="button"
                className="btn btn-secondary"
                onClick={() => void copyInvite()}
                disabled={!inviteLink || busy}
              >
                {copied ? <Check size={13} /> : <Copy size={13} />} {copied ? 'Copied' : 'Copy invite link'}
              </button>
              <button type="button" className="btn btn-secondary" onClick={() => void cancel()} disabled={busy}>
                <X size={13} /> Cancel invite
              </button>
            </div>
          </div>
        </div>
      );
    }
    if (phase === 'confirming') {
      return (
        <div className="sync-confirm">
          <span className="sync-peer-icon is-big">{deviceIcon(state.peer?.platform ?? '')}</span>
          <h3>{state.peer?.deviceName ?? 'A device'} wants to sync</h3>
          <p>
            Only accept if you recognise this device. Pairing uses the one-time invite and an
            encrypted connection.
          </p>
          <span className="sync-count-pill" role="timer">
            <Timer size={13} /> Invite expires in {countdown}
          </span>
          <div className="sync-actions">
            <button
              type="button"
              className="btn btn-secondary"
              onClick={() => void confirmGuest(false)}
              disabled={busy}
            >
              Reject
            </button>
            <button
              type="button"
              className="btn btn-primary"
              onClick={() => void confirmGuest(true)}
              disabled={busy}
            >
              <ShieldCheck size={14} /> Accept &amp; sync
            </button>
          </div>
        </div>
      );
    }
    if (phase === 'connecting' || phase === 'awaiting-host') {
      return (
        <div className="sync-wait" role="status">
          <Loader2 className="spin" size={22} />
          <h3>{phase === 'connecting' ? 'Connecting to host…' : 'Waiting for the host to approve'}</h3>
          <p>{state.message}</p>
          {state.peer ? (
            <p className="sync-hint">
              Host: <strong>{state.peer.deviceName}</strong>
            </p>
          ) : null}
          <div className="sync-actions">
            <button type="button" className="btn btn-secondary" onClick={() => void cancel()} disabled={busy}>
              Cancel
            </button>
          </div>
        </div>
      );
    }
    if (phase === 'transferring') return transferView(state);
    return resultView();
  };

  return (
    <Modal
      title={title}
      subtitle={subtitle}
      onClose={onClose}
      size="lg"
      className="sync-modal"
      footer={
        <>
          <span className="modal-foot-note sync-foot-note">
            <ShieldCheck size={12} /> Encrypted in transit · tokens wiped when done
          </span>
          <button type="button" className="btn btn-secondary" onClick={onClose}>
            {active ? 'Stop & close' : 'Close'}
          </button>
        </>
      }
    >
      <div className="sync-tabs" role="tablist" aria-label="Sync method">
        <button
          type="button"
          role="tab"
          aria-selected={tab === 'lan'}
          className={`sync-tab${tab === 'lan' ? ' is-active' : ''}`}
          onClick={() => switchTab('lan')}
          disabled={busy}
        >
          <Wifi size={14} /> Same network
        </button>
        <button
          type="button"
          role="tab"
          aria-selected={tab === 'qr'}
          className={`sync-tab${tab === 'qr' ? ' is-active' : ''}`}
          onClick={() => switchTab('qr')}
          disabled={busy}
        >
          <QrCode size={14} /> QR invite
        </button>
      </div>

      {preview ? (
        <p className="sync-preview-note">
          Browser preview: Sync pairs other Vault Trade tabs in this browser, and QR invites only
          work between preview tabs. Real Wi-Fi discovery, the QR host server and the relay run in
          the desktop app.
        </p>
      ) : null}

      {actionError ? (
        <p className="sync-error-text" role="alert">
          {actionError}
        </p>
      ) : null}

      {state ? (
        tab === 'lan' ? (
          lanView()
        ) : (
          qrView()
        )
      ) : (
        <div className="sync-wait" role="status">
          <Loader2 className="spin" size={20} />
          <p>Preparing sync…</p>
        </div>
      )}
    </Modal>
  );
}
