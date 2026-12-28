import 'package:flutter/widgets.dart';

import 'catalog.dart';

class ShortVideoPlayerSurface extends StatelessWidget {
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
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xff111827),
      child: Center(
        child: ProductImage(src: coverUrl, fit: BoxFit.contain),
      ),
    );
  }
}
