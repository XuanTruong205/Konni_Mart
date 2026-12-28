// ignore_for_file: deprecated_member_use
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'purchase_ui.dart';

/// Duolingo-inspired tactile & celebratory motion primitives for Konni Mart.
abstract final class KonniMotion {
  static const fast = Duration(milliseconds: 140);
  static const normal = Duration(milliseconds: 240);
  static const bounce = Duration(milliseconds: 340);
  static const celebration = Duration(milliseconds: 880);
}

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
          child: AnimatedContainer(
            duration: reduce ? Duration.zero : const Duration(milliseconds: 95),
            curve: _pressed ? Curves.easeOut : Curves.easeOutBack,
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

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 760),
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
              ? Curves.easeOutBack.transform((t / 0.28).clamp(0.0, 1.0))
              : 1.0;
          final dy = -34.0 * Curves.easeOutCubic.transform(t);
          final alpha =
              t < 0.65 ? 1.0 : (1.0 - ((t - 0.65) / 0.35)).clamp(0.0, 1.0);
          return Opacity(
            opacity: alpha,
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
                  ? 1.0 + 0.34 * Curves.easeOut.transform(t / 0.45)
                  : 1.34 - 0.34 * Curves.easeOutBack.transform((t - 0.45) / 0.55));
          return CustomPaint(
            painter: t > 0 && t < 1 ? _SparklePainter(progress: t) : null,
            child: Transform.scale(scale: scale, child: child),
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

/// Animated numeric/price label sliding vertically when updated.
class DuoPriceCounter extends StatelessWidget {
  const DuoPriceCounter({
    super.key,
    required this.text,
    this.style,
  });

  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    return AnimatedSwitcher(
      duration: reduce ? Duration.zero : const Duration(milliseconds: 200),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeIn,
      transitionBuilder: (child, anim) {
        final slide = Tween<Offset>(
          begin: const Offset(0, 0.22),
          end: Offset.zero,
        ).animate(anim);
        return FadeTransition(
          opacity: anim,
          child: SlideTransition(position: slide, child: child),
        );
      },
      child: Text(
        text,
        key: ValueKey(text),
        style: style,
      ),
    );
  }
}

/// Smooth upward entrance animation executed once on mount.
class DuoFadeSlideIn extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    if (reduce) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: duration,
      curve: Curves.easeOutCubic,
      builder: (_, t, inner) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, offsetY * (1 - t)),
          child: inner,
        ),
      ),
      child: child,
    );
  }
}
