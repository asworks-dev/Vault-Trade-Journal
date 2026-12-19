// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import '../models/models.dart';
import 'sync_engine_stub.dart' if (dart.library.io) 'sync_engine_io.dart' as impl;
import 'sync_types.dart';

export 'sync_types.dart';

SyncEngine createSyncEngine({
  required DeviceInfo device,
  required SyncContext context,
  String? relayUrl,
}) =>
    impl.createSyncEngine(device: device, context: context, relayUrl: relayUrl);
