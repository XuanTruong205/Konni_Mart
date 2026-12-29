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
import 'motion_ui.dart';
import 'orders.dart';
import 'purchase_ui.dart';
import 'shop.dart';

class CartRoute extends StatelessWidget {
  const CartRoute({super.key, required this.shop});
  final Shop shop;
  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: KonniColors.canvas,
        appBar: AppBar(
          backgroundColor: KonniColors.canvas,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          titleSpacing: 8,
          title: const Text(
            'KONNI MART',
            style: TextStyle(
              color: KonniColors.ink,
              fontSize: 16.5,
              letterSpacing: -0.2,
              fontWeight: FontWeight.w700,
            ),
          ),
          actions: [
            IconButton(
              tooltip: 'Yêu thích',
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute(builder: (_) => FavoritesPage(shop: shop)),
              ),
              icon: const Icon(Icons.favorite_border_rounded),
            ),
          ],
        ),
        body: SafeArea(
          top: false,
          bottom: false,
          child: ListenableBuilder(
            listenable: shop,
            builder: (context, _) => CartPage(
              shop: shop,
              browse: () =>
                  Navigator.of(context).popUntil((route) => route.isFirst),
            ),
          ),
        ),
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

    void openCheckout() {
      if (!enabled) return;
      HapticFeedback.lightImpact();
      Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => CheckoutPage(
            shop: shop,
            selected: Set.of(selected),
          ),
        ),
      );
    }

    Future<void> confirmClearCart() async {
      if (shop.checkoutLocked || shop.cart.isEmpty) return;
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Xóa toàn bộ giỏ hàng?'),
          content: const Text(
            'Các sản phẩm đang chọn trong giỏ sẽ được xóa khỏi danh sách.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Giữ lại'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Xóa hết'),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
      for (final id in shop.cart.keys.toList()) {
        await shop.setQuantity(id, 0);
      }
    }

    final displayPayable = currentQuote == null
        ? subtotal
        : integer(currentQuote['total']);
    final zoneName = str(shop.deliveryPreference?['name']).trim();

    return Scaffold(
      backgroundColor: KonniColors.canvas,
      body: CartBackdrop(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: Column(
              children: [
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: shop.refresh,
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Row(
                            children: [
                              Expanded(
                                child: Wrap(
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  spacing: 6,
                                  children: [
                                    const Text(
                                      'Giỏ hàng',
                                      style: TextStyle(
                                        fontSize: 22,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: -0.35,
                                        color: KonniColors.ink,
                                      ),
                                    ),
                                    Text(
                                      '(${shop.cart.length} sản phẩm)',
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        color: KonniColors.inkMuted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (shop.cart.isNotEmpty && !shop.checkoutLocked)
                                TextButton(
                                  onPressed: confirmClearCart,
                                  style: TextButton.styleFrom(
                                    foregroundColor: KonniColors.inkMuted,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    minimumSize: const Size(44, 36),
                                  ),
                                  child: const Text(
                                    'Xóa hết',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        PendingOrderCard(shop: shop),
                        if (shop.error != null)
                          PurchasePanel(
                            child: const Text(
                              'Chưa cập nhật được giá và tồn. Kéo xuống để thử lại.',
                            ),
                          ),
                        if (shop.cartWarning != null)
                          PurchasePanel(
                            child: Column(
                              children: [
                                Text(shop.cartWarning!),
                                TextButton(
                                  onPressed: shop.retryCartSave,
                                  child: const Text('Lưu lại giỏ'),
                                ),
                              ],
                            ),
                          ),
                        if (shop.cart.isEmpty) ...[
                          const SizedBox(height: 12),
                          PurchaseEmpty(
                            'Giỏ hàng đang trống.',
                            icon: Icons.shopping_basket_outlined,
                            message:
                                'Khám phá sản phẩm cho mẹ, bé và gia đình.',
                            action: FilledButton(
                              onPressed: browse,
                              child: const Text('Khám phá sản phẩm'),
                            ),
                          ),
                          if (last != null) ...[
                            const SizedBox(height: 12),
                            PurchasePanel(
                              padding: EdgeInsets.zero,
                              child: ListTile(
                                leading:
                                    const Icon(Icons.receipt_long_outlined),
                                title: const Text('Theo dõi đơn vừa đặt'),
                                subtitle: Text(orderId(last)),
                                trailing: const Icon(Icons.chevron_right),
                                onTap: () => Navigator.of(context).push<void>(
                                  MaterialPageRoute(
                                    builder: (_) => OrderDetailPage(
                                      shop: shop,
                                      id: orderId(last),
                                      initial: last,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ] else ...[
                          if (freeThreshold != null)
                            _FreeshipProgressBanner(
                              freeThreshold: freeThreshold,
                              freeRemaining: freeRemaining,
                              freeProgress: freeProgress,
                              freeReached: freeReached,
                              subtotal: subtotal,
                            ),
                          if (!accepting || !available) ...[
                            PurchasePanel(
                              child: Text(
                                accepting
                                    ? 'Giảm số lượng hoặc bỏ chọn món hết hàng để tiếp tục.'
                                    : 'Cửa hàng hiện chưa nhận đơn mới. Kéo xuống để làm mới.',
                                style:
                                    TextStyle(color: theme.colorScheme.error),
                              ),
                            ),
                            const SizedBox(height: 10),
                          ],
                          AnimatedSize(
                            duration: MediaQuery.disableAnimationsOf(context)
                                ? Duration.zero
                                : KonniMotion.normal,
                            curve: KonniMotion.curve,
                            alignment: Alignment.topCenter,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                for (final entry in shop.cart.entries
                                    .toList()
                                    .asMap()
                                    .entries) ...[
                                  if (entry.key > 0)
                                    const Divider(
                                      height: 1,
                                      color: KonniColors.border,
                                    ),
                                  KonniStaggerIn(
                                    key: ValueKey('cart-row-${entry.value.key}'),
                                    index: entry.key,
                                    stepMs: 36,
                                    baseMs: 240,
                                    maxStaggerIndex: 6,
                                    offsetY: 10,
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                          vertical: 11),
                                      key: ValueKey(entry.value.key),
                                      child: _line(
                                        context,
                                        entry.value,
                                        selected.contains(entry.value.key),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton.icon(
                              onPressed: browse,
                              icon: const Icon(Icons.add_rounded, size: 18),
                              label: const Text('Thêm sản phẩm khác'),
                              style: TextButton.styleFrom(
                                foregroundColor: KonniColors.brand,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 6,
                                ),
                                textStyle: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          CartVoucherField(
                            controller: coupon,
                            enabled: !shop.checkoutLocked,
                            busy: applying,
                            message: couponMessage,
                            onChanged: (_) => setState(() {
                              quote = null;
                              couponMessage = null;
                            }),
                            onApply: enabled ? applyCoupon : null,
                          ),
                          const SizedBox(height: 14),
                          // Video-style 3 quick preview rows (Deliver to / Method / Payment)
                          _CartPreviewRow(
                            icon: Icons.location_on_outlined,
                            title: 'Giao đến',
                            value: zoneName.isNotEmpty
                                ? zoneName
                                : 'Chọn địa chỉ ở bước tiếp theo',
                            onTap: enabled ? openCheckout : null,
                          ),
                          const Divider(height: 1, color: KonniColors.border),
                          _CartPreviewRow(
                            icon: Icons.storefront_outlined,
                            title: 'Nhận hàng',
                            value: 'Giao tận nơi hoặc Nhận tại quầy',
                            onTap: enabled ? openCheckout : null,
                          ),
                          const Divider(height: 1, color: KonniColors.border),
                          _CartPreviewRow(
                            icon: Icons.account_balance_wallet_outlined,
                            title: 'Thanh toán',
                            value: 'VietQR · Tiền mặt (COD)',
                            onTap: enabled ? openCheckout : null,
                          ),
                          const Divider(height: 18, color: KonniColors.border),
                          _amount(
                            'Tạm tính (${selected.length} sản phẩm)',
                            vnd(subtotal),
                          ),
                          _amount(
                            'Phí vận chuyển',
                            currentQuote == null
                                ? 'Tính khi thanh toán'
                                : integer(currentQuote['shipping']) == 0
                                    ? 'Miễn phí'
                                    : vnd(integer(currentQuote['shipping'])),
                            green: currentQuote != null &&
                                integer(currentQuote['shipping']) == 0,
                          ),
                          if (currentQuote != null &&
                              integer(currentQuote['discount']) > 0)
                            _amount(
                              'Giảm giá',
                              '−${vnd(integer(currentQuote['discount']))}',
                            ),
                          const SizedBox(height: 4),
                          _amount(
                            currentQuote == null
                                ? 'Tổng tạm tính'
                                : 'Tổng cộng',
                            vnd(displayPayable),
                            strong: true,
                          ),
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
                            if (plan.offers.isEmpty) {
                              return const SizedBox.shrink();
                            }
                            return Padding(
                              padding: const EdgeInsets.only(top: 18),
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
                            Row(
                              children: [
                                const Expanded(
                                  child: Text(
                                    'Sản phẩm gợi ý cho bạn',
                                    style: TextStyle(
                                      fontSize: 16.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                TextButton(
                                  onPressed: browse,
                                  child: const Text('Xem thêm'),
                                ),
                              ],
                            ),
                            SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  for (final product in recommendations)
                                    CartRecommendation(
                                      shop: shop,
                                      product: product,
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ],
                    ),
                  ),
                ),
                if (shop.cart.isNotEmpty)
                  DecoratedBox(
                    decoration: const BoxDecoration(
                      color: KonniColors.canvas,
                      border: Border(
                        top: BorderSide(color: KonniColors.border),
                      ),
                    ),
                    child: SafeArea(
                      top: false,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                        child: SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            onPressed: enabled ? openCheckout : null,
                            style: FilledButton.styleFrom(
                              backgroundColor: KonniColors.brand,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 18,
                                vertical: 13,
                              ),
                              minimumSize: const Size(0, 50),
                              shape: const StadiumBorder(),
                            ),
                            child: const Text(
                              'Tiến hành thanh toán',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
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
                    child: DuoPriceCounter(
                      text: value,
                      textAlign: TextAlign.right,
                      style: KonniText.price(
                          fontSize: strong ? 18 : 13,
                          color: strong
                              ? KonniColors.brand
                              : green
                                  ? KonniColors.success
                                  : KonniColors.ink,
                          fontWeight:
                              strong ? FontWeight.w700 : FontWeight.w600),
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

class _CartPreviewRow extends StatelessWidget {
  const _CartPreviewRow({
    required this.icon,
    required this.title,
    required this.value,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 11),
        child: Row(
          children: [
            Icon(icon, size: 19, color: KonniColors.inkMuted),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 12,
                      color: KonniColors.inkMuted,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: KonniColors.ink,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: KonniColors.inkSubtle,
            ),
          ],
        ),
      ),
    );
  }
}

/// Smooth animated freeship progress banner (00:10 reference video) with
/// spring check pop when crossing the threshold (`false -> true`).
class _FreeshipProgressBanner extends StatefulWidget {
  const _FreeshipProgressBanner({
    required this.freeThreshold,
    required this.freeRemaining,
    required this.freeProgress,
    required this.freeReached,
    required this.subtotal,
  });

  final int freeThreshold;
  final int? freeRemaining;
  final double freeProgress;
  final bool freeReached;
  final int subtotal;

  @override
  State<_FreeshipProgressBanner> createState() =>
      _FreeshipProgressBannerState();
}

class _FreeshipProgressBannerState extends State<_FreeshipProgressBanner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _checkPopCtrl;
  late final Animation<double> _checkScale;

  @override
  void initState() {
    super.initState();
    _checkPopCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
      value: widget.freeReached ? 1.0 : 0.0,
    );
    _checkScale = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(begin: 0.65, end: 1.24)
            .chain(CurveTween(curve: Curves.easeOutCubic)),
        weight: 52,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.24, end: 1.0)
            .chain(CurveTween(curve: KonniMotion.spring)),
        weight: 48,
      ),
    ]).animate(_checkPopCtrl);
  }

  @override
  void didUpdateWidget(covariant _FreeshipProgressBanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (widget.freeReached && !oldWidget.freeReached) {
      if (reduceMotion) {
        _checkPopCtrl.value = 1.0;
      } else {
        _checkPopCtrl.forward(from: 0.0);
      }
    } else if (!widget.freeReached && oldWidget.freeReached) {
      _checkPopCtrl.value = 0.0;
    }
  }

  @override
  void dispose() {
    _checkPopCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final duration = reduceMotion ? Duration.zero : KonniMotion.normal;
    final targetFill =
        widget.freeReached ? KonniColors.success : KonniColors.brand;
    final targetTrack =
        widget.freeReached ? const Color(0xffc9ecd9) : KonniColors.border;

    return AnimatedContainer(
      duration: duration,
      curve: KonniMotion.curve,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: widget.freeReached
            ? KonniColors.successSoft
            : KonniColors.surfaceStage,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              AnimatedSwitcher(
                duration: reduceMotion ? Duration.zero : KonniMotion.fast,
                switchInCurve: KonniMotion.curve,
                transitionBuilder: (child, anim) => ScaleTransition(
                  scale: anim,
                  child: FadeTransition(opacity: anim, child: child),
                ),
                child: widget.freeReached
                    ? ScaleTransition(
                        key: const ValueKey('freeship-check'),
                        scale: reduceMotion
                            ? const AlwaysStoppedAnimation<double>(1.0)
                            : _checkScale,
                        child: const Icon(
                          Icons.check_circle_rounded,
                          size: 18,
                          color: KonniColors.success,
                        ),
                      )
                    : const Icon(
                        Icons.local_shipping_outlined,
                        key: ValueKey('freeship-truck'),
                        size: 18,
                        color: KonniColors.ink,
                      ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      if (widget.freeReached) ...[
                        const TextSpan(
                          text: 'Đã đạt ',
                          style: TextStyle(color: KonniColors.success),
                        ),
                        const TextSpan(
                          text: 'Miễn phí vận chuyển',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: KonniColors.success,
                          ),
                        ),
                      ] else if (widget.freeRemaining != null &&
                          widget.freeRemaining! > 0 &&
                          widget.subtotal > 0) ...[
                        const TextSpan(text: 'Mua thêm '),
                        TextSpan(
                          text: vnd(widget.freeRemaining!),
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: KonniColors.brand,
                          ),
                        ),
                        const TextSpan(text: ' để Miễn phí vận chuyển'),
                      ] else ...[
                        const TextSpan(
                          text: 'Miễn phí vận chuyển',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: KonniColors.brand,
                          ),
                        ),
                        TextSpan(
                          text: ' cho đơn từ ${vnd(widget.freeThreshold)}',
                        ),
                      ],
                    ],
                  ),
                  style: const TextStyle(
                    fontSize: 12,
                    height: 1.3,
                    color: KonniColors.ink,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          TweenAnimationBuilder<Color?>(
            tween: ColorTween(end: targetFill),
            duration: duration,
            curve: KonniMotion.curve,
            builder: (_, fillColor, __) => TweenAnimationBuilder<Color?>(
              tween: ColorTween(end: targetTrack),
              duration: duration,
              curve: KonniMotion.curve,
              builder: (_, trackColor, __) => DuoXpProgressBar(
                value: widget.freeProgress,
                height: 5.5,
                fillColor: fillColor ?? targetFill,
                trackColor: trackColor ?? targetTrack,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
