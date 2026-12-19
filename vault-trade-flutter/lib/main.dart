// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/semantics.dart' show SemanticsBinding;
import 'package:flutter/widgets.dart' show WidgetsFlutterBinding;
import 'package:material_ui/material_ui.dart' show runApp;

import 'app.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Browser previews need an explicit accessibility tree for automation and
  // screen readers. On mobile the platform always provides one.
  if (kIsWeb) {
    SemanticsBinding.instance.ensureSemantics();
  }
  runApp(const VaultTradeApp());
}
