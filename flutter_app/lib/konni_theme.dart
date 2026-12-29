// Material remains available through the Flutter SDK for older toolchains.
// ignore_for_file: deprecated_member_use
import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show SchedulerPhase;

/// Unified color palette for Konni Mart Cam Ranh (pure white canvas + single
/// Konni Crimson brand accent + neutral gray scale).
abstract final class KonniColors {
  static const brand = Color(0xffc8102e);
  static const brandPressed = Color(0xffa60d26);
  static const brandHero = Color(0xff8b0d22);
  static const brandHeroDark = Color(0xff6b0a1a);
  static const brandSoft = Color(0xfffff1f2);
  static const brandBorder = Color(0xfffecdd3);

  static const canvas = Color(0xffffffff);
  static const surfaceStage = Color(0xfff6f7f8);
  static const surfaceSubtle = Color(0xfff9fafb);
  static const surfaceMuted = Color(0xfff3f4f6);

  static const border = Color(0xffe5e7eb);
  static const borderStrong = Color(0xffd1d5db);

  static const ink = Color(0xff111827);
  static const inkSecondary = Color(0xff374151);
  static const inkMuted = Color(0xff6b7280);
  static const inkSubtle = Color(0xff9ca3af);

  static const danger = Color(0xffb91c1c);
  static const dangerSoft = Color(0xfffef2f2);
  static const dangerBorder = Color(0xfffecaca);

  static const success = Color(0xff15803d);
  static const successSoft = Color(0xfff0fdf4);

  static const gold = Color(0xffd97706);
}

/// Consistent corner-radius scale across the entire Mini App.
abstract final class KonniRadius {
  static const double tag = 6.0;
  static const double chip = 10.0;
  static const double control = 12.0;
  static const double card = 16.0;
  static const double productImage = 16.0;
  static const double banner = 22.0;
  static const double sheet = 24.0;
  static const double sheetLarge = 28.0;
}

/// Unified motion durations and curves (respect MediaQuery.disableAnimationsOf).
abstract final class KonniMotion {
  static const fast = Duration(milliseconds: 180);
  static const normal = Duration(milliseconds: 280);
  static const sheet = Duration(milliseconds: 340);
  static const bounce = Duration(milliseconds: 380);
  static const celebration = Duration(milliseconds: 880);
  static const curve = Cubic(0.22, 1.0, 0.36, 1.0);
  static const spring = Cubic(0.34, 1.28, 0.64, 1.0);
}

/// Dispatched by inner horizontal gesture widgets (e.g. Cart swipe-to-reveal
/// delete rows) so [RetainedTabView] does not treat the drag as a fallback
/// tab-switch gesture.
class KonniHorizontalGestureNotification extends Notification {
  const KonniHorizontalGestureNotification();
}

class _SheetDepthEntry {
  _SheetDepthEntry({
    required this.owner,
    required this.targetRoute,
    required this.animation,
    required this.listener,
  });

  final Object owner;
  final Route<dynamic> targetRoute;
  final Animation<double> animation;
  final VoidCallback listener;
  double progress = 0.0;
}

/// Tracks active bottom-sheet depth progress (stack-safe for nested sheets) so
/// the route immediately behind a presenting modal sheet (e.g. Quick-Add) can
/// smoothly scale back to ~0.955 with rounded corners, matching the reference
/// video (00:08–00:09).
class KonniSheetDepth extends ChangeNotifier {
  KonniSheetDepth._();

  static final KonniSheetDepth instance = KonniSheetDepth._();

  final List<_SheetDepthEntry> _entries = [];
  bool _notifyScheduled = false;

  double _computeProgress(Animation<double> anim) {
    final raw = anim.value.clamp(0.0, 1.0);
    // Keep reverse/drag linear for 1:1 finger tracking; ease forward entry.
    if (anim.status == AnimationStatus.reverse) {
      return raw;
    }
    return KonniMotion.curve.transform(raw);
  }

  void _safeNotify() {
    final phase = WidgetsBinding.instance.schedulerPhase;
    if (phase == SchedulerPhase.persistentCallbacks ||
        phase == SchedulerPhase.midFrameMicrotasks) {
      if (_notifyScheduled) return;
      _notifyScheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _notifyScheduled = false;
        notifyListeners();
      });
      return;
    }
    notifyListeners();
  }

  double depthFor(Route<dynamic> route) {
    var best = 0.0;
    for (final entry in _entries) {
      if (identical(entry.targetRoute, route) && entry.progress > best) {
        best = entry.progress;
      }
    }
    return best;
  }

  /// Current normalized depth (`0.0 .. 1.0`) for inspection & testing.
  double get currentDepth => _entries.isEmpty ? 0.0 : _entries.last.progress;

  void attach({
    required Object owner,
    required Route<dynamic>? targetRoute,
    required Animation<double> animation,
  }) {
    if (targetRoute == null) return;
    detach(owner, notify: false);
    late final _SheetDepthEntry entry;
    void handleTick() {
      final next = _computeProgress(animation);
      if ((next - entry.progress).abs() < 0.0005 && next != 0.0 && next != 1.0) {
        return;
      }
      entry.progress = next;
      _safeNotify();
    }

    entry = _SheetDepthEntry(
      owner: owner,
      targetRoute: targetRoute,
      animation: animation,
      listener: handleTick,
    )..progress = _computeProgress(animation);
    animation.addListener(entry.listener);
    _entries.add(entry);
    _safeNotify();
  }

  void detach(Object owner, {bool notify = true}) {
    final idx = _entries.indexWhere((e) => identical(e.owner, owner));
    if (idx < 0) return;
    final removed = _entries.removeAt(idx);
    removed.animation.removeListener(removed.listener);
    if (notify) {
      _safeNotify();
    }
  }
}

/// Stable tree-slot wrapper that scales back [route] when a depth sheet is
/// active over it without ever unmounting or resetting [child]'s state.
class KonniSheetDepthHost extends StatelessWidget {
  const KonniSheetDepthHost({
    super.key,
    required this.route,
    required this.child,
  });

  final Route<dynamic> route;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: KonniSheetDepth.instance,
      child: child,
      builder: (context, inner) {
        final depth = KonniSheetDepth.instance.depthFor(route);
        final active = depth > 0.001 && !MediaQuery.disableAnimationsOf(context);
        final scale = active ? (1.0 - 0.045 * depth) : 1.0;
        final radius = active ? 22.0 * depth : 0.0;
        final translateY = active ? 6.0 * depth : 0.0;
        return ColoredBox(
          color: active
              ? const Color(0xff0d111a).withValues(alpha: depth.clamp(0.0, 1.0))
              : Colors.transparent,
          child: Transform.translate(
            offset: Offset(0, translateY),
            child: Transform.scale(
              scale: scale,
              alignment: Alignment.center,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(radius),
                clipBehavior: active ? Clip.antiAlias : Clip.none,
                child: inner,
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Interactive iOS/Zalo-style slide transition with edge-swipe-to-go-back gesture,
/// parallax secondary page shift, and left-edge shadow across all platforms
/// (Android, iOS, Web touch & mouse), respecting [MediaQuery.disableAnimationsOf].
class KonniSlideFadeTransitionsBuilder extends PageTransitionsBuilder {
  const KonniSlideFadeTransitionsBuilder();

  static const _cupertinoBuilder = CupertinoPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final hosted = KonniSheetDepthHost(route: route, child: child);
    if (route.isFirst || MediaQuery.disableAnimationsOf(context)) {
      return hosted;
    }
    return _cupertinoBuilder.buildTransitions<T>(
      route,
      context,
      animation,
      secondaryAnimation,
      hosted,
    );
  }
}

/// Vertical slide-up full-screen route for dramatic hero sheets (Login, Welcome,
/// Order Placed), respecting [MediaQuery.disableAnimationsOf].
PageRouteBuilder<T> konniVerticalSheetRoute<T>({
  required WidgetBuilder builder,
  RouteSettings? settings,
  bool fullscreenDialog = true,
}) {
  return PageRouteBuilder<T>(
    settings: settings,
    fullscreenDialog: fullscreenDialog,
    transitionDuration: KonniMotion.sheet,
    reverseTransitionDuration: KonniMotion.normal,
    pageBuilder: (context, _, __) => builder(context),
    transitionsBuilder: (context, animation, _, child) {
      if (MediaQuery.disableAnimationsOf(context)) return child;
      final curved = CurvedAnimation(
        parent: animation,
        curve: KonniMotion.curve,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: CurvedAnimation(
          parent: animation,
          curve: const Interval(0.0, 0.65, curve: Curves.easeOut),
        ),
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.08),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        ),
      );
    },
  );
}

/// Typography helpers using native platform system fonts (SF Pro / Roboto),
/// capped at [FontWeight.w700] with tabular figures for VND prices.
abstract final class KonniText {
  static TextStyle price({
    double fontSize = 15,
    FontWeight fontWeight = FontWeight.w700,
    Color color = KonniColors.brand,
    TextDecoration? decoration,
  }) =>
      TextStyle(
        fontSize: fontSize,
        fontWeight: fontWeight,
        color: color,
        decoration: decoration,
        fontFeatures: const [FontFeature.tabularFigures()],
        height: 1.25,
      );

  static const title = TextStyle(
    fontSize: 18,
    fontWeight: FontWeight.w700,
    color: KonniColors.ink,
    letterSpacing: -0.2,
    height: 1.3,
  );

  static const section = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w700,
    color: KonniColors.ink,
    letterSpacing: -0.1,
    height: 1.35,
  );

  static const body = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w400,
    color: KonniColors.inkSecondary,
    height: 1.45,
  );

  static const caption = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w400,
    color: KonniColors.inkMuted,
    height: 1.4,
  );

  static const label = TextStyle(
    fontSize: 12.5,
    fontWeight: FontWeight.w600,
    color: KonniColors.ink,
    height: 1.3,
  );
}

/// Builds the unified Material 3 theme for Konni Mart Mini App.
ThemeData buildKonniTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: KonniColors.brand,
    primary: KonniColors.brand,
    onPrimary: Colors.white,
    surface: KonniColors.canvas,
    onSurface: KonniColors.ink,
    error: KonniColors.danger,
  ).copyWith(
    surfaceContainerLowest: KonniColors.canvas,
    surfaceContainerLow: KonniColors.surfaceSubtle,
    surfaceContainer: KonniColors.surfaceMuted,
    outline: KonniColors.border,
    outlineVariant: KonniColors.border,
  );

  const controlBorder = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(KonniRadius.control)),
  );

  final inputBorder = OutlineInputBorder(
    borderRadius: BorderRadius.circular(KonniRadius.control),
    borderSide: const BorderSide(color: KonniColors.border),
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: KonniColors.canvas,
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: KonniSlideFadeTransitionsBuilder(),
        TargetPlatform.iOS: KonniSlideFadeTransitionsBuilder(),
        TargetPlatform.macOS: KonniSlideFadeTransitionsBuilder(),
        TargetPlatform.windows: KonniSlideFadeTransitionsBuilder(),
        TargetPlatform.linux: KonniSlideFadeTransitionsBuilder(),
        TargetPlatform.fuchsia: KonniSlideFadeTransitionsBuilder(),
      },
    ),
    textTheme: const TextTheme(
      titleLarge: TextStyle(
        fontSize: 20,
        fontWeight: FontWeight.w700,
        color: KonniColors.ink,
        letterSpacing: -0.25,
        height: 1.3,
      ),
      titleMedium: TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w700,
        color: KonniColors.ink,
        letterSpacing: -0.1,
        height: 1.35,
      ),
      titleSmall: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        color: KonniColors.ink,
        height: 1.35,
      ),
      bodyLarge: TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w400,
        color: KonniColors.ink,
        height: 1.45,
      ),
      bodyMedium: TextStyle(
        fontSize: 13.5,
        fontWeight: FontWeight.w400,
        color: KonniColors.inkSecondary,
        height: 1.45,
      ),
      bodySmall: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w400,
        color: KonniColors.inkMuted,
        height: 1.4,
      ),
      labelLarge: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        color: KonniColors.ink,
        height: 1.3,
      ),
      labelMedium: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: KonniColors.inkSecondary,
        height: 1.3,
      ),
      labelSmall: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w600,
        color: KonniColors.inkMuted,
        height: 1.25,
      ),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: KonniColors.canvas,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      foregroundColor: KonniColors.ink,
      titleTextStyle: TextStyle(
        color: KonniColors.ink,
        fontSize: 17,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.15,
      ),
    ),
    dividerTheme: const DividerThemeData(
      color: KonniColors.border,
      thickness: 1,
      space: 1,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: const WidgetStatePropertyAll(Colors.white),
      trackColor: WidgetStateProperty.resolveWith((states) =>
          states.contains(WidgetState.selected)
              ? KonniColors.brand
              : KonniColors.borderStrong),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: KonniColors.canvas,
      selectedColor: KonniColors.brandSoft,
      side: const BorderSide(color: KonniColors.border),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(KonniRadius.chip),
      ),
      labelStyle: const TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w600,
        color: KonniColors.ink,
      ),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith((states) =>
          states.contains(WidgetState.selected)
              ? KonniColors.brand
              : Colors.transparent),
      checkColor: const WidgetStatePropertyAll(Colors.white),
      side: const BorderSide(color: KonniColors.inkSubtle, width: 1.5),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(5),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: KonniColors.canvas,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: KonniColors.canvas,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: KonniColors.borderStrong,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(KonniRadius.sheet),
        ),
      ),
      constraints: BoxConstraints(maxWidth: 600),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: KonniColors.ink,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(KonniRadius.card),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: KonniColors.surfaceSubtle,
      border: inputBorder,
      enabledBorder: inputBorder,
      focusedBorder: inputBorder.copyWith(
        borderSide: const BorderSide(color: KonniColors.ink, width: 1.4),
      ),
      errorBorder: inputBorder.copyWith(
        borderSide: const BorderSide(color: KonniColors.danger),
      ),
      focusedErrorBorder: inputBorder.copyWith(
        borderSide: const BorderSide(color: KonniColors.danger, width: 1.4),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      hintStyle: const TextStyle(
        color: KonniColors.inkSubtle,
        fontSize: 13.5,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: KonniColors.brand,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 48),
        shape: controlBorder,
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: KonniColors.ink,
        side: const BorderSide(color: KonniColors.borderStrong),
        minimumSize: const Size(0, 48),
        shape: controlBorder,
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      ),
    ),
  );
}
