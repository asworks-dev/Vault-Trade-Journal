// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Receives `vaulttrade://pair?...` links opened from outside the app (for
/// example the phone camera scanning the desktop's sync QR code).
///
/// MainActivity.kt forwards the launch intent and every later onNewIntent
/// over the `vt/deep_link` channel. On other platforms this is a no-op.
class DeepLinkService {
  DeepLinkService._();

  static final DeepLinkService instance = DeepLinkService._();
  static const MethodChannel _channel = MethodChannel('vt/deep_link');

  bool _listening = false;
  void Function(String link)? _listener;

  /// Listens for links that arrive while the app is running.
  void listen(void Function(String link) onLink) {
    _listener = onLink;
    if (_listening || kIsWeb) return;
    _listening = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'link' && call.arguments is String) {
        final link = call.arguments as String;
        if (link.isNotEmpty) _listener?.call(link);
      }
      return null;
    });
  }

  /// The link that launched the app, if any (cold start).
  Future<String?> initialLink() async {
    if (kIsWeb) return null;
    try {
      final link = await _channel.invokeMethod<String>('getInitialLink');
      return link != null && link.isNotEmpty ? link : null;
    } catch (_) {
      return null;
    }
  }
}
