// Material remains available through the Flutter SDK for older toolchains.
// ignore_for_file: deprecated_member_use
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'api.dart';
import 'catalog.dart';
import 'cart.dart';
import 'cart_reference_ui.dart';
export 'cart.dart' show CartPage;
import 'home_sections.dart';
import 'orders.dart';
import 'purchase_ui.dart';
import 'shop.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  const base = String.fromEnvironment(
    'KONNI_API_BASE_URL',
    defaultValue: 'https://konni-mart-admin.vercel.app',
  );
  runApp(KonniMart(shop: Shop(StoreApi(base: base))));
}

class KonniMart extends StatefulWidget {
  const KonniMart({super.key, required this.shop});
  final Shop shop;
  @override
  State<KonniMart> createState() => _KonniMartState();
}

class _KonniMartState extends State<KonniMart> with WidgetsBindingObserver {
  Timer? _catalogTimer;

  void _startCatalogUpdates() {
    _catalogTimer?.cancel();
    _catalogTimer = Timer.periodic(const Duration(seconds: 45), (_) {
      unawaited(widget.shop.refresh());
    });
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
    }
  }

  @override
  void dispose() {
    _catalogTimer?.cancel();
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
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(
              seedColor: brand, primary: brand, surface: cream),
          scaffoldBackgroundColor: cream,
          useMaterial3: true,
          appBarTheme: const AppBarTheme(
            backgroundColor: cream,
            surfaceTintColor: Colors.transparent,
            centerTitle: false,
            titleTextStyle: TextStyle(
              color: Color(0xff2d2528),
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
          dialogTheme: DialogThemeData(
            backgroundColor: Colors.white,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          ),
          bottomSheetTheme: const BottomSheetThemeData(
            backgroundColor: cream,
            constraints: BoxConstraints(maxWidth: 600),
          ),
          snackBarTheme:
              const SnackBarThemeData(behavior: SnackBarBehavior.floating),
          navigationBarTheme: NavigationBarThemeData(
            backgroundColor: Colors.white,
            surfaceTintColor: Colors.transparent,
            indicatorColor: const Color(0xfffdecef),
            labelTextStyle:
                WidgetStateProperty.resolveWith((states) => TextStyle(
                      fontSize: 11.5,
                      fontWeight: states.contains(WidgetState.selected)
                          ? FontWeight.w700
                          : FontWeight.w500,
                      color: states.contains(WidgetState.selected)
                          ? brand
                          : inkMuted,
                    )),
            iconTheme:
                WidgetStateProperty.resolveWith((states) => IconThemeData(
                      size: 23,
                      color: states.contains(WidgetState.selected)
                          ? brand
                          : inkMuted,
                    )),
          ),
          inputDecorationTheme: InputDecorationTheme(
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          ),
          filledButtonTheme: FilledButtonThemeData(
              style: FilledButton.styleFrom(
            minimumSize: const Size(0, 46),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          )),
          outlinedButtonTheme: OutlinedButtonThemeData(
              style: OutlinedButton.styleFrom(
            minimumSize: const Size(0, 46),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          )),
        ),
        home: StoreShell(shop: widget.shop),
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
  final catalogState = CatalogBrowseState();

  void browse({String categoryId = '', bool offers = false}) => setState(() {
        catalogState.open(category: categoryId, sale: offers);
        index = 1;
      });

  @override
  Widget build(BuildContext context) {
    final shop = widget.shop;
    return ListenableBuilder(
        listenable: shop,
        builder: (context, _) {
          final title = [
            'KONNI MART',
            'Danh mục',
            'Giỏ hàng',
            'Đơn hàng',
            'Tài khoản'
          ][index];
          final catalog = shop.catalog;
          final activeOrders =
              shop.recentOrders.where((order) => !orderIsClosed(order)).length;
          final announcementCount =
              str(catalog?.cms['announcement']).trim().isNotEmpty ? 1 : 0;
          final pauseCount =
              catalog != null && !catalog.acceptingOrders ? 1 : 0;
          final promoCount = catalog?.promotions.length ?? 0;
          final notificationCount =
              activeOrders + announcementCount + pauseCount + promoCount;

          return Scaffold(
            backgroundColor: index == 1 ? const Color(0xfffaf7f8) : null,
            appBar: index==3 ? null : AppBar(
              toolbarHeight: index == 2 ? 64 : 56,
              leading: index == 1
                  ? IconButton(
                      tooltip: 'Về trang chủ',
                      icon:
                          const Icon(Icons.arrow_back_rounded, color: inkDark),
                      onPressed: () => setState(() => index = 0),
                    )
                  : null,
              flexibleSpace: index == 2
                  ? const CartBackdrop()
                  : index == 0 || index == 1 || index == 2
                      ? const DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [Color(0xffffe9ef), cream],
                            ),
                          ),
                        )
                      : null,
              title: index == 0 || index == 1 || index == 2
                  ? Row(children: [
                      Container(
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: sakuraBorder),
                          color: Colors.white,
                        ),
                        child: ClipOval(
                            child: Image.asset('assets/konni-mart-logo.jpg',
                                width: 32, height: 32, fit: BoxFit.cover)),
                      ),
                      const SizedBox(width: 9),
                      Flexible(
                          child: Text(catalog?.storeName ?? 'KONNI MART',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 18,
                                  color: brand,
                                  letterSpacing: 0.2,
                                  fontWeight: FontWeight.w800))),
                    ])
                  : Text(title),
              actions: [
                if (index == 0 || index == 1 || index == 2) ...[
                  IconButton(
                      tooltip: 'Yêu thích',
                      icon: Badge(
                        isLabelVisible: shop.favorites.isNotEmpty,
                        backgroundColor: brand,
                        label: Text('${shop.favorites.length}'),
                        child:
                            const Icon(Icons.favorite_border, color: inkDark),
                      ),
                      onPressed: () => Navigator.push<void>(
                          context,
                          MaterialPageRoute(
                              builder: (_) => FavoritesPage(shop: shop)))),
                  if (index == 1 || index == 2)
                    IconButton(
                        tooltip: 'Mở giỏ hàng',
                        icon: Badge(
                          isLabelVisible: shop.count > 0,
                          backgroundColor: brand,
                          label: Text('${shop.count}'),
                          child: const Icon(Icons.shopping_cart_outlined,
                              color: inkDark),
                        ),
                        onPressed: () => setState(() => index = 2)),
                  if (index == 0)
                    IconButton(
                        tooltip: 'Thông báo',
                        icon: Badge(
                          isLabelVisible: notificationCount > 0,
                          backgroundColor: brand,
                          label: Text('$notificationCount'),
                          child: const Icon(Icons.notifications_none_rounded,
                              color: inkDark),
                        ),
                        onPressed: () =>
                            showHomeNotificationsSheet(context, shop)),
                  const SizedBox(width: 4),
                ],
              ],
            ),
            body: SafeArea(
                top: index==3,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 180),
                  child: KeyedSubtree(
                    key: ValueKey(index),
                    child: switch (index) {
                      0 => HomePage(shop: shop, onBrowse: browse),
                      1 => CatalogPage(
                          key: ValueKey(catalogState.revision),
                          shop: shop,
                          state: catalogState),
                      2 => CartPage(shop: shop, browse: browse),
                      3 => shop.restoring
                          ? const Center(child: CircularProgressIndicator())
                          : Center(
                              child: ConstrainedBox(
                                constraints:
                                    const BoxConstraints(maxWidth: 600),
                                child: OrdersPage(shop: shop,browse:()=>browse()),
                              ),
                            ),
                      _ => AccountPage(shop: shop),
                    },
                  ),
                )),
            bottomNavigationBar: DecoratedBox(
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: sakuraBorder)),
                boxShadow: [
                  BoxShadow(
                    color: Color(0x0d000000),
                    blurRadius: 10,
                    offset: Offset(0, -3),
                  ),
                ],
              ),
              child: NavigationBarTheme(
                  data: index == 2 || index==3
                      ? Theme.of(context).navigationBarTheme.copyWith(
                          iconTheme: WidgetStateProperty.resolveWith((states) =>
                              IconThemeData(
                                  size: 27,
                                  color: states.contains(WidgetState.selected)
                                      ? brand
                                      : inkMuted)),
                          labelTextStyle: WidgetStateProperty.resolveWith(
                              (states) => TextStyle(
                                  fontSize: 12,
                                  fontWeight:
                                      states.contains(WidgetState.selected)
                                          ? FontWeight.w600
                                          : FontWeight.w400,
                                  color: states.contains(WidgetState.selected)
                                      ? brand
                                      : inkMuted)))
                      : Theme.of(context).navigationBarTheme,
                  child: NavigationBar(
                    height: index == 2 || index==3 ? 76 : 66,
                    selectedIndex: index,
                    onDestinationSelected: (value) =>
                        setState(() => index = value),
                    destinations: [
                      const NavigationDestination(
                          icon: Icon(Icons.home_outlined),
                          selectedIcon: Icon(Icons.home_rounded),
                          label: 'Trang chủ'),
                      const NavigationDestination(
                          icon: Icon(Icons.grid_view_outlined),
                          selectedIcon: Icon(Icons.grid_view_rounded),
                          label: 'Danh mục'),
                      NavigationDestination(
                          icon: Badge(
                              isLabelVisible: shop.count > 0,
                              backgroundColor: brand,
                              label: Text('${shop.count}'),
                              child: const Icon(Icons.shopping_cart_outlined)),
                          selectedIcon: Badge(
                              isLabelVisible: shop.count > 0,
                              backgroundColor: brand,
                              label: Text('${shop.count}'),
                              child: const Icon(Icons.shopping_cart_outlined)),
                          label: 'Giỏ hàng'),
                      const NavigationDestination(
                          icon: Icon(Icons.receipt_long_outlined),
                          selectedIcon: Icon(Icons.receipt_long_outlined),
                          label: 'Đơn hàng'),
                      const NavigationDestination(
                          icon: Icon(Icons.person_outline),
                          selectedIcon: Icon(Icons.person_rounded),
                          label: 'Tài khoản'),
                    ],
                  )),
            ),
          );
        });
  }
}

class AccountPage extends StatelessWidget {
  const AccountPage({super.key, required this.shop});
  final Shop shop;

  Future<void> _lookup(BuildContext context) async {
    String id = '', phone = '';
    final data = await showDialog<Json>(
        context: context,
        builder: (context) => StatefulBuilder(
            builder: (context, update) => AlertDialog(
                  title: const Text('Tra cứu đơn hàng'),
                  scrollable: true,
                  content: Column(mainAxisSize: MainAxisSize.min, children: [
                    const Text(
                        'Tra cứu đơn thuộc phiên mua hàng hiện tại bằng mã đơn và số điện thoại người nhận. Nếu mất phiên, liên hệ cửa hàng để được hỗ trợ.'),
                    const SizedBox(height: 14),
                    TextField(
                        decoration:
                            const InputDecoration(labelText: 'Mã đơn hàng'),
                        onChanged: (value) =>
                            update(() => id = value.trim().toUpperCase())),
                    const SizedBox(height: 12),
                    TextField(
                        decoration: const InputDecoration(
                            labelText: 'Số điện thoại người nhận'),
                        keyboardType: TextInputType.phone,
                        onChanged: (value) =>
                            update(() => phone = value.trim())),
                  ]),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Đóng')),
                    FilledButton(
                        onPressed: !RegExp(r'^KM\d{6}-\d+$').hasMatch(id) ||
                                phone.isEmpty
                            ? null
                            : () => Navigator.pop(context,
                                {'orderId': id, 'recipientPhone': phone}),
                        child: const Text('Tra cứu')),
                  ],
                )));
    if (data == null || !context.mounted) return;
    try {
      final response = object(await shop.api
          .request('/orders/lookup-verify', body: data, buyer: true));
      final order = object(response['order'] ?? response);
      if (!context.mounted) return;
      if (orderId(order).isEmpty)
        throw const ApiError('Chưa xác minh được đơn hàng.');
      await Navigator.push<void>(
          context,
          MaterialPageRoute(
              builder: (_) => OrderDetailPage(
                  shop: shop, id: orderId(order), initial: order)));
    } catch (error) {
      if (context.mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  @override
  Widget build(BuildContext context) =>
      ListView(padding: const EdgeInsets.all(16), children: [
        const PurchasePanel(
          color: purchaseTint,
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.person_outline, color: brand),
            title: Text('Khách mua hàng'),
            subtitle: Text('Đơn hàng gắn với phiên mua hàng trên thiết bị.'),
          ),
        ),
        const SizedBox(height: 12),
        ListTile(
            title: const Text('Sản phẩm yêu thích'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push<void>(context,
                MaterialPageRoute(builder: (_) => FavoritesPage(shop: shop)))),
        ListTile(
            title: const Text('Tra cứu đơn hàng'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _lookup(context)),
        ListTile(
            title: const Text('Chính sách cửa hàng'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push<void>(
                context,
                MaterialPageRoute(
                    builder: (_) =>
                        PolicyPage(future: shop.api.request('/policies'))))),
        if (shop.catalog?.supportPhone.isNotEmpty == true)
          ListTile(
              title: const Text('Điện thoại hỗ trợ'),
              subtitle: SelectableText(shop.catalog!.supportPhone)),
        ListTile(
            title: const Text('Xóa dữ liệu mua hàng trên thiết bị'),
            onTap: () async {
              final verified = await showDialog<bool>(
                  context: context,
                  builder: (context) => AlertDialog(
                        title: const Text('Xóa dữ liệu trên thiết bị?'),
                        content: const Text(
                            'Giỏ hàng, yêu thích và phiên mua hàng trên thiết bị sẽ bị xóa.'),
                        actions: [
                          TextButton(
                              onPressed: () => Navigator.pop(context),
                              child: const Text('Quay lại')),
                          FilledButton(
                              onPressed: () => Navigator.pop(context, true),
                              child: const Text('Xóa dữ liệu'))
                        ],
                      ));
              if (verified != true) return;
              try {
                await shop.clearDevice();
              } catch (error) {
                if (context.mounted)
                  ScaffoldMessenger.of(context)
                      .showSnackBar(SnackBar(content: Text(error.toString())));
              }
            }),
      ]);
}

class PolicyPage extends StatelessWidget {
  const PolicyPage({super.key, required this.future});
  final Future<dynamic> future;
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Chính sách cửa hàng')),
        body: FutureBuilder(
            future: future,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting)
                return const Center(child: CircularProgressIndicator());
              if (snapshot.hasError)
                return Center(
                    child: Text(snapshot.error.toString(),
                        textAlign: TextAlign.center));
              final policies = rows(object(snapshot.data)['policies']);
              return ListView(padding: const EdgeInsets.all(16), children: [
                if (policies.isEmpty)
                  const Text('Cửa hàng chưa công bố chính sách.'),
                for (final item in policies)
                  ExpansionTile(title: Text(str(item['title'])), children: [
                    Padding(
                        padding: const EdgeInsets.all(12),
                        child: SelectableText(str(item['contentMarkdown'] ??
                            item['content_markdown']))),
                  ]),
              ]);
            }),
      );
}
