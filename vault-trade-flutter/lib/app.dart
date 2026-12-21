// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:material_ui/material_ui.dart';

import 'app_info.dart';
import 'data/vault_backend.dart';
import 'data/vault_controller.dart';
import 'screens/splash_screen.dart';
import 'screens/shell.dart';
import 'screens/sync_screen.dart';
import 'services/deep_link_service.dart';
import 'services/notification_service.dart';
import 'theme/tokens.dart';
import 'widgets/toast.dart';

/// Widest the app frame grows on tablets, landscape phones and desktop.
const double kAppFrameMaxWidth = 600;

class VaultTradeApp extends StatefulWidget {
  const VaultTradeApp({super.key, this.backend, this.notifications, this.controller});

  /// Injectable controller that is already initialized (used by `main` so the
  /// first frame has the saved theme). Tests leave this null.
  final VaultController? controller;

  /// Injectable backend for tests. Production uses the platform default.
  final VaultBackend? backend;

  /// Injectable notification service for tests. Production uses the platform default.
  final NotificationService? notifications;

  @override
  State<VaultTradeApp> createState() => _VaultTradeAppState();
}

class _VaultTradeAppState extends State<VaultTradeApp> {
  late final VaultController _controller;
  late final ValueNotifier<int> _routeDepth;
  late final NavigatorObserver _routeObserver;
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  String? _pendingInvite;

  @override
  void initState() {
    super.initState();
    _routeDepth = ValueNotifier<int>(0);
    _routeObserver = _RouteDepthObserver(_routeDepth);
    _controller = widget.controller ??
        VaultController(
          widget.backend ?? createVaultBackend(),
          notifications: widget.notifications,
        );
    _controller.addListener(_onControllerChanged);
    if (widget.controller == null) _controller.init();
    // A sync invite opened from the phone camera (vaulttrade://pair?…) lands here.
    DeepLinkService.instance.listen(_openInvite);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final link = await DeepLinkService.instance.initialLink();
      if (link != null && mounted) _openInvite(link);
    });
  }

  void _onControllerChanged() {
    final pending = _pendingInvite;
    if (pending == null) return;
    if (_controller.loading || _controller.bootError != null || !_controller.syncReady) return;
    _pendingInvite = null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _openInvite(pending);
    });
  }

  void _openInvite(String link) {
    if (link.trim().isEmpty) return;
    if (_controller.loading || _controller.bootError != null || !_controller.syncReady) {
      _pendingInvite = link;
      return;
    }
    final navigator = _navigatorKey.currentState;
    if (navigator == null) {
      _pendingInvite = link;
      return;
    }
    navigator.push(MaterialPageRoute<void>(
      builder: (_) => SyncScreen(controller: _controller, initialInvite: link),
    ));
  }

  @override
  void dispose() {
    _controller.removeListener(_onControllerChanged);
    _controller.dispose();
    _routeDepth.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        // Until the saved settings are known, paint the same dark Obsidian
        // color as the native launch splash. Never show a light frame first.
        final preboot = _controller.loading || _controller.bootError != null;
        final palette = preboot ? VaultPalette.dark : VaultPalette.of(_controller.settings.isDark);
        return MaterialApp(
          title: kAppName,
          navigatorKey: _navigatorKey,
          debugShowCheckedModeBanner: false,
          theme: buildVaultTheme(VaultPalette.light),
          darkTheme: buildVaultTheme(VaultPalette.dark),
          themeMode: preboot || _controller.settings.isDark ? ThemeMode.dark : ThemeMode.light,
          themeAnimationDuration: const Duration(milliseconds: 200),
          navigatorObservers: [_routeObserver],
          builder: (context, child) {
            final dark = Theme.of(context).brightness == Brightness.dark;
            final vp = Theme.of(context).extension<VaultPalette>() ?? palette;
            final windowWidth = MediaQuery.sizeOf(context).width;
            final framed = windowWidth > kAppFrameMaxWidth;
            return AnnotatedRegion<SystemUiOverlayStyle>(
              value: SystemUiOverlayStyle(
                statusBarColor: Colors.transparent,
                statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
                statusBarBrightness: dark ? Brightness.dark : Brightness.light,
                systemNavigationBarColor: palette.bg,
                systemNavigationBarIconBrightness: dark ? Brightness.light : Brightness.dark,
              ),
              child: ColoredBox(
                color: vp.bg,
                child: Stack(
                  children: [
                    // Phones use the full window. Wider windows (tablets,
                    // landscape, desktop) keep a centered phone-width column so
                    // charts, calendars and type never stretch edge to edge.
                    Positioned.fill(
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: kAppFrameMaxWidth),
                          child: DecoratedBox(
                            position: DecorationPosition.foreground,
                            decoration: BoxDecoration(
                              border: framed ? Border.symmetric(vertical: BorderSide(color: vp.border)) : null,
                            ),
                            child: child ?? const SizedBox.shrink(),
                          ),
                        ),
                      ),
                    ),
                    VaultToastHost(controller: _controller, routeDepth: _routeDepth),
                  ],
                ),
              ),
            );
          },
          home: _RootGate(controller: _controller),
        );
      },
    );
  }
}

/// Tracks how many routes are stacked so the toast layer can clear bottom bars.
class _RouteDepthObserver extends NavigatorObserver {
  _RouteDepthObserver(this.depth);

  final ValueNotifier<int> depth;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    depth.value += 1;
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    depth.value = depth.value > 0 ? depth.value - 1 : 0;
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    depth.value = depth.value > 0 ? depth.value - 1 : 0;
  }
}

class _RootGate extends StatelessWidget {
  const _RootGate({required this.controller});

  final VaultController controller;

  @override
  Widget build(BuildContext context) {
    if (controller.loading) {
      return SplashScreen(controller: controller);
    }
    if (controller.bootError != null) {
      return SplashScreen(controller: controller, error: controller.bootError);
    }
    return ShellScreen(controller: controller);
  }
}
