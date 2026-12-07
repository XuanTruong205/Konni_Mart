// ignore_for_file: deprecated_member_use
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
        appBar: AppBar(title: const Text('Giỏ hàng')),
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

class CartPage extends StatelessWidget {
  const CartPage({super.key, required this.shop, required this.browse});
  final Shop shop;
  final VoidCallback browse;

  @override
  Widget build(BuildContext context) {
    final selected = shop.selectedCartIds;
    final allSelected = selected.length == shop.cart.length;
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
                Text(product.displayUnit, style: theme.textTheme.bodySmall),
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
        child: QuantityControl(shop: shop, product: product),
      ),
    ]);
  }
}
