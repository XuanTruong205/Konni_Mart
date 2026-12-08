// ignore_for_file: deprecated_member_use
import 'dart:convert';
import 'dart:async';
import 'package:flutter/material.dart';
import 'api.dart';
import 'catalog.dart';
import 'checkout.dart';
import 'orders.dart';
import 'purchase_ui.dart';
import 'shop.dart';

class CartRoute extends StatelessWidget {
  const CartRoute({super.key, required this.shop});
  final Shop shop;
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
            backgroundColor: const Color(0xfffff5f7),
            titleSpacing: 12,
            title: Row(children: [
              ClipOval(
                  child: Image.asset('assets/konni-mart-logo.jpg',
                      width: 32, height: 32, fit: BoxFit.cover)),
              const SizedBox(width: 8),
              const Flexible(
                  child: Text('KONNI MART',
                      style: TextStyle(
                          color: brand,
                          fontSize: 18,
                          fontWeight: FontWeight.w800)))
            ]),
            actions: [
              IconButton(
                  tooltip: 'Yêu thích',
                  onPressed: () => Navigator.of(context).push<void>(
                      MaterialPageRoute(
                          builder: (_) => FavoritesPage(shop: shop))),
                  icon: const Icon(Icons.favorite_border))
            ]),
        body: SafeArea(
            top: false,
            child: ListenableBuilder(
                listenable: shop,
                builder: (context, _) => CartPage(
                    shop: shop,
                    browse: () => Navigator.of(context)
                        .popUntil((route) => route.isFirst)))),
      );
}

class CartPage extends StatefulWidget {
  const CartPage({super.key, required this.shop, required this.browse});
  final Shop shop;
  final VoidCallback browse;

  @override
  State<CartPage> createState() => _CartPageState();
}

class _CartPageState extends State<CartPage> {
  Shop get shop => widget.shop;
  VoidCallback get browse => widget.browse;
  late final TextEditingController coupon =
      TextEditingController(text: shop.coupon);
  bool applying = false;
  String? couponMessage, quotedContext;
  Json? quote;
  Timer? expiryTimer;
  String get cartContext => jsonEncode({
        'branch': shop.catalog?.branchId,
        'items': shop.checkoutItems(selected: shop.selectedCartIds),
        'zone': shop.deliveryPreference,
        'coupon': shop.coupon,
        'products': [
          for (final id in shop.selectedCartIds)
            [
              id,
              shop.product(id)?.price,
              shop.product(id)?.stock,
              shop.product(id)?.metadataVersion
            ]
        ],
      });
  @override
  void dispose() {
    expiryTimer?.cancel();
    coupon.dispose();
    super.dispose();
  }

  Future<void> applyCoupon() async {
    if (applying || shop.checkoutLocked) return;
    setState(() {
      applying = true;
      couponMessage = null;
      quote = null;
    });
    try {
      await shop.setCoupon(coupon.text);
      if (!mounted) return;
      final context = cartContext;
      final zone = shop.deliveryPreference;
      if (zone == null) {
        setState(() => couponMessage =
            'Đã lưu mã. Chọn địa chỉ khi thanh toán để kiểm tra ưu đãi.');
        return;
      }
      final result =
          object(await shop.api.request('/checkout/quote', buyer: true, body: {
        'branchId': shop.catalog?.branchId,
        'items': shop.checkoutItems(selected: shop.selectedCartIds),
        'promoCode': shop.coupon,
        'fulfillmentMethod': 'delivery',
        'deliveryArea': zone['name'],
        'defaultOosAction': 'remove_item',
        'allowUnderweightPct': 0,
        'allowOverweightPct': 0,
        'lineOverageCapVnd': 0,
        'orderOverageCapVnd': 0,
      }));
      if (!mounted || context != cartContext) return;
      final valid = ['subtotal', 'shipping', 'total']
              .every((k) => result[k] is int && result[k] >= 0) &&
          (result['discount'] ?? 0) is int &&
          integer(result['discount']) >= 0 &&
          integer(result['total']) ==
              integer(result['subtotal']) -
                  integer(result['discount']) +
                  integer(result['shipping']);
      if (!valid)
        throw const ApiError(
            'Chưa kiểm tra được số tiền. Vui lòng thử lại khi thanh toán.');
      setState(() {
        expiryTimer?.cancel();
        final expiry = DateTime.tryParse(str(result['expiresAt']));
        if (expiry != null)
          expiryTimer = Timer(
              expiry.difference(DateTime.now()).isNegative
                  ? Duration.zero
                  : expiry.difference(DateTime.now()), () {
            if (mounted) setState(() => quote = null);
          });
        quote = result;
        quotedContext = context;
        couponMessage =
            'Đã kiểm tra ưu đãi. Giá và phí được xác nhận lại khi thanh toán.';
      });
    } catch (e) {
      if (mounted)
        setState(() => couponMessage = e is ApiError
            ? e.message
            : 'Chưa kiểm tra được mã. Vui lòng thử lại.');
    } finally {
      if (mounted) setState(() => applying = false);
    }
  }

  Widget panel(Widget child, {EdgeInsets padding = const EdgeInsets.all(12)}) =>
      Container(
          padding: padding,
          decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0xfffaf2f4)),
              boxShadow: konniCardShadow),
          child: child);

  @override
  Widget build(BuildContext context) {
    final selected = shop.selectedCartIds;
    final lines = shop.checkoutQuantities(selected: selected);
    final available = lines.entries.every((entry) =>
        shop.product(entry.key)?.purchasable == true &&
        entry.value <= (shop.product(entry.key)?.stock ?? 0));
    final subtotal = lines.entries.fold(
        0,
        (sum, entry) =>
            sum + (shop.product(entry.key)?.price ?? 0) * entry.value);
    final theme = Theme.of(context);
    final accepting = shop.catalog?.acceptingOrders == true;
    final enabled = !shop.checkoutLocked &&
        !shop.loading &&
        shop.error == null &&
        accepting &&
        selected.isNotEmpty &&
        available &&
        !shop.requiresCartReview(selected);
    final last = shop.lastOrder;
    final expires = DateTime.tryParse(str(quote?['expiresAt']));
    final currentQuote = quotedContext == cartContext &&
            expires != null &&
            expires.isAfter(DateTime.now())
        ? quote
        : null;
    final freeAbove = shop.deliveryPreference?['free_shipping_threshold_vnd'] ??
        shop.deliveryPreference?['free_above_vnd'];
    final recommendations = shop.catalog?.products
            .where((p) =>
                p.purchasable && p.stock > 0 && !shop.cart.containsKey(p.id))
            .take(8)
            .toList() ??
        <Product>[];

    return Scaffold(
      backgroundColor: const Color(0xfffffcfc),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: RefreshIndicator(
            onRefresh: shop.refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
              children: [
                Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 6,
                        children: [
                          const Text('Giỏ hàng',
                              style: TextStyle(
                                  fontSize: 23,
                                  fontWeight: FontWeight.w800,
                                  color: inkDark)),
                          Text('(${shop.cart.length} sản phẩm)',
                              style: const TextStyle(
                                  fontSize: 16, color: inkMuted)),
                        ])),
                PendingOrderCard(shop: shop),
                if (shop.error != null)
                  PurchasePanel(
                      child: Text(
                          'Chưa cập nhật được giá và tồn. Kéo xuống để thử lại.')),
                if (shop.cartWarning != null)
                  PurchasePanel(
                      child: Column(children: [
                    Text(shop.cartWarning!),
                    TextButton(
                        onPressed: shop.retryCartSave,
                        child: const Text('Lưu lại giỏ'))
                  ])),
                if (shop.cart.isEmpty) ...[
                  const SizedBox(height: 8),
                  PurchaseEmpty(
                    'Giỏ hàng đang trống.',
                    icon: Icons.shopping_basket_outlined,
                    message: 'Khám phá sản phẩm cho mẹ, bé và gia đình.',
                    action: FilledButton(
                        onPressed: browse,
                        child: const Text('Khám phá sản phẩm')),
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
                  Container(
                      margin: const EdgeInsets.only(bottom: 14),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                          color: blush,
                          borderRadius: BorderRadius.circular(28)),
                      child: Row(children: [
                        const Icon(Icons.local_shipping_outlined, size: 23),
                        const SizedBox(width: 8),
                        Expanded(
                            child: Text.rich(
                                TextSpan(children: [
                                  const TextSpan(
                                      text: 'Miễn phí vận chuyển',
                                      style: TextStyle(
                                          color: brand,
                                          fontWeight: FontWeight.w700)),
                                  TextSpan(
                                      text: freeAbove is int
                                          ? ' cho đơn từ ' + vnd(freeAbove)
                                          : ' · Xem theo khu vực giao'),
                                ]),
                                style: const TextStyle(fontSize: 13))),
                        IconButton(
                            tooltip: 'Chính sách vận chuyển',
                            icon: const Icon(Icons.chevron_right, size: 18),
                            onPressed: () => showModalBottomSheet<void>(
                                context: context,
                                builder: (c) => SafeArea(
                                    child: Padding(
                                        padding: const EdgeInsets.all(24),
                                        child: Text(freeAbove is int
                                            ? 'Miễn phí vận chuyển từ ' +
                                                vnd(freeAbove) +
                                                '. Phí được kiểm tra theo địa chỉ tại bước thanh toán.'
                                            : 'Chọn địa chỉ tại bước thanh toán để xem phí và ưu đãi vận chuyển.'))))),
                      ])),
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
                      key: ValueKey(line.key),
                      child: panel(
                          _line(context, line, selected.contains(line.key)),
                          padding: const EdgeInsets.fromLTRB(0, 12, 10, 8)),
                    ),
                  const SizedBox(height: 4),
                  Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                          border: Border.all(color: sakuraBorder),
                          borderRadius: BorderRadius.circular(16)),
                      child: LayoutBuilder(
                          builder: (c, b) => Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Row(children: [
                                      Icon(Icons.sell_outlined,
                                          color: brand, size: 20),
                                      SizedBox(width: 8),
                                      Text('Mã giảm giá',
                                          style: TextStyle(
                                              fontWeight: FontWeight.w600))
                                    ]),
                                    const SizedBox(height: 8),
                                    Row(children: [
                                      Expanded(
                                          child: TextField(
                                              controller: coupon,
                                              enabled: !applying &&
                                                  !shop.checkoutLocked,
                                              onChanged: (_) => setState(() {
                                                    quote = null;
                                                    couponMessage = null;
                                                  }),
                                              decoration: InputDecoration(
                                                  hintText: 'Nhập mã giảm giá',
                                                  isDense: true,
                                                  filled: true,
                                                  fillColor:
                                                      const Color(0xfffff8fa),
                                                  enabledBorder: OutlineInputBorder(
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              12),
                                                      borderSide: const BorderSide(
                                                          color:
                                                              sakuraBorder))))),
                                      const SizedBox(width: 8),
                                      TextButton(
                                          onPressed: applying || !enabled
                                              ? null
                                              : applyCoupon,
                                          style: TextButton.styleFrom(
                                              backgroundColor: blush,
                                              foregroundColor: brand),
                                          child: applying
                                              ? const SizedBox(
                                                  width: 18,
                                                  height: 18,
                                                  child:
                                                      CircularProgressIndicator(
                                                          strokeWidth: 2))
                                              : const Text('Áp dụng'))
                                    ]),
                                    if (couponMessage != null)
                                      Padding(
                                          padding:
                                              const EdgeInsets.only(top: 8),
                                          child: Text(couponMessage!,
                                              style: const TextStyle(
                                                  fontSize: 12,
                                                  color: inkMuted))),
                                  ]))),
                  const SizedBox(height: 10),
                  panel(Column(children: [
                    _amount('Tạm tính (${selected.length} sản phẩm)',
                        vnd(subtotal)),
                    _amount(
                        'Phí vận chuyển',
                        currentQuote == null
                            ? 'Tính khi thanh toán'
                            : integer(currentQuote['shipping']) == 0
                                ? 'Miễn phí'
                                : vnd(integer(currentQuote['shipping'])),
                        green: currentQuote != null &&
                            integer(currentQuote['shipping']) == 0),
                    if (currentQuote != null &&
                        integer(currentQuote['discount']) > 0)
                      _amount('Giảm giá',
                          '−' + vnd(integer(currentQuote['discount']))),
                    const Divider(color: sakuraBorder, height: 24),
                    _amount(
                        currentQuote == null ? 'Tổng tạm tính' : 'Tổng cộng',
                        vnd(currentQuote == null
                            ? subtotal
                            : integer(currentQuote['total'])),
                        strong: true),
                  ])),
                  const SizedBox(height: 8),
                  SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                          onPressed: enabled
                              ? () => Navigator.of(context).push<void>(
                                  MaterialPageRoute(
                                      builder: (_) => CheckoutPage(
                                          shop: shop,
                                          selected: Set.of(selected))))
                              : null,
                          style: FilledButton.styleFrom(
                              backgroundColor: brand,
                              foregroundColor: Colors.white,
                              minimumSize: const Size(0, 48),
                              shape: const StadiumBorder()),
                          child: const Padding(
                              padding: EdgeInsets.symmetric(vertical: 8),
                              child: Wrap(
                                  alignment: WrapAlignment.center,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  spacing: 8,
                                  children: [
                                    Icon(Icons.credit_card_outlined, size: 20),
                                    Text('Tiến hành thanh toán',
                                        style: TextStyle(
                                            fontWeight: FontWeight.w700)),
                                    Icon(Icons.arrow_forward, size: 20)
                                  ])))),
                  if (recommendations.isNotEmpty) ...[
                    const SizedBox(height: 18),
                    Row(children: [
                      const Expanded(
                          child: Text('Sản phẩm gợi ý cho bạn',
                              style: TextStyle(
                                  fontSize: 17, fontWeight: FontWeight.w700))),
                      TextButton(
                          onPressed: browse, child: const Text('Xem thêm'))
                    ]),
                    SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              for (final p in recommendations)
                                SizedBox(
                                    width: 155,
                                    height: 390 *
                                        MediaQuery.textScalerOf(context)
                                            .scale(14) /
                                        14,
                                    child: Padding(
                                        padding:
                                            const EdgeInsets.only(right: 8),
                                        child: ProductTile(
                                            shop: shop, product: p)))
                            ])),
                  ],
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _amount(String label, String value,
          {bool strong = false, bool green = false}) =>
      Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
                child: Text(label,
                    style: TextStyle(
                        color: strong ? inkDark : inkMuted,
                        fontSize: strong ? 16 : 14,
                        fontWeight:
                            strong ? FontWeight.w700 : FontWeight.w400))),
            const SizedBox(width: 10),
            Flexible(
                child: Align(
                    alignment: Alignment.centerRight,
                    child: Text(value,
                        textAlign: TextAlign.right,
                        style: TextStyle(
                            fontSize: strong ? 20 : 13,
                            color: strong
                                ? brand
                                : green
                                    ? const Color(0xff16a34a)
                                    : inkDark,
                            fontWeight:
                                strong ? FontWeight.w800 : FontWeight.w500))))
          ]));

  Widget _line(
      BuildContext context, MapEntry<String, int> line, bool selected) {
    final product = shop.product(line.key);
    final theme = Theme.of(context);
    final toggle = SizedBox(
        width: 32,
        child: Checkbox(
          value: selected,
          shape: const CircleBorder(),
          activeColor: brand,
          semanticLabel: 'Chọn ${product?.name ?? 'sản phẩm ngừng bán'}',
          onChanged: shop.checkoutLocked
              ? null
              : (value) => shop.selectCartItems([line.key], value == true),
        ));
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
              width: MediaQuery.sizeOf(context).width < 375 ? 82 : 100,
              height: 106,
              child: GestureDetector(
                  onTap: () => pushProduct(context, shop, product),
                  child:
                      ProductImage(src: product.image, fit: BoxFit.contain))),
        ),
        const SizedBox(width: 10),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (product.brand.isNotEmpty)
              Padding(
                  padding: const EdgeInsets.only(bottom: 5),
                  child: Text(product.brand,
                      style: const TextStyle(
                          fontSize: 12, fontWeight: FontWeight.w600))),
            Text(product.name,
                style: theme.textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.w800)),
            if (product.unit.isNotEmpty)
              Container(
                  margin: const EdgeInsets.symmetric(vertical: 5),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                  decoration: BoxDecoration(
                      color: purchaseTint,
                      borderRadius: BorderRadius.circular(20)),
                  child: Text(product.displayUnit,
                      style: theme.textTheme.bodySmall)),
            const SizedBox(height: 4),
            Text(vnd(product.price),
                style: const TextStyle(
                    color: brand, fontSize: 18, fontWeight: FontWeight.w800)),
            if (product.originalPrice > product.price)
              Wrap(
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(vnd(product.originalPrice),
                        style: const TextStyle(
                            color: inkMuted,
                            fontSize: 12,
                            decoration: TextDecoration.lineThrough)),
                    Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 3),
                        decoration: BoxDecoration(
                            color: blush,
                            borderRadius: BorderRadius.circular(20)),
                        child: Text(
                            'Giảm ${((product.originalPrice - product.price) * 100 ~/ product.originalPrice)}%',
                            style: const TextStyle(color: brand, fontSize: 11)))
                  ]),
            const SizedBox(height: 6),
            Container(
                decoration: BoxDecoration(
                    color: purchaseTint,
                    borderRadius: BorderRadius.circular(24)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(
                      tooltip: 'Giảm số lượng',
                      visualDensity: VisualDensity.compact,
                      onPressed: shop.checkoutLocked || line.value <= 1
                          ? null
                          : () => shop.setQuantity(line.key, line.value - 1),
                      icon: const Icon(Icons.remove, size: 18)),
                  Text('${line.value}',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  IconButton(
                      tooltip: 'Tăng số lượng',
                      visualDensity: VisualDensity.compact,
                      onPressed: shop.checkoutLocked ||
                              !product.purchasable ||
                              line.value >= product.stock ||
                              line.value >= 99
                          ? null
                          : () => shop.setQuantity(line.key, line.value + 1),
                      icon: const Icon(Icons.add, size: 18)),
                ])),
            if (line.value > product.stock)
              Text(
                product.stock == 0
                    ? 'Món đã hết hàng'
                    : 'Chỉ còn ${product.stock} phần',
                style: TextStyle(color: theme.colorScheme.error),
              ),
          ]),
        ),
        IconButton(
          constraints: const BoxConstraints.tightFor(width: 32, height: 40),
          padding: EdgeInsets.zero,
          tooltip: 'Bỏ ${product.name}',
          icon: const Icon(Icons.delete_outline, size: 20),
          onPressed:
              shop.checkoutLocked ? null : () => shop.setQuantity(line.key, 0),
        ),
      ]),
      if (shop.cartNeedsReview(line.key))
        Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 0, 0),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(shop.cartBaselines[line.key] == null
                  ? 'Giỏ cũ chưa lưu thông tin đối chiếu. Kiểm tra giá và quy cách hiện tại.'
                  : shop.cartBaselines[line.key]!['branch'] !=
                          shop.catalog?.branchId
                      ? 'Chi nhánh đã thay đổi. Kiểm tra thông tin tại chi nhánh hiện tại.'
                      : 'Thông tin sản phẩm vừa thay đổi.'),
              if (shop.cartBaselines[line.key] case final Json previous) ...[
                if (previous['price'] is int &&
                    previous['price'] != product.price)
                  Text('Giá khi thêm: ' +
                      vnd(previous['price']) +
                      ' · Hiện tại: ' +
                      vnd(product.price)),
                if (previous['unit'] != product.displayUnit)
                  Text('Quy cách khi thêm: ' +
                      str(previous['unit']) +
                      ' → ' +
                      product.displayUnit),
              ],
              TextButton(
                  key: Key('cart-review-' + line.key),
                  onPressed: shop.checkoutLocked ||
                          shop.loading ||
                          line.value > product.stock ||
                          !product.purchasable
                      ? null
                      : () => shop.acceptCartReview({line.key}),
                  child: const Text('Xác nhận thông tin mới')),
            ])),
      if (line.value > product.stock && product.stock > 0)
        Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
                onPressed: shop.checkoutLocked
                    ? null
                    : () => shop.setQuantity(line.key, product.stock),
                child: const Text('Dùng số lượng còn lại'))),
    ]);
  }
}
