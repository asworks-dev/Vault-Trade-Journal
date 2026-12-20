// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import 'import_drop_base.dart';
import 'import_drop_stub.dart' if (dart.library.js_interop) 'import_drop_web.dart' as impl;

export 'import_drop_base.dart';

/// Attaches browser drop listeners for backup files when the Backup page is
/// visible. Returns null on native platforms (the import box is tap-only).
BackupDropHandle? attachBackupDrop({
  required void Function(bool) onHover,
  required BackupDropCallback onDrop,
}) =>
    impl.attachBackupDrop(onHover: onHover, onDrop: onDrop);
