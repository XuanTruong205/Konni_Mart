// Material remains available through the Flutter SDK for older toolchains.
// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'account_page.dart';
export 'account_page.dart' show AccountPage, PolicyPage;
import 'api.dart';
import 'catalog.dart';
import 'cart.dart';
export 'cart.dart' show CartPage;
import 'chat_page.dart' show openShopChat;

import 'motion_ui.dart';
import 'notifications_page.dart';
import 'order_history_ui.dart' show OrderGroup;
import 'orders.dart';
import 'purchase_ui.dart';
import 'retained_tabs.dart';
import 'shop.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  const base = String.fromEnvironment(
    'KONNI_API_BASE_URL',
    defaultValue: 'https://konni-mart-admin.vercel.app',
  );
  runApp(KonniMart(shop: Shop(StoreApi(base: base)), showSplash: true));
}

class KonniMart extends StatefulWidget {
  const KonniMart({super.key, required this.shop, this.showSplash = false});
  final bool showSplash;
  final Shop shop;
  @override
  State<KonniMart> createState() => _KonniMartState();
}

class _KonniMartState extends State<KonniMart> with WidgetsBindingObserver {
  Timer? _catalogTimer;
  Timer? _chatUnreadTimer;

  void _startCatalogUpdates() {
    _catalogTimer?.cancel();
    _chatUnreadTimer?.cancel();
    _catalogTimer = Timer.periodic(const Duration(seconds: 45), (_) {
      unawaited(widget.shop.refresh());
    });
    if (!widget.shop.api.base.contains('.example.invalid')) {
      unawaited(widget.shop.refreshChatUnread());
      _chatUnreadTimer = Timer.periodic(const Duration(seconds: 25), (_) {
        unawaited(widget.shop.refreshChatUnread());
      });
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(widget.shop.initialize());
    _startCatalogUpdates();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _startCatalogUpdates();
      unawaited(widget.shop.checkPending());
      unawaited(widget.shop.refresh());
      unawaited(widget.shop.refreshHomeContext());
    } else {
      _catalogTimer?.cancel();
      _chatUnreadTimer?.cancel();
    }
  }

  @override
  void dispose() {
    _catalogTimer?.cancel();
    _chatUnreadTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'KONNI MART',
        debugShowCheckedModeBanner: false,
        scrollBehavior: const MaterialScrollBehavior().copyWith(
          dragDevices: const {
            PointerDeviceKind.touch,
            PointerDeviceKind.mouse,
            PointerDeviceKind.trackpad,
            PointerDeviceKind.stylus,
          },
        ),
        locale: const Locale('vi'),
        supportedLocales: const [Locale('vi'), Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: buildKonniTheme(),
        home: widget.showSplash
            ? _KonniSplashGate(child: StoreShell(shop: widget.shop))
            : StoreShell(shop: widget.shop),
      );
}

class StoreShell extends StatefulWidget {
  const StoreShell({super.key, required this.shop});
  final Shop shop;
  @override
  State<StoreShell> createState() => _StoreShellState();
}

class _StoreShellState extends State<StoreShell> {
  int index = 0;
  final Set<int> _visitedTabs = {0};
  final catalogState = CatalogBrowseState();
  final ValueNotifier<({int seq, OrderGroup group})?> _ordersFilterRequest =
      ValueNotifier(null);
  final GlobalKey _cartFabKey = GlobalKey();
  final ValueNotifier<int> _cartLandingTick = ValueNotifier<int>(0);
  final ValueNotifier<double> _tabProgress = ValueNotifier<double>(0.0);

  @override
  void initState() {
    super.initState();
    widget.shop.onRequestHomeTab = _goHome;
  }

  void _goHome() => _selectTab(0);

  @override
  void dispose() {
    if (identical(widget.shop.onRequestHomeTab, _goHome)) {
      widget.shop.onRequestHomeTab = null;
    }
    _ordersFilterRequest.dispose();
    _cartLandingTick.dispose();
    _tabProgress.dispose();
    super.dispose();
  }

  void _openOrders([OrderGroup? group]) {
    if (group != null) {
      final nextSeq = (_ordersFilterRequest.value?.seq ?? 0) + 1;
      _ordersFilterRequest.value = (seq: nextSeq, group: group);
    }
    _selectTab(3);
  }

  void _prepareTab(int value) {
    if (_visitedTabs.contains(value)) return;
    setState(() => _visitedTabs.add(value));
  }

  void _selectTab(int value) {
    if (index == value) return;
    HapticFeedback.selectionClick();
    setState(() {
      _visitedTabs.add(value);
      index = value;
    });
  }

  void browse({String categoryId = '', bool offers = false}) => setState(() {
        catalogState.open(category: categoryId, sale: offers);
        _visitedTabs.add(1);
        index = 1;
      });

  @override
  Widget build(BuildContext context) {
    final shop = widget.shop;
    return ListenableBuilder(
        listenable: shop,
        builder: (context, _) {
          final catalog = shop.catalog;
          final notificationCount = shop.unreadNotificationCount;

          final memberName = str(
            shop.memberCustomer?['name'] ?? shop.memberCustomer?['fullName'],
          ).trim();
          final initials = _buildInitials(memberName);
          final zoneLabel = str(shop.deliveryPreference?['name']).trim();

          return KonniCartFlightScope(
            cartFabKey: _cartFabKey,
            landingTick: _cartLandingTick,
            child: Scaffold(
            backgroundColor: KonniColors.canvas,
            extendBody: true,
            appBar: AppBar(
              toolbarHeight: 58,
              automaticallyImplyLeading: false,
              titleSpacing: 16,
              backgroundColor: KonniColors.canvas,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              scrolledUnderElevation: 0,
              title: InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: () => _selectTab(4),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 32,
                        height: 32,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: KonniColors.surfaceMuted,
                        ),
                        padding: const EdgeInsets.all(2),
                        child: ClipOval(
                          child: Image.asset(
                            'assets/konni-mart-logo.jpg',
                            width: 28,
                            height: 28,
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                      const SizedBox(width: 9),
                      Flexible(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (zoneLabel.isNotEmpty)
                              Text(
                                zoneLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  height: 1.1,
                                  fontWeight: FontWeight.w500,
                                  color: KonniColors.inkMuted,
                                ),
                              ),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  child: Text(
                                    catalog?.storeName ?? 'KONNI MART',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 15.5,
                                      color: KonniColors.ink,
                                      letterSpacing: -0.2,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 2),
                                const Icon(
                                  Icons.keyboard_arrow_down_rounded,
                                  size: 18,
                                  color: KonniColors.brand,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                _HeaderCircleAction(
                  tooltip: 'Chat tư vấn',
                  badgeCount: shop.unreadChatCount,
                  icon: Icons.chat_bubble_outline_rounded,
                  onTap: () => openShopChat(context, shop),
                ),
                _HeaderCircleAction(
                  tooltip: 'Thông báo',
                  badgeCount: notificationCount,
                  icon: Icons.notifications_none_rounded,
                  onTap: () => Navigator.push<void>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => NotificationsPage(
                        shop: shop,
                        onOpenOrders: _openOrders,
                        onOpenCart: () => _selectTab(2),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(left: 2, right: 12),
                  child: Center(
                    child: InkWell(
                      key: const ValueKey('konni-header-avatar'),
                      customBorder: const CircleBorder(),
                      onTap: () => _selectTab(4),
                      child: ConstrainedBox(
                        constraints:
                            const BoxConstraints(minWidth: 40, minHeight: 44),
                        child: Center(
                          child: Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: initials.isNotEmpty
                                  ? KonniColors.brandHero
                                  : KonniColors.surfaceMuted,
                            ),
                            alignment: Alignment.center,
                            child: initials.isNotEmpty
                                ? Text(
                                    initials,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white,
                                      letterSpacing: 0.2,
                                    ),
                                  )
                                : const Icon(
                                    Icons.person_outline_rounded,
                                    size: 18,
                                    color: KonniColors.ink,
                                  ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            body: SafeArea(
                top: false,
                bottom: false,
                child: RetainedTabView(
                  index: index,
                  pagePosition: _tabProgress,
                  onPrepareIndex: _prepareTab,
                  onIndexChanged: _selectTab,
                  children: [
                    RepaintBoundary(
                      child: _visitedTabs.contains(0)
                          ? HomePage(shop: shop, onBrowse: browse)
                          : const SizedBox.shrink(),
                    ),
                    RepaintBoundary(
                      child: _visitedTabs.contains(1)
                          ? CatalogPage(
                              key: ValueKey(catalogState.revision),
                              shop: shop,
                              state: catalogState)
                          : const SizedBox.shrink(),
                    ),
                    RepaintBoundary(
                      child: _visitedTabs.contains(2)
                          ? CartPage(shop: shop, browse: browse)
                          : const SizedBox.shrink(),
                    ),
                    RepaintBoundary(
                      child: _visitedTabs.contains(3)
                          ? (shop.restoring
                              ? const Center(child: CircularProgressIndicator())
                              : Center(
                                  child: ConstrainedBox(
                                    constraints:
                                        const BoxConstraints(maxWidth: 600),
                                    child: OrdersPage(
                                        shop: shop, browse: () => browse(), requestedFilter: _ordersFilterRequest),
                                  ),
                                ))
                          : const SizedBox.shrink(),
                    ),
                    RepaintBoundary(
                      child: _visitedTabs.contains(4)
                          ? AccountPage(
                              shop: shop,
                              onOpenOrders: _openOrders,
                            )
                          : const SizedBox.shrink(),
                    ),
                  ],
                )),
            bottomNavigationBar: _KonniBottomNav(
              currentIndex: index,
              tabProgress: _tabProgress,
              cartCount: shop.count,
              cartFabKey: _cartFabKey,
              landingTick: _cartLandingTick,
              onPrepare: _prepareTab,
              onSelect: _selectTab,
            ),
          ),
          );
        });
  }
}

String _buildInitials(String fullName) {
  final parts = fullName
      .trim()
      .split(RegExp(r'\s+'))
      .where((p) => p.isNotEmpty)
      .toList();
  if (parts.isEmpty) return '';
  if (parts.length == 1) {
    final word = parts.first;
    return (word.length >= 2 ? word.substring(0, 2) : word).toUpperCase();
  }
  final first = parts.first.characters.first;
  final last = parts.last.characters.first;
  return '$first$last'.toUpperCase();
}

class _HeaderCircleAction extends StatelessWidget {
  const _HeaderCircleAction({
    required this.tooltip,
    required this.badgeCount,
    required this.icon,
    required this.onTap,
  });

  final String tooltip;
  final int badgeCount;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      constraints: const BoxConstraints(minWidth: 42, minHeight: 44),
      padding: const EdgeInsets.symmetric(horizontal: 3),
      onPressed: onTap,
      icon: Container(
        width: 34,
        height: 34,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          color: KonniColors.surfaceMuted,
        ),
        alignment: Alignment.center,
        child: Badge(
          isLabelVisible: badgeCount > 0,
          backgroundColor: KonniColors.brand,
          label: Text('$badgeCount'),
          child: Icon(icon, size: 19, color: KonniColors.ink),
        ),
      ),
    );
  }
}

class _KonniBottomNav extends StatefulWidget {
  const _KonniBottomNav({
    required this.currentIndex,
    required this.tabProgress,
    required this.cartCount,
    required this.cartFabKey,
    required this.landingTick,
    required this.onPrepare,
    required this.onSelect,
  });

  final int currentIndex;
  final ValueNotifier<double> tabProgress;
  final int cartCount;
  final GlobalKey cartFabKey;
  final ValueNotifier<int> landingTick;
  final ValueChanged<int> onPrepare;
  final ValueChanged<int> onSelect;

  static const _pillItems = <({
    int tabIndex,
    IconData icon,
    IconData activeIcon,
    String label,
  })>[
    (
      tabIndex: 0,
      icon: Icons.home_outlined,
      activeIcon: Icons.home_rounded,
      label: 'Trang chủ',
    ),
    (
      tabIndex: 1,
      icon: Icons.grid_view_outlined,
      activeIcon: Icons.grid_view_rounded,
      label: 'Danh mục',
    ),
    (
      tabIndex: 3,
      icon: Icons.receipt_long_outlined,
      activeIcon: Icons.receipt_long_rounded,
      label: 'Đơn hàng',
    ),
    (
      tabIndex: 4,
      icon: Icons.person_outline_rounded,
      activeIcon: Icons.person_rounded,
      label: 'Tài khoản',
    ),
  ];

  /// Maps continuous PageView position (`0.0 .. 4.0`, where `2` is the Cart FAB)
  /// onto `(pillSlot: 0.0 .. 3.0, pillOpacity: 0.0 .. 1.0)`.
  static ({double slot, double opacity}) _resolvePillMetrics(double page) {
    final p = page.clamp(0.0, 4.0);
    if (p <= 1.0) {
      return (slot: p, opacity: 1.0);
    }
    if (p < 2.0) {
      final t = p - 1.0; // 1 -> 2 (sliding from Danh mục into Cart)
      return (slot: 1.0 + 0.5 * t, opacity: (1.0 - t).clamp(0.0, 1.0));
    }
    if (p == 2.0) {
      return (slot: 1.5, opacity: 0.0);
    }
    if (p < 3.0) {
      final t = p - 2.0; // 2 -> 3 (sliding from Cart into Đơn hàng)
      return (slot: 1.5 + 0.5 * t, opacity: t.clamp(0.0, 1.0));
    }
    // 3 -> 4 (Đơn hàng <-> Tài khoản)
    return (slot: p - 1.0, opacity: 1.0);
  }

  @override
  State<_KonniBottomNav> createState() => _KonniBottomNavState();
}

class _KonniBottomNavState extends State<_KonniBottomNav>
    with SingleTickerProviderStateMixin {
  late final AnimationController _impactCtrl;
  double? _scrubSlot;
  double? _scrubDownRawSlot;
  int? _scrubDownActiveSlot;
  int? _scrubPointer;
  Offset? _scrubDownLocal;
  Timer? _scrubHoldTimer;
  int? _lastScrubTab;
  bool _isScrubbing = false;
  bool _scrubMoved = false;
  bool _scrubOverCart = false;
  bool _suppressTap = false;

  static const double _cartFabSize = 58.0;
  static const double _barGap = 10.0;
  static const double _pillInnerPad = 5.0;
  static const double _scrubStartSlop = 6.0;
  static const Duration _scrubHoldDelay = Duration(milliseconds: 140);

  @override
  void initState() {
    super.initState();
    _impactCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 360),
    );
    widget.landingTick.addListener(_onCartLanding);
  }

  @override
  void didUpdateWidget(covariant _KonniBottomNav oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.landingTick != widget.landingTick) {
      oldWidget.landingTick.removeListener(_onCartLanding);
      widget.landingTick.addListener(_onCartLanding);
    }
  }

  void _onCartLanding() {
    if (!mounted || MediaQuery.disableAnimationsOf(context)) return;
    _impactCtrl.forward(from: 0.0);
  }

  int? _activePillSlot() {
    final items = _KonniBottomNav._pillItems;
    for (var i = 0; i < items.length; i++) {
      if (items[i].tabIndex == widget.currentIndex) return i;
    }
    return null;
  }

  double _unclampedSlotForDx(
      double localDx, double pillInnerWidth, int slotCount) {
    final slotWidth = pillInnerWidth / slotCount;
    final innerDx = (localDx - _pillInnerPad).clamp(0.0, pillInnerWidth);
    return (innerDx - slotWidth * 0.5) / slotWidth;
  }

  void _handleBarPointerDown(PointerDownEvent event, double totalBarWidth) {
    if (_scrubPointer != null) return;
    _scrubPointer = event.pointer;
    _scrubDownLocal = event.localPosition;
    _scrubMoved = false;
    _suppressTap = false;

    final pillOuterWidth = totalBarWidth - _cartFabSize - _barGap;
    final pillInnerWidth = pillOuterWidth - _pillInnerPad * 2;
    final slotCount = _KonniBottomNav._pillItems.length;
    final activeSlot = _activePillSlot();

    // Record touch-down inside the currently active pill slot so dragging the
    // indicator capsule tracks 1:1 with the finger even when grabbed off-center.
    _scrubDownRawSlot = null;
    _scrubDownActiveSlot = null;
    if (activeSlot != null &&
        pillInnerWidth > 0 &&
        event.localPosition.dx < pillOuterWidth) {
      final slotWidth = pillInnerWidth / slotCount;
      final slotLeft = _pillInnerPad + activeSlot * slotWidth;
      final slotRight = slotLeft + slotWidth;
      if (event.localPosition.dx >= slotLeft - 4 &&
          event.localPosition.dx <= slotRight + 4) {
        _scrubDownRawSlot = _unclampedSlotForDx(
            event.localPosition.dx, pillInnerWidth, slotCount);
        _scrubDownActiveSlot = activeSlot;
      }
    }

    _scrubHoldTimer?.cancel();
    _scrubHoldTimer = Timer(_scrubHoldDelay, () {
      if (!mounted || _scrubPointer == null || _scrubDownLocal == null) return;
      if (!_isScrubbing) {
        _updateScrubAt(_scrubDownLocal!.dx, totalBarWidth);
      }
    });
  }

  void _handleBarPointerMove(PointerMoveEvent event, double totalBarWidth) {
    if (event.pointer != _scrubPointer) return;
    final down = _scrubDownLocal;
    if (down != null) {
      final dx = (event.localPosition.dx - down.dx).abs();
      final dy = (event.localPosition.dy - down.dy).abs();
      if (!_scrubMoved) {
        if (dx < _scrubStartSlop && (dx + dy * 0.35) < _scrubStartSlop) {
          return;
        }
        _scrubMoved = true;
        _suppressTap = true;
        _scrubHoldTimer?.cancel();
      }
    }
    _updateScrubAt(event.localPosition.dx, totalBarWidth);
  }

  void _handleBarPointerUp(PointerUpEvent event) {
    if (event.pointer != _scrubPointer) return;
    _scrubHoldTimer?.cancel();
    _scrubPointer = null;
    _scrubDownLocal = null;
    final shouldSuppressTap = _scrubMoved;
    _endScrub();
    if (shouldSuppressTap) {
      _suppressTap = true;
      scheduleMicrotask(() {
        if (mounted) {
          _suppressTap = false;
        }
      });
    }
  }

  void _handleBarPointerCancel(PointerCancelEvent event) {
    if (event.pointer != _scrubPointer) return;
    _scrubHoldTimer?.cancel();
    _scrubPointer = null;
    _scrubDownLocal = null;
    _suppressTap = false;
    _endScrub();
  }

  void _updateScrubAt(double localDx, double totalBarWidth) {
    final pillOuterWidth = totalBarWidth - _cartFabSize - _barGap;
    final pillInnerWidth = pillOuterWidth - _pillInnerPad * 2;
    if (pillInnerWidth <= 0) return;

    final slotCount = _KonniBottomNav._pillItems.length;
    final overCart = localDx >= pillOuterWidth + _barGap * 0.4;

    if (overCart) {
      // Clear initial pill grab offset once thumb crosses onto the detached Cart FAB
      _scrubDownRawSlot = null;
      _scrubDownActiveSlot = null;
      setState(() {
        _isScrubbing = true;
        _scrubOverCart = true;
        _scrubSlot = (slotCount - 1).toDouble();
      });
      if (_lastScrubTab != 2) {
        _lastScrubTab = 2;
        widget.onPrepare(2);
        if (widget.currentIndex != 2) {
          widget.onSelect(2);
        }
      }
      return;
    }

    final rawFingerUnclamped =
        _unclampedSlotForDx(localDx, pillInnerWidth, slotCount);
    final slotWidth = pillInnerWidth / slotCount;
    final fingerSlotIndex =
        ((localDx - _pillInnerPad) / slotWidth).floor().clamp(0, slotCount - 1);
    final double rawSlot;
    if (_scrubDownRawSlot != null && _scrubDownActiveSlot != null) {
      final deltaSlots = rawFingerUnclamped - _scrubDownRawSlot!;
      final relativeSlot = _scrubDownActiveSlot! + deltaSlots;
      final clampedFinger =
          rawFingerUnclamped.clamp(0.0, (slotCount - 1).toDouble());
      // Use whichever advances further in the drag direction so both:
      // 1) grabbing the left edge of the active pill and dragging +0.75 slot switches tab, AND
      // 2) grabbing the right edge of the active pill and dragging 15px across the slot divider
      //    into the neighbor slot immediately lands inside that neighbor slot!
      if (deltaSlots >= 0) {
        final minTarget = fingerSlotIndex > _scrubDownActiveSlot!
            ? (fingerSlotIndex - 0.35).clamp(0.0, (slotCount - 1).toDouble())
            : 0.0;
        rawSlot = [relativeSlot, clampedFinger, minTarget]
            .reduce((a, b) => a > b ? a : b)
            .clamp(0.0, (slotCount - 1).toDouble());
      } else {
        final maxTarget = fingerSlotIndex < _scrubDownActiveSlot!
            ? (fingerSlotIndex + 0.35).clamp(0.0, (slotCount - 1).toDouble())
            : (slotCount - 1).toDouble();
        rawSlot = [relativeSlot, clampedFinger, maxTarget]
            .reduce((a, b) => a < b ? a : b)
            .clamp(0.0, (slotCount - 1).toDouble());
      }
    } else {
      rawSlot = rawFingerUnclamped.clamp(0.0, (slotCount - 1).toDouble());
    }
    final nearestSlot = rawSlot.round().clamp(0, slotCount - 1);
    final targetTab = _KonniBottomNav._pillItems[nearestSlot].tabIndex;

    setState(() {
      _isScrubbing = true;
      _scrubOverCart = false;
      _scrubSlot = rawSlot;
    });

    if (_lastScrubTab != targetTab) {
      _lastScrubTab = targetTab;
      widget.onPrepare(targetTab);
      if (targetTab != widget.currentIndex) {
        widget.onSelect(targetTab);
      }
    }
  }

  void _endScrub() {
    _scrubHoldTimer?.cancel();
    _scrubDownRawSlot = null;
    _scrubDownActiveSlot = null;
    _scrubMoved = false;
    if (!_isScrubbing && _scrubSlot == null) return;
    final slotCount = _KonniBottomNav._pillItems.length;
    final targetTab = _scrubOverCart
        ? 2
        : _KonniBottomNav
            ._pillItems[(_scrubSlot ?? 0.0).round().clamp(0, slotCount - 1)]
            .tabIndex;
    setState(() {
      _isScrubbing = false;
      _scrubOverCart = false;
      _scrubSlot = null;
      _lastScrubTab = null;
    });
    if (targetTab != widget.currentIndex) {
      widget.onSelect(targetTab);
    }
  }

  @override
  void dispose() {
    _scrubHoldTimer?.cancel();
    widget.landingTick.removeListener(_onCartLanding);
    _impactCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: [0.0, 0.42, 1.0],
          colors: [
            Color(0x00ffffff),
            Color(0xd9ffffff),
            Color(0xfcffffff),
          ],
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: SizedBox(
                height: 58,
                child: ValueListenableBuilder<double>(
                  valueListenable: widget.tabProgress,
                  builder: (context, livePage, _) {
                    final cartProximity =
                        (1.0 - (livePage - 2.0).abs()).clamp(0.0, 1.0);
                    final effectiveCartProximity = _isScrubbing
                        ? (_scrubOverCart ? 1.0 : 0.0)
                        : cartProximity;
                    final cartSelected = _isScrubbing
                        ? _scrubOverCart
                        : (widget.currentIndex == 2 || cartProximity > 0.55);
                    final metrics = _isScrubbing && _scrubSlot != null
                        ? (
                            slot: _scrubSlot!,
                            opacity: _scrubOverCart ? 0.0 : 1.0,
                          )
                        : _KonniBottomNav._resolvePillMetrics(livePage);

                    final Row barRow = Row(
                      key: const ValueKey('konni-bottom-bar-row'),
                      children: [
                        Expanded(
                          child: DecoratedBox(
                            key: const ValueKey('konni-nav-pill-bar'),
                            decoration: BoxDecoration(
                              color: const Color(0xfaffffff),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: const Color(0x14111827),
                                width: 1,
                              ),
                              boxShadow: const [
                                BoxShadow(
                                  color: Color(0x1c111827),
                                  blurRadius: 24,
                                  offset: Offset(0, 8),
                                ),
                                BoxShadow(
                                  color: Color(0x08111827),
                                  blurRadius: 6,
                                  offset: Offset(0, 2),
                                ),
                              ],
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 5, vertical: 5),
                              child: LayoutBuilder(
                                builder: (context, pillConstraints) {
                                  final slotCount =
                                      _KonniBottomNav._pillItems.length;
                                  final maxW = pillConstraints.maxWidth;
                                  final slotWidth = maxW / slotCount;
                                  final alignX = slotCount <= 1
                                      ? 0.0
                                      : -1.0 +
                                          (2.0 * metrics.slot) /
                                              (slotCount - 1);

                                  return RepaintBoundary(
                                    child: Stack(
                                      children: [
                                        // Continuous finger-tracking indicator pill (alpha-baked, zero saveLayer)
                                        Align(
                                          alignment: Alignment(alignX, 0),
                                          child: AnimatedScale(
                                            scale: _isScrubbing && !reduceMotion
                                                ? 1.04
                                                : 1.0,
                                            duration: reduceMotion
                                                ? Duration.zero
                                                : KonniMotion.fast,
                                            curve: KonniMotion.curve,
                                            child: SizedBox(
                                              width: slotWidth,
                                              height: double.infinity,
                                              child: DecoratedBox(
                                                decoration: BoxDecoration(
                                                  color: KonniColors.brandSoft
                                                      .withValues(
                                                          alpha: metrics.opacity
                                                              .clamp(0.0, 1.0)),
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                          999),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      Row(
                                        children: List.generate(slotCount,
                                            (slotIdx) {
                                          final item = _KonniBottomNav
                                              ._pillItems[slotIdx];
                                          final activeWeight = metrics
                                                  .opacity *
                                              (1.0 -
                                                      (metrics.slot - slotIdx)
                                                          .abs())
                                                  .clamp(0.0, 1.0);
                                          final selected = _isScrubbing
                                              ? (!_scrubOverCart &&
                                                  activeWeight >= 0.5)
                                              : (widget.currentIndex ==
                                                      item.tabIndex ||
                                                  activeWeight >= 0.55);
                                          final color = Color.lerp(
                                                KonniColors.inkMuted,
                                                KonniColors.brand,
                                                activeWeight,
                                              ) ??
                                              (selected
                                                  ? KonniColors.brand
                                                  : KonniColors.inkMuted);
                                          final iconScale = reduceMotion
                                              ? 1.0
                                              : 1.0 + 0.12 * activeWeight;

                                          return Expanded(
                                            child: Semantics(
                                              selected: selected,
                                              button: true,
                                              label: item.label,
                                              child: Material(
                                                color: Colors.transparent,
                                                child: InkWell(
                                                  key: ValueKey(
                                                      'konni-nav-${item.tabIndex}'),
                                                  onTap: () {
                                                    if (_suppressTap) return;
                                                    widget.onSelect(
                                                        item.tabIndex);
                                                  },
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                          999),
                                                  splashColor:
                                                      KonniColors.brandSoft,
                                                  highlightColor: KonniColors
                                                      .brandSoft
                                                      .withValues(
                                                          alpha: 0.35),
                                                  child: Padding(
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                        horizontal: 2,
                                                        vertical: 4),
                                                    child: Column(
                                                      mainAxisAlignment:
                                                          MainAxisAlignment
                                                              .center,
                                                      children: [
                                                        Transform.scale(
                                                          scale: iconScale,
                                                          child: Icon(
                                                            selected
                                                                ? item
                                                                    .activeIcon
                                                                : item.icon,
                                                            size: 21,
                                                            color: color,
                                                          ),
                                                        ),
                                                        const SizedBox(
                                                            height: 1.5),
                                                        Text(
                                                          item.label,
                                                          maxLines: 1,
                                                          overflow:
                                                              TextOverflow
                                                                  .ellipsis,
                                                          style: TextStyle(
                                                            fontSize: 10.5,
                                                            height: 1.1,
                                                            fontWeight: selected
                                                                ? FontWeight
                                                                    .w700
                                                                : FontWeight
                                                                    .w500,
                                                            color: color,
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          );
                                        }),
                                      ),
                                    ],
                                  ),
                                );
                                },
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Semantics(
                          label: 'Giỏ hàng',
                          button: true,
                          selected: cartSelected,
                          child: Tooltip(
                            message: 'Giỏ hàng',
                            child: KonniSpringTap(
                              pressScale: 0.92,
                              child: AnimatedBuilder(
                                animation: _impactCtrl,
                                builder: (_, child) {
                                  final t = _impactCtrl.value;
                                  double sx =
                                      1.0 + 0.05 * effectiveCartProximity;
                                  double sy = sx;
                                  if (t > 0 && t < 1) {
                                    // Squash & stretch landing bounce when Fly-to-Cart arrives
                                    final wave = t < 0.35
                                        ? (t / 0.35)
                                        : (1.0 - (t - 0.35) / 0.65);
                                    sx *= 1.0 + 0.22 * wave;
                                    sy *= 1.0 +
                                        (t < 0.35 ? -0.14 : 0.16) * wave;
                                  }
                                  return Transform(
                                    alignment: Alignment.center,
                                    transform:
                                        Matrix4.diagonal3Values(sx, sy, 1.0),
                                    child: child,
                                  );
                                },
                                child: Material(
                                  key: widget.cartFabKey,
                                  color: Color.lerp(
                                        KonniColors.brand,
                                        KonniColors.brandHero,
                                        effectiveCartProximity,
                                      ) ??
                                      KonniColors.brand,
                                  shape: const CircleBorder(),
                                  elevation: 0,
                                  shadowColor: const Color(0x3dc8102e),
                                  child: DecoratedBox(
                                    decoration: const BoxDecoration(
                                      shape: BoxShape.circle,
                                      boxShadow: [
                                        BoxShadow(
                                          color: Color(0x3dc8102e),
                                          blurRadius: 18,
                                          offset: Offset(0, 7),
                                        ),
                                      ],
                                    ),
                                    child: InkWell(
                                      key: const ValueKey('konni-nav-2'),
                                      customBorder: const CircleBorder(),
                                      onTap: () {
                                        if (_suppressTap) return;
                                        widget.onSelect(2);
                                      },
                                      child: SizedBox(
                                        width: 58,
                                        height: 58,
                                        child: Center(
                                          child: DuoBadgeBounce(
                                            count: widget.cartCount,
                                            child: Badge(
                                              isLabelVisible:
                                                  widget.cartCount > 0,
                                              backgroundColor: Colors.white,
                                              textColor: KonniColors.brand,
                                              label: Text(
                                                '${widget.cartCount}',
                                                style: const TextStyle(
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                              child: const Icon(
                                                Icons.shopping_cart_rounded,
                                                size: 22,
                                                color: Colors.white,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    );

                    return LayoutBuilder(
                      builder: (context, barConstraints) {
                        final totalW = barConstraints.maxWidth;
                        return Listener(
                          behavior: HitTestBehavior.opaque,
                          onPointerDown: (e) => _handleBarPointerDown(e, totalW),
                          onPointerMove: (e) => _handleBarPointerMove(e, totalW),
                          onPointerUp: _handleBarPointerUp,
                          onPointerCancel: _handleBarPointerCancel,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            dragStartBehavior: DragStartBehavior.down,
                            onHorizontalDragStart: (details) =>
                                _updateScrubAt(details.localPosition.dx, totalW),
                            onHorizontalDragUpdate: (details) =>
                                _updateScrubAt(details.localPosition.dx, totalW),
                            onHorizontalDragEnd: (_) => _endScrub(),
                            onHorizontalDragCancel: _endScrub,
                            child: barRow,
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _KonniSplashGate extends StatefulWidget {
  const _KonniSplashGate({required this.child});
  final Widget child;

  @override
  State<_KonniSplashGate> createState() => _KonniSplashGateState();
}

class _KonniSplashGateState extends State<_KonniSplashGate>
    with SingleTickerProviderStateMixin {
  late final AnimationController _timelineCtrl;
  late final Animation<double> _scaleAnim;
  late final Animation<Offset> _glideInAnim;
  late final Animation<double> _titleFade;
  late final Animation<Offset> _titleSlide;
  late final Animation<double> _subFade;
  late final Animation<Offset> _subSlide;
  late final Animation<double> _overlayFade;
  late final Animation<Offset> _logoExitSlide;
  late final Animation<Offset> _titleExitSlide;
  bool _started = false;
  bool _exiting = false;
  bool _removed = false;

  @override
  void initState() {
    super.initState();
    _timelineCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1520),
    )
      ..addListener(() {
        final nextExiting = _timelineCtrl.value >= 0.74;
        if (nextExiting != _exiting && mounted) {
          setState(() => _exiting = nextExiting);
        }
      })
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted) {
          setState(() => _removed = true);
        }
      });

    _scaleAnim = Tween<double>(begin: 0.82, end: 1.0).animate(
      CurvedAnimation(
        parent: _timelineCtrl,
        curve: const Interval(0.0, 0.38, curve: KonniMotion.spring),
      ),
    );
    _glideInAnim = Tween<Offset>(
      begin: const Offset(-0.36, 0),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _timelineCtrl,
        curve: const Interval(0.0, 0.40, curve: KonniMotion.spring),
      ),
    );
    _titleFade = CurvedAnimation(
      parent: _timelineCtrl,
      curve: const Interval(0.14, 0.40, curve: Curves.easeOut),
    );
    _titleSlide = Tween<Offset>(
      begin: const Offset(0, 0.28),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _timelineCtrl,
        curve: const Interval(0.14, 0.42, curve: KonniMotion.curve),
      ),
    );
    _subFade = CurvedAnimation(
      parent: _timelineCtrl,
      curve: const Interval(0.24, 0.50, curve: Curves.easeOut),
    );
    _subSlide = Tween<Offset>(
      begin: const Offset(0, 0.24),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _timelineCtrl,
        curve: const Interval(0.24, 0.52, curve: KonniMotion.curve),
      ),
    );
    // Smooth accelerating exit (00:02) — zero AnimatedOpacity saveLayer, zero easeInBack.
    _overlayFade = Tween<double>(begin: 1.0, end: 0.0).animate(
      CurvedAnimation(
        parent: _timelineCtrl,
        curve: const Interval(0.76, 1.0, curve: Curves.easeInCubic),
      ),
    );
    _logoExitSlide = Tween<Offset>(
      begin: Offset.zero,
      end: const Offset(0.55, 0),
    ).animate(
      CurvedAnimation(
        parent: _timelineCtrl,
        curve: const Interval(0.74, 1.0, curve: Curves.easeInCubic),
      ),
    );
    _titleExitSlide = Tween<Offset>(
      begin: Offset.zero,
      end: const Offset(0, -0.18),
    ).animate(
      CurvedAnimation(
        parent: _timelineCtrl,
        curve: const Interval(0.74, 1.0, curve: Curves.easeInCubic),
      ),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (reduceMotion) {
      if (_timelineCtrl.isAnimating) {
        _timelineCtrl.stop();
      }
      _removed = true;
      return;
    }
    if (!_started && !_removed) {
      _started = true;
      _timelineCtrl.forward();
    }
  }

  @override
  void dispose() {
    _timelineCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final showOverlay = !_removed && !reduceMotion;
    return Stack(
      children: [
        widget.child,
        if (showOverlay)
          Positioned.fill(
            child: IgnorePointer(
              ignoring: _exiting,
              child: RepaintBoundary(
                child: FadeTransition(
                  opacity: _overlayFade,
                  child: ColoredBox(
                    color: KonniColors.canvas,
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.all(28),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // Glide-in (00:00) + gentle idle bob + accelerating right exit (00:02)
                            SlideTransition(
                              position: _logoExitSlide,
                              child: SlideTransition(
                                position: _glideInAnim,
                                child: ScaleTransition(
                                  scale: _scaleAnim,
                                  child: AnimatedBuilder(
                                    animation: _timelineCtrl,
                                    builder: (_, logo) {
                                      final t = _timelineCtrl.value;
                                      final bob = t > 0.42 && t < 0.72
                                          ? -5.5 *
                                              math.sin(
                                                ((t - 0.42) / 0.30) * math.pi,
                                              )
                                          : 0.0;
                                      return Transform.translate(
                                        offset: Offset(0, bob),
                                        child: logo,
                                      );
                                    },
                                    child: _splashLogo(),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 22),
                            SlideTransition(
                              position: _titleExitSlide,
                              child: FadeTransition(
                                opacity: _titleFade,
                                child: SlideTransition(
                                  position: _titleSlide,
                                  child: _splashTitle(),
                                ),
                              ),
                            ),
                            const SizedBox(height: 7),
                            SlideTransition(
                              position: _titleExitSlide,
                              child: FadeTransition(
                                opacity: _subFade,
                                child: SlideTransition(
                                  position: _subSlide,
                                  child: _splashSub(),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _splashLogo() => Container(
        width: 132,
        height: 132,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          color: KonniColors.surfaceStage,
        ),
        alignment: Alignment.center,
        child: Container(
          width: 102,
          height: 102,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white,
            boxShadow: [
              BoxShadow(
                color: Color(0x18c8102e),
                blurRadius: 28,
                offset: Offset(0, 10),
              ),
            ],
          ),
          padding: const EdgeInsets.all(5),
          child: ClipOval(
            child: Image.asset(
              'assets/konni-mart-logo.jpg',
              width: 92,
              height: 92,
              fit: BoxFit.cover,
            ),
          ),
        ),
      );

  Widget _splashTitle() => const Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: 'Konni ',
              style: TextStyle(color: KonniColors.ink),
            ),
            TextSpan(
              text: 'Mart.',
              style: TextStyle(color: KonniColors.brand),
            ),
          ],
        ),
        style: TextStyle(
          fontSize: 30,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.7,
          height: 1.1,
          decoration: TextDecoration.none,
        ),
      );

  Widget _splashSub() => const Text(
        'Hàng nội địa Nhật · Mẹ & Bé chính hãng',
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w500,
          color: KonniColors.inkMuted,
          letterSpacing: -0.1,
          decoration: TextDecoration.none,
        ),
      );
}
