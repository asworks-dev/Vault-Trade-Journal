// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import 'package:flutter/foundation.dart';

import '../logic/sync_protocol.dart';

export '../logic/sync_protocol.dart'
    show SyncApplied, SyncApplyInput, SyncConflict, SyncProgress, SyncResultSummary, syncSummaryMessage;

class SyncPeerInfo {
  const SyncPeerInfo({
    required this.deviceId,
    required this.deviceName,
    required this.platform,
    required this.address,
    required this.port,
    required this.sessionId,
    required this.lastSeenMs,
    this.selected = false,
    this.wantsSync = false,
  });
  final String deviceId;
  final String deviceName;
  final String platform;
  final String address;
  final int port;
  final String sessionId;
  final int lastSeenMs;
  final bool selected;
  final bool wantsSync;
}

class SyncState {
  const SyncState({
    this.mode,
    this.role,
    this.phase = 'idle',
    this.peers = const [],
    this.peerName,
    this.qrPayload,
    this.expiresAtMs,
    this.nowMs = 0,
    this.safetyCode,
    this.syncSettings = true,
    this.progress,
    this.result,
    this.message,
    this.error,
    this.held = false,
    this.isTransferring = false,
    this.selectedPeerId,
    this.conflicts = const [],
  });

  final String? mode;
  final String? role;
  final String phase;
  final List<SyncPeerInfo> peers;
  final String? peerName;
  final String? qrPayload;
  final int? expiresAtMs;
  final int nowMs;
  final String? safetyCode;
  final bool syncSettings;
  final SyncProgress? progress;
  final SyncResultSummary? result;
  final String? message;
  final String? error;
  final bool held;
  final bool isTransferring;
  final String? selectedPeerId;

  /// Sections where both devices hold data and the user must choose a side.
  final List<SyncConflict> conflicts;

  bool get isActive => phase != 'idle' && phase != 'done' && phase != 'cancelled' && phase != 'expired' && phase != 'error';

  int? get remainingMs {
    if (expiresAtMs == null || isTransferring) return null;
    final left = expiresAtMs! - nowMs;
    return left < 0 ? 0 : left;
  }

  SyncState copyWith({
    Object? mode = _unset,
    Object? role = _unset,
    String? phase,
    List<SyncPeerInfo>? peers,
    Object? peerName = _unset,
    Object? qrPayload = _unset,
    Object? expiresAtMs = _unset,
    int? nowMs,
    Object? safetyCode = _unset,
    bool? syncSettings,
    Object? progress = _unset,
    Object? result = _unset,
    Object? message = _unset,
    Object? error = _unset,
    bool? held,
    bool? isTransferring,
    Object? selectedPeerId = _unset,
    List<SyncConflict>? conflicts,
  }) =>
      SyncState(
        mode: mode == _unset ? this.mode : mode as String?,
        role: role == _unset ? this.role : role as String?,
        phase: phase ?? this.phase,
        peers: peers ?? this.peers,
        peerName: peerName == _unset ? this.peerName : peerName as String?,
        qrPayload: qrPayload == _unset ? this.qrPayload : qrPayload as String?,
        expiresAtMs: expiresAtMs == _unset ? this.expiresAtMs : expiresAtMs as int?,
        nowMs: nowMs ?? this.nowMs,
        safetyCode: safetyCode == _unset ? this.safetyCode : safetyCode as String?,
        syncSettings: syncSettings ?? this.syncSettings,
        progress: progress == _unset ? this.progress : progress as SyncProgress?,
        result: result == _unset ? this.result : result as SyncResultSummary?,
        message: message == _unset ? this.message : message as String?,
        error: error == _unset ? this.error : error as String?,
        held: held ?? this.held,
        isTransferring: isTransferring ?? this.isTransferring,
        selectedPeerId: selectedPeerId == _unset ? this.selectedPeerId : selectedPeerId as String?,
        conflicts: conflicts ?? this.conflicts,
      );
}

const Object _unset = Object();

abstract class SyncContext {
  Future<({SyncSnapshot snapshot, SyncManifest manifest})> buildLocal(bool syncSettings);
  Future<SyncApplied> applyIncoming(SyncApplyInput input);
}

abstract class SyncEngine extends ChangeNotifier {
  SyncState get state;
  Future<void> startLan({required bool syncSettings});
  Future<void> selectPeer(String deviceId);
  Future<void> startQrHost({required bool syncSettings});
  Future<void> scanQr(String payload);
  Future<void> confirmGuest(bool accept);

  /// Answers a `conflict` phase prompt with `'local'` or `'remote'` for each
  /// conflicted section (`'journal'`, `'strategies'`, `'watchlist'`).
  Future<void> resolveConflicts(Map<String, String> choices);
  Future<void> cancel();
  Future<void> reset();
  Future<void> disposeEngine();
}

String formatCountdown(int ms) {
  final total = (ms / 1000).ceil();
  final safe = total < 0 ? 0 : total;
  return '${(safe ~/ 60).toString().padLeft(2, '0')}:${(safe % 60).toString().padLeft(2, '0')}';
}
