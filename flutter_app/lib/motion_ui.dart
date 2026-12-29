// ignore_for_file: deprecated_member_use
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import 'purchase_ui.dart';
export 'konni_theme.dart' show KonniMotion;

/// Duolingo-style 3D tactile button wrapping [FilledButton] so accessibility
/// semantics and widget-tree contracts remain intact while adding depth + press bounce.
class DuoPressButton extends StatefulWidget {
  const DuoPressButton({
    super.key,
    this.buttonKey,
    required this.onPressed,
    required this.child,
    this.backgroundColor = brand,
    this.shadowColor = brandDeep,
    this.foregroundColor = Colors.white,
    this.disabledBackgroundColor = const Color(0xffe5e7eb),
    this.disabledForegroundColor = const Color(0xff6b7280),
    this.height = 46,
    this.minWidth = 0,
    this.depth = 4,
    this.borderRadius = 12,
    this.padding = const EdgeInsets.symmetric(horizontal: 18),
  });

  final Key? buttonKey;
  final VoidCallback? onPressed;
  final Widget child;
  final Color backgroundColor;
  final Color shadowColor;
  final Color foregroundColor;
  final Color disabledBackgroundColor;
  final Color disabledForegroundColor;
  final double height;
  final double minWidth;
  final double depth;
  final double borderRadius;
  final EdgeInsetsGeometry padding;

  @override
  State<DuoPressButton> createState() => _DuoPressButtonState();
}

class _DuoPressButtonState extends State<DuoPressButton> {
  bool _pressed = false;

  void _setPressed(bool next) {
    if (_pressed == next) return;
    setState(() => _pressed = next);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    final reduce = MediaQuery.disableAnimationsOf(context);
    final dy = enabled && _pressed && !reduce ? widget.depth - 0.5 : 0.0;
    final lipColor =
        enabled ? widget.shadowColor : const Color(0xffd1d5db);

    return Listener(
      onPointerDown: enabled ? (_) => _setPressed(true) : null,
      onPointerUp: (_) => _setPressed(false),
      onPointerCancel: (_) => _setPressed(false),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: lipColor,
          borderRadius: BorderRadius.circular(widget.borderRadius),
        ),
        child: Padding(
          padding: EdgeInsets.only(bottom: enabled ? widget.depth : 1.5),
          child: RepaintBoundary(
            child: AnimatedContainer(
              duration: reduce ? Duration.zero : const Duration(milliseconds: 120),
              curve: _pressed ? Curves.easeOutCubic : KonniMotion.spring,
              transform: Matrix4.translationValues(0, dy, 0),
            child: FilledButton(
              key: widget.buttonKey,
              onPressed: widget.onPressed,
              style: FilledButton.styleFrom(
                elevation: 0,
                backgroundColor: widget.backgroundColor,
                foregroundColor: widget.foregroundColor,
                disabledBackgroundColor: widget.disabledBackgroundColor,
                disabledForegroundColor: widget.disabledForegroundColor,
                minimumSize: Size(widget.minWidth, widget.height),
                padding: widget.padding,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(widget.borderRadius),
                ),
              ),
              child: widget.child,
            ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Finite 60fps confetti burst painter triggered on celebrations (check-in, order placed, voucher redeem).
class DuoConfettiBurst extends StatefulWidget {
  const DuoConfettiBurst({
    super.key,
    required this.child,
    this.trigger = 0,
    this.autoPlay = false,
  });

  final Widget child;
  final int trigger;
  final bool autoPlay;

  @override
  State<DuoConfettiBurst> createState() => _DuoConfettiBurstState();
}

class _DuoConfettiBurstState extends State<DuoConfettiBurst>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  bool _scheduledAuto = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: KonniMotion.celebration,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      if (_ctrl.isAnimating || _ctrl.value != 0) {
        _ctrl.stop();
        _ctrl.value = 0;
      }
      return;
    }
    if (widget.autoPlay && !_scheduledAuto) {
      _scheduledAuto = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _play();
      });
    }
  }

  @override
  void didUpdateWidget(covariant DuoConfettiBurst oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.trigger > 0 && widget.trigger != oldWidget.trigger) {
      _play();
    }
  }

  void _play() {
    if (!mounted || MediaQuery.disableAnimationsOf(context)) return;
    _ctrl.forward(from: 0);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        widget.child,
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedBuilder(
              animation: _ctrl,
              builder: (_, __) {
                if (_ctrl.status == AnimationStatus.dismissed ||
                    _ctrl.value == 0 ||
                    _ctrl.value >= 1) {
                  return const SizedBox.shrink();
                }
                return CustomPaint(
                  painter: _ConfettiPainter(progress: _ctrl.value),
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _ConfettiPainter extends CustomPainter {
  const _ConfettiPainter({required this.progress});
  final double progress;

  static const _palette = [
    brand,
    Color(0xfff59e0b),
    Color(0xff15803d),
    Color(0xfffb7185),
    Color(0xff0ea5e9),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final origin = Offset(size.width * 0.5, size.height * 0.42);
    final opacity = (1.0 - math.pow(progress, 2.2)).clamp(0.0, 1.0).toDouble();
    final paint = Paint()..style = PaintingStyle.fill;

    const count = 22;
    for (var i = 0; i < count; i++) {
      final frac = i / count;
      final angle = -math.pi * 0.92 + frac * math.pi * 0.84;
      final speed = 95.0 + (i % 5) * 28.0;
      final vx = math.cos(angle) * speed;
      final vy = math.sin(angle) * speed - 40.0;
      final t = progress;
      final x = origin.dx + vx * t;
      final y = origin.dy + vy * t + 165.0 * t * t;
      final spin = t * (i.isEven ? 6.0 : -5.0);
      paint.color = _palette[i % _palette.length].withValues(alpha: opacity);

      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(spin);
      if (i % 3 == 0) {
        canvas.drawCircle(Offset.zero, 3.6, paint);
      } else {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(-4, -2.5, 8, 5),
            const Radius.circular(1.5),
          ),
          paint,
        );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _ConfettiPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

/// Finite, GPU-friendly Japanese sakura petal burst (~1.2s, single
/// [AnimationController], zero infinite loops, zero `Opacity` saveLayers).
///
/// Use [subtle] for delicate ambient welcomes (e.g. Wine welcome overlay) and
/// the default radial fan for celebration moments (e.g. Order placed).
class KonniSakuraBurst extends StatefulWidget {
  const KonniSakuraBurst({
    super.key,
    required this.child,
    this.trigger = 0,
    this.autoPlay = false,
    this.subtle = false,
    this.duration = const Duration(milliseconds: 2600),
  });

  final Widget child;
  final int trigger;
  final bool autoPlay;
  final bool subtle;
  final Duration duration;

  @override
  State<KonniSakuraBurst> createState() => _KonniSakuraBurstState();
}

class _KonniSakuraBurstState extends State<KonniSakuraBurst>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  bool _scheduledAuto = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: widget.duration,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      if (_ctrl.isAnimating || _ctrl.value != 0) {
        _ctrl.stop();
        _ctrl.value = 0;
      }
      return;
    }
    if (widget.autoPlay && !_scheduledAuto) {
      _scheduledAuto = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _play();
      });
    }
  }

  @override
  void didUpdateWidget(covariant KonniSakuraBurst oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.duration != widget.duration) {
      _ctrl.duration = widget.duration;
    }
    if (widget.trigger > 0 && widget.trigger != oldWidget.trigger) {
      _play();
    }
  }

  void _play() {
    if (!mounted || MediaQuery.disableAnimationsOf(context)) return;
    _ctrl.forward(from: 0);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        widget.child,
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: AnimatedBuilder(
                animation: _ctrl,
                builder: (_, __) {
                  if (MediaQuery.disableAnimationsOf(context) ||
                      _ctrl.status == AnimationStatus.dismissed ||
                      _ctrl.value == 0 ||
                      _ctrl.value >= 1) {
                    return const SizedBox.shrink();
                  }
                  return CustomPaint(
                    painter: _SakuraPetalPainter(
                      progress: _ctrl.value,
                      subtle: widget.subtle,
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SakuraPetalSpec {
  const _SakuraPetalSpec({
    required this.angleFrac,
    required this.speed,
    required this.size,
    required this.driftAmp,
    required this.driftFreq,
    required this.rotBase,
    required this.rotSpeed,
    required this.tumbleFreq,
    required this.phase,
    required this.delay,
    required this.colorIndex,
  });

  final double angleFrac;
  final double speed;
  final double size;
  final double driftAmp;
  final double driftFreq;
  final double rotBase;
  final double rotSpeed;
  final double tumbleFreq;
  final double phase;
  final double delay;
  final int colorIndex;
}

class _SakuraPetalPainter extends CustomPainter {
  const _SakuraPetalPainter({
    required this.progress,
    required this.subtle,
  });

  final double progress;
  final bool subtle;

  // Restrained Japanese sakura palette harmonized with Konni Crimson/Wine.
  static const _palette = [
    Color(0xffffd6e0),
    Color(0xfffff0f3),
    Color(0xfff9a8bc),
    Color(0xffffe4ea),
    Color(0xfff47291),
  ];

  // Classic notched cherry blossom petal centered at origin (unit scale ~10px).
  static final Path _petalPath = Path()
    ..moveTo(0, 6.2)
    ..cubicTo(-5.8, 3.8, -6.2, -3.4, -1.9, -6.0)
    ..lineTo(0, -3.5)
    ..lineTo(1.9, -6.0)
    ..cubicTo(6.2, -3.4, 5.8, 3.8, 0, 6.2)
    ..close();

  static const _specs = <_SakuraPetalSpec>[
    _SakuraPetalSpec(angleFrac: 0.03, speed: 122, size: 1.00, driftAmp: 18, driftFreq: 4.2, rotBase: 0.4, rotSpeed: 4.5, tumbleFreq: 5.0, phase: 0.2, delay: 0.00, colorIndex: 0),
    _SakuraPetalSpec(angleFrac: 0.11, speed: 96, size: 0.78, driftAmp: 14, driftFreq: 3.8, rotBase: 1.1, rotSpeed: -3.6, tumbleFreq: 4.4, phase: 1.4, delay: 0.04, colorIndex: 1),
    _SakuraPetalSpec(angleFrac: 0.18, speed: 146, size: 1.14, driftAmp: 22, driftFreq: 3.4, rotBase: -0.7, rotSpeed: 5.2, tumbleFreq: 3.9, phase: 2.1, delay: 0.02, colorIndex: 2),
    _SakuraPetalSpec(angleFrac: 0.26, speed: 112, size: 0.86, driftAmp: 16, driftFreq: 4.6, rotBase: 2.0, rotSpeed: -4.1, tumbleFreq: 5.3, phase: 0.9, delay: 0.08, colorIndex: 3),
    _SakuraPetalSpec(angleFrac: 0.34, speed: 138, size: 0.96, driftAmp: 20, driftFreq: 3.9, rotBase: -1.4, rotSpeed: 3.8, tumbleFreq: 4.6, phase: 3.0, delay: 0.01, colorIndex: 4),
    _SakuraPetalSpec(angleFrac: 0.42, speed: 104, size: 0.74, driftAmp: 15, driftFreq: 4.8, rotBase: 0.8, rotSpeed: -5.0, tumbleFreq: 4.0, phase: 4.2, delay: 0.06, colorIndex: 1),
    _SakuraPetalSpec(angleFrac: 0.49, speed: 154, size: 1.08, driftAmp: 19, driftFreq: 3.6, rotBase: -0.2, rotSpeed: 4.3, tumbleFreq: 5.1, phase: 1.8, delay: 0.00, colorIndex: 0),
    _SakuraPetalSpec(angleFrac: 0.56, speed: 118, size: 0.90, driftAmp: 21, driftFreq: 4.1, rotBase: 1.6, rotSpeed: -3.9, tumbleFreq: 3.7, phase: 5.1, delay: 0.05, colorIndex: 2),
    _SakuraPetalSpec(angleFrac: 0.63, speed: 142, size: 1.04, driftAmp: 17, driftFreq: 4.4, rotBase: -2.1, rotSpeed: 4.9, tumbleFreq: 4.8, phase: 2.7, delay: 0.03, colorIndex: 3),
    _SakuraPetalSpec(angleFrac: 0.70, speed: 94, size: 0.80, driftAmp: 13, driftFreq: 3.5, rotBase: 0.5, rotSpeed: -4.4, tumbleFreq: 5.4, phase: 0.5, delay: 0.09, colorIndex: 1),
    _SakuraPetalSpec(angleFrac: 0.78, speed: 132, size: 1.12, driftAmp: 24, driftFreq: 4.0, rotBase: -1.0, rotSpeed: 3.5, tumbleFreq: 4.2, phase: 3.6, delay: 0.02, colorIndex: 4),
    _SakuraPetalSpec(angleFrac: 0.85, speed: 108, size: 0.88, driftAmp: 16, driftFreq: 4.7, rotBase: 1.9, rotSpeed: -4.8, tumbleFreq: 3.8, phase: 4.9, delay: 0.07, colorIndex: 0),
    _SakuraPetalSpec(angleFrac: 0.92, speed: 148, size: 0.98, driftAmp: 20, driftFreq: 3.7, rotBase: -0.5, rotSpeed: 4.1, tumbleFreq: 5.2, phase: 1.1, delay: 0.01, colorIndex: 2),
    _SakuraPetalSpec(angleFrac: 0.97, speed: 100, size: 0.76, driftAmp: 15, driftFreq: 4.3, rotBase: 2.4, rotSpeed: -3.4, tumbleFreq: 4.5, phase: 2.4, delay: 0.05, colorIndex: 3),
    _SakuraPetalSpec(angleFrac: 0.14, speed: 134, size: 0.84, driftAmp: 22, driftFreq: 4.9, rotBase: -1.7, rotSpeed: 5.1, tumbleFreq: 4.1, phase: 5.7, delay: 0.10, colorIndex: 1),
    _SakuraPetalSpec(angleFrac: 0.29, speed: 158, size: 0.92, driftAmp: 18, driftFreq: 3.3, rotBase: 0.2, rotSpeed: -4.6, tumbleFreq: 4.9, phase: 3.3, delay: 0.04, colorIndex: 0),
    _SakuraPetalSpec(angleFrac: 0.46, speed: 120, size: 1.10, driftAmp: 23, driftFreq: 4.5, rotBase: -0.9, rotSpeed: 3.7, tumbleFreq: 3.6, phase: 0.7, delay: 0.06, colorIndex: 2),
    _SakuraPetalSpec(angleFrac: 0.61, speed: 144, size: 0.78, driftAmp: 14, driftFreq: 3.9, rotBase: 1.3, rotSpeed: -4.2, tumbleFreq: 5.0, phase: 4.0, delay: 0.02, colorIndex: 3),
    _SakuraPetalSpec(angleFrac: 0.74, speed: 106, size: 1.02, driftAmp: 19, driftFreq: 4.2, rotBase: -2.4, rotSpeed: 4.7, tumbleFreq: 4.3, phase: 2.9, delay: 0.08, colorIndex: 4),
    _SakuraPetalSpec(angleFrac: 0.88, speed: 128, size: 0.86, driftAmp: 17, driftFreq: 3.6, rotBase: 0.9, rotSpeed: -3.5, tumbleFreq: 4.7, phase: 1.5, delay: 0.03, colorIndex: 1),
    _SakuraPetalSpec(angleFrac: 0.07, speed: 152, size: 0.94, driftAmp: 21, driftFreq: 4.0, rotBase: -1.2, rotSpeed: 4.0, tumbleFreq: 5.5, phase: 3.8, delay: 0.07, colorIndex: 0),
    _SakuraPetalSpec(angleFrac: 0.39, speed: 92, size: 0.72, driftAmp: 15, driftFreq: 4.6, rotBase: 1.7, rotSpeed: -5.2, tumbleFreq: 3.9, phase: 5.3, delay: 0.11, colorIndex: 2),
    _SakuraPetalSpec(angleFrac: 0.67, speed: 130, size: 1.06, driftAmp: 20, driftFreq: 3.5, rotBase: -0.4, rotSpeed: 3.9, tumbleFreq: 4.4, phase: 0.3, delay: 0.05, colorIndex: 3),
    _SakuraPetalSpec(angleFrac: 0.82, speed: 116, size: 0.82, driftAmp: 16, driftFreq: 4.4, rotBase: 2.1, rotSpeed: -4.3, tumbleFreq: 4.8, phase: 2.2, delay: 0.09, colorIndex: 1),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final paint = Paint()..style = PaintingStyle.fill;
    final count = subtle ? 16 : _specs.length;

    if (subtle) {
      // Delicate diagonal drift across the canvas (e.g. Welcome hero & receipt details).
      final baseAlpha = 0.76;
      for (var i = 0; i < count; i++) {
        final s = _specs[i];
        final local = ((progress - s.delay * 0.7) / (1.0 - s.delay * 0.7))
            .clamp(0.0, 1.0);
        if (local <= 0 || local >= 1) continue;
        final fadeIn = (local / 0.14).clamp(0.0, 1.0);
        final fadeOut = local > 0.56
            ? (1.0 - ((local - 0.56) / 0.44)).clamp(0.0, 1.0)
            : 1.0;
        final alpha = baseAlpha * fadeIn * fadeOut * fadeOut;
        if (alpha <= 0.01) continue;

        final startX = size.width * (0.06 + s.angleFrac * 0.88);
        final startY = size.height * (0.08 + (i % 4) * 0.12);
        final x = startX +
            math.sin(local * s.driftFreq + s.phase) * (s.driftAmp * 1.15) +
            (i.isEven ? 18.0 : -14.0) * local;
        final y = startY + (size.height * 0.36 + (i % 3) * 26.0) * local;
        final scaleX = (0.34 + 0.66 * math.cos(local * s.tumbleFreq + s.phase).abs());
        final petalScale = s.size * 0.92;

        paint.color = _palette[s.colorIndex].withValues(alpha: alpha);
        canvas.save();
        canvas.translate(x, y);
        canvas.rotate(s.rotBase + local * s.rotSpeed * 0.72);
        canvas.scale(petalScale * scaleX, petalScale);
        canvas.drawPath(_petalPath, paint);
        canvas.restore();
      }
      return;
    }

    // Celebratory gentle fan burst from the checkmark zone with fluttering descent.
    final origin = Offset(size.width * 0.5, size.height * 0.30);
    final reachScale = (size.width / 320.0).clamp(0.85, 1.30);

    for (var i = 0; i < count; i++) {
      final s = _specs[i];
      final local =
          ((progress - s.delay) / (1.0 - s.delay)).clamp(0.0, 1.0);
      if (local <= 0 || local >= 1) continue;

      final fadeIn = (local / 0.10).clamp(0.0, 1.0);
      final fadeOut = local > 0.52
          ? (1.0 - ((local - 0.52) / 0.48)).clamp(0.0, 1.0)
          : 1.0;
      final alpha = 0.94 * fadeIn * fadeOut * (1.0 - (1.0 - fadeOut) * 0.25);
      if (alpha <= 0.01) continue;

      final angle = -math.pi * 0.95 + s.angleFrac * math.pi * 0.90;
      final burstEase = 1.0 - math.pow(1.0 - local, 2.35).toDouble();
      final speed = s.speed * reachScale;
      final sway = math.sin(local * s.driftFreq + s.phase) * s.driftAmp * local;
      final x = origin.dx + math.cos(angle) * speed * burstEase + sway;
      final y = origin.dy +
          math.sin(angle) * speed * 0.88 * burstEase +
          148.0 * local * local;
      final tumble = 0.30 + 0.70 * math.cos(local * s.tumbleFreq + s.phase).abs();
      final petalScale = s.size * (0.90 + 0.16 * (1.0 - local));

      paint.color = _palette[s.colorIndex].withValues(alpha: alpha);
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(s.rotBase + local * s.rotSpeed);
      canvas.scale(petalScale * tumble, petalScale);
      canvas.drawPath(_petalPath, paint);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _SakuraPetalPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.subtle != subtle;
}

/// Floating XP/points pill ("+5 điểm") that pops and rises cleanly on reward.
class DuoFloatingReward extends StatefulWidget {
  const DuoFloatingReward({
    super.key,
    required this.trigger,
    required this.label,
  });

  final int trigger;
  final String label;

  @override
  State<DuoFloatingReward> createState() => _DuoFloatingRewardState();
}

class _DuoFloatingRewardState extends State<DuoFloatingReward>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 780),
    );
    _opacity = Tween<double>(begin: 1.0, end: 0.0).animate(
      CurvedAnimation(
        parent: _ctrl,
        curve: const Interval(0.62, 1.0, curve: Curves.easeOut),
      ),
    );
  }

  @override
  void didUpdateWidget(covariant DuoFloatingReward oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.trigger > 0 &&
        widget.trigger != oldWidget.trigger &&
        widget.label.trim().isNotEmpty &&
        !MediaQuery.disableAnimationsOf(context)) {
      _ctrl.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.label.trim().isEmpty) return const SizedBox.shrink();
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (_, child) {
          if (_ctrl.status == AnimationStatus.dismissed ||
              _ctrl.value == 0 ||
              _ctrl.value >= 1) {
            return const SizedBox.shrink();
          }
          final t = _ctrl.value;
          final scale = t < 0.28
              ? KonniMotion.spring.transform((t / 0.28).clamp(0.0, 1.0))
              : 1.0;
          final dy = -34.0 * KonniMotion.curve.transform(t);
          return FadeTransition(
            opacity: _opacity,
            child: Transform.translate(
              offset: Offset(0, dy),
              child: Transform.scale(scale: scale, child: child),
            ),
          );
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          decoration: BoxDecoration(
            color: const Color(0xfff59e0b),
            borderRadius: BorderRadius.circular(999),
            boxShadow: const [
              BoxShadow(
                color: Color(0x33b45309),
                blurRadius: 8,
                offset: Offset(0, 3),
              ),
            ],
          ),
          child: Text(
            widget.label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.2,
            ),
          ),
        ),
      ),
    );
  }
}

/// Duolingo-style XP/Tier progress bar with smooth animated fill and top gloss sheen.
class DuoXpProgressBar extends StatelessWidget {
  const DuoXpProgressBar({
    super.key,
    required this.value,
    this.height = 9,
    this.fillColor = brand,
    this.trackColor = const Color(0xffe5e7eb),
  });

  final double value;
  final double height;
  final Color fillColor;
  final Color trackColor;

  @override
  Widget build(BuildContext context) {
    final target = value.clamp(0.0, 1.0);
    final reduce = MediaQuery.disableAnimationsOf(context);
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: target),
      duration: reduce ? Duration.zero : const Duration(milliseconds: 460),
      curve: Curves.easeOutCubic,
      builder: (_, v, __) {
        return ClipRRect(
          borderRadius: BorderRadius.circular(height),
          child: Container(
            height: height,
            width: double.infinity,
            color: trackColor,
            alignment: Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor: v,
              child: Container(
                height: height,
                decoration: BoxDecoration(
                  color: fillColor,
                  borderRadius: BorderRadius.circular(height),
                ),
                child: Align(
                  alignment: Alignment.topCenter,
                  child: Container(
                    height: height * 0.34,
                    margin: const EdgeInsets.fromLTRB(3, 1.5, 3, 0),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.32),
                      borderRadius: BorderRadius.circular(height),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Bouncy heart favorite button with subtle radial sparkle dots on activation.
class DuoHeartPop extends StatefulWidget {
  const DuoHeartPop({
    super.key,
    required this.isFavorite,
    required this.onTap,
    this.size = 18,
    this.inactiveColor = const Color(0xff6b7280),
    this.tooltip,
  });

  final bool isFavorite;
  final VoidCallback onTap;
  final double size;
  final Color inactiveColor;
  final String? tooltip;

  @override
  State<DuoHeartPop> createState() => _DuoHeartPopState();
}

class _DuoHeartPopState extends State<DuoHeartPop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 340),
    );
  }

  @override
  void didUpdateWidget(covariant DuoHeartPop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isFavorite &&
        !oldWidget.isFavorite &&
        !MediaQuery.disableAnimationsOf(context)) {
      _ctrl.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IconButton(
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
      tooltip: widget.tooltip,
      onPressed: widget.onTap,
      icon: AnimatedBuilder(
        animation: _ctrl,
        builder: (_, child) {
          final t = _ctrl.value;
          final scale = t == 0 || t >= 1
              ? 1.0
              : (t < 0.45
                  ? 1.0 + 0.32 * KonniMotion.curve.transform(t / 0.45)
                  : 1.32 - 0.32 * KonniMotion.spring.transform((t - 0.45) / 0.55));
          return RepaintBoundary(
            child: CustomPaint(
              painter: t > 0 && t < 1 ? _SparklePainter(progress: t) : null,
              child: Transform.scale(scale: scale, child: child),
            ),
          );
        },
        child: Icon(
          widget.isFavorite
              ? Icons.favorite_rounded
              : Icons.favorite_border_rounded,
          size: widget.size,
          color: widget.isFavorite ? saleAccent : widget.inactiveColor,
        ),
      ),
    );
  }
}

class _SparklePainter extends CustomPainter {
  const _SparklePainter({required this.progress});
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final alpha = (1.0 - progress).clamp(0.0, 1.0);
    final paint = Paint()..color = saleAccent.withValues(alpha: alpha);
    final radius = 8.0 + progress * 10.0;
    for (var i = 0; i < 6; i++) {
      final a = (i / 6) * math.pi * 2;
      final pt = Offset(
        center.dx + math.cos(a) * radius,
        center.dy + math.sin(a) * radius,
      );
      canvas.drawCircle(pt, 2.0 * (1.0 - progress * 0.5), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _SparklePainter oldDelegate) =>
      oldDelegate.progress != progress;
}

/// Snappy scale bounce whenever an integer count increases (e.g. cart badge).
class DuoBadgeBounce extends StatefulWidget {
  const DuoBadgeBounce({
    super.key,
    required this.count,
    required this.child,
  });

  final int count;
  final Widget child;

  @override
  State<DuoBadgeBounce> createState() => _DuoBadgeBounceState();
}

class _DuoBadgeBounceState extends State<DuoBadgeBounce>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    );
  }

  @override
  void didUpdateWidget(covariant DuoBadgeBounce oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.count > oldWidget.count &&
        !MediaQuery.disableAnimationsOf(context)) {
      _ctrl.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, child) {
        final t = _ctrl.value;
        final scale = t == 0 || t >= 1
            ? 1.0
            : 1.0 + math.sin(t * math.pi) * 0.28;
        return Transform.scale(scale: scale, child: child);
      },
      child: widget.child,
    );
  }
}

/// Animated numeric/price label with directional odometer vertical roll
/// (rolls upward when value increases, rolls downward when value decreases).
class DuoPriceCounter extends StatefulWidget {
  const DuoPriceCounter({
    super.key,
    required this.text,
    this.style,
    this.numericValue,
    this.textAlign,
  });

  final String text;
  final TextStyle? style;
  final int? numericValue;
  final TextAlign? textAlign;

  @override
  State<DuoPriceCounter> createState() => _DuoPriceCounterState();
}

class _DuoPriceCounterState extends State<DuoPriceCounter> {
  int _direction = 1;

  @override
  void didUpdateWidget(covariant DuoPriceCounter oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.numericValue != null &&
        oldWidget.numericValue != null &&
        widget.numericValue != oldWidget.numericValue) {
      _direction = widget.numericValue! > oldWidget.numericValue! ? 1 : -1;
    } else if (widget.text != oldWidget.text) {
      _direction = widget.text.compareTo(oldWidget.text) >= 0 ? 1 : -1;
    }
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    if (reduce) {
      return Text(
        widget.text,
        textAlign: widget.textAlign,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: widget.style,
      );
    }
    final align = switch (widget.textAlign) {
      TextAlign.center => Alignment.center,
      TextAlign.right || TextAlign.end => Alignment.centerRight,
      _ => Alignment.centerLeft,
    };
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 210),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      layoutBuilder: (currentChild, previousChildren) => Stack(
        alignment: align,
        children: [
          ...previousChildren,
          if (currentChild != null) currentChild,
        ],
      ),
      transitionBuilder: (child, anim) {
        final isIncoming = child.key == ValueKey<String>(widget.text);
        final dy = isIncoming ? 0.34 * _direction : -0.34 * _direction;
        final slide = Tween<Offset>(
          begin: Offset(0, dy),
          end: Offset.zero,
        ).animate(anim);
        return FadeTransition(
          opacity: anim,
          child: SlideTransition(position: slide, child: child),
        );
      },
      child: Text(
        widget.text,
        key: ValueKey<String>(widget.text),
        textAlign: widget.textAlign,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: widget.style,
      ),
    );
  }
}

/// Smooth upward entrance animation executed once on mount using compositor
/// [FadeTransition] (avoids expensive per-frame `Opacity` saveLayers).
class DuoFadeSlideIn extends StatefulWidget {
  const DuoFadeSlideIn({
    super.key,
    required this.child,
    this.offsetY = 12,
    this.duration = KonniMotion.normal,
  });

  final Widget child;
  final double offsetY;
  final Duration duration;

  @override
  State<DuoFadeSlideIn> createState() => _DuoFadeSlideInState();
}

class _DuoFadeSlideInState extends State<DuoFadeSlideIn>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _curved;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: widget.duration);
    _curved = CurvedAnimation(parent: _ctrl, curve: KonniMotion.curve);
    _ctrl.forward();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return widget.child;
    return RepaintBoundary(
      child: FadeTransition(
        opacity: _curved,
        child: AnimatedBuilder(
          animation: _curved,
          builder: (_, inner) => Transform.translate(
            offset: Offset(0, widget.offsetY * (1.0 - _curved.value)),
            child: inner,
          ),
          child: widget.child,
        ),
      ),
    );
  }
}

/// Choreographed staggered cascade entrance (Ticker-driven, zero pending Timers).
/// Uses GPU-composited [FadeTransition] + [ScaleTransition] + [Transform.translate]
/// inside a [RepaintBoundary] to eliminate `Opacity` saveLayer stalls.
class KonniStaggerIn extends StatefulWidget {
  const KonniStaggerIn({
    super.key,
    required this.index,
    required this.child,
    this.stepMs = 40,
    this.baseMs = 310,
    this.maxStaggerIndex = 8,
    this.offsetY = 14,
    this.offsetX = 0,
    this.scaleFrom = 0.975,
  });

  final int index;
  final Widget child;
  final int stepMs;
  final int baseMs;
  final int maxStaggerIndex;
  final double offsetY;
  final double offsetX;
  final double scaleFrom;

  @override
  State<KonniStaggerIn> createState() => _KonniStaggerInState();
}

class _KonniStaggerInState extends State<KonniStaggerIn>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _curved;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    final clamped = widget.index.clamp(0, widget.maxStaggerIndex);
    final delayMs = clamped * widget.stepMs;
    final totalMs = delayMs + widget.baseMs;
    final startFrac = totalMs > 0 ? delayMs / totalMs : 0.0;
    _ctrl = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: totalMs > 0 ? totalMs : 1),
    );
    _curved = CurvedAnimation(
      parent: _ctrl,
      curve: Interval(startFrac, 1.0, curve: KonniMotion.curve),
    );
    _scale = Tween<double>(begin: widget.scaleFrom, end: 1.0).animate(_curved);
    _ctrl.forward();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return widget.child;
    return RepaintBoundary(
      child: FadeTransition(
        opacity: _curved,
        child: ScaleTransition(
          scale: _scale,
          child: AnimatedBuilder(
            animation: _curved,
            builder: (_, inner) {
              final inv = 1.0 - _curved.value;
              return Transform.translate(
                offset: Offset(widget.offsetX * inv, widget.offsetY * inv),
                child: inner,
              );
            },
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

/// Tactile physical spring press wrapper using [Listener] + [ScaleTransition]
/// (zero `setState` rebuilds on press/release, never competes in gesture arena).
class KonniSpringTap extends StatefulWidget {
  const KonniSpringTap({
    super.key,
    required this.child,
    this.pressScale = 0.96,
    this.enabled = true,
  });

  final Widget child;
  final double pressScale;
  final bool enabled;

  @override
  State<KonniSpringTap> createState() => _KonniSpringTapState();
}

class _KonniSpringTapState extends State<KonniSpringTap>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 95),
      reverseDuration: const Duration(milliseconds: 260),
    );
    _bindScale();
  }

  void _bindScale() {
    _scale = Tween<double>(begin: 1.0, end: widget.pressScale).animate(
      CurvedAnimation(
        parent: _ctrl,
        curve: Curves.easeOutCubic,
        reverseCurve: KonniMotion.spring,
      ),
    );
  }

  @override
  void didUpdateWidget(covariant KonniSpringTap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pressScale != widget.pressScale) {
      _bindScale();
    }
  }

  void _press() {
    if (!mounted) return;
    _ctrl.forward();
  }

  void _release() {
    if (!mounted) return;
    _ctrl.reverse();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled || MediaQuery.disableAnimationsOf(context)) {
      return widget.child;
    }
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _press(),
      onPointerUp: (_) => _release(),
      onPointerCancel: (_) => _release(),
      child: RepaintBoundary(
        child: ScaleTransition(
          scale: _scale,
          child: widget.child,
        ),
      ),
    );
  }
}

/// Self-drawing circular ring + continuous checkmark stroke + dual expanding
/// pulse rings matching 00:11 of the reference video.
class KonniAnimatedCheckmark extends StatefulWidget {
  const KonniAnimatedCheckmark({
    super.key,
    this.size = 92,
    this.color = Colors.white,
  });

  final double size;
  final Color color;

  @override
  State<KonniAnimatedCheckmark> createState() => _KonniAnimatedCheckmarkState();
}

class _KonniAnimatedCheckmarkState extends State<KonniAnimatedCheckmark>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..forward();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    return SizedBox(
      width: widget.size * 1.35,
      height: widget.size * 1.35,
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (_, __) => CustomPaint(
          painter: _AnimatedCheckmarkPainter(
            progress: reduce ? 1.0 : _ctrl.value,
            baseSize: widget.size,
            color: widget.color,
          ),
        ),
      ),
    );
  }
}

class _AnimatedCheckmarkPainter extends CustomPainter {
  const _AnimatedCheckmarkPainter({
    required this.progress,
    required this.baseSize,
    required this.color,
  });

  final double progress;
  final double baseSize;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = baseSize / 2;

    // 1. Soft radiating glow halo + expanding outer pulse rings (fade cleanly to 0)
    if (progress > 0.18 && progress < 1.0) {
      final glowT = ((progress - 0.18) / 0.82).clamp(0.0, 1.0);
      final glowRadius = radius * (1.02 + 0.56 * Curves.easeOutCubic.transform(glowT));
      final glowAlpha = (1.0 - Curves.easeIn.transform(glowT)) * 0.12;
      canvas.drawCircle(
        center,
        glowRadius,
        Paint()..color = color.withValues(alpha: glowAlpha),
      );
      for (final spec in const [
        (shift: 0.22, spread: 0.42, alpha: 0.30, width: 1.8),
        (shift: 0.36, spread: 0.54, alpha: 0.22, width: 1.4),
        (shift: 0.50, spread: 0.62, alpha: 0.14, width: 1.1),
      ]) {
        if (progress <= spec.shift) continue;
        final rt = ((progress - spec.shift) / (1.0 - spec.shift)).clamp(0.0, 1.0);
        final eased = Curves.easeOutCubic.transform(rt);
        final ringRadius = radius * (1.0 + spec.spread * eased);
        final ringAlpha = (1.0 - rt) * (1.0 - rt * 0.25) * spec.alpha;
        final ringPaint = Paint()
          ..color = color.withValues(alpha: ringAlpha)
          ..style = PaintingStyle.stroke
          ..strokeWidth = spec.width;
        canvas.drawCircle(center, ringRadius, ringPaint);
      }
    }

    // 2. Soft inner translucent fill
    final fillT = Curves.easeOut.transform((progress / 0.45).clamp(0.0, 1.0));
    canvas.drawCircle(
      center,
      radius * (0.82 + 0.18 * fillT),
      Paint()..color = color.withValues(alpha: 0.15 * fillT),
    );

    // 3. Self-drawing 360-degree circle stroke
    final circleT =
        Curves.easeOutCubic.transform((progress / 0.56).clamp(0.0, 1.0));
    if (circleT > 0) {
      final circlePaint = Paint()
        ..color = color.withValues(alpha: 0.88)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2,
        math.pi * 2 * circleT,
        false,
        circlePaint,
      );
    }

    // 4. Continuous self-drawing checkmark path
    final checkRaw = ((progress - 0.38) / 0.52).clamp(0.0, 1.0);
    if (checkRaw > 0) {
      final checkT = KonniMotion.spring.transform(checkRaw).clamp(0.0, 1.05);
      final p0 = Offset(center.dx - radius * 0.34, center.dy + radius * 0.02);
      final p1 = Offset(center.dx - radius * 0.08, center.dy + radius * 0.28);
      final p2 = Offset(center.dx + radius * 0.38, center.dy - radius * 0.22);

      final seg1Len = (p1 - p0).distance;
      final seg2Len = (p2 - p1).distance;
      final totalLen = seg1Len + seg2Len;
      final drawn = totalLen * checkT.clamp(0.0, 1.0);

      final path = Path()..moveTo(p0.dx, p0.dy);
      if (drawn <= seg1Len) {
        final f = (drawn / seg1Len).clamp(0.0, 1.0);
        path.lineTo(
          p0.dx + (p1.dx - p0.dx) * f,
          p0.dy + (p1.dy - p0.dy) * f,
        );
      } else {
        path.lineTo(p1.dx, p1.dy);
        final f = ((drawn - seg1Len) / seg2Len).clamp(0.0, 1.0);
        path.lineTo(
          p1.dx + (p2.dx - p1.dx) * f,
          p1.dy + (p2.dy - p1.dy) * f,
        );
      }

      final checkPaint = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.6
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      canvas.drawPath(path, checkPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _AnimatedCheckmarkPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.color != color;
}

/// Scope provided by [StoreShell] so any Quick-Add / Add-to-Cart tap can fly a
/// parabolic particle directly into the floating circular Cart FAB and trigger
/// a squash-and-stretch landing pulse without global GlobalKey collisions.
class KonniCartFlightScope extends InheritedWidget {
  const KonniCartFlightScope({
    super.key,
    required this.cartFabKey,
    required this.landingTick,
    required super.child,
  });

  final GlobalKey cartFabKey;
  final ValueNotifier<int> landingTick;

  static KonniCartFlightScope? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<KonniCartFlightScope>();

  @override
  bool updateShouldNotify(covariant KonniCartFlightScope oldWidget) =>
      oldWidget.cartFabKey != cartFabKey ||
      oldWidget.landingTick != landingTick;
}

/// Shared Japanese paper-sheen shimmer scope driven by a single
/// [AnimationController] per loading skeleton.
///
/// Automatically pauses when [TickerMode] is disabled, when
/// [MediaQuery.disableAnimationsOf] is true, or when [enabled] is false.
/// Uses gradient transforms only (zero `ShaderMask` or `Opacity` saveLayers).
class KonniShimmer extends StatefulWidget {
  const KonniShimmer({
    super.key,
    required this.child,
    this.enabled = true,
    this.duration = const Duration(milliseconds: 1450),
    this.baseColor = const Color(0xffeaedf2),
    this.highlightColor,
  });

  final Widget child;
  final bool enabled;
  final Duration duration;
  final Color baseColor;
  final Color? highlightColor;

  /// Returns true when a [KonniShimmer] ancestor already exists so composite
  /// skeleton cards can share a single [AnimationController] in lists.
  static bool hasScope(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_KonniShimmerScope>() != null;

  @override
  State<KonniShimmer> createState() => _KonniShimmerState();
}

class _KonniShimmerState extends State<KonniShimmer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  bool _active = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: widget.duration);
  }

  bool _computeActive() =>
      widget.enabled &&
      !MediaQuery.disableAnimationsOf(context) &&
      TickerMode.of(context);

  void _syncTicker() {
    final next = _computeActive();
    _active = next;
    if (next) {
      if (!_ctrl.isAnimating) {
        _ctrl.repeat();
      }
    } else if (_ctrl.isAnimating) {
      _ctrl.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncTicker();
  }

  @override
  void didUpdateWidget(covariant KonniShimmer oldWidget) {
    super.didUpdateWidget(oldWidget);
    final durationChanged = oldWidget.duration != widget.duration;
    if (durationChanged) {
      _ctrl.duration = widget.duration;
    }
    _syncTicker();
    if (durationChanged && _active) {
      _ctrl.repeat();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _KonniShimmerScope(
      animation: _active ? _ctrl : null,
      baseColor: widget.baseColor,
      highlightColor: widget.highlightColor,
      child: RepaintBoundary(child: widget.child),
    );
  }
}

class _KonniShimmerScope extends InheritedWidget {
  const _KonniShimmerScope({
    required this.animation,
    required this.baseColor,
    required this.highlightColor,
    required super.child,
  });

  final Animation<double>? animation;
  final Color baseColor;
  final Color? highlightColor;

  static _KonniShimmerScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_KonniShimmerScope>();

  @override
  bool updateShouldNotify(covariant _KonniShimmerScope oldWidget) =>
      oldWidget.animation != animation ||
      oldWidget.baseColor != baseColor ||
      oldWidget.highlightColor != highlightColor;
}

class _KonniShimmerSlideTransform extends GradientTransform {
  const _KonniShimmerSlideTransform(this.slidePercent);

  final double slidePercent;

  @override
  Matrix4 transform(Rect bounds, {TextDirection? textDirection}) =>
      Matrix4.translationValues(bounds.width * slidePercent, 0.0, 0.0);
}

/// Placeholder bone wired automatically to the nearest [KonniShimmer] scope.
/// Falls back to a solid static box when reduced motion is enabled, when
/// [TickerMode] is off, or when used outside a [KonniShimmer].
class KonniSkeletonBox extends StatelessWidget {
  const KonniSkeletonBox({
    super.key,
    this.width,
    this.height,
    this.borderRadius,
    this.shape = BoxShape.rectangle,
    this.color,
    this.highlightColor,
  });

  final double? width;
  final double? height;
  final BorderRadiusGeometry? borderRadius;
  final BoxShape shape;
  final Color? color;
  final Color? highlightColor;

  @override
  Widget build(BuildContext context) {
    final scope = _KonniShimmerScope.maybeOf(context);
    final base = color ?? scope?.baseColor ?? const Color(0xffeaedf2);
    final resolvedRadius = shape == BoxShape.circle
        ? null
        : (borderRadius ?? BorderRadius.circular(6));
    final anim = scope?.animation;

    if (anim == null) {
      return SizedBox(
        width: width,
        height: height,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: base,
            shape: shape,
            borderRadius: resolvedRadius,
          ),
        ),
      );
    }

    final highlight = highlightColor ??
        (color != null
            ? Color.lerp(base, Colors.white, 0.72)!
            : (scope?.highlightColor ??
                Color.lerp(base, Colors.white, 0.72)!));

    return SizedBox(
      width: width,
      height: height,
      child: AnimatedBuilder(
        animation: anim,
        builder: (_, __) {
          // Gentle calm sweep across 76% of the cycle with a soft pause at the edge.
          final raw = anim.value;
          final sweep = raw <= 0.76
              ? Curves.easeInOutSine.transform(raw / 0.76)
              : 1.0;
          final slide = -1.35 + 2.70 * sweep;
          return DecoratedBox(
            decoration: BoxDecoration(
              shape: shape,
              borderRadius: resolvedRadius,
              gradient: LinearGradient(
                begin: const Alignment(-1.0, -0.18),
                end: const Alignment(1.0, 0.18),
                colors: [base, highlight, base],
                stops: const [0.22, 0.5, 0.78],
                transform: _KonniShimmerSlideTransform(slide),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// 12-bar iOS-style radial activity spinner matching the order submission beat.
/// Automatically stops ticking when [TickerMode] is disabled or when
/// [MediaQuery.disableAnimationsOf] is true, and uses zero `Opacity` saveLayers.
class KonniRadialSpinner extends StatefulWidget {
  const KonniRadialSpinner({
    super.key,
    this.size = 34,
    this.color = KonniColors.ink,
    this.barCount = 12,
    this.duration = const Duration(milliseconds: 960),
    this.active = true,
  });

  final double size;
  final Color color;
  final int barCount;
  final Duration duration;
  final bool active;

  @override
  State<KonniRadialSpinner> createState() => _KonniRadialSpinnerState();
}

class _KonniRadialSpinnerState extends State<KonniRadialSpinner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  bool _running = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: widget.duration);
  }

  bool _shouldRun() =>
      widget.active &&
      !MediaQuery.disableAnimationsOf(context) &&
      TickerMode.of(context);

  void _syncTicker() {
    final next = _shouldRun();
    _running = next;
    if (next) {
      if (!_ctrl.isAnimating) {
        _ctrl.repeat();
      }
    } else if (_ctrl.isAnimating) {
      _ctrl.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncTicker();
  }

  @override
  void didUpdateWidget(covariant KonniRadialSpinner oldWidget) {
    super.didUpdateWidget(oldWidget);
    final durationChanged = oldWidget.duration != widget.duration;
    if (durationChanged) {
      _ctrl.duration = widget.duration;
    }
    _syncTicker();
    if (durationChanged && _running) {
      _ctrl.repeat();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.barCount < 4 ? 12 : widget.barCount;
    return RepaintBoundary(
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: _running
            ? AnimatedBuilder(
                animation: _ctrl,
                builder: (_, __) => CustomPaint(
                  painter: _RadialSpinnerPainter(
                    progress: _ctrl.value,
                    color: widget.color,
                    barCount: count,
                  ),
                ),
              )
            : CustomPaint(
                painter: _RadialSpinnerPainter(
                  progress: 0.0,
                  color: widget.color,
                  barCount: count,
                ),
              ),
      ),
    );
  }
}

class _RadialSpinnerPainter extends CustomPainter {
  const _RadialSpinnerPainter({
    required this.progress,
    required this.color,
    required this.barCount,
  });

  final double progress;
  final Color color;
  final int barCount;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final outerRadius = math.min(size.width, size.height) * 0.48;
    final innerRadius = outerRadius * 0.50;
    final barWidth = math.max(2.0, outerRadius * 0.19);
    final paint = Paint()
      ..strokeWidth = barWidth
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    final head = progress * barCount;
    for (var i = 0; i < barCount; i++) {
      // Smooth trailing wave: spoke closest behind [head] is crispest (1.0).
      final dist = (head - i) % barCount;
      final normalized = (dist / barCount).clamp(0.0, 1.0);
      final alpha = 0.16 + 0.84 * math.pow(1.0 - normalized, 1.65).toDouble();
      final angle = -math.pi / 2 + (i / barCount) * math.pi * 2;
      final cosA = math.cos(angle);
      final sinA = math.sin(angle);
      paint.color = color.withValues(alpha: alpha);
      canvas.drawLine(
        Offset(center.dx + cosA * innerRadius, center.dy + sinA * innerRadius),
        Offset(center.dx + cosA * outerRadius, center.dy + sinA * outerRadius),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RadialSpinnerPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.color != color ||
      oldDelegate.barCount != barCount;
}

/// Full-screen frosted glass order-submission overlay using [BackdropFilter],
/// [KonniRadialSpinner], and compositor [FadeTransition]/[ScaleTransition]
/// (zero `Opacity` saveLayers). Falls back to a solid translucent scrim without
/// blur or spinning when [MediaQuery.disableAnimationsOf] is true.
class KonniOrderBlurOverlay extends StatefulWidget {
  const KonniOrderBlurOverlay({
    super.key,
    required this.visible,
    this.title = 'Đang xử lý…',
    this.subtitle = 'Đang gửi đơn hàng của bạn',
    this.blurSigma = 8.0,
  });

  final bool visible;
  final String title;
  final String subtitle;
  final double blurSigma;

  @override
  State<KonniOrderBlurOverlay> createState() => _KonniOrderBlurOverlayState();
}

class _KonniOrderBlurOverlayState extends State<KonniOrderBlurOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _entry;
  late final Animation<double> _fade;
  late final Animation<double> _scale;
  bool _didInitEntry = false;

  @override
  void initState() {
    super.initState();
    _entry = AnimationController(vsync: this, duration: KonniMotion.fast);
    _fade = CurvedAnimation(parent: _entry, curve: Curves.easeOutCubic);
    _scale = Tween<double>(begin: 0.94, end: 1.0).animate(
      CurvedAnimation(parent: _entry, curve: KonniMotion.curve),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final instant =
        MediaQuery.disableAnimationsOf(context) || !TickerMode.of(context);
    if (!_didInitEntry) {
      _didInitEntry = true;
      if (widget.visible) {
        if (instant) {
          _entry.value = 1.0;
        } else {
          _entry.forward(from: 0.0);
        }
      }
      return;
    }
    if (widget.visible && instant) {
      _entry.value = 1.0;
    }
  }

  @override
  void didUpdateWidget(covariant KonniOrderBlurOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.visible && !oldWidget.visible) {
      if (MediaQuery.disableAnimationsOf(context) ||
          !TickerMode.of(context)) {
        _entry.value = 1.0;
      } else {
        _entry.forward(from: 0.0);
      }
    } else if (!widget.visible && oldWidget.visible) {
      _entry.stop();
      _entry.value = 0.0;
    }
  }

  @override
  void dispose() {
    _entry.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.visible) return const SizedBox.shrink();
    final reduce = MediaQuery.disableAnimationsOf(context);

    final card = Semantics(
      container: true,
      liveRegion: true,
      excludeSemantics: true,
      label: '${widget.title} ${widget.subtitle}',
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 280),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: reduce ? KonniColors.canvas : const Color(0xebffffff),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: reduce ? KonniColors.border : const Color(0xd9ffffff),
            ),
            boxShadow: const [
              BoxShadow(
                color: Color(0x14111827),
                blurRadius: 24,
                offset: Offset(0, 10),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: 28,
              vertical: 24,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ExcludeSemantics(
                  child: KonniRadialSpinner(
                    size: 36,
                    color: KonniColors.ink,
                    active: widget.visible && !reduce,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  widget.title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    color: KonniColors.ink,
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  widget.subtitle,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13,
                    color: KonniColors.inkMuted,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (reduce) {
      return RepaintBoundary(
        child: AbsorbPointer(
          absorbing: true,
          child: Material(
            type: MaterialType.transparency,
            child: ColoredBox(
              color: const Color(0xe8ffffff),
              child: SafeArea(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: card,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    // Never wrap BackdropFilter inside FadeTransition/Opacity saveLayer:
    // animate scrim alpha + blur sigma directly on BackdropFilter, and run
    // compositor FadeTransition + ScaleTransition only on the compact card.
    final animatedCard = FadeTransition(
      opacity: _fade,
      child: ScaleTransition(scale: _scale, child: card),
    );

    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _fade,
        child: Material(
          type: MaterialType.transparency,
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: animatedCard,
              ),
            ),
          ),
        ),
        builder: (_, inner) {
          final t = _fade.value.clamp(0.0, 1.0);
          final scrim = const Color(0xffffffff).withValues(alpha: 0.55 * t);
          final sigma = widget.blurSigma * t;
          final body = ColoredBox(color: scrim, child: inner);
          return AbsorbPointer(
            absorbing: true,
            child: ClipRect(
              child: sigma > 0.05
                  ? BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
                      child: body,
                    )
                  : body,
            ),
          );
        },
      ),
    );
  }
}
