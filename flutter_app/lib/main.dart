// Material remains available through the Flutter SDK for older toolchains.
// ignore_for_file: deprecated_member_use
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'api.dart';
import 'catalog.dart';
import 'checkout.dart';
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
            backgroundColor: cream,
            surfaceTintColor: Colors.transparent,
            centerTitle: false,
            titleTextStyle: TextStyle(
              color: Color(0xff2d2528),
              fontSize: 20,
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
                      : Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 600),
                            child: OrdersPage(shop: shop),
                          ),
                        ),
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
    final accepting = shop.catalog?.acceptingOrders == true;
    final enabled =
        !shop.checkoutLocked && accepting && selected.isNotEmpty && available;
    final last = shop.lastOrder;

    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: RefreshIndicator(
            onRefresh: shop.refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              children: [
                PendingOrderCard(shop: shop),
                if (shop.cart.isEmpty) ...[
                  const SizedBox(height: 8),
                  PurchaseEmpty(
                    'Giỏ hàng đang trống.',
                    icon: Icons.shopping_basket_outlined,
                    message: 'Chọn món bạn muốn mua tại gian hàng.',
                    action: FilledButton(
                        onPressed: browse, child: const Text('Đi chợ')),
                  ),
                  if (last != null) ...[
                    const SizedBox(height: 12),
                    PurchasePanel(
                      padding: EdgeInsets.zero,
                      child: ListTile(
                        leading: const Icon(Icons.receipt_long_outlined),
                        title: const Text('Theo dõi đơn vừa đặt'),
                        subtitle: Text(orderId(last)),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.of(context).push<void>(
                          MaterialPageRoute(
                            builder: (_) => OrderDetailPage(
                                shop: shop, id: orderId(last), initial: last),
                          ),
                        ),
                      ),
                    ),
                  ],
                ] else ...[
                  PurchasePanel(
                    color: purchaseTint,
                    padding: const EdgeInsets.fromLTRB(4, 0, 14, 0),
                    child: Row(children: [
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
                            : (_) => shop.selectCartItems(
                                shop.cart.keys, !allSelected),
                      ),
                      Expanded(
                        child: Text('Chọn tất cả',
                            style: theme.textTheme.titleSmall),
                      ),
                      Text('${selected.length}/${shop.cart.length} món',
                          style: theme.textTheme.bodySmall),
                    ]),
                  ),
                  const SizedBox(height: 10),
                  if (!accepting || !available) ...[
                    PurchasePanel(
                      child: Text(
                        accepting
                            ? 'Giảm số lượng hoặc bỏ chọn món hết hàng để tiếp tục.'
                            : 'Cửa hàng hiện chưa nhận đơn mới. Kéo xuống để làm mới.',
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  for (final line in shop.cart.entries)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: PurchasePanel(
                        padding: const EdgeInsets.fromLTRB(4, 12, 12, 8),
                        child:
                            _line(context, line, selected.contains(line.key)),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: shop.cart.isEmpty
          ? null
          : PurchaseBar(
              safeArea: false,
              child: Row(children: [
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Tạm tính', style: theme.textTheme.bodySmall),
                      Text(vnd(subtotal),
                          style: theme.textTheme.titleMedium?.copyWith(
                              color: brand, fontWeight: FontWeight.w800)),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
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
                  ),
                ),
              ]),
            ),
    );
  }

  Widget _line(
      BuildContext context, MapEntry<String, int> line, bool selected) {
    final product = shop.product(line.key);
    final theme = Theme.of(context);
    final toggle = Checkbox(
      value: selected,
      semanticLabel: 'Chọn ${product?.name ?? 'sản phẩm ngừng bán'}',
      onChanged: shop.checkoutLocked
          ? null
          : (value) => shop.selectCartItems([line.key], value == true),
    );
    if (product == null) {
      return Row(children: [
        toggle,
        const Expanded(child: Text('Sản phẩm hiện không bán')),
        TextButton(
          onPressed:
              shop.checkoutLocked ? null : () => shop.setQuantity(line.key, 0),
          child: const Text('Bỏ món'),
        ),
      ]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        toggle,
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: SizedBox(
              width: 62, height: 62, child: ProductImage(src: product.image)),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: InkWell(
            onTap: () => pushProduct(context, shop, product),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(product.name,
                  style: theme.textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w800)),
              if (product.unit.isNotEmpty)
                Text(product.unit, style: theme.textTheme.bodySmall),
              const SizedBox(height: 4),
              Text(vnd(product.price),
                  style: theme.textTheme.titleSmall?.copyWith(color: brand)),
              if (line.value > product.stock)
                Text(
                  product.stock == 0
                      ? 'Món đã hết hàng'
                      : 'Chỉ còn ${product.stock} phần',
                  style: TextStyle(color: theme.colorScheme.error),
                ),
            ]),
          ),
        ),
        IconButton(
          tooltip: 'Bỏ ${product.name}',
          icon: const Icon(Icons.delete_outline, size: 20),
          onPressed:
              shop.checkoutLocked ? null : () => shop.setQuantity(line.key, 0),
        ),
      ]),
      const SizedBox(height: 8),
      Padding(
        padding: const EdgeInsets.only(left: 10),
        child: Wrap(
          spacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            QuantityControl(shop: shop, product: product),
            FilterChip(
              label: const Text('Món bắt buộc'),
              selected: shop.mustHave.contains(product.id),
              onSelected: shop.checkoutLocked
                  ? null
                  : (value) => shop.toggleMustHave(product.id, value),
            ),
          ],
        ),
      ),
    ]);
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
                        'Dùng mã đơn và số điện thoại đã nhập khi đặt hàng.'),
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
