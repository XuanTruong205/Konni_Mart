import 'dart:async';
import 'dart:js_interop';
import 'dart:ui_web' as ui_web;

import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

import 'catalog.dart';

class ShortVideoPlayerSurface extends StatefulWidget {
  const ShortVideoPlayerSurface({
    super.key,
    required this.videoUrl,
    required this.coverUrl,
    required this.paused,
    required this.muted,
    this.onProgress,
  });

  final String videoUrl;
  final String coverUrl;
  final bool paused;
  final bool muted;
  final ValueChanged<double>? onProgress;

  @override
  State<ShortVideoPlayerSurface> createState() =>
      _ShortVideoPlayerSurfaceState();
}

class _ShortVideoPlayerSurfaceState extends State<ShortVideoPlayerSurface> {
  static int _viewCounter = 0;

  late final String _viewType;
  late final web.HTMLVideoElement _video;
  StreamSubscription<web.Event>? _timeSub;
  StreamSubscription<web.Event>? _errorSub;
  StreamSubscription<web.Event>? _loadedSub;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _viewCounter += 1;
    _viewType = 'konni-short-video-$_viewCounter';

    final video = web.document.createElement('video') as web.HTMLVideoElement;
    video.src = widget.videoUrl;
    video.loop = true;
    video.muted = widget.muted;
    video.autoplay = !widget.paused;
    video.playsInline = true;
    video.preload = 'auto';
    video.setAttribute('playsinline', 'true');
    video.setAttribute('webkit-playsinline', 'true');
    video.style
      ..width = '100%'
      ..height = '100%'
      ..objectFit = 'cover'
      ..pointerEvents = 'none'
      ..backgroundColor = 'transparent';
    _video = video;

    ui_web.platformViewRegistry.registerViewFactory(
      _viewType,
      (int viewId) => _video,
    );

    _timeSub = _video.onTimeUpdate.listen((_) {
      final duration = _video.duration;
      if (duration.isFinite && duration > 0) {
        final pct = (_video.currentTime / duration).clamp(0.0, 1.0);
        widget.onProgress?.call(pct);
      }
    });

    _loadedSub = _video.onLoadedData.listen((_) {
      if (!widget.paused) {
        _syncPlayback();
      }
    });

    _errorSub = _video.onError.listen((_) {
      if (mounted && !_failed) {
        setState(() => _failed = true);
      }
    });

    if (!widget.paused) {
      _syncPlayback();
    }
  }

  void _syncPlayback() {
    _video.muted = widget.muted;
    if (widget.paused) {
      _video.pause();
    } else {
      _video.play().toDart.catchError((_) => null);
    }
  }

  @override
  void didUpdateWidget(covariant ShortVideoPlayerSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.videoUrl != widget.videoUrl) {
      _failed = false;
      _video.src = widget.videoUrl;
      _video.load();
    }
    if (oldWidget.muted != widget.muted) {
      _video.muted = widget.muted;
    }
    if (oldWidget.paused != widget.paused ||
        oldWidget.videoUrl != widget.videoUrl) {
      _syncPlayback();
    }
  }

  @override
  void dispose() {
    _timeSub?.cancel();
    _errorSub?.cancel();
    _loadedSub?.cancel();
    _video.pause();
    _video.removeAttribute('src');
    _video.load();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xff111827),
      child: Stack(
        fit: StackFit.expand,
        children: [
          ProductImage(
            src: widget.coverUrl,
            fit: _failed ? BoxFit.contain : BoxFit.cover,
          ),
          if (!_failed) HtmlElementView(viewType: _viewType),
        ],
      ),
    );
  }
}
