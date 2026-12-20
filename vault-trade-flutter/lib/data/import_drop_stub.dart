// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import 'import_drop_base.dart';

/// Native platforms have no browser drag-and-drop; the import box is tap-only.
BackupDropHandle? attachBackupDrop({
  required void Function(bool) onHover,
  required BackupDropCallback onDrop,
}) =>
    null;
