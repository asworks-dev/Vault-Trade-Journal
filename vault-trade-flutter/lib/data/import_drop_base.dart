// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import 'dart:typed_data';

/// Handle that removes the browser drop listeners when the Backup page closes.
class BackupDropHandle {
  BackupDropHandle(this._dispose);
  final void Function() _dispose;
  void dispose() => _dispose();
}

typedef BackupDropCallback = void Function(String filename, Uint8List bytes);
