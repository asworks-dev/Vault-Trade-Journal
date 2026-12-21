// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/semantics.dart' show SemanticsBinding;
import 'package:flutter/widgets.dart' show WidgetsFlutterBinding;
import 'package:material_ui/material_ui.dart' show runApp;

import 'app.dart';
import 'data/vault_backend.dart';
import 'data/vault_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Browser previews need an explicit accessibility tree for automation and
  // screen readers. On mobile the platform always provides one.
  if (kIsWeb) {
    SemanticsBinding.instance.ensureSemantics();
  }
  // Read the saved vault before the first Flutter frame. The native dark
  // launch splash stays on screen until the saved theme is known, so the
  // first frame already uses the right theme (no white flash in dark mode).
  final controller = VaultController(createVaultBackend());
  await controller.init();
  runApp(VaultTradeApp(controller: controller));
}
