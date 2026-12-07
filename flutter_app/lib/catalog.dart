// Material remains available through the Flutter SDK for older toolchains.
// ignore_for_file: deprecated_member_use
import 'dart:convert';
import 'package:flutter/material.dart';

import 'api.dart';
import 'product_detail.dart' show ProductPage;
import 'purchase_ui.dart';
import 'shop.dart';

export 'home.dart' show HomePage;
export 'catalog_page.dart' show CatalogPage;
export 'catalog_state.dart';
export 'product_detail.dart' show ProductPage;

class BrowseSearch extends StatelessWidget {
  const BrowseSearch(
      {super.key, required this.shop, this.label = 'Tìm sản phẩm'});
  final Shop shop;
  final String label;

  @override
  Widget build(BuildContext context) => Material(
        color: const Color(0xfffbf3f5),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: Color(0xffecdde1))),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () async {
            await showSearch<void>(
                context: context, delegate: ProductSearch(shop));
            shop.rememberSearchQuery(shop.lastSearchQuery);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(children: [
              const Icon(Icons.search, color: brand, size: 22),
              const SizedBox(width: 10),
              Expanded(
                  child: Text(
                      shop.lastSearchQuery.isEmpty
                          ? label
                          : shop.lastSearchQuery,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w400,
                          color: Color(0xff76666c)))),
            ]),
          ),
        ),
      );
}

class SectionHeading extends StatelessWidget {
  const SectionHeading(this.title, {super.key, this.action});
  final String title;
  final VoidCallback? action;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 10, bottom: 6),
        child: LayoutBuilder(builder: (context, constraints) {
          final heading = Text(title,
              style: const TextStyle(
                  fontSize: 18, height: 1.3, fontWeight: FontWeight.w700));
          final button = action == null
              ? null
              : TextButton(
                  onPressed: action,
                  child:
                      const Text('Xem tất cả', style: TextStyle(fontSize: 13)),
                );
          if (MediaQuery.textScalerOf(context).scale(14) > 21 &&
              constraints.maxWidth < 500) {
            return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  heading,
                  if (button != null)
                    Align(alignment: Alignment.centerRight, child: button),
                ]);
          }
          return Row(
              children: [Expanded(child: heading), if (button != null) button]);
        }),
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
  const ProductImage({super.key, required this.src, this.fit = BoxFit.cover});
  final String src;
  final BoxFit fit;
  @override
  Widget build(BuildContext context) {
    const placeholder = ColoredBox(
        color: blush,
        child:
            Center(child: Icon(Icons.shopping_basket_outlined, color: brand)));
    if (src.length <= 400000 &&
        RegExp(r'^data:image/(png|jpe?g|webp|gif);base64,[A-Za-z0-9+/=]+$')
            .hasMatch(src)) {
      try {
        return Image.memory(base64Decode(src.substring(src.indexOf(',') + 1)),
            fit: fit,
            width: double.infinity,
            height: double.infinity,
            errorBuilder: (_, error, stack) => placeholder);
      } on FormatException {
        return placeholder;
      }
    }
    final link = Uri.tryParse(src);
    if (link == null || !['https', 'http'].contains(link.scheme))
      return placeholder;
    return Image.network(src,
        fit: fit,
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
        final columns = MediaQuery.textScalerOf(context).scale(14) > 21 &&
                constraints.maxWidth < 620
            ? 1
            : constraints.maxWidth >= 960
                ? 4
                : constraints.maxWidth >= 620
                    ? 3
                    : 2;
        return Column(children: [
          for (var start = 0; start < products.length; start += columns)
            Padding(
              padding: EdgeInsets.only(
                  bottom: start + columns < products.length ? 10 : 0),
              child: IntrinsicHeight(
                  child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var column = 0; column < columns; column++) ...[
                    if (column > 0) const SizedBox(width: 10),
                    Expanded(
                        child: start + column < products.length
                            ? ProductTile(
                                shop: shop, product: products[start + column])
                            : const SizedBox.shrink()),
                  ],
                ],
              )),
            ),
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
  Widget build(BuildContext context) {
    final discounted = product.originalPrice > product.price;
    final quantity = shop.cart[product.id] ?? 0;
    const titleStyle =
        TextStyle(fontSize: 14, height: 1.35, fontWeight: FontWeight.w600);
    final painter = TextPainter(
        text: TextSpan(
            text: 'Ag',
            style: DefaultTextStyle.of(context).style.merge(titleStyle)),
        textScaler: MediaQuery.textScalerOf(context),
        textDirection: Directionality.of(context),
        maxLines: 1)
      ..layout();
    final titleHeight = painter.height * 2;
    painter.dispose();
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xffecdde1)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Stack(children: [
          InkWell(
            onTap: () => pushProduct(context, shop, product),
            child: AspectRatio(
                aspectRatio: 1.5, child: ProductImage(src: product.image)),
          ),
          if (discounted)
            Positioned(
                top: 8,
                left: 8,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                      color: blush, borderRadius: BorderRadius.circular(6)),
                  child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 4),
                      child: Text(
                          '−${((1 - product.price / product.originalPrice) * 100).floor()}%',
                          style: const TextStyle(
                              color: brand,
                              fontSize: 12,
                              fontWeight: FontWeight.w600))),
                )),
          Positioned(
              top: 1,
              right: 1,
              child: IconButton(
                tooltip: shop.favorites.contains(product.id)
                    ? 'Bỏ yêu thích'
                    : 'Yêu thích',
                style: IconButton.styleFrom(
                    backgroundColor: Colors.white.withValues(alpha: .92)),
                onPressed: () => shop.toggleFavorite(product.id),
                icon: Icon(
                    shop.favorites.contains(product.id)
                        ? Icons.favorite
                        : Icons.favorite_border,
                    size: 19,
                    color: shop.favorites.contains(product.id)
                        ? brand
                        : const Color(0xff76666c)),
              )),
          if (quantity > 0 && quantity >= product.stock)
            Positioned(
                left: 6,
                right: 6,
                bottom: 6,
                child: Semantics(
                    liveRegion: true,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                          color: blush, borderRadius: BorderRadius.circular(6)),
                      child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 4),
                          child: Text(
                              product.stock <= 0
                                  ? 'Sản phẩm vừa hết hàng'
                                  : 'Đã đạt số lượng còn lại',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 11,
                                  color: brand,
                                  fontWeight: FontWeight.w600))),
                    ))),
        ]),
        Expanded(
            child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            InkWell(
              onTap: () => pushProduct(context, shop, product),
              child: SizedBox(
                  height: titleHeight,
                  child: Text(product.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: titleStyle)),
            ),
            const SizedBox(height: 1),
            Text(product.displayUnit.isEmpty ? ' ' : product.displayUnit,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, color: Color(0xff76666c))),
            const SizedBox(height: 4),
            Text(vnd(product.price),
                style: const TextStyle(
                    fontSize: 17, color: brand, fontWeight: FontWeight.w700)),
            Text(discounted ? vnd(product.originalPrice) : ' ',
                style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xff76666c),
                    decoration: TextDecoration.lineThrough)),
            const Spacer(),
            const SizedBox(height: 4),
            if (product.stock <= 0 && (shop.cart[product.id] ?? 0) == 0)
              const SizedBox(
                  height: 44,
                  child: Center(
                      child: Text('Hết hàng',
                          style: TextStyle(
                              fontSize: 13, color: Color(0xff76666c)))))
            else
              QuantityControl(shop: shop, product: product),
          ]),
        )),
      ]),
    );
  }
}

class QuantityControl extends StatelessWidget {
  const QuantityControl({super.key, required this.shop, required this.product});
  final Shop shop;
  final Product product;

  @override
  Widget build(BuildContext context) {
    final qty = shop.cart[product.id] ?? 0;
    final locked = shop.checkoutLocked;
    final accepting = shop.catalog?.acceptingOrders == true;
    if (qty == 0) {
      return SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: locked ||
                    !accepting ||
                    !product.purchasable ||
                    product.stock <= 0
                ? null
                : () => shop.setQuantity(product.id, 1),
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 44),
              visualDensity: VisualDensity.standard,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
              backgroundColor: blush,
              foregroundColor: brand,
              textStyle:
                  const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(9)),
            ),
            child: Text(
                !product.purchasable
                    ? 'Đang cập nhật quy cách'
                    : accepting
                        ? 'Thêm vào giỏ'
                        : 'Tạm ngưng nhận đơn',
                textAlign: TextAlign.center),
          ));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      DecoratedBox(
        decoration: BoxDecoration(
          color: blush,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Row(children: [
          IconButton(
            constraints: const BoxConstraints.tightFor(width: 44, height: 44),
            padding: EdgeInsets.zero,
            tooltip: 'Giảm số lượng',
            onPressed:
                locked ? null : () => shop.setQuantity(product.id, qty - 1),
            icon: const Icon(Icons.remove, size: 18, color: brand),
          ),
          Expanded(
              child: Semantics(
            liveRegion: true,
            label: '${product.name}, $qty trong giỏ',
            child: Text('$qty',
                textAlign: TextAlign.center,
                style:
                    const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
          )),
          IconButton(
            constraints: const BoxConstraints.tightFor(width: 44, height: 44),
            padding: EdgeInsets.zero,
            tooltip: qty >= product.stock
                ? 'Đã đạt số lượng còn lại'
                : 'Tăng số lượng',
            onPressed: locked ||
                    !accepting ||
                    !product.purchasable ||
                    qty >= product.stock
                ? null
                : () => shop.setQuantity(product.id, qty + 1),
            icon: const Icon(Icons.add, size: 18, color: brand),
          ),
        ]),
      ),
    ]);
  }
}

bool matchText(String text, String query) =>
    foldVietnamese(text).contains(foldVietnamese(query.trim()));

class ProductSearch extends SearchDelegate<void> {
  ProductSearch(this.shop) : super(searchFieldLabel: 'Tìm sản phẩm') {
    query = shop.lastSearchQuery;
  }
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
    shop.lastSearchQuery = input;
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
