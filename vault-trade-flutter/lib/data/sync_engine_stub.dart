// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import '../models/models.dart';
import 'sync_engine.dart';
import 'sync_types.dart';

SyncEngine createSyncEngine({
  required DeviceInfo device,
  required SyncContext context,
  String? relayUrl,
}) =>
    PreviewSyncEngine(device: device);

const String kPreviewSyncNotice =
    'Network and QR sync run in the installed phone app. This browser preview cannot open LAN sockets.';

class PreviewSyncEngine extends SyncEngine {
  PreviewSyncEngine({required this.device});
  final DeviceInfo device;
  SyncState _state = const SyncState();
  @override
  SyncState get state => _state;

  void _set(SyncState next) {
    _state = next;
    notifyListeners();
  }

  @override
  Future<void> startLan({required bool syncSettings}) async {
    _set(SyncState(
      mode: 'lan',
      role: 'peer',
      phase: 'error',
      syncSettings: syncSettings,
      error: kPreviewSyncNotice,
      nowMs: DateTime.now().millisecondsSinceEpoch,
    ));
  }

  @override
  Future<void> startQrHost({required bool syncSettings}) async {
    _set(SyncState(
      mode: 'qr',
      role: 'host',
      phase: 'error',
      syncSettings: syncSettings,
      error: kPreviewSyncNotice,
      nowMs: DateTime.now().millisecondsSinceEpoch,
    ));
  }

  @override
  Future<void> scanQr(String payload) async {
    _set(SyncState(
      mode: 'qr',
      role: 'guest',
      phase: 'error',
      error: kPreviewSyncNotice,
      nowMs: DateTime.now().millisecondsSinceEpoch,
    ));
  }

  @override
  Future<void> selectPeer(String deviceId) async {}

  @override
  Future<void> confirmGuest(bool accept) async {}

  @override
  Future<void> resolveConflicts(Map<String, String> choices) async {}

  @override
  Future<void> cancel() async => _set(const SyncState());

  @override
  Future<void> reset() async => _set(const SyncState());

  @override
  Future<void> disposeEngine() async {
    if (hasListeners) {
      // ChangeNotifier owns listener teardown in super.dispose().
    }
    super.dispose();
  }
}
