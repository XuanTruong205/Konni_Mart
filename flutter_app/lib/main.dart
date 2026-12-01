// Material remains available through the Flutter SDK for older toolchains.
// ignore_for_file: deprecated_member_use
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'api.dart';
import 'catalog.dart';
import 'checkout.dart';
import 'orders.dart';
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
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(widget.shop.initialize());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed)
      unawaited(widget.shop.checkPending());
  }

  @override
  void dispose() {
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
              backgroundColor: cream, surfaceTintColor: Colors.transparent),
          navigationBarTheme: const NavigationBarThemeData(
              backgroundColor: Colors.white, indicatorColor: blush),
          inputDecorationTheme: InputDecorationTheme(
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          ),
          filledButtonTheme: FilledButtonThemeData(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 46))),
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
  String category = '';
  bool sale = false;

  void browse({String categoryId = '', bool offers = false}) => setState(() {
        category = categoryId;
        sale = offers;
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
            'Đi chợ',
            'Giỏ hàng',
            'Đơn hàng',
            'Tài khoản'
          ][index];
          return Scaffold(
            appBar: AppBar(
              title: index == 0
                  ? Row(children: [
                      ClipOval(
                          child: Image.asset('assets/konni-mart-logo.jpg',
                              width: 38, height: 38, fit: BoxFit.cover)),
                      const SizedBox(width: 9),
                      const Text('KONNI MART',
                          style: TextStyle(
                              color: brand, fontWeight: FontWeight.w800)),
                    ])
                  : Text(title),
              actions: [
                if (index <= 1)
                  IconButton(
                      tooltip: 'Tìm sản phẩm',
                      icon: const Icon(Icons.search),
                      onPressed: () => showSearch<void>(
                          context: context, delegate: ProductSearch(shop))),
                if (index == 0)
                  IconButton(
                      tooltip: 'Yêu thích',
                      icon: const Icon(Icons.favorite_border),
                      onPressed: () => Navigator.push<void>(
                          context,
                          MaterialPageRoute(
                              builder: (_) => FavoritesPage(shop: shop)))),
              ],
            ),
            body: SafeArea(
                top: false,
                child: switch (index) {
                  0 => HomePage(shop: shop, onBrowse: browse),
                  1 => CatalogPage(
                      key: ValueKey('$category:$sale'),
                      shop: shop,
                      initialCategory: category,
                      initialSale: sale),
                  2 => CartPage(shop: shop, browse: browse),
                  3 => shop.restoring
                      ? const Center(child: CircularProgressIndicator())
                      : OrdersPage(shop: shop),
                  _ => AccountPage(shop: shop),
                }),
            bottomNavigationBar: NavigationBar(
              height: 66,
              selectedIndex: index,
              onDestinationSelected: (value) =>
                  value == 1 ? browse() : setState(() => index = value),
              destinations: [
                const NavigationDestination(
                    icon: Icon(Icons.home_outlined), label: 'Trang chủ'),
                const NavigationDestination(
                    icon: Icon(Icons.grid_view_outlined), label: 'Danh mục'),
                NavigationDestination(
                    icon: Badge(
                        isLabelVisible: shop.count > 0,
                        label: Text('${shop.count}'),
                        child: const Icon(Icons.shopping_basket_outlined)),
                    label: 'Giỏ hàng'),
                const NavigationDestination(
                    icon: Icon(Icons.receipt_long_outlined), label: 'Đơn hàng'),
                const NavigationDestination(
                    icon: Icon(Icons.person_outline), label: 'Tài khoản'),
              ],
            ),
          );
        });
  }
}

class CartPage extends StatelessWidget {
  const CartPage({super.key, required this.shop, required this.browse});
  final Shop shop;
  final VoidCallback browse;

  @override
  Widget build(BuildContext context) {
    final selected = shop.selectedCartIds;
    final allSelected = selected.length == shop.cart.length;
    final lines = shop.checkoutQuantities(selected: selected);
    final available = lines.entries
        .every((entry) => entry.value <= (shop.product(entry.key)?.stock ?? 0));
    final subtotal = lines.entries.fold(
        0,
        (sum, entry) =>
            sum + (shop.product(entry.key)?.price ?? 0) * entry.value);
    final theme = Theme.of(context);
    final enabled = !shop.checkoutLocked &&
        shop.catalog?.acceptingOrders == true &&
        selected.isNotEmpty &&
        available;

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: shop.refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          children: [
            PendingOrderCard(shop: shop),
            if (shop.cart.isEmpty) ...[
              if (shop.lastOrder case final Json order)
                ListTile(
                  title: const Text('Theo dõi đơn vừa đặt'),
                  subtitle: Text(orderId(order)),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () =>
                      Navigator.of(context).push<void>(MaterialPageRoute(
                    builder: (_) => OrderDetailPage(
                        shop: shop, id: orderId(order), initial: order),
                  )),
                ),
              const SizedBox(height: 32),
              const Center(child: Text('Giỏ hàng đang trống.')),
              const SizedBox(height: 12),
              OutlinedButton(onPressed: browse, child: const Text('Đi chợ')),
            ] else ...[
              Row(children: [
                Checkbox(
                  tristate: true,
                  value: selected.isEmpty
                      ? false
                      : allSelected
                          ? true
                          : null,
                  semanticLabel: 'Chọn tất cả sản phẩm',
                  onChanged: shop.checkoutLocked
                      ? null
                      : (_) =>
                          shop.selectCartItems(shop.cart.keys, !allSelected),
                ),
                Expanded(
                    child:
                        Text('Chọn tất cả', style: theme.textTheme.titleSmall)),
                Text('${selected.length}/${shop.cart.length} món',
                    style: theme.textTheme.bodySmall),
              ]),
              const Divider(height: 1),
              for (final line in shop.cart.entries) ...[
                if (shop.product(line.key) case final Product product)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Checkbox(
                              value: selected.contains(line.key),
                              semanticLabel: 'Chọn ${product.name}',
                              onChanged: shop.checkoutLocked
                                  ? null
                                  : (value) => shop.selectCartItems(
                                      [line.key], value == true)),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: SizedBox(
                                width: 54,
                                height: 54,
                                child: ProductImage(src: product.image)),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                InkWell(
                                  onTap: () =>
                                      pushProduct(context, shop, product),
                                  child: Text(product.name,
                                      style: theme.textTheme.titleSmall),
                                ),
                                if (product.unit.isNotEmpty)
                                  Text(product.unit,
                                      style: theme.textTheme.bodySmall),
                                const SizedBox(height: 6),
                                Text(vnd(product.price),
                                    style: theme.textTheme.titleSmall
                                        ?.copyWith(color: brand)),
                                if (line.value > product.stock)
                                  Text(
                                      product.stock == 0
                                          ? 'Món đã hết hàng'
                                          : 'Chỉ còn ${product.stock} phần',
                                      style: TextStyle(
                                          color: theme.colorScheme.error)),
                                QuantityControl(shop: shop, product: product),
                                CheckboxListTile(
                                  contentPadding: EdgeInsets.zero,
                                  dense: true,
                                  controlAffinity:
                                      ListTileControlAffinity.leading,
                                  title: const Text('Món bắt buộc'),
                                  value: shop.mustHave.contains(product.id),
                                  onChanged: shop.checkoutLocked
                                      ? null
                                      : (value) => shop.toggleMustHave(
                                          product.id, value == true),
                                ),
                              ])),
                        ]),
                  )
                else
                  ListTile(
                    title: const Text('Sản phẩm hiện không bán'),
                    leading: Checkbox(
                      value: selected.contains(line.key),
                      semanticLabel: 'Chọn sản phẩm ngừng bán',
                      onChanged: shop.checkoutLocked
                          ? null
                          : (value) =>
                              shop.selectCartItems([line.key], value == true),
                    ),
                    trailing: TextButton(
                        onPressed: shop.checkoutLocked
                            ? null
                            : () => shop.setQuantity(line.key, 0),
                        child: const Text('Bỏ món')),
                  ),
                const Divider(height: 1),
              ],
              if (!available)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                      'Giảm số lượng hoặc bỏ chọn món hết hàng để tiếp tục.',
                      style: TextStyle(color: theme.colorScheme.error)),
                ),
            ],
          ],
        ),
      ),
      bottomNavigationBar: shop.cart.isEmpty
          ? null
          : Material(
              color: Colors.white,
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                decoration: BoxDecoration(
                    border: Border(top: BorderSide(color: theme.dividerColor))),
                child: Row(children: [
                  Expanded(
                      child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Tạm tính'),
                      Text(vnd(subtotal),
                          style: theme.textTheme.titleMedium?.copyWith(
                              color: brand, fontWeight: FontWeight.w800)),
                    ],
                  )),
                  const SizedBox(width: 12),
                  Flexible(
                      child: FilledButton(
                    onPressed: enabled
                        ? () =>
                            Navigator.of(context).push<void>(MaterialPageRoute(
                              builder: (_) =>
                                  CheckoutPage(shop: shop, selected: selected),
                            ))
                        : null,
                    child: Text('Mua hàng (${selected.length})',
                        textAlign: TextAlign.center),
                  )),
                ]),
              ),
            ),
    );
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
                  content: Column(mainAxisSize: MainAxisSize.min, children: [
                    TextField(
                        decoration:
                            const InputDecoration(labelText: 'Mã đơn hàng'),
                        onChanged: (value) =>
                            update(() => id = value.trim().toUpperCase())),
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
        const ListTile(
            title: Text('Khách mua hàng'),
            subtitle: Text('Đơn hàng gắn với phiên mua hàng trên thiết bị.')),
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
