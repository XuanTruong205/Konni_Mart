// Material remains available through the Flutter SDK for older toolchains.
// ignore_for_file: deprecated_member_use
import 'dart:async';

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

import 'motion_ui.dart' hide KonniMotion;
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
    super.dispose();
  }

  void _openOrders([OrderGroup? group]) {
    if (group != null) {
      final nextSeq = (_ordersFilterRequest.value?.seq ?? 0) + 1;
      _ordersFilterRequest.value = (seq: nextSeq, group: group);
    }
    _selectTab(3);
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

          return Scaffold(
            backgroundColor: KonniColors.canvas,
            appBar: AppBar(
              toolbarHeight: 56,
              automaticallyImplyLeading: false,
              titleSpacing: 16,
              backgroundColor: KonniColors.canvas,
              bottom: const PreferredSize(
                preferredSize: Size.fromHeight(1),
                child: Divider(
                  height: 1,
                  thickness: 1,
                  color: KonniColors.border,
                ),
              ),
              title: Row(children: [
                Container(
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: KonniColors.border),
                    color: KonniColors.canvas,
                  ),
                  child: ClipOval(
                      child: Image.asset('assets/konni-mart-logo.jpg',
                          width: 30, height: 30, fit: BoxFit.cover)),
                ),
                const SizedBox(width: 9),
                Flexible(
                    child: Text(catalog?.storeName ?? 'KONNI MART',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 17,
                            color: KonniColors.brand,
                            letterSpacing: 0.3,
                            fontWeight: FontWeight.w700))),
              ]),
              actions: [
                IconButton(
                    tooltip: 'Chat tư vấn',
                    constraints:
                        const BoxConstraints(minWidth: 44, minHeight: 44),
                    icon: Badge(
                      isLabelVisible: shop.unreadChatCount > 0,
                      backgroundColor: KonniColors.brand,
                      label: Text('${shop.unreadChatCount}'),
                      child: const Icon(Icons.chat_bubble_outline_rounded,
                          color: KonniColors.ink),
                    ),
                    onPressed: () => openShopChat(context, shop)),
                IconButton(
                    tooltip: 'Thông báo',
                    constraints:
                        const BoxConstraints(minWidth: 44, minHeight: 44),
                    icon: Badge(
                      isLabelVisible: notificationCount > 0,
                      backgroundColor: KonniColors.brand,
                      label: Text('$notificationCount'),
                      child: const Icon(Icons.notifications_none_rounded,
                          color: KonniColors.ink),
                    ),
                    onPressed: () => Navigator.push<void>(
                        context,
                        MaterialPageRoute(
                            builder: (_) => NotificationsPage(
                                  shop: shop,
                                  onOpenOrders: _openOrders,
                                  onOpenCart: () => _selectTab(2),
                                )))),
                const SizedBox(width: 4),
              ],
            ),
            body: SafeArea(
                top: false,
                child: RetainedTabView(
                  index: index,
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
              cartCount: shop.count,
              onSelect: _selectTab,
            ),
          );
        });
  }
}

class _KonniBottomNav extends StatelessWidget {
  const _KonniBottomNav({
    required this.currentIndex,
    required this.cartCount,
    required this.onSelect,
  });

  final int currentIndex;
  final int cartCount;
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

  @override
  Widget build(BuildContext context) {
    final cartSelected = currentIndex == 2;
    return ColoredBox(
      color: KonniColors.canvas,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: SizedBox(
                height: 56,
                child: Row(
                  children: [
                    Expanded(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: KonniColors.canvas,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: KonniColors.border),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x14111827),
                              blurRadius: 16,
                              offset: Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 4, vertical: 4),
                          child: Row(
                            children: _pillItems.map((item) {
                              final selected = currentIndex == item.tabIndex;
                              final color = selected
                                  ? KonniColors.brand
                                  : KonniColors.inkMuted;
                              return Expanded(
                                child: Semantics(
                                  selected: selected,
                                  button: true,
                                  label: item.label,
                                  child: InkWell(
                                    key: ValueKey('konni-nav-${item.tabIndex}'),
                                    onTap: () => onSelect(item.tabIndex),
                                    borderRadius: BorderRadius.circular(999),
                                    splashColor: KonniColors.brandSoft,
                                    highlightColor: KonniColors.brandSoft
                                        .withValues(alpha: 0.45),
                                    child: AnimatedContainer(
                                      duration: KonniMotion.fast,
                                      curve: KonniMotion.curve,
                                      decoration: BoxDecoration(
                                        color: selected
                                            ? KonniColors.brandSoft
                                            : Colors.transparent,
                                        borderRadius:
                                            BorderRadius.circular(999),
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 2, vertical: 4),
                                      child: Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Icon(
                                            selected
                                                ? item.activeIcon
                                                : item.icon,
                                            size: 21,
                                            color: color,
                                          ),
                                          const SizedBox(height: 1.5),
                                          Text(
                                            item.label,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 10.5,
                                              height: 1.1,
                                              fontWeight: selected
                                                  ? FontWeight.w700
                                                  : FontWeight.w500,
                                              color: color,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            }).toList(),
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
                        child: AnimatedScale(
                          scale: cartSelected ? 1.04 : 1.0,
                          duration: KonniMotion.fast,
                          curve: KonniMotion.curve,
                          child: Material(
                            color: cartSelected
                                ? KonniColors.brandHero
                                : KonniColors.brand,
                            shape: const CircleBorder(),
                            elevation: 0,
                            shadowColor: const Color(0x33c8102e),
                            child: DecoratedBox(
                              decoration: const BoxDecoration(
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: Color(0x33c8102e),
                                    blurRadius: 14,
                                    offset: Offset(0, 5),
                                  ),
                                ],
                              ),
                              child: InkWell(
                                key: const ValueKey('konni-nav-2'),
                                customBorder: const CircleBorder(),
                                onTap: () => onSelect(2),
                                child: SizedBox(
                                  width: 56,
                                  height: 56,
                                  child: Center(
                                    child: DuoBadgeBounce(
                                      count: cartCount,
                                      child: Badge(
                                        isLabelVisible: cartCount > 0,
                                        backgroundColor: Colors.white,
                                        textColor: KonniColors.brand,
                                        label: Text(
                                          '$cartCount',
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
                  ],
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
  late final AnimationController _introCtrl;
  late final Animation<double> _scaleAnim;
  late final Animation<double> _titleFade;
  late final Animation<Offset> _titleSlide;
  late final Animation<double> _subFade;
  late final Animation<Offset> _subSlide;
  Timer? _holdTimer;
  Timer? _removeTimer;
  bool _fading = false;
  bool _removed = false;

  @override
  void initState() {
    super.initState();
    _introCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 760),
    )..forward();
    _scaleAnim = Tween<double>(begin: 0.88, end: 1.0).animate(
      CurvedAnimation(
        parent: _introCtrl,
        curve: const Interval(0.0, 0.58, curve: Curves.easeOutBack),
      ),
    );
    _titleFade = CurvedAnimation(
      parent: _introCtrl,
      curve: const Interval(0.28, 0.72, curve: Curves.easeOut),
    );
    _titleSlide = Tween<Offset>(
      begin: const Offset(0, 0.25),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _introCtrl,
        curve: const Interval(0.28, 0.75, curve: KonniMotion.curve),
      ),
    );
    _subFade = CurvedAnimation(
      parent: _introCtrl,
      curve: const Interval(0.45, 0.92, curve: Curves.easeOut),
    );
    _subSlide = Tween<Offset>(
      begin: const Offset(0, 0.25),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _introCtrl,
        curve: const Interval(0.45, 0.95, curve: KonniMotion.curve),
      ),
    );
    _holdTimer = Timer(const Duration(milliseconds: 1150), () {
      if (!mounted) return;
      setState(() => _fading = true);
      _removeTimer = Timer(const Duration(milliseconds: 420), () {
        if (!mounted) return;
        setState(() => _removed = true);
      });
    });
  }

  @override
  void dispose() {
    _holdTimer?.cancel();
    _removeTimer?.cancel();
    _introCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return Stack(
      children: [
        widget.child,
        if (!_removed)
          Positioned.fill(
            child: IgnorePointer(
              ignoring: _fading,
              child: AnimatedOpacity(
                opacity: _fading ? 0.0 : 1.0,
                duration: reduceMotion
                    ? Duration.zero
                    : const Duration(milliseconds: 380),
                curve: Curves.easeOut,
                child: ColoredBox(
                  color: Colors.white,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          reduceMotion
                              ? _splashLogo()
                              : ScaleTransition(
                                  scale: _scaleAnim,
                                  child: _splashLogo(),
                                ),
                          const SizedBox(height: 20),
                          reduceMotion
                              ? _splashTitle()
                              : FadeTransition(
                                  opacity: _titleFade,
                                  child: SlideTransition(
                                    position: _titleSlide,
                                    child: _splashTitle(),
                                  ),
                                ),
                          const SizedBox(height: 6),
                          reduceMotion
                              ? _splashSub()
                              : FadeTransition(
                                  opacity: _subFade,
                                  child: SlideTransition(
                                    position: _subSlide,
                                    child: _splashSub(),
                                  ),
                                ),
                          const SizedBox(height: 22),
                          SizedBox(
                            width: 120,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(99),
                              child: const LinearProgressIndicator(
                                minHeight: 2.5,
                                backgroundColor: KonniColors.border,
                                valueColor:
                                    AlwaysStoppedAnimation(KonniColors.brand),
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
      ],
    );
  }

  Widget _splashLogo() => Container(
        width: 128,
        height: 128,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          color: KonniColors.brandSoft,
          boxShadow: [
            BoxShadow(
              color: Color(0x1ac8102e),
              blurRadius: 30,
              offset: Offset(0, 10),
            ),
          ],
        ),
        alignment: Alignment.center,
        child: ClipOval(
          child: Image.asset(
            'assets/konni-mart-logo.jpg',
            width: 104,
            height: 104,
            fit: BoxFit.cover,
          ),
        ),
      );

  Widget _splashTitle() => const Text(
        'KONNI MART',
        style: TextStyle(
          fontSize: 21,
          fontWeight: FontWeight.w700,
          letterSpacing: 2.0,
          color: KonniColors.brand,
          decoration: TextDecoration.none,
        ),
      );

  Widget _splashSub() => const Text(
        'Hệ thống Siêu thị Nhật Bản',
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w500,
          color: KonniColors.inkMuted,
          decoration: TextDecoration.none,
        ),
      );
}
