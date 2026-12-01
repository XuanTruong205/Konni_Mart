// Material remains available through the Flutter SDK for older toolchains.
// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import 'api.dart';
import 'checkout.dart';
import 'purchase_ui.dart';
import 'shop.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key, required this.shop, required this.onBrowse});
  final Shop shop;
  final void Function({String categoryId, bool offers}) onBrowse;

  void _openBanner(BuildContext context, String target) {
    if (target.startsWith('product:')) {
      final product = shop.product(target.substring(8));
      if (product != null) {
        pushProduct(context, shop, product);
        return;
      }
    }
    if (target == 'sale') {
      onBrowse(offers: true);
      return;
    }
    final exists =
        shop.catalog?.categories.any((item) => item['id'] == target) == true;
    onBrowse(categoryId: exists ? target : '');
  }

  @override
  Widget build(BuildContext context) {
    final catalog = shop.catalog;
    if (catalog == null) return CatalogAvailability(shop: shop);
    final cms = catalog.cms;
    final banners =
        rows(cms['banners']).where((item) => item['active'] == true).toList();
    final hero = banners.isEmpty
        ? <String, dynamic>{}
        : banners.firstWhere(
            (item) => item['id'] == 'hero-main',
            orElse: () => banners.first,
          );
    final discounts = shop.products
        .where((item) => item.originalPrice > item.price)
        .take(4)
        .toList();
    final configured = cms['featuredProductIds'];
    final featured = configured is List
        ? configured.map(str).map(shop.product).whereType<Product>().toList()
        : shop.products.where((product) => product.stock > 0).take(4).toList();
    final blocks = cms['blocks'] is List
        ? rows(cms['blocks'])
        : [
            {'id': 'hero', 'visible': true, 'order': 0},
            {'id': 'categories', 'visible': true, 'order': 1},
            {'id': 'sale', 'visible': true, 'order': 2},
            {'id': 'featured', 'visible': true, 'order': 3},
            {'id': 'benefits', 'visible': true, 'order': 4},
          ];
    blocks.sort((a, b) => integer(a['order']).compareTo(integer(b['order'])));
    return RefreshIndicator(
        onRefresh: shop.refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 28),
          children: [
            _BrowseSearch(shop: shop),
            const SizedBox(height: 10),
            if (str(cms['announcement']).isNotEmpty)
              Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(str(cms['announcement']),
                      style: const TextStyle(color: brand))),
            if (shop.error != null) Text(shop.error!),
            if (!catalog.acceptingOrders)
              const Card(
                  child: ListTile(
                      title: Text('Cửa hàng đang tạm ngưng nhận đơn mới.'))),
            for (final block in blocks.where((item) => item['visible'] == true))
              ...switch (block['id']) {
                'hero' => [
                    ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: Stack(children: [
                          const Positioned.fill(
                              child: ColoredBox(color: Color(0xff650f24))),
                          if (str(hero['image']).startsWith('https://'))
                            Positioned.fill(
                                child: Opacity(
                                    opacity: .24,
                                    child:
                                        ProductImage(src: str(hero['image'])))),
                          Padding(
                              padding: const EdgeInsets.all(22),
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                        str(cms['heroTitle']).isEmpty
                                            ? 'Đi chợ tươi mỗi ngày'
                                            : str(cms['heroTitle']),
                                        style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 28,
                                            height: 1.17,
                                            fontWeight: FontWeight.w800)),
                                    if (str(cms['heroSubtitle']).isNotEmpty)
                                      Padding(
                                          padding:
                                              const EdgeInsets.only(top: 10),
                                          child: Text(str(cms['heroSubtitle']),
                                              style: const TextStyle(
                                                  color: Colors.white))),
                                    const SizedBox(height: 15),
                                    FilledButton(
                                        onPressed: () => _openBanner(
                                            context, str(hero['target'])),
                                        style: FilledButton.styleFrom(
                                            backgroundColor: Colors.white,
                                            foregroundColor: brand),
                                        child: const Text('Đi chợ ngay')),
                                  ])),
                        ])),
                    for (final banner in banners.where((item) => item != hero))
                      Card(
                          child: ListTile(
                              title: Text(str(banner['title'])),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () =>
                                  _openBanner(context, str(banner['target'])))),
                  ],
                'categories' when catalog.categories.isNotEmpty => [
                    const SectionHeading('Đi chợ theo danh mục'),
                    Wrap(spacing: 8, runSpacing: 4, children: [
                      for (final item in catalog.categories)
                        ActionChip(
                            label: Text(str(item['name'])),
                            onPressed: () =>
                                onBrowse(categoryId: str(item['id']))),
                    ]),
                  ],
                'sale'
                    when discounts.isNotEmpty ||
                        catalog.promotions.isNotEmpty =>
                  [
                    SectionHeading('Ưu đãi hôm nay',
                        action: discounts.isEmpty
                            ? null
                            : () => onBrowse(offers: true)),
                    for (final offer in catalog.promotions)
                      Card(
                          color: blush,
                          child: ListTile(
                              title: Text(str(offer['title'])),
                              subtitle: Text(str(offer['code'])),
                              trailing: TextButton(
                                  onPressed: shop.pending != null ||
                                          shop.coupon == offer['code']
                                      ? null
                                      : () async {
                                          await shop
                                              .setCoupon(str(offer['code']));
                                          if (context.mounted)
                                            ScaffoldMessenger.of(context)
                                                .showSnackBar(const SnackBar(
                                                    content: Text(
                                                        'Đã lưu mã vào giỏ.')));
                                        },
                                  child: Text(shop.coupon == offer['code']
                                      ? 'Đã lưu'
                                      : 'Lưu mã')))),
                    if (discounts.isNotEmpty)
                      ProductGrid(products: discounts, shop: shop),
                  ],
                'featured' when featured.isNotEmpty => [
                    SectionHeading('Gợi ý cho bạn', action: () => onBrowse()),
                    ProductGrid(products: featured, shop: shop),
                  ],
                'benefits' => [
                    const SizedBox(height: 12),
                    const ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.local_shipping_outlined),
                        title: Text('Giao tận nơi hoặc nhận tại quầy'),
                        subtitle:
                            Text('Xem tổng tiền trước khi xác nhận đơn.')),
                  ],
                _ => <Widget>[],
              },
          ],
        ));
  }
}

class _BrowseSearch extends StatelessWidget {
  const _BrowseSearch({required this.shop});
  final Shop shop;

  @override
  Widget build(BuildContext context) => PurchasePanel(
        color: purchaseTint,
        padding: EdgeInsets.zero,
        child: ListTile(
          leading: const Icon(Icons.search, color: brand),
          title: const Text('Tìm sản phẩm'),
          onTap: () =>
              showSearch<void>(context: context, delegate: ProductSearch(shop)),
        ),
      );
}

class SectionHeading extends StatelessWidget {
  const SectionHeading(this.title, {super.key, this.action});
  final String title;
  final VoidCallback? action;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 20, bottom: 8),
        child: Row(children: [
          Expanded(
              child: Text(title,
                  style: Theme.of(context)
                      .textTheme
                      .titleLarge
                      ?.copyWith(fontWeight: FontWeight.w700))),
          if (action != null)
            TextButton(onPressed: action, child: const Text('Xem tất cả')),
        ]),
      );
}

class CatalogAvailability extends StatelessWidget {
  const CatalogAvailability({super.key, required this.shop});
  final Shop shop;
  @override
  Widget build(BuildContext context) => Center(
          child: Padding(
        padding: const EdgeInsets.all(24),
        child: shop.loading
            ? const CircularProgressIndicator()
            : Column(mainAxisSize: MainAxisSize.min, children: [
                Text(shop.error ?? 'Danh mục đang được chuẩn bị.',
                    textAlign: TextAlign.center),
                const SizedBox(height: 10),
                OutlinedButton(
                    onPressed: shop.refresh,
                    child: const Text('Tải lại danh mục')),
              ]),
      ));
}

class ProductImage extends StatelessWidget {
  const ProductImage({super.key, required this.src});
  final String src;
  @override
  Widget build(BuildContext context) {
    const placeholder = ColoredBox(
        color: blush,
        child:
            Center(child: Icon(Icons.shopping_basket_outlined, color: brand)));
    final link = Uri.tryParse(src);
    if (link == null || !['https', 'http'].contains(link.scheme))
      return placeholder;
    return Image.network(src,
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
        errorBuilder: (context, error, stack) => placeholder);
  }
}

class ProductGrid extends StatelessWidget {
  const ProductGrid({super.key, required this.products, required this.shop});
  final List<Product> products;
  final Shop shop;
  @override
  Widget build(BuildContext context) =>
      LayoutBuilder(builder: (context, constraints) {
        final columns = constraints.maxWidth >= 960
            ? 4
            : constraints.maxWidth >= 620
                ? 3
                : 2;
        final width = (constraints.maxWidth - (columns - 1) * 10) / columns;
        return Wrap(spacing: 10, runSpacing: 10, children: [
          for (final item in products)
            SizedBox(
                width: width, child: ProductTile(shop: shop, product: item)),
        ]);
      });
}

void pushProduct(BuildContext context, Shop shop, Product product) =>
    Navigator.push<void>(
      context,
      MaterialPageRoute(
          builder: (_) => ProductPage(shop: shop, product: product)),
    );

class ProductTile extends StatelessWidget {
  const ProductTile({super.key, required this.shop, required this.product});
  final Shop shop;
  final Product product;
  @override
  Widget build(BuildContext context) => Card(
        color: Colors.white,
        elevation: 0,
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: const BorderSide(color: Color(0xffecdde1))),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Stack(children: [
            InkWell(
                onTap: () => pushProduct(context, shop, product),
                child: AspectRatio(
                    aspectRatio: 1.24,
                    child: ProductImage(src: product.image))),
            Positioned(
                top: 5,
                right: 5,
                child: IconButton.filledTonal(
                  tooltip: shop.favorites.contains(product.id)
                      ? 'Bỏ yêu thích'
                      : 'Yêu thích',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => shop.toggleFavorite(product.id),
                  icon: Icon(
                      shop.favorites.contains(product.id)
                          ? Icons.favorite
                          : Icons.favorite_border,
                      size: 19,
                      color: brand),
                )),
          ]),
          Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  InkWell(
                      onTap: () => pushProduct(context, shop, product),
                      child: Text(product.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w700))),
                  Text(product.unit,
                      style: Theme.of(context).textTheme.bodySmall),
                  const SizedBox(height: 5),
                  Text(vnd(product.price),
                      style: const TextStyle(
                          color: brand, fontWeight: FontWeight.w800)),
                  if (product.originalPrice > product.price)
                    Text(vnd(product.originalPrice),
                        style: const TextStyle(
                            decoration: TextDecoration.lineThrough,
                            fontSize: 11)),
                  const SizedBox(height: 3),
                  if (product.stock <= 0)
                    const Text('Hết hàng', style: TextStyle(fontSize: 12))
                  else
                    QuantityControl(shop: shop, product: product),
                ],
              )),
        ]),
      );
}

class QuantityControl extends StatelessWidget {
  const QuantityControl({super.key, required this.shop, required this.product});
  final Shop shop;
  final Product product;
  @override
  Widget build(BuildContext context) {
    final qty = shop.cart[product.id] ?? 0;
    final locked = shop.pending != null || shop.ordering;
    if (qty == 0)
      return SizedBox(
          width: double.infinity,
          child: FilledButton.tonal(
            onPressed: locked || product.stock <= 0
                ? null
                : () => shop.setQuantity(product.id, 1),
            child: const Text('Thêm vào giỏ',
                maxLines: 1, overflow: TextOverflow.ellipsis),
          ));
    return Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
      IconButton(
          tooltip: 'Giảm số lượng',
          onPressed:
              locked ? null : () => shop.setQuantity(product.id, qty - 1),
          icon: const Icon(Icons.remove)),
      Text('$qty'),
      IconButton(
          tooltip: 'Tăng số lượng',
          onPressed: locked || qty >= product.stock
              ? null
              : () => shop.setQuantity(product.id, qty + 1),
          icon: const Icon(Icons.add)),
    ]);
  }
}

class ProductPage extends StatefulWidget {
  const ProductPage({super.key, required this.shop, required this.product});
  final Shop shop;
  final Product product;
  @override
  State<ProductPage> createState() => _ProductPageState();
}

class _ProductPageState extends State<ProductPage> {
  final _messenger = GlobalKey<ScaffoldMessengerState>();
  Future<void> _buyNow(Product product) async {
    var quantity = 1;
    final selected = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => StatefulBuilder(
          builder: (context, update) => SafeArea(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                  child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text('Chọn số lượng',
                            style: Theme.of(context).textTheme.titleLarge),
                        const SizedBox(height: 12),
                        PurchasePanel(
                          padding: const EdgeInsets.all(10),
                          child: Row(children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: SizedBox(
                                  width: 52,
                                  height: 52,
                                  child: ProductImage(src: product.image)),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                                child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(product.name,
                                    style:
                                        Theme.of(context).textTheme.titleSmall),
                                if (product.unit.isNotEmpty) Text(product.unit),
                              ],
                            )),
                            const SizedBox(width: 8),
                            Text(vnd(product.price),
                                style: const TextStyle(
                                    color: brand, fontWeight: FontWeight.w700)),
                          ]),
                        ),
                        const SizedBox(height: 8),
                        Row(children: [
                          const Expanded(child: Text('Số lượng')),
                          IconButton(
                              tooltip: 'Giảm số lượng',
                              onPressed: quantity > 1
                                  ? () => update(() => quantity--)
                                  : null,
                              icon: const Icon(Icons.remove_circle_outline)),
                          Text('$quantity',
                              style: Theme.of(context).textTheme.titleMedium),
                          IconButton(
                              tooltip: 'Tăng số lượng',
                              onPressed: quantity < product.stock
                                  ? () => update(() => quantity++)
                                  : null,
                              icon: const Icon(Icons.add_circle_outline)),
                        ]),
                        const SizedBox(height: 8),
                        FilledButton(
                            onPressed: () => Navigator.pop(context, quantity),
                            child: Text(
                                'Tiếp tục · ${vnd(product.price * quantity)}')),
                      ]),
                ),
              )),
    );
    if (!mounted || selected == null || widget.shop.checkoutLocked) return;
    await Navigator.of(context).push<void>(MaterialPageRoute(
      builder: (_) =>
          CheckoutPage(shop: widget.shop, buyNow: (product.id, selected)),
    ));
  }

  late final reviews = widget.shop.api
      .request('/products/${Uri.encodeComponent(widget.product.id)}/reviews');
  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: widget.shop,
      builder: (context, _) {
        final current = widget.shop.product(widget.product.id);
        final inCatalog = current != null;
        final item = current ?? widget.product;
        final theme = Theme.of(context);
        final canAdd = inCatalog &&
            !widget.shop.checkoutLocked &&
            (widget.shop.cart[item.id] ?? 0) < item.stock;
        final canBuy = inCatalog &&
            !widget.shop.checkoutLocked &&
            item.stock > 0 &&
            widget.shop.catalog?.acceptingOrders == true;
        final details = [item.origin, item.unit]
            .where((value) => value.isNotEmpty)
            .join(' · ');
        return ScaffoldMessenger(
            key: _messenger,
            child: Scaffold(
              appBar: AppBar(title: const Text('Chi tiết sản phẩm'), actions: [
                IconButton(
                    tooltip: widget.shop.favorites.contains(item.id)
                        ? 'Bỏ yêu thích'
                        : 'Yêu thích',
                    onPressed: () => widget.shop.toggleFavorite(item.id),
                    icon: Icon(
                        widget.shop.favorites.contains(item.id)
                            ? Icons.favorite
                            : Icons.favorite_border,
                        color: brand)),
              ]),
              body: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 600),
                  child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(18),
                          child: AspectRatio(
                              aspectRatio: 1.35,
                              child: ProductImage(src: item.image)),
                        ),
                        const SizedBox(height: 12),
                        PurchasePanel(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(item.name,
                                    style: theme.textTheme.headlineSmall
                                        ?.copyWith(
                                            fontWeight: FontWeight.w800)),
                                if (details.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Text(details,
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(
                                              color: theme.colorScheme
                                                  .onSurfaceVariant)),
                                ],
                                const SizedBox(height: 12),
                                Wrap(
                                    spacing: 10,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      Text(vnd(item.price),
                                          style: theme.textTheme.headlineSmall
                                              ?.copyWith(
                                                  color: brand,
                                                  fontWeight: FontWeight.w800)),
                                      if (item.originalPrice > item.price)
                                        Text(vnd(item.originalPrice),
                                            style: theme.textTheme.bodyMedium
                                                ?.copyWith(
                                                    color: theme.colorScheme
                                                        .onSurfaceVariant,
                                                    decoration: TextDecoration
                                                        .lineThrough)),
                                    ]),
                                if (item.byWeight) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                      'Ước tính ${item.estimatedGrams} g · ${vnd(item.pricePerKg)}/kg'),
                                ],
                                const SizedBox(height: 12),
                                DecoratedBox(
                                  decoration: BoxDecoration(
                                      color: purchaseTint,
                                      borderRadius: BorderRadius.circular(8)),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 10, vertical: 6),
                                    child: Text(
                                        !inCatalog
                                            ? 'Sản phẩm hiện không bán'
                                            : item.stock > 0
                                                ? 'Còn ${item.stock} phần'
                                                : 'Hết hàng',
                                        style: theme.textTheme.labelLarge),
                                  ),
                                ),
                              ]),
                        ),
                        if (item.description.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          PurchasePanel(
                              child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Thông tin sản phẩm',
                                  style: theme.textTheme.titleMedium),
                              const SizedBox(height: 8),
                              Text(item.description),
                            ],
                          )),
                        ],
                        const SizedBox(height: 12),
                        PurchasePanel(
                            child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text('Đánh giá',
                                style: theme.textTheme.titleMedium),
                            const SizedBox(height: 8),
                            FutureBuilder(
                              future: reviews,
                              builder: (context, snapshot) {
                                final items =
                                    rows(object(snapshot.data)['reviews']);
                                if (snapshot.connectionState ==
                                    ConnectionState.waiting)
                                  return const LinearProgressIndicator(
                                      minHeight: 2);
                                if (snapshot.hasError)
                                  return const Text('Chưa tải được đánh giá.');
                                if (items.isEmpty)
                                  return const Text(
                                      'Sản phẩm chưa có đánh giá.');
                                return Column(children: [
                                  for (final review in items)
                                    ListTile(
                                      contentPadding: EdgeInsets.zero,
                                      title: Text(
                                          "${review['displayName'] ?? review['display_name'] ?? 'Khách hàng'} · ${review['rating']} sao"),
                                      subtitle: Text(str(review['comment'])),
                                    ),
                                ]);
                              },
                            ),
                          ],
                        )),
                      ]),
                ),
              ),
              bottomNavigationBar: PurchaseBar(
                child: Row(children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: canAdd
                          ? () async {
                              await widget.shop.setQuantity(item.id,
                                  (widget.shop.cart[item.id] ?? 0) + 1);
                              if (context.mounted)
                                _messenger.currentState?.showSnackBar(
                                  const SnackBar(
                                    behavior: SnackBarBehavior.floating,
                                    content: Text('Đã thêm vào giỏ'),
                                  ),
                                );
                            }
                          : null,
                      child: const Text('Thêm vào giỏ',
                          textAlign: TextAlign.center),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: canBuy ? () => _buyNow(item) : null,
                      child:
                          const Text('Mua ngay', textAlign: TextAlign.center),
                    ),
                  ),
                ]),
              ),
            ));
      });
}

bool matchText(String text, String query) =>
    foldVietnamese(text).contains(foldVietnamese(query.trim()));

class ProductSearch extends SearchDelegate<void> {
  ProductSearch(this.shop) : super(searchFieldLabel: 'Tìm sản phẩm');
  final Shop shop;
  String _lastInput = '';
  Future<List<Product>>? _suggestions;

  @override
  List<Widget> buildActions(BuildContext context) => [
        IconButton(
            tooltip: 'Xóa tìm kiếm',
            icon: const Icon(Icons.clear),
            onPressed: () => query = ''),
      ];
  @override
  Widget buildLeading(BuildContext context) =>
      BackButton(onPressed: () => close(context, null));
  @override
  Widget buildResults(BuildContext context) =>
      _results(context, suggest: false);
  @override
  Widget buildSuggestions(BuildContext context) =>
      _results(context, suggest: true);

  Widget _results(BuildContext context, {required bool suggest}) {
    final input = query.trim();
    final local = shop.products
        .where((product) =>
            matchText(product.name, input) || matchText(product.origin, input))
        .toList();
    if (input.isEmpty)
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Align(
          alignment: Alignment.topCenter,
          child: PurchaseEmpty('Nhập tên sản phẩm để tìm.', icon: Icons.search),
        ),
      );
    if (!suggest) return _list(local);
    if (_lastInput != input) {
      _lastInput = input;
      _suggestions = input.length < 2
          ? null
          : Future.delayed(
              const Duration(milliseconds: 220),
              () => _lastInput == input
                  ? shop.api.suggest(input, shop.catalog?.branchId ?? '')
                  : <Product>[]);
    }
    return FutureBuilder<List<Product>>(
      key: ValueKey(input),
      future: _suggestions,
      builder: (context, snapshot) => _list(
        snapshot.data?.isNotEmpty == true
            ? snapshot.data!
            : local.take(5).toList(),
        loading: snapshot.connectionState == ConnectionState.waiting &&
            local.isEmpty,
      ),
    );
  }

  Widget _list(List<Product> products, {bool loading = false}) => ListView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
        children: [
          if (loading) const LinearProgressIndicator(minHeight: 2),
          if (products.isEmpty && !loading)
            const PurchaseEmpty('Không tìm thấy sản phẩm phù hợp.',
                icon: Icons.search_off,
                message: 'Thử tìm bằng tên món ngắn hơn.'),
          for (final product in products)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: PurchasePanel(
                padding: EdgeInsets.zero,
                child: Builder(
                  builder: (context) => ListTile(
                    leading: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: SizedBox(
                          width: 48,
                          height: 48,
                          child: ProductImage(src: product.image)),
                    ),
                    title: Text(product.name,
                        maxLines: 2, overflow: TextOverflow.ellipsis),
                    subtitle: Text([
                      product.unit,
                      if (product.stock == 0) 'Hết hàng',
                    ].where((text) => text.isNotEmpty).join(' · ')),
                    trailing: Text(vnd(product.price),
                        style: const TextStyle(
                            color: brand, fontWeight: FontWeight.w700)),
                    onTap: () => pushProduct(context, shop, product),
                  ),
                ),
              ),
            ),
        ],
      );
}

class CatalogPage extends StatefulWidget {
  const CatalogPage(
      {super.key,
      required this.shop,
      required this.initialCategory,
      required this.initialSale});
  final Shop shop;
  final String initialCategory;
  final bool initialSale;
  @override
  State<CatalogPage> createState() => _CatalogPageState();
}

class _CatalogPageState extends State<CatalogPage> {
  late String category = widget.initialCategory;
  late bool sale = widget.initialSale;
  bool inStock = false;
  int sort = 0;

  @override
  Widget build(BuildContext context) {
    final shop = widget.shop;
    if (shop.catalog == null) return CatalogAvailability(shop: shop);
    final products = shop.products
        .where((p) =>
            (category.isEmpty || p.categoryId == category) &&
            (!sale || p.originalPrice > p.price) &&
            (!inStock || p.stock > 0))
        .toList();
    if (sort != 0) products.sort((a, b) => sort * a.price.compareTo(b.price));
    return RefreshIndicator(
        onRefresh: shop.refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            _BrowseSearch(shop: shop),
            const SizedBox(height: 12),
            SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: [
                  ChoiceChip(
                      label: const Text('Tất cả'),
                      selected: category.isEmpty,
                      onSelected: (_) => setState(() => category = '')),
                  for (final item in shop.catalog!.categories)
                    Padding(
                        padding: const EdgeInsets.only(left: 7),
                        child: ChoiceChip(
                          selected: category == item['id'],
                          label: Text(str(item['name'])),
                          onSelected: (_) =>
                              setState(() => category = str(item['id'])),
                        )),
                ])),
            Wrap(
                spacing: 7,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  FilterChip(
                      label: const Text('Ưu đãi'),
                      selected: sale,
                      onSelected: (value) => setState(() => sale = value)),
                  FilterChip(
                      label: const Text('Còn hàng'),
                      selected: inStock,
                      onSelected: (value) => setState(() => inStock = value)),
                  DropdownButton<int>(
                      value: sort,
                      onChanged: (value) => setState(() => sort = value ?? 0),
                      items: const [
                        DropdownMenuItem(value: 0, child: Text('Mặc định')),
                        DropdownMenuItem(value: 1, child: Text('Giá tăng dần')),
                        DropdownMenuItem(
                            value: -1, child: Text('Giá giảm dần')),
                      ]),
                ]),
            const SizedBox(height: 8),
            if (products.isNotEmpty) ...[
              Text('${products.length} sản phẩm',
                  style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: 8),
            ],
            if (products.isEmpty)
              PurchaseEmpty(
                'Không có sản phẩm phù hợp với bộ lọc.',
                icon: Icons.filter_alt_off_outlined,
                action: TextButton(
                  onPressed: () => setState(() {
                    category = '';
                    sale = false;
                    inStock = false;
                    sort = 0;
                  }),
                  child: const Text('Xóa bộ lọc'),
                ),
              ),
            ProductGrid(products: products, shop: shop),
          ],
        ));
  }
}

class FavoritesPage extends StatelessWidget {
  const FavoritesPage({super.key, required this.shop});
  final Shop shop;
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Yêu thích')),
        body: ListenableBuilder(
            listenable: shop,
            builder: (context, _) {
              final products = shop.products
                  .where((p) => shop.favorites.contains(p.id))
                  .toList();
              return ListView(padding: const EdgeInsets.all(16), children: [
                if (products.isEmpty)
                  const PurchaseEmpty('Bạn chưa lưu sản phẩm yêu thích.',
                      icon: Icons.favorite_border,
                      message:
                          'Chạm vào biểu tượng trái tim trên món bạn muốn lưu.'),
                ProductGrid(products: products, shop: shop),
              ]);
            }),
      );
}
