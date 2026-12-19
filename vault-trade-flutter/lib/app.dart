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
import 'theme/tokens.dart';
import 'widgets/toast.dart';

class VaultTradeApp extends StatefulWidget {
  const VaultTradeApp({super.key, this.backend});

  /// Injectable backend for tests. Production uses the platform default.
  final VaultBackend? backend;

  @override
  State<VaultTradeApp> createState() => _VaultTradeAppState();
}

class _VaultTradeAppState extends State<VaultTradeApp> {
  late final VaultController _controller;
  late final ValueNotifier<int> _routeDepth;
  late final NavigatorObserver _routeObserver;

  @override
  void initState() {
    super.initState();
    _routeDepth = ValueNotifier<int>(0);
    _routeObserver = _RouteDepthObserver(_routeDepth);
    _controller = VaultController(widget.backend ?? createVaultBackend());
    _controller.init();
  }

  @override
  void dispose() {
    _controller.dispose();
    _routeDepth.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final palette = _controller.loading || _controller.bootError != null
            ? VaultPalette.light
            : VaultPalette.of(_controller.settings.isDark);
        return MaterialApp(
          title: kAppName,
          debugShowCheckedModeBanner: false,
          theme: buildVaultTheme(VaultPalette.light),
          darkTheme: buildVaultTheme(VaultPalette.dark),
          themeMode: _controller.settings.isDark ? ThemeMode.dark : ThemeMode.light,
          themeAnimationDuration: const Duration(milliseconds: 200),
          navigatorObservers: [_routeObserver],
          builder: (context, child) {
            final dark = Theme.of(context).brightness == Brightness.dark;
            return AnnotatedRegion<SystemUiOverlayStyle>(
              value: SystemUiOverlayStyle(
                statusBarColor: Colors.transparent,
                statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
                statusBarBrightness: dark ? Brightness.dark : Brightness.light,
                systemNavigationBarColor: palette.bg,
                systemNavigationBarIconBrightness: dark ? Brightness.light : Brightness.dark,
              ),
              child: Stack(
                children: [
                  Positioned.fill(child: child ?? const SizedBox.shrink()),
                  VaultToastHost(controller: _controller, routeDepth: _routeDepth),
                ],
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
