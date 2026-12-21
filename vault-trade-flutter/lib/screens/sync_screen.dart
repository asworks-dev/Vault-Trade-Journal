// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../data/sync_engine.dart';
import '../data/vault_controller.dart';
import '../theme/tokens.dart';
import '../widgets/ui.dart';
import 'qr_scan_screen.dart';

/// Sync center: nearby LAN discovery with mutual selection, or QR pairing
/// where one phone shows a code and the other scans it. Both transports use
/// the desktop wire protocol and encryption.
class SyncScreen extends StatefulWidget {
  const SyncScreen({super.key, required this.controller, this.initialInvite});
  final VaultController controller;

  /// A `vaulttrade://pair?…` invite from a deep link; joined as a guest on open.
  final String? initialInvite;

  @override
  State<SyncScreen> createState() => _SyncScreenState();
}

class _SyncScreenState extends State<SyncScreen> {
  late String _tab;
  final TextEditingController _manual = TextEditingController();

  VaultController get controller => widget.controller;

  @override
  void initState() {
    super.initState();
    _tab = controller.syncReady && controller.syncEngine.state.mode == 'qr' ? 'qr' : 'lan';
    final invite = widget.initialInvite;
    if (invite != null && invite.isNotEmpty) {
      _tab = 'qr';
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted || !controller.syncReady) return;
        // Same join flow as scanning the QR code with the in-app scanner.
        await controller.syncEngine.scanQr(invite);
      });
    }
  }

  @override
  void dispose() {
    if (controller.syncReady) {
      final engine = controller.syncEngine;
      if (engine.state.isActive) unawaited(engine.cancel());
    }
    _manual.dispose();
    super.dispose();
  }

  Future<void> _switchTab(String tab) async {
    if (_tab == tab || !controller.syncReady) return;
    final engine = controller.syncEngine;
    if (engine.state.isActive) {
      await engine.cancel();
      if (engine.state.phase == 'cancelled' || engine.state.phase == 'expired' || engine.state.phase == 'error') {
        await engine.reset();
      }
    }
    if (mounted) setState(() => _tab = tab);
  }

  Future<void> _scan() async {
    final engine = controller.syncEngine;
    final value = await Navigator.of(context).push<String>(MaterialPageRoute(builder: (_) => const QrScanScreen()));
    if (value != null && value.isNotEmpty && mounted) {
      await engine.scanQr(value);
    }
  }

  Future<void> _pasteInvite() async {
    final text = _manual.text.trim();
    if (text.isEmpty) {
      controller.showToast('Paste the invite link or QR text first.', tone: 'error');
      return;
    }
    FocusScope.of(context).unfocus();
    await controller.syncEngine.scanQr(text);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Container(
              height: 52,
              padding: const EdgeInsets.fromLTRB(6, 0, 12, 0),
              decoration: BoxDecoration(color: p.bg, border: Border(bottom: BorderSide(color: p.border))),
              child: Row(
                children: [
                  IconBtn(icon: Icons.arrow_back_ios_new_rounded, semanticLabel: 'Back', size: 38, iconSize: 16, onTap: () => Navigator.of(context).maybePop()),
                  const SizedBox(width: 4),
                  Expanded(child: Text('Sync', style: context.sans(size: 16, weight: FontWeight.w800, letterSpacing: -0.2, height: 1.1))),
                  const AppLogo(size: 22),
                ],
              ),
            ),
            Expanded(
              child: !controller.syncReady
                  ? const Center(child: CircularProgressIndicator())
                  : ListenableBuilder(
                      listenable: controller.syncEngine,
                      builder: (context, _) {
                        final engine = controller.syncEngine;
                        return ListView(
                          padding: const EdgeInsets.fromLTRB(16, 14, 16, 34),
                          children: [
                            SegmentedControl(
                              semanticLabel: 'Sync method',
                              value: _tab,
                              options: const [SegmentOption('Nearby (LAN)', 'lan'), SegmentOption('QR code', 'qr')],
                              onChanged: _switchTab,
                            ),
                            const SizedBox(height: 9),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 4),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.lock_outline_rounded, size: 13, color: p.faint),
                                  const SizedBox(width: 5),
                                  Flexible(
                                    child: Text(
                                      'End-to-end encrypted · no account, nothing stored',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: context.sans(size: 11, weight: FontWeight.w600, color: p.muted),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),
                            if (_tab == 'lan') ..._lanChildren(engine) else ..._qrChildren(engine),
                          ],
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------------------- LAN

  List<Widget> _lanChildren(SyncEngine engine) {
    final state = engine.state;
    if (state.mode != 'lan' || state.phase == 'idle') {
      return [
        _ModeIntro(
          icon: Icons.wifi_tethering_rounded,
          eyebrow: 'SAME WI-FI, DIRECT',
          title: 'Sync nearby',
          body: 'Both devices find each other on the local network. Select the same device on both screens and the vaults merge with end-to-end encryption.',
          bullets: const [
            'Nothing leaves your Wi-Fi network.',
            'Data on only one device transfers automatically. If both devices changed a section, you choose which side to keep.',
            'Includes screenshots, playbook, watchlist and settings.',
          ],
          buttonLabel: 'Find nearby devices',
          onStart: () => engine.startLan(syncSettings: true),
          preview: controller.mode == 'preview',
        ),
      ];
    }
    if (state.phase == 'error') {
      return [
        _ErrorCard(
          message: state.error ?? 'Sync could not start.',
          onRetry: () => engine.startLan(syncSettings: true),
          onDone: engine.reset,
        ),
      ];
    }
    if (state.phase == 'done') {
      return [_DoneCard(state: state, onDone: engine.reset)];
    }
    if (state.phase == 'cancelled' || state.phase == 'expired') {
      return [
        _EndedCard(
          title: state.phase == 'expired' ? 'Sync timed out' : 'Sync stopped',
          message: state.message ?? 'The sync did not finish.',
          onRetry: () => engine.startLan(syncSettings: true),
          onDone: engine.reset,
        ),
      ];
    }
    if (state.phase == 'conflict' && state.conflicts.isNotEmpty) {
      return [
        _ConflictCard(
          key: ValueKey('conflict-${state.conflicts.map((c) => '${c.section}:${c.localCount}:${c.remoteCount}').join('|')}'),
          engine: engine,
          state: state,
        ),
      ];
    }
    if (state.isTransferring || state.phase == 'transferring') {
      return [_TransferCard(engine: engine, state: state, onCancel: engine.cancel)];
    }
    return [
      _DiscoveryCard(controller: controller, engine: engine, state: state),
    ];
  }

  // -------------------------------------------------------------------- QR

  List<Widget> _qrChildren(SyncEngine engine) {
    final p = context.vp;
    final state = engine.state;
    final activeQr = state.mode == 'qr' && state.phase != 'idle' && state.phase != 'cancelled' && state.phase != 'expired' && state.phase != 'error' && state.phase != 'done';
    if (activeQr || (state.mode == 'qr' && state.phase == 'done')) {
      if (state.phase == 'done') return [_DoneCard(state: state, onDone: engine.reset)];
      if (state.phase == 'conflict' && state.conflicts.isNotEmpty) {
        return [
          _ConflictCard(
            key: ValueKey('conflict-${state.conflicts.map((c) => '${c.section}:${c.localCount}:${c.remoteCount}').join('|')}'),
            engine: engine,
            state: state,
          ),
        ];
      }
      if (state.isTransferring || state.phase == 'transferring') {
        return [_TransferCard(engine: engine, state: state, onCancel: engine.cancel)];
      }
      if (state.role == 'host' && state.phase == 'confirming' && state.peerName != null) {
        return [_ConfirmGuestCard(engine: engine, state: state)];
      }
      if (state.role == 'host' && state.phase == 'waiting' && state.qrPayload != null) {
        return [_QrHostCard(engine: engine, state: state)];
      }
      if (state.role == 'guest' && (state.phase == 'connecting' || state.phase == 'awaiting-host')) {
        return [_GuestWaitCard(engine: engine, state: state)];
      }
    }
    return [
      if (state.mode == 'qr' && state.phase == 'error')
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: _ErrorCard(message: state.error ?? 'The invite did not work.', onDone: engine.reset),
        ),
      if (state.mode == 'qr' && (state.phase == 'cancelled' || state.phase == 'expired'))
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: _EndedCard(title: state.phase == 'expired' ? 'Invite expired' : 'Invite closed', message: state.message ?? 'Start a new invite when you are ready.', onDone: engine.reset),
        ),
      _ModeIntro(
        icon: Icons.qr_code_2_rounded,
        eyebrow: 'PAIR TWO DEVICES',
        title: 'Show a QR',
        body: 'Turn this device into the host. The other device scans the code, you confirm it, and both vaults sync. The host is the source of truth for settings.',
        bullets: const [
          'The invite is valid for 5 minutes and can be used once.',
          'Both devices show the same 6-character safety code before data moves.',
          'Works on the local network and across networks (Wi-Fi or mobile data) through an encrypted relay.',
        ],
        buttonLabel: 'Create QR invite',
        onStart: () => engine.startQrHost(syncSettings: true),
        preview: controller.mode == 'preview',
      ),
      const SizedBox(height: 12),
      VaultCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(color: p.accentSoft, borderRadius: BorderRadius.circular(14), border: Border.all(color: p.accent.withValues(alpha: 0.22))),
                  alignment: Alignment.center,
                  child: Icon(Icons.qr_code_scanner_rounded, size: 22, color: p.accent),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Scan a QR', style: context.sans(size: 15.5, weight: FontWeight.w800, letterSpacing: -0.2)),
                      const SizedBox(height: 3),
                      Text('Join another device that is showing its invite.', style: context.sans(size: 12, weight: FontWeight.w500, color: p.muted, height: 1.35)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            VaultButton(
              label: 'Scan with camera',
              icon: Icons.qr_code_scanner_rounded,
              variant: VaultButtonVariant.primary,
              expand: true,
              onTap: _scan,
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(child: Container(height: 1, color: p.border)),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Text('OR PASTE THE INVITE', style: context.eyebrow(size: 8.8, color: p.muted)),
                ),
                Expanded(child: Container(height: 1, color: p.border)),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _manual,
              style: context.mono(size: 12.5, weight: FontWeight.w600),
              decoration: InputDecoration(
                hintText: 'vaulttrade://pair?sid=…',
                hintStyle: TextStyle(fontFamily: 'JetBrainsMono', fontSize: 12.5, color: p.faint),
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                filled: true,
                fillColor: p.isDark ? p.surfaceAlt.withValues(alpha: 0.65) : p.surface,
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: p.borderStrong)),
                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: p.accent, width: 1.5)),
              ),
            ),
            const SizedBox(height: 10),
            VaultButton(label: 'Use invite link', icon: Icons.link_rounded, variant: VaultButtonVariant.secondary, expand: true, onTap: _pasteInvite),
          ],
        ),
      ),
    ];
  }
}

class _ModeIntro extends StatelessWidget {
  const _ModeIntro({
    required this.icon,
    required this.eyebrow,
    required this.title,
    required this.body,
    required this.bullets,
    required this.buttonLabel,
    required this.onStart,
    this.preview = false,
  });

  final IconData icon;
  final String eyebrow;
  final String title;
  final String body;
  final List<String> bullets;
  final String buttonLabel;
  final VoidCallback onStart;
  final bool preview;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    return VaultCard(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: p.accentSoft, borderRadius: BorderRadius.circular(14), border: Border.all(color: p.accent.withValues(alpha: 0.22))),
                alignment: Alignment.center,
                child: Icon(icon, size: 22, color: p.accent),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(eyebrow, style: context.eyebrow(size: 9, color: p.accent)),
                    const SizedBox(height: 3),
                    Text(title, style: context.sans(size: 19, weight: FontWeight.w800, letterSpacing: -0.3, height: 1.15)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 11),
          Text(body, style: context.sans(size: 12.5, weight: FontWeight.w500, color: p.muted, height: 1.5)),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.fromLTRB(12, 11, 12, 6),
            decoration: BoxDecoration(
              color: p.isDark ? p.surfaceAlt.withValues(alpha: 0.5) : const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: p.border),
            ),
            child: Column(
              children: [
                for (final b in bullets)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 7),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(padding: const EdgeInsets.only(top: 1.5), child: Icon(Icons.check_rounded, size: 13, color: p.accent)),
                        const SizedBox(width: 8),
                        Expanded(child: Text(b, style: context.sans(size: 11.5, weight: FontWeight.w600, color: p.inkDim, height: 1.42))),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          VaultButton(label: buttonLabel, icon: icon, variant: preview ? VaultButtonVariant.secondary : VaultButtonVariant.primary, expand: true, onTap: preview ? null : onStart),
          if (preview) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(color: p.goldSoft, borderRadius: BorderRadius.circular(12), border: Border.all(color: p.gold.withValues(alpha: 0.22))),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline_rounded, size: 15, color: p.gold),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'This is the browser preview. LAN sockets, the camera and the QR host run only in the installed phone app.',
                      style: context.sans(size: 11, weight: FontWeight.w600, color: p.inkDim, height: 1.42),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _DiscoveryCard extends StatelessWidget {
  const _DiscoveryCard({required this.controller, required this.engine, required this.state});
  final VaultController controller;
  final SyncEngine engine;
  final SyncState state;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final incoming = state.phase == 'peer-wants' && state.peerName != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        VaultCard(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(color: p.accentSoft, borderRadius: BorderRadius.circular(13)),
                alignment: Alignment.center,
                child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: p.accent)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(state.phase == 'waiting-peer' ? 'Waiting for ${state.peerName ?? 'the other device'}…' : 'Looking for devices…', style: context.sans(size: 14, weight: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Text('This device: ${controller.device.name}', style: context.sans(size: 11.5, weight: FontWeight.w500, color: p.muted), maxLines: 1, overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
              VaultButton(label: 'Cancel', size: VaultButtonSize.xs, variant: VaultButtonVariant.ghost, onTap: engine.cancel),
            ],
          ),
        ),
        if (incoming) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: p.accentSoft, borderRadius: BorderRadius.circular(18), border: Border.all(color: p.accent.withValues(alpha: 0.4))),
            child: Row(
              children: [
                Icon(Icons.waving_hand_rounded, size: 20, color: p.accent),
                const SizedBox(width: 10),
                Expanded(
                  child: Text('${state.peerName} selected you. Select it below to start the sync.', style: context.sans(size: 12.5, weight: FontWeight.w700, color: p.ink, height: 1.4)),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(child: Text('DEVICES ON THIS NETWORK', style: context.eyebrow(color: p.accent))),
            Text('${state.peers.length} found', style: context.mono(size: 10.5, weight: FontWeight.w700, color: p.muted)),
          ],
        ),
        const SizedBox(height: 8),
        if (state.peers.isEmpty)
          VaultCard(
            padding: const EdgeInsets.fromLTRB(18, 22, 18, 22),
            shadow: false,
            child: Column(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(color: p.surfaceAlt.withValues(alpha: p.isDark ? 0.6 : 0.8), borderRadius: BorderRadius.circular(15)),
                  alignment: Alignment.center,
                  child: Icon(Icons.wifi_find_rounded, size: 24, color: p.muted),
                ),
                const SizedBox(height: 10),
                Text('No other Vault Trade device yet', style: context.sans(size: 14.5, weight: FontWeight.w800)),
                const SizedBox(height: 5),
                Text(
                  'Keep Vault Trade open on the other device, join the same Wi-Fi, or use the QR code tab from different networks.',
                  textAlign: TextAlign.center,
                  style: context.sans(size: 12, weight: FontWeight.w500, color: p.muted, height: 1.48),
                ),
              ],
            ),
          )
        else
          for (final peer in state.peers) ...[
            _PeerTile(engine: engine, state: state, peer: peer),
            const SizedBox(height: 8),
          ],
      ],
    );
  }
}

class _PeerTile extends StatelessWidget {
  const _PeerTile({required this.engine, required this.state, required this.peer});
  final SyncEngine engine;
  final SyncState state;
  final SyncPeerInfo peer;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final selected = state.selectedPeerId == peer.deviceId;
    final locked = state.phase == 'waiting-peer' || state.selectedPeerId != null;
    return VaultCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(color: p.surfaceAlt.withValues(alpha: p.isDark ? 0.7 : 0.7), borderRadius: BorderRadius.circular(13)),
            alignment: Alignment.center,
            child: Icon(peer.platform == 'Web' ? Icons.public_rounded : Icons.smartphone_rounded, size: 20, color: p.inkDim),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(child: Text(peer.deviceName, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.sans(size: 14, weight: FontWeight.w800))),
                    if (peer.wantsSync) ...[
                      const SizedBox(width: 6),
                      Pill(label: 'Wants sync', fg: p.accent, bg: p.accentSoft, fontSize: 9, height: 19, padding: 6),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text('${peer.platform} · ${peer.deviceId.length > 12 ? peer.deviceId.substring(0, 12) : peer.deviceId}…', style: context.mono(size: 10, weight: FontWeight.w600, color: p.muted)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (selected)
            Pill(label: 'Selected', fg: p.accent, bg: p.accentSoft, fontSize: 11, height: 32, padding: 10, icon: Icons.check_rounded)
          else
            VaultButton(
              label: 'Select',
              size: VaultButtonSize.sm,
              variant: peer.wantsSync ? VaultButtonVariant.primary : VaultButtonVariant.secondary,
              onTap: locked ? null : () => engine.selectPeer(peer.deviceId),
            ),
        ],
      ),
    );
  }
}

class _TransferCard extends StatelessWidget {
  const _TransferCard({required this.engine, required this.state, required this.onCancel});
  final SyncEngine engine;
  final SyncState state;
  final VoidCallback onCancel;

  String _bytes(int value) {
    if (value < 1024) return '$value B';
    if (value < 1024 * 1024) return '${(value / 1024).toStringAsFixed(1)} KB';
    return '${(value / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final progress = state.progress;
    final ratio = progress != null && progress.total > 0 ? progress.done / progress.total : null;
    final code = state.safetyCode;
    return VaultCard(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: p.accentSoft, borderRadius: BorderRadius.circular(14)),
                alignment: Alignment.center,
                child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: p.accent)),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Syncing with ${state.peerName ?? 'device'}', style: context.sans(size: 15, weight: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Text(state.isTransferring ? 'Keep both devices open and on the same screen.' : (state.message ?? 'Preparing…'), style: context.sans(size: 11.5, weight: FontWeight.w500, color: p.muted, height: 1.35)),
                  ],
                ),
              ),
            ],
          ),
          if (code != null && code.trim().isNotEmpty) ...[
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              decoration: BoxDecoration(color: p.surfaceAlt.withValues(alpha: p.isDark ? 0.5 : 0.55), borderRadius: BorderRadius.circular(16)),
              child: Column(
                children: [
                  Text('SAFETY CODE · MUST MATCH ON BOTH PHONES', style: context.eyebrow(size: 8.6, color: p.muted)),
                  const SizedBox(height: 6),
                  Text(_groupCode(code), textAlign: TextAlign.center, style: context.mono(size: 20, weight: FontWeight.w800, letterSpacing: 2, color: p.ink)),
                ],
              ),
            ),
          ],
          const SizedBox(height: 16),
          Text((progress?.label ?? (state.message ?? 'Starting')).toUpperCase(), style: context.eyebrow(size: 9, color: p.accent)),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: ratio?.clamp(0.0, 1.0),
              minHeight: 9,
              backgroundColor: p.surfaceAlt.withValues(alpha: 0.7),
              color: p.accent,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Text(
                progress != null && progress.bytesTotal > 0 ? '${_bytes(progress.bytesDone)} / ${_bytes(progress.bytesTotal)}' : 'Working…',
                style: context.mono(size: 10.5, weight: FontWeight.w600, color: p.muted),
              ),
              const Spacer(),
              if (progress != null && progress.total > 0)
                Text('${ratio == null ? '' : '${(ratio.clamp(0.0, 1.0) * 100).round()}% · '}${progress.done} / ${progress.total} steps', style: context.mono(size: 10.5, weight: FontWeight.w600, color: p.muted)),
            ],
          ),
          if (state.held) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(color: p.goldSoft, borderRadius: BorderRadius.circular(13)),
              child: Text('The invite window has passed. This transfer keeps going until it finishes.', style: context.sans(size: 11.5, weight: FontWeight.w600, color: p.inkDim, height: 1.4)),
            ),
          ],
          const SizedBox(height: 14),
          VaultButton(label: 'Stop sync', icon: Icons.stop_rounded, variant: VaultButtonVariant.danger, expand: true, onTap: onCancel),
        ],
      ),
    );
  }
}

String _groupCode(String code) {
  final clean = code.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').toUpperCase();
  final out = <String>[];
  for (var i = 0; i < clean.length; i += 3) {
    out.add(clean.substring(i, math.min(i + 3, clean.length)));
  }
  return out.join(' ');
}

/// Per-section conflict prompt shown on the device that started the sync when
/// both sides hold different rows in the same section. Rows that exist on only
/// one device are still added automatically; this picks the winner for rows
/// that exist on both.
class _ConflictCard extends StatefulWidget {
  const _ConflictCard({super.key, required this.engine, required this.state});
  final SyncEngine engine;
  final SyncState state;

  @override
  State<_ConflictCard> createState() => _ConflictCardState();
}

class _ConflictCardState extends State<_ConflictCard> {
  final Map<String, String> _choices = {};
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    for (final conflict in widget.state.conflicts) {
      _choices[conflict.section] = 'local';
    }
  }

  Future<void> _apply() async {
    if (_sending) return;
    setState(() => _sending = true);
    await widget.engine.resolveConflicts(Map<String, String>.from(_choices));
  }

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final state = widget.state;
    final peer = state.peerName ?? 'the other device';
    return VaultCard(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: p.accentSoft, borderRadius: BorderRadius.circular(14)),
                alignment: Alignment.center,
                child: Icon(Icons.call_split_rounded, size: 21, color: p.accent),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Choose what to keep', style: context.sans(size: 15, weight: FontWeight.w800)),
                    const SizedBox(height: 3),
                    Text(
                      '$peer has different data in these sections. New rows from either device are always added; pick which side wins where both have entries.',
                      style: context.sans(size: 11.5, weight: FontWeight.w500, color: p.muted, height: 1.4),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          for (final conflict in state.conflicts) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(12, 11, 12, 12),
              margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(
                color: p.surfaceAlt.withValues(alpha: p.isDark ? 0.4 : 0.55),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: p.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(child: Text(conflict.label, style: context.sans(size: 13.5, weight: FontWeight.w800, letterSpacing: -0.1))),
                      const SizedBox(width: 8),
                      Text('${conflict.localCount} here · ${conflict.remoteCount} on $peer', style: context.mono(size: 10.5, weight: FontWeight.w600, color: p.muted)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SegmentedControl(
                    semanticLabel: '${conflict.label} conflict: keep this device or use other device',
                    value: _choices[conflict.section] ?? 'local',
                    height: 38,
                    options: const [SegmentOption('Keep this device', 'local'), SegmentOption('Use other device', 'remote')],
                    onChanged: (value) => setState(() => _choices[conflict.section] = value),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    (_choices[conflict.section] ?? 'local') == 'local'
                        ? 'Keeps your entries from this device and sends them to $peer.'
                        : 'Uses $peer’s entries over yours. Rows that exist only here are still added to $peer.',
                    style: context.sans(size: 10.8, weight: FontWeight.w500, color: p.muted, height: 1.4),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 4),
          VaultButton(
            label: _sending ? 'Applying…' : 'Apply & finish sync',
            icon: Icons.sync_rounded,
            variant: VaultButtonVariant.primary,
            expand: true,
            busy: _sending,
            onTap: _sending ? null : _apply,
          ),
          const SizedBox(height: 8),
          VaultButton(
            label: 'Cancel sync',
            variant: VaultButtonVariant.danger,
            expand: true,
            onTap: _sending ? null : widget.engine.cancel,
          ),
        ],
      ),
    );
  }
}

class _ConfirmGuestCard extends StatelessWidget {
  const _ConfirmGuestCard({required this.engine, required this.state});
  final SyncEngine engine;
  final SyncState state;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final remaining = state.remainingMs;
    return VaultCard(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(color: p.accentSoft, borderRadius: BorderRadius.circular(14)),
                alignment: Alignment.center,
                child: Icon(Icons.devices_rounded, size: 23, color: p.accent),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${state.peerName} wants to sync', style: context.sans(size: 15, weight: FontWeight.w800, height: 1.3)),
                    const SizedBox(height: 2),
                    Text('Only accept if you recognise this device.', style: context.sans(size: 12, weight: FontWeight.w500, color: p.muted)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'Accepting shares this vault with ${state.peerName}. Your settings win, and this device applies the merge rules to trades, playbook, watchlist and screenshots.',
            style: context.sans(size: 12.5, weight: FontWeight.w500, color: p.inkDim, height: 1.5),
          ),
          if (remaining != null) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(Icons.timer_outlined, size: 15, color: remaining < 30000 ? p.red : p.muted),
                const SizedBox(width: 5),
                Text('Invite window ${formatCountdown(remaining)}', style: context.mono(size: 11, weight: FontWeight.w700, color: remaining < 30000 ? p.red : p.muted)),
              ],
            ),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: VaultButton(label: 'Reject', variant: VaultButtonVariant.danger, expand: true, onTap: () => engine.confirmGuest(false)),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: VaultButton(label: 'Accept & sync', icon: Icons.check_rounded, variant: VaultButtonVariant.primary, expand: true, onTap: () => engine.confirmGuest(true)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _QrHostCard extends StatelessWidget {
  const _QrHostCard({required this.engine, required this.state});
  final SyncEngine engine;
  final SyncState state;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final remaining = state.remainingMs ?? 0;
    final total = 300000.0;
    final urgent = remaining < 30000;
    final size = math.min(236.0, MediaQuery.sizeOf(context).width - 140);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        VaultCard(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(child: Text('SCAN THIS CODE', style: context.eyebrow(size: 9.2, color: p.accent))),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                    decoration: BoxDecoration(color: (urgent ? p.red : p.accent).withValues(alpha: 0.12), borderRadius: BorderRadius.circular(99)),
                    child: Row(
                      children: [
                        Icon(Icons.timer_outlined, size: 13, color: urgent ? p.red : p.accent),
                        const SizedBox(width: 4),
                        Text(formatCountdown(remaining), style: context.mono(size: 11.5, weight: FontWeight.w800, color: urgent ? p.red : p.accent)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24), boxShadow: const [BoxShadow(color: Color(0x1F000000), blurRadius: 18, offset: Offset(0, 6))]),
                child: QrImageView(
                  data: state.qrPayload!,
                  version: QrVersions.auto,
                  size: size,
                  backgroundColor: Colors.white,
                  errorCorrectionLevel: QrErrorCorrectLevel.M,
                  padding: EdgeInsets.zero,
                ),
              ),
              const SizedBox(height: 12),
              Text('On the other device, open Vault Trade, open Sync, choose the QR code tab and scan this code.', textAlign: TextAlign.center, style: context.sans(size: 12, weight: FontWeight.w500, color: p.muted, height: 1.42)),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(value: (remaining / total).clamp(0.0, 1.0), minHeight: 5, backgroundColor: p.surfaceAlt.withValues(alpha: 0.7), color: urgent ? p.red : p.accent),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child:                             VaultButton(
                      label: 'Copy invite link',
                      icon: Icons.copy_rounded,
                      variant: VaultButtonVariant.secondary,
                      expand: true,
                      onTap: () async {
                        await Clipboard.setData(ClipboardData(text: state.qrPayload!));
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Invite link copied.', style: context.sans(size: 13, weight: FontWeight.w600)), behavior: SnackBarBehavior.floating, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))));
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: VaultButton(label: 'Cancel', variant: VaultButtonVariant.ghost, expand: true, onTap: engine.cancel)),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Center(child: Text('Waiting for a device to scan… This invite works once and expires in 5 minutes.', textAlign: TextAlign.center, style: context.sans(size: 11.5, weight: FontWeight.w500, color: p.muted, height: 1.4))),
      ],
    );
  }
}

class _GuestWaitCard extends StatelessWidget {
  const _GuestWaitCard({required this.engine, required this.state});
  final SyncEngine engine;
  final SyncState state;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final remaining = state.remainingMs;
    return VaultCard(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: p.accentSoft, borderRadius: BorderRadius.circular(14)),
                alignment: Alignment.center,
                child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: p.accent)),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(state.phase == 'awaiting-host' ? 'Waiting for ${state.peerName ?? 'the host'} to confirm…' : 'Connecting to the host…', style: context.sans(size: 15, weight: FontWeight.w800, height: 1.3)),
                    const SizedBox(height: 2),
                    Text('Ask the other device to accept the request.', style: context.sans(size: 12, weight: FontWeight.w500, color: p.muted)),
                  ],
                ),
              ),
            ],
          ),
          if (remaining != null) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(Icons.timer_outlined, size: 15, color: p.muted),
                const SizedBox(width: 5),
                Text('Invite window ${formatCountdown(remaining)}', style: context.mono(size: 11, weight: FontWeight.w700, color: p.muted)),
              ],
            ),
          ],
          const SizedBox(height: 14),
          VaultButton(label: 'Cancel', icon: Icons.stop_rounded, variant: VaultButtonVariant.danger, expand: true, onTap: engine.cancel),
        ],
      ),
    );
  }
}

class _DoneCard extends StatelessWidget {
  const _DoneCard({required this.state, required this.onDone});
  final SyncState state;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final r = state.result;
    return VaultCard(
      padding: const EdgeInsets.fromLTRB(18, 22, 18, 18),
      child: Column(
        children: [
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(color: p.greenSoft, borderRadius: BorderRadius.circular(19)),
            alignment: Alignment.center,
            child: Icon(Icons.check_rounded, size: 30, color: p.green),
          ),
          const SizedBox(height: 12),
          Text('Sync complete', style: context.display(size: 30)),
          const SizedBox(height: 5),
          Text(
            r == null ? 'Both vaults are up to date.' : syncSummaryMessage(r),
            textAlign: TextAlign.center,
            style: context.sans(size: 13, weight: FontWeight.w600, color: p.inkDim, height: 1.48),
          ),
          if (r != null) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(child: _CountTile(label: 'Trades in', value: r.receivedTrades)),
                const SizedBox(width: 7),
                Expanded(child: _CountTile(label: 'Trades out', value: r.sentTrades)),
              ],
            ),
            const SizedBox(height: 7),
            Row(
              children: [
                Expanded(child: _CountTile(label: 'Strategies in', value: r.receivedStrategies)),
                const SizedBox(width: 7),
                Expanded(child: _CountTile(label: 'Strategies out', value: r.sentStrategies)),
              ],
            ),
            const SizedBox(height: 7),
            Row(
              children: [
                Expanded(child: _CountTile(label: 'Stocks in', value: r.receivedWatchlist)),
                const SizedBox(width: 7),
                Expanded(child: _CountTile(label: 'Stocks out', value: r.sentWatchlist)),
              ],
            ),
            const SizedBox(height: 7),
            Row(
              children: [
                Expanded(child: _CountTile(label: 'Screenshots in', value: r.receivedScreenshots)),
                const SizedBox(width: 7),
                Expanded(child: _CountTile(label: 'Screenshots out', value: r.sentScreenshots)),
              ],
            ),
            if (r.settingsApplied) ...[
              const SizedBox(height: 10),
              Pill(label: 'Settings synced from the other device', fg: p.accent, bg: p.accentSoft, fontSize: 11, height: 28, padding: 11, icon: Icons.tune_rounded),
            ],
          ],
          const SizedBox(height: 18),
          VaultButton(label: 'Done', icon: Icons.check_rounded, variant: VaultButtonVariant.primary, expand: true, onTap: onDone),
        ],
      ),
    );
  }
}

class _CountTile extends StatelessWidget {
  const _CountTile({required this.label, required this.value});
  final String label;
  final int value;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
      decoration: BoxDecoration(color: p.surfaceAlt.withValues(alpha: p.isDark ? 0.45 : 0.5), borderRadius: BorderRadius.circular(13)),
      child: Row(
        children: [
          Expanded(child: Text(label, style: context.sans(size: 11.5, weight: FontWeight.w600, color: p.muted))),
          Text('$value', style: context.mono(size: 13, weight: FontWeight.w800)),
        ],
      ),
    );
  }
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.message, this.onRetry, required this.onDone});
  final String message;
  final VoidCallback? onRetry;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    return VaultCard(
      padding: const EdgeInsets.fromLTRB(18, 20, 18, 18),
      child: Column(
        children: [
          Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(color: p.redSoft, borderRadius: BorderRadius.circular(18)),
            alignment: Alignment.center,
            child: Icon(Icons.portable_wifi_off_rounded, size: 27, color: p.red),
          ),
          const SizedBox(height: 12),
          Text('Sync did not finish', style: context.display(size: 28)),
          const SizedBox(height: 6),
          Text(message, textAlign: TextAlign.center, style: context.sans(size: 13, weight: FontWeight.w500, color: p.inkDim, height: 1.48)),
          const SizedBox(height: 16),
          if (onRetry != null) ...[
            VaultButton(label: 'Try again', icon: Icons.refresh_rounded, variant: VaultButtonVariant.primary, expand: true, onTap: onRetry),
            const SizedBox(height: 8),
          ],
          VaultButton(label: 'Close', variant: VaultButtonVariant.secondary, expand: true, onTap: onDone),
        ],
      ),
    );
  }
}

class _EndedCard extends StatelessWidget {
  const _EndedCard({required this.title, required this.message, this.onRetry, required this.onDone});
  final String title;
  final String message;
  final VoidCallback? onRetry;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    return VaultCard(
      padding: const EdgeInsets.fromLTRB(18, 20, 18, 18),
      child: Column(
        children: [
          Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(color: p.goldSoft, borderRadius: BorderRadius.circular(18)),
            alignment: Alignment.center,
            child: Icon(Icons.timer_off_outlined, size: 27, color: p.gold),
          ),
          const SizedBox(height: 12),
          Text(title, style: context.display(size: 28), textAlign: TextAlign.center),
          const SizedBox(height: 6),
          Text(message, textAlign: TextAlign.center, style: context.sans(size: 13, weight: FontWeight.w500, color: p.inkDim, height: 1.48)),
          const SizedBox(height: 16),
          if (onRetry != null) ...[
            VaultButton(label: 'Start again', icon: Icons.refresh_rounded, variant: VaultButtonVariant.primary, expand: true, onTap: onRetry),
            const SizedBox(height: 8),
          ],
          VaultButton(label: 'Close', variant: VaultButtonVariant.secondary, expand: true, onTap: onDone),
        ],
      ),
    );
  }
}
