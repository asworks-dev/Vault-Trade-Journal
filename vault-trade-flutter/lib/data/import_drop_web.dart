// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'import_drop_base.dart';

/// Listens for a file dropped anywhere on the browser preview window. The
/// handlers call preventDefault so the browser does not navigate to the file.
BackupDropHandle? attachBackupDrop({
  required void Function(bool) onHover,
  required BackupDropCallback onDrop,
}) {
  var depth = 0;
  final listeners = <(String, JSFunction)>[];
  void add(String type, void Function(web.Event) handler) {
    final js = handler.toJS;
    web.window.addEventListener(type, js);
    listeners.add((type, js));
  }

  add('dragenter', (event) {
    event.preventDefault();
    depth++;
    if (depth == 1) onHover(true);
  });
  add('dragover', (event) {
    event.preventDefault();
    final dt = (event as web.DragEvent).dataTransfer;
    if (dt != null) dt.dropEffect = 'copy';
  });
  add('dragleave', (event) {
    depth = depth > 0 ? depth - 1 : 0;
    if (depth == 0) onHover(false);
  });
  add('drop', (event) {
    event.preventDefault();
    depth = 0;
    onHover(false);
    final files = (event as web.DragEvent).dataTransfer?.files;
    if (files == null || files.length == 0) return;
    final file = files.item(0);
    if (file == null) return;
    unawaited(() async {
      try {
        final buffer = await file.arrayBuffer().toDart;
        onDrop(file.name, buffer.toDart.asUint8List());
      } catch (_) {
        // Unreadable drops are ignored; the user can pick the file instead.
      }
    }());
  });

  return BackupDropHandle(() {
    for (final (type, js) in listeners) {
      web.window.removeEventListener(type, js);
    }
    listeners.clear();
  });
}
