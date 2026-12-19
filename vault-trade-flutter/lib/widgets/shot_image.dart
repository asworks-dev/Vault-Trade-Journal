// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../data/vault_controller.dart';
import '../theme/tokens.dart';

/// Loads a stored screenshot from the vault backend with caching.
class ShotBytesLoader {
  ShotBytesLoader(this.controller);
  final VaultController controller;
  final Map<String, Future<Uint8List?>> _cache = {};

  Future<Uint8List?> load(String url) {
    if (url.isEmpty) return Future.value(null);
    return _cache.putIfAbsent(url, () => controller.readScreenshot(url));
  }
}

/// Screenshot thumbnail with a calm placeholder when the image is missing.
class VaultImage extends StatefulWidget {
  const VaultImage({
    super.key,
    required this.controller,
    required this.url,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.radius = 16,
    this.onTap,
  });

  final VaultController controller;
  final String url;
  final double? width;
  final double? height;
  final BoxFit fit;
  final double radius;
  final VoidCallback? onTap;

  @override
  State<VaultImage> createState() => _VaultImageState();
}

class _VaultImageState extends State<VaultImage> {
  late Future<Uint8List?> _future;

  @override
  void initState() {
    super.initState();
    _future = widget.controller.readScreenshot(widget.url);
  }

  @override
  void didUpdateWidget(covariant VaultImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _future = widget.controller.readScreenshot(widget.url);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final placeholder = Container(
      width: widget.width,
      height: widget.height,
      decoration: BoxDecoration(
        color: p.surfaceAlt.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(widget.radius),
        border: Border.all(color: p.border),
      ),
      alignment: Alignment.center,
      child: Icon(Icons.image_outlined, color: p.faint, size: 22),
    );
    final image = FutureBuilder<Uint8List?>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return Container(
            width: widget.width,
            height: widget.height,
            decoration: BoxDecoration(color: p.surfaceAlt.withValues(alpha: 0.5), borderRadius: BorderRadius.circular(widget.radius)),
          );
        }
        final bytes = snap.data;
        if (bytes == null || bytes.isEmpty) return placeholder;
        return ClipRRect(
          borderRadius: BorderRadius.circular(widget.radius),
          child: Image.memory(
            bytes,
            width: widget.width,
            height: widget.height,
            fit: widget.fit,
            gaplessPlayback: true,
            errorBuilder: (_, _, _) => placeholder,
          ),
        );
      },
    );
    if (widget.onTap == null) return image;
    return GestureDetector(behavior: HitTestBehavior.opaque, onTap: widget.onTap, child: image);
  }
}

/// Full-screen viewer with pinch zoom and swipe between screenshots.
Future<void> openShotViewer(BuildContext context, VaultController controller, List<String> urls, int initialIndex) {
  return Navigator.of(context).push(
    PageRouteBuilder<void>(
      opaque: false,
      barrierColor: Colors.black,
      transitionDuration: const Duration(milliseconds: 220),
      reverseTransitionDuration: const Duration(milliseconds: 180),
      pageBuilder: (_, animation, _) => FadeTransition(
        opacity: animation,
        child: ShotViewer(controller: controller, urls: urls, initialIndex: initialIndex),
      ),
    ),
  );
}

class ShotViewer extends StatefulWidget {
  const ShotViewer({super.key, required this.controller, required this.urls, required this.initialIndex});
  final VaultController controller;
  final List<String> urls;
  final int initialIndex;

  @override
  State<ShotViewer> createState() => _ShotViewerState();
}

class _ShotViewerState extends State<ShotViewer> {
  late final PageController _pages;
  late int _index;

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex.clamp(0, widget.urls.isEmpty ? 0 : widget.urls.length - 1);
    _pages = PageController(initialPage: _index);
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            PageView.builder(
              controller: _pages,
              itemCount: widget.urls.length,
              onPageChanged: (value) => setState(() => _index = value),
              itemBuilder: (context, index) => InteractiveViewer(
                minScale: 1,
                maxScale: 4,
                child: Center(
                  child: FutureBuilder<Uint8List?>(
                    future: widget.controller.readScreenshot(widget.urls[index]),
                    builder: (context, snap) {
                      final bytes = snap.data;
                      if (snap.connectionState != ConnectionState.done) {
                        return const CircularProgressIndicator(color: Colors.white70, strokeWidth: 2);
                      }
                      if (bytes == null) {
                        return const Text('This screenshot is missing.', style: TextStyle(color: Colors.white70, fontFamily: 'Manrope'));
                      }
                      return Image.memory(bytes, fit: BoxFit.contain);
                    },
                  ),
                ),
              ),
            ),
            Positioned(
              top: 10,
              left: 12,
              right: 12,
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(99)),
                    child: Text(
                      '${_index + 1} / ${widget.urls.length}',
                      style: context.mono(size: 12, color: Colors.white),
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: 'Close screenshot',
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(Icons.close_rounded, color: Colors.white),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
