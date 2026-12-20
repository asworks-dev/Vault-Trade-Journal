// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Real system-bar insets reported by the Android window, in logical pixels.
///
/// Flutter's MediaQuery padding is the first source for the bottom menu bar,
/// but on Android 15/16 edge-to-edge devices (notably One UI 7/8 with the
/// three-button navigation bar) the system buttons can sit on top of the app
/// while the reported padding is too small. The window's own insets are the
/// ground truth, so the bottom bar takes the larger of the two.
class SystemInsets extends ChangeNotifier with WidgetsBindingObserver {
  SystemInsets._();

  static final SystemInsets instance = SystemInsets._();
  static const MethodChannel _channel = MethodChannel('vt/system_ui');

  double bottom = 0;
  double left = 0;
  double right = 0;
  bool _started = false;

  /// Starts listening for window changes. Safe to call more than once.
  void start() {
    if (_started || kIsWeb) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    refresh();
  }

  @override
  void didChangeMetrics() {
    refresh();
  }

  Future<void> refresh() async {
    if (kIsWeb) return;
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>('systemInsets');
      if (raw == null) return;
      double read(String key) {
        final value = raw[key];
        return value is num && value >= 0 ? value.toDouble() : 0;
      }

      final nextBottom = read('bottom');
      final nextLeft = read('left');
      final nextRight = read('right');
      if (nextBottom != bottom || nextLeft != left || nextRight != right) {
        bottom = nextBottom;
        left = nextLeft;
        right = nextRight;
        notifyListeners();
      }
    } catch (_) {
      // Channel not available (browser preview, tests): MediaQuery is used.
    }
  }
}
