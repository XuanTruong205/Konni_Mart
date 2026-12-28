// ignore_for_file: deprecated_member_use
import 'dart:convert';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'api.dart';
import 'catalog.dart';
import 'cart_reference_ui.dart';
import 'checkout.dart';
import 'growth_widgets.dart';
import 'orders.dart';
import 'purchase_ui.dart';
import 'shop.dart';

class CartRoute extends StatelessWidget {
  const CartRoute({super.key, required this.shop});
  final Shop shop;
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
            backgroundColor: Colors.white,
            surfaceTintColor: Colors.transparent,
            titleSpacing: 12,
            bottom: const PreferredSize(
              preferredSize: Size.fromHeight(1),
              child: Divider(height: 1, color: sakuraBorder),
            ),
            title: Row(children: [
              ClipOval(
                  child: Image.asset('assets/konni-mart-logo.jpg',
                      width: 32, height: 32, fit: BoxFit.cover)),
              const SizedBox(width: 8),
              const Flexible(
                  child: Text('KONNI MART',
                      style: TextStyle(
                          color: brand,
                          fontSize: 17,
                          fontWeight: FontWeight.w700)))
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
    final freeAbove = shop.deliveryPreference?['free_ship_threshold_vnd'] ??
        shop.deliveryPreference?['free_shipping_threshold_vnd'] ??
        shop.deliveryPreference?['free_above_vnd'];
    final freeThreshold = freeAbove is num && freeAbove > 0
        ? freeAbove.toInt()
        : null;
    final freeRemaining =
        freeThreshold == null ? null : (freeThreshold - subtotal).clamp(0, freeThreshold);
    final freeProgress = freeThreshold == null
        ? 0.0
        : (subtotal / freeThreshold).clamp(0.0, 1.0);
    final freeReached =
        freeThreshold != null && subtotal >= freeThreshold && subtotal > 0;
    final recommendations = shop.catalog?.products
            .where((p) =>
                p.purchasable && p.stock > 0 && !shop.cart.containsKey(p.id))
            .take(8)
            .toList() ??
        <Product>[];

    return Scaffold(
      backgroundColor: const Color(0xffffffff),
      body: CartBackdrop(
          child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: RefreshIndicator(
            onRefresh: shop.refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
              children: [
                Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 6,
                        children: [
                          const Text('Giỏ hàng',
                              style: TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.25,
                                  color: KonniColors.ink)),
                          Text('(${shop.cart.length} sản phẩm)',
                              style: const TextStyle(
                                  fontSize: 14, color: KonniColors.inkMuted)),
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
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                          color: freeReached
                              ? KonniColors.successSoft
                              : KonniColors.surfaceStage,
                          border: Border.all(
                            color: freeReached
                                ? const Color(0xffbbf7d0)
                                : KonniColors.border,
                          ),
                          borderRadius:
                              BorderRadius.circular(KonniRadius.card)),
                      child: InkWell(
                          onTap: () => showModalBottomSheet<void>(
                              context: context,
                              builder: (c) => SafeArea(
                                  child: Padding(
                                      padding: const EdgeInsets.all(24),
                                      child: Text(freeThreshold != null
                                          ? 'Miễn phí vận chuyển cho đơn từ ' +
                                              vnd(freeThreshold) +
                                              '. Phí được kiểm tra theo địa chỉ khi thanh toán.'
                                          : 'Chọn địa chỉ khi thanh toán để kiểm tra phí và ưu đãi vận chuyển.')))),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(children: [
                                Icon(
                                    freeReached
                                        ? Icons.check_circle_rounded
                                        : Icons.local_shipping_outlined,
                                    size: 21,
                                    color: freeReached
                                        ? const Color(0xff1f8a5b)
                                        : inkDark),
                                const SizedBox(width: 8),
                                Expanded(
                                    child: Text.rich(
                                        TextSpan(children: [
                                          if (freeReached) ...[
                                            const TextSpan(
                                                text: 'Đã đạt ',
                                                style: TextStyle(
                                                    color: Color(0xff1f8a5b))),
                                            const TextSpan(
                                                text: 'Miễn phí vận chuyển',
                                                style: TextStyle(
                                                    fontWeight: FontWeight.w700,
                                                    color: Color(0xff1f8a5b))),
                                          ] else if (freeRemaining != null &&
                                              freeRemaining > 0 &&
                                              subtotal > 0) ...[
                                            const TextSpan(text: 'Mua thêm '),
                                            TextSpan(
                                                text: vnd(freeRemaining),
                                                style: const TextStyle(
                                                    fontWeight: FontWeight.w700,
                                                    color: brand)),
                                            const TextSpan(
                                                text: ' để được '),
                                            const TextSpan(
                                                text: 'Miễn phí vận chuyển',
                                                style: TextStyle(
                                                    fontWeight: FontWeight.w700,
                                                    color: brand)),
                                          ] else ...[
                                            const TextSpan(
                                                text: 'Miễn phí vận chuyển',
                                                style: TextStyle(
                                                    fontWeight: FontWeight.w700,
                                                    color: brand)),
                                            TextSpan(
                                                text: freeThreshold != null
                                                    ? ' cho đơn từ '
                                                    : ' · Theo khu vực giao'),
                                            if (freeThreshold != null)
                                              TextSpan(
                                                  text: vnd(freeThreshold),
                                                  style: const TextStyle(
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color: brand,
                                                      decoration: TextDecoration
                                                          .underline)),
                                          ],
                                        ]),
                                        style: const TextStyle(
                                            fontSize: 12.2,
                                            height: 1.3,
                                            color: inkDark))),
                                const SizedBox(width: 6),
                                const Icon(Icons.chevron_right_rounded,
                                    size: 20, color: Color(0xff9ca3af)),
                              ]),
                              if (freeThreshold != null) ...[
                                const SizedBox(height: 6),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(99),
                                  child: LinearProgressIndicator(
                                    value: freeProgress,
                                    minHeight: 4,
                                    backgroundColor: freeReached
                                        ? const Color(0xffc9ecd9)
                                        : const Color(0xffe5e7eb),
                                    valueColor: AlwaysStoppedAnimation(
                                      freeReached
                                          ? const Color(0xff1f8a5b)
                                          : brand,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ))),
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
                  for (final entry in shop.cart.entries.toList().asMap().entries) ...[
                    if (entry.key > 0)
                      const Divider(height: 1, color: KonniColors.border),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      key: ValueKey(entry.value.key),
                      child: _line(
                        context,
                        entry.value,
                        selected.contains(entry.value.key),
                      ),
                    ),
                  ],
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: browse,
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('Thêm sản phẩm khác'),
                      style: TextButton.styleFrom(
                        foregroundColor: KonniColors.inkSecondary,
                        textStyle: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  CartVoucherField(
                      controller: coupon,
                      enabled: !shop.checkoutLocked,
                      busy: applying,
                      message: couponMessage,
                      onChanged: (_) => setState(() {
                            quote = null;
                            couponMessage = null;
                          }),
                      onApply: enabled ? applyCoupon : null),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: KonniColors.surfaceSubtle,
                      borderRadius: BorderRadius.circular(KonniRadius.card),
                      border: Border.all(color: KonniColors.border),
                    ),
                    child: Column(children: [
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
                      const Divider(color: KonniColors.border, height: 18),
                      _amount(
                          currentQuote == null ? 'Tổng tạm tính' : 'Tổng cộng',
                          vnd(currentQuote == null
                              ? subtotal
                              : integer(currentQuote['total'])),
                          strong: true),
                    ]),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                          onPressed: enabled
                              ? () {
                                  HapticFeedback.lightImpact();
                                  Navigator.of(context).push<void>(
                                      MaterialPageRoute(
                                          builder: (_) => CheckoutPage(
                                              shop: shop,
                                              selected: Set.of(selected))));
                                }
                              : null,
                          style: FilledButton.styleFrom(
                              backgroundColor: KonniColors.brand,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 12),
                              minimumSize: const Size(0, 50),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(
                                    KonniRadius.control),
                              )),
                          child: const Text('Tiến hành thanh toán',
                              style: TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w700)))),
                  Builder(builder: (_) {
                    final cartAnchors = shop.cart.keys
                        .map(shop.product)
                        .whereType<Product>()
                        .toList();
                    final plan = resolveSmartCrossSell(
                      shop,
                      cartAnchors,
                      excludeIds: shop.cart.keys.toSet(),
                      limit: 6,
                      displayScope: 'cart',
                    );
                    if (plan.offers.isEmpty) return const SizedBox.shrink();
                    return Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: SmartCrossSellSection(
                        shop: shop,
                        offers: plan.offers,
                        title: plan.title ?? 'Mua kèm deal sốc',
                        subtitle: plan.subtitle ??
                            'Thường mua cùng các sản phẩm trong giỏ của bạn',
                      ),
                    );
                  }),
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
                              for (final product in recommendations)
                                CartRecommendation(shop: shop, product: product)
                            ])),
                  ],
                ],
              ],
            ),
          ),
        ),
      )),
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
                        height: 1.25,
                        color: strong ? KonniColors.ink : KonniColors.inkMuted,
                        fontSize: strong ? 15 : 13,
                        fontWeight:
                            strong ? FontWeight.w700 : FontWeight.w400))),
            const SizedBox(width: 10),
            Flexible(
                child: Align(
                    alignment: Alignment.centerRight,
                    child: AnimatedSwitcher(
                      duration: KonniMotion.fast,
                      child: Text(value,
                          key: ValueKey(value),
                          textAlign: TextAlign.right,
                          style: KonniText.price(
                              fontSize: strong ? 18 : 13,
                              color: strong
                                  ? KonniColors.brand
                                  : green
                                      ? KonniColors.success
                                      : KonniColors.ink,
                              fontWeight: strong
                                  ? FontWeight.w700
                                  : FontWeight.w600)),
                    )))
          ]));

  Widget _line(
      BuildContext context, MapEntry<String, int> line, bool selected) {
    final product = shop.product(line.key);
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
      CartProductCardContent(
          shop: shop,
          product: product,
          quantity: line.value,
          selected: selected),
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
