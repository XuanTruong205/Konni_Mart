// Material remains available through the Flutter SDK for older toolchains.
// ignore_for_file: deprecated_member_use
import 'dart:math' as math;
import 'package:flutter/material.dart';

import 'konni_theme.dart';
export 'konni_theme.dart';
import 'motion_ui.dart'
    show KonniCartFlightScope, KonniShimmer, KonniSkeletonBox;

// Backward-compatible aliases pointing to KonniColors (single source of truth).
const brand = KonniColors.brand;
const brandDeep = KonniColors.brandPressed;
const blush = KonniColors.brandSoft;
const sakuraLight = KonniColors.surfaceMuted;
const sakuraBorder = KonniColors.border;
const cream = KonniColors.canvas;
const purchaseTint = KonniColors.surfaceMuted;
const inkDark = KonniColors.ink;
const inkMuted = KonniColors.inkMuted;
const goldStar = KonniColors.gold;
const saleAccent = KonniColors.brand;
const saleTint = KonniColors.brandSoft;

const konniCardShadow = [
  BoxShadow(
    color: Color(0x08111827),
    blurRadius: 10,
    offset: Offset(0, 2),
  ),
];

class PurchasePanel extends StatelessWidget {
  const PurchasePanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.color = Colors.white,
    this.borderColor,
    this.elevationShadow = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color color;
  final Color? borderColor;
  final bool elevationShadow;

  @override
  Widget build(BuildContext context) {
    final border = borderColor ?? sakuraBorder;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(KonniRadius.card),
        boxShadow: elevationShadow ? konniCardShadow : null,
      ),
      child: Material(
        color: color,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(KonniRadius.card),
          side: BorderSide(color: border),
        ),
        clipBehavior: Clip.antiAlias,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

class PurchaseBar extends StatelessWidget {
  const PurchaseBar({super.key, required this.child, this.safeArea = true});

  final Widget child;
  final bool safeArea;

  @override
  Widget build(BuildContext context) {
    final content = Center(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          child: child,
        ),
      ),
    );
    return Material(
      color: KonniColors.canvas,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(
            top: BorderSide(color: KonniColors.border),
          ),
        ),
        child: safeArea ? SafeArea(top: false, child: content) : content,
      ),
    );
  }
}

OverlayEntry? _activeCartToast;

void showAppToast(
  BuildContext context, {
  required String message,
  IconData icon = Icons.check_circle_rounded,
  Color iconColor = const Color(0xff34c784),
  String? actionLabel,
  VoidCallback? onAction,
}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  _activeCartToast?.remove();
  _activeCartToast = null;

  late final OverlayEntry entry;
  void dismiss() {
    if (entry.mounted) entry.remove();
    if (identical(_activeCartToast, entry)) _activeCartToast = null;
  }

  entry = OverlayEntry(
    builder: (ctx) => _TopCartToast(
      message: message,
      icon: icon,
      iconColor: iconColor,
      actionLabel: actionLabel,
      onAction: onAction == null
          ? null
          : () {
              dismiss();
              onAction();
            },
      onDismiss: dismiss,
    ),
  );
  _activeCartToast = entry;
  overlay.insert(entry);
}

void showAddedToCartToast(
  BuildContext context, {
  required String productName,
  int addedQuantity = 1,
  int? totalInCart,
  VoidCallback? onViewCart,
}) {
  final message = totalInCart != null && totalInCart > 1
      ? 'Đã cập nhật "$productName" ($totalInCart trong giỏ)'
      : addedQuantity > 1
          ? 'Đã thêm $addedQuantity × $productName vào giỏ'
          : 'Đã thêm "$productName" vào giỏ';
  showAddToCartBurst(context, quantity: addedQuantity);
  showAppToast(
    context,
    message: message,
    actionLabel: onViewCart == null ? null : 'Xem giỏ',
    onAction: onViewCart,
  );
}

OverlayEntry? _activeCartBurst;

/// Parabolic Bézier "Fly-to-Cart" arc from the tapped control directly into the
/// floating circular Crimson Cart FAB, triggering a landing bounce on impact.
void showAddToCartBurst(BuildContext context, {int quantity = 1}) {
  if (MediaQuery.disableAnimationsOf(context)) return;
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  final overlayBox = overlay.context.findRenderObject() as RenderBox?;
  final screenSize = overlayBox?.size ?? MediaQuery.sizeOf(context);

  Offset start = Offset(screenSize.width * 0.55, screenSize.height * 0.52);
  final originObj = context.findRenderObject();
  if (originObj is RenderBox && originObj.hasSize && originObj.attached) {
    final global = originObj.localToGlobal(
      originObj.size.center(Offset.zero),
      ancestor: overlayBox,
    );
    if (global.dx.isFinite && global.dy.isFinite) {
      start = global;
    }
  }

  final flightScope = KonniCartFlightScope.maybeOf(context);
  Offset end = Offset(screenSize.width - 43, screenSize.height - 44);
  final targetObj = flightScope?.cartFabKey.currentContext?.findRenderObject();
  if (targetObj is RenderBox && targetObj.hasSize && targetObj.attached) {
    final global = targetObj.localToGlobal(
      targetObj.size.center(Offset.zero),
      ancestor: overlayBox,
    );
    if (global.dx.isFinite && global.dy.isFinite) {
      end = global;
    }
  }

  _activeCartBurst?.remove();
  _activeCartBurst = null;
  late OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _CartPlusBurst(
      label: '+$quantity',
      start: start,
      end: end,
      onDone: () {
        if (entry.mounted) entry.remove();
        if (identical(_activeCartBurst, entry)) _activeCartBurst = null;
        if (flightScope != null) {
          flightScope.landingTick.value++;
        }
      },
    ),
  );
  _activeCartBurst = entry;
  overlay.insert(entry);
}

class _TopCartToast extends StatefulWidget {
  const _TopCartToast({
    required this.message,
    required this.icon,
    required this.iconColor,
    required this.onDismiss,
    this.actionLabel,
    this.onAction,
  });

  final String message;
  final IconData icon;
  final Color iconColor;
  final VoidCallback onDismiss;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  State<_TopCartToast> createState() => _TopCartToastState();
}

class _TopCartToastState extends State<_TopCartToast>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          widget.onDismiss();
        }
      })
      ..forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final topOffset = MediaQuery.paddingOf(context).top + 60;
    return Positioned(
      top: topOffset,
      left: 16,
      right: 16,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Material(
            color: KonniColors.ink,
            elevation: 6,
            borderRadius: BorderRadius.circular(KonniRadius.card),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(widget.icon, size: 18, color: widget.iconColor),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      widget.message,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  if (widget.actionLabel != null && widget.onAction != null) ...[
                    const SizedBox(width: 10),
                    GestureDetector(
                      onTap: widget.onAction,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: KonniColors.brandSoft.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(KonniRadius.tag),
                        ),
                        child: Text(
                          widget.actionLabel!,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: KonniColors.brandSoft,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class PurchaseEmpty extends StatelessWidget {
  const PurchaseEmpty(this.title,
      {super.key, required this.icon, this.message, this.action});

  final String title;
  final IconData icon;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PurchasePanel(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 30),
      elevationShadow: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CircleAvatar(
            radius: 26,
            backgroundColor: blush,
            foregroundColor: brand,
            child: Icon(icon, size: 24),
          ),
          const SizedBox(height: 12),
          Text(title,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                  color: inkDark, fontWeight: FontWeight.w700)),
          if (message != null) ...[
            const SizedBox(height: 6),
            Text(message!,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(color: inkMuted)),
          ],
          if (action != null) ...[
            const SizedBox(height: 14),
            Center(child: action!),
          ],
        ],
      ),
    );
  }
}

class HomeSkeletonLoader extends StatelessWidget {
  const HomeSkeletonLoader({super.key});

  @override
  Widget build(BuildContext context) {
    const bone = Color(0xffe2eaf5);
    const cardBone = Color(0xfff1f5f9);
    return KonniShimmer(
      baseColor: bone,
      child: SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1120),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: KonniSkeletonBox(
                    height: 22,
                    width: 210,
                    color: bone,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                const SizedBox(height: 12),
                KonniSkeletonBox(
                  height: 46,
                  color: bone,
                  borderRadius: BorderRadius.circular(14),
                ),
                const SizedBox(height: 14),
                KonniSkeletonBox(
                  height: 156,
                  color: blush,
                  borderRadius: BorderRadius.circular(20),
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: sakuraBorder),
                  ),
                  child: Column(children: [
                    Row(children: [
                      for (var i = 0; i < 4; i++) ...[
                        if (i > 0) const SizedBox(width: 10),
                        Expanded(
                          child: Column(children: [
                            KonniSkeletonBox(
                              height: 48,
                              color: cardBone,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            const SizedBox(height: 6),
                            KonniSkeletonBox(
                              height: 12,
                              color: bone,
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ]),
                        ),
                      ],
                    ]),
                  ]),
                ),
                const SizedBox(height: 16),
                Align(
                  alignment: Alignment.centerLeft,
                  child: KonniSkeletonBox(
                    height: 18,
                    width: 150,
                    color: bone,
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
                const SizedBox(height: 10),
                Row(children: [
                  for (var i = 0; i < 2; i++) ...[
                    if (i > 0) const SizedBox(width: 10),
                    Expanded(
                      child: Container(
                        height: 240,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: sakuraBorder),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            KonniSkeletonBox(
                              height: 120,
                              color: cardBone,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            const SizedBox(height: 10),
                            KonniSkeletonBox(
                              height: 14,
                              width: double.infinity,
                              color: bone,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            const SizedBox(height: 6),
                            KonniSkeletonBox(
                              height: 14,
                              width: 90,
                              color: bone,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            const Spacer(),
                            KonniSkeletonBox(
                              height: 36,
                              color: blush,
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ]),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Smooth skeleton shimmer box for loading product images & cards.
class ShimmerBox extends StatelessWidget {
  const ShimmerBox({super.key, this.borderRadius = BorderRadius.zero});
  final BorderRadius borderRadius;

  @override
  Widget build(BuildContext context) {
    final box = KonniSkeletonBox(
      width: double.infinity,
      height: double.infinity,
      borderRadius: borderRadius,
      color: const Color(0xfff1f5f9),
      highlightColor: const Color(0xfff8fafc),
    );
    if (KonniShimmer.hasScope(context)) {
      return box;
    }
    return KonniShimmer(
      duration: const Duration(milliseconds: 1450),
      baseColor: const Color(0xfff1f5f9),
      highlightColor: const Color(0xfff8fafc),
      child: box,
    );
  }
}

class _CartPlusBurst extends StatefulWidget {
  const _CartPlusBurst({
    required this.label,
    required this.start,
    required this.end,
    required this.onDone,
  });
  final String label;
  final Offset start;
  final Offset end;
  final VoidCallback onDone;

  @override
  State<_CartPlusBurst> createState() => _CartPlusBurstState();
}

class _CartPlusBurstState extends State<_CartPlusBurst>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
  );

  @override
  void initState() {
    super.initState();
    _ctrl.addStatusListener((s) {
      if (s == AnimationStatus.completed) widget.onDone();
    });
    _ctrl.forward();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p0 = widget.start;
    final p2 = widget.end;
    final peakY = math.min(p0.dy, p2.dy) - 96.0;
    final p1 = Offset((p0.dx + p2.dx) * 0.52, peakY);

    return Stack(
      children: [
        AnimatedBuilder(
          animation: _ctrl,
          builder: (_, child) {
            final raw = _ctrl.value;
            final t = Curves.easeInOutCubic.transform(raw);
            final inv = 1.0 - t;
            final x = inv * inv * p0.dx + 2 * inv * t * p1.dx + t * t * p2.dx;
            final y = inv * inv * p0.dy + 2 * inv * t * p1.dy + t * t * p2.dy;
            final scale = raw < 0.22
                ? 0.85 + 0.32 * KonniMotion.spring.transform(raw / 0.22)
                : 1.17 - 0.68 * ((raw - 0.22) / 0.78).clamp(0.0, 1.0);
            final opacity =
                raw < 0.84 ? 1.0 : ((1.0 - raw) / 0.16).clamp(0.0, 1.0);

            return Positioned(
              left: x - 22,
              top: y - 14,
              child: IgnorePointer(
                child: RepaintBoundary(
                  child: FadeTransition(
                    opacity: AlwaysStoppedAnimation<double>(opacity),
                    child: Transform.scale(scale: scale, child: child),
                  ),
                ),
              ),
            );
          },
          child: DecoratedBox(
            decoration: const BoxDecoration(
              color: KonniColors.brand,
              borderRadius: BorderRadius.all(Radius.circular(999)),
              boxShadow: [
                BoxShadow(
                  color: Color(0x45c8102e),
                  blurRadius: 12,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.shopping_bag_rounded,
                      size: 13, color: Colors.white),
                  const SizedBox(width: 3),
                  Text(
                    widget.label,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
