import 'discovery_search.dart';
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
  const BrowseSearch({
    super.key,
    required this.shop,
    this.label = 'Tìm tên, thương hiệu hoặc quy cách',
  });
  final Shop shop;
  final String label;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          boxShadow: const [
            BoxShadow(
              color: Color(0x087a1026),
              blurRadius: 10,
              offset: Offset(0, 3),
            ),
          ],
        ),
        child: Material(
          color: const Color(0xfffdf2f4),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
              side: const BorderSide(color: Color(0xfff2dce1))),
          child: InkWell(
            borderRadius: BorderRadius.circular(24),
            onTap: () async {
              await showSearch<void>(
                  maintainState: true,
                  query: null,
                  context: context,
                  delegate: ProductSearch(shop));
              shop.rememberSearchQuery(shop.lastSearchQuery);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(children: [
                Container(
                  width: 28,
                  height: 28,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.search_rounded, color: brand, size: 18),
                ),
                const SizedBox(width: 10),
                Expanded(
                    child: Text(
                        shop.lastSearchQuery.isEmpty
                            ? label
                            : shop.lastSearchQuery,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 14,
                            fontWeight: shop.lastSearchQuery.isEmpty
                                ? FontWeight.w400
                                : FontWeight.w500,
                            color: shop.lastSearchQuery.isEmpty
                                ? inkMuted
                                : inkDark))),
              ]),
            ),
          ),
        ),
      );
}

class SectionHeading extends StatelessWidget {
  const SectionHeading(
    this.title, {
    super.key,
    this.action,
    this.icon,
    this.badge,
  });
  final String title;
  final VoidCallback? action;
  final IconData? icon;
  final String? badge;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 8),
        child: LayoutBuilder(builder: (context, constraints) {
          final narrowScaled =
              MediaQuery.textScalerOf(context).scale(14) > 21 &&
                  constraints.maxWidth < 500;
          final heading = Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (icon != null)
                Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    color: blush,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(icon, color: brand, size: 16),
                ),
              Text(title,
                  style: const TextStyle(
                      fontSize: 17.5,
                      height: 1.25,
                      color: inkDark,
                      fontWeight: FontWeight.w800)),
              if (badge != null && badge!.isNotEmpty)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: blush,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(badge!,
                      style: const TextStyle(
                          color: brand,
                          fontSize: 11,
                          fontWeight: FontWeight.w700)),
                ),
            ],
          );
          final button = action == null
              ? null
              : InkWell(
                  onTap: action,
                  borderRadius: BorderRadius.circular(8),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                    child: Wrap(
                      spacing: 2,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text('Xem tất cả',
                            style: TextStyle(
                                fontSize: 13,
                                color: brand,
                                fontWeight: FontWeight.w600)),
                        Icon(Icons.chevron_right_rounded,
                            size: 16, color: brand),
                      ],
                    ),
                  ),
                );
          if (narrowScaled) {
            return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  heading,
                  if (button != null)
                    Align(alignment: Alignment.centerRight, child: button),
                ]);
          }
          return Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(child: heading),
                if (button != null) ...[const SizedBox(width: 6), button],
              ]);
        }),
      );
}

class CatalogAvailability extends StatelessWidget {
  const CatalogAvailability({super.key, required this.shop});
  final Shop shop;
  @override
  Widget build(BuildContext context) {
    if (shop.loading) {
      return const HomeSkeletonLoader();
    }
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: PurchaseEmpty(
            'Không thể tải danh mục',
            icon: Icons.wifi_off_rounded,
            message: shop.error ?? 'Danh mục đang được chuẩn bị.',
            action: FilledButton.icon(
              onPressed: shop.refresh,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Tải lại danh mục'),
            ),
          ),
        ),
      ),
    );
  }
}

class ProductImage extends StatelessWidget {
  const ProductImage({super.key, required this.src, this.fit = BoxFit.cover});
  final String src;
  final BoxFit fit;
  @override
  Widget build(BuildContext context) {
    const placeholder = ColoredBox(
        color: sakuraLight,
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
        loadingBuilder: (context, child, loadingProgress) {
          if (loadingProgress == null) return child;
          return const ColoredBox(
            color: Color(0xfff4e7ea),
            child: Center(
              child: Icon(Icons.image_outlined, color: Color(0xffd8bfc6)),
            ),
          );
        },
        errorBuilder: (context, error, stack) => placeholder);
  }
}

class ProductGrid extends StatelessWidget {
  const ProductGrid({
    super.key,
    required this.products,
    required this.shop,
    this.badgeText,
  });
  final List<Product> products;
  final Shop shop;
  final String? badgeText;

  @override
  Widget build(BuildContext context) {
    final showMetaRow =
        products.any((p) => p.brand.isNotEmpty || p.ratingCount > 0);
    return LayoutBuilder(builder: (context, constraints) {
      final columns = MediaQuery.textScalerOf(context).scale(14) > 21 &&
              constraints.maxWidth < 620
          ? 1
          : constraints.maxWidth >= 1180
              ? 5
              : constraints.maxWidth >= 900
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
                              key: ValueKey(products[start + column].id),
                              shop: shop,
                              product: products[start + column],
                              showMetaRow: showMetaRow,
                              badgeText: badgeText,
                            )
                          : const SizedBox.shrink()),
                ],
              ],
            )),
          ),
      ]);
    });
  }
}

void pushProduct(BuildContext context, Shop shop, Product product) =>
    Navigator.push<void>(
      context,
      MaterialPageRoute(
          builder: (_) => ProductPage(shop: shop, product: product)),
    );

double _lineHeight(BuildContext context, TextStyle style) {
  final painter = TextPainter(
      text: TextSpan(
          text: 'Ag', style: DefaultTextStyle.of(context).style.merge(style)),
      textScaler: MediaQuery.textScalerOf(context),
      textDirection: Directionality.of(context),
      maxLines: 1)
    ..layout();
  final h = painter.height;
  painter.dispose();
  return h;
}

class ProductTile extends StatelessWidget {
  const ProductTile({
    super.key,
    required this.shop,
    required this.product,
    this.showMetaRow = true,
    this.badgeText,
  });
  final Shop shop;
  final Product product;
  final bool showMetaRow;
  final String? badgeText;

  @override
  Widget build(BuildContext context) {
    final discounted = product.originalPrice > product.price;
    final discountPct = discounted
        ? ((1 - product.price / product.originalPrice) * 100).floor()
        : 0;
    final quantity = shop.cart[product.id] ?? 0;
    final favorite = shop.favorites.contains(product.id);
    const titleStyle = TextStyle(
      fontSize: 13.5,
      height: 1.32,
      fontWeight: FontWeight.w600,
      color: inkDark,
    );
    const metaStyle = TextStyle(
      fontSize: 11,
      height: 1.25,
      fontWeight: FontWeight.w600,
      color: inkMuted,
    );
    final titleHeight = _lineHeight(context, titleStyle) * 2;
    final metaHeight = showMetaRow ? _lineHeight(context, metaStyle) : 0.0;
    final tagLabel = () {
      for (final tag in product.tags) {
        final low = tag.toLowerCase();
        if (low.contains('best') || low.contains('ban chay') || low.contains('bán chạy')) {
          return 'Bán chạy';
        }
        if (low.contains('new') || low.contains('moi') || low.contains('mới')) {
          return 'Mới';
        }
      }
      return '';
    }();
    final effectiveBadge =
        (badgeText != null && badgeText!.isNotEmpty) ? badgeText! : tagLabel;

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        boxShadow: konniCardShadow,
      ),
      child: Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: Color(0xfff2e4e8), width: 0.8),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Stack(children: [
            InkWell(
              onTap: () => pushProduct(context, shop, product),
              child: ColoredBox(
                color: const Color(0xfffffafa),
                child: AspectRatio(
                  aspectRatio: 1.15,
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: ProductImage(
                        src: product.image,
                        fit: BoxFit.contain,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (discounted && discountPct > 0)
              Positioned(
                  top: 8,
                  left: 8,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                        color: brand, borderRadius: BorderRadius.circular(8)),
                    child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 3),
                        child: Text('−$discountPct%',
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700))),
                  ))
            else if (effectiveBadge.isNotEmpty)
              Positioned(
                  top: 8,
                  left: 8,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                        color: blush,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: sakuraBorder)),
                    child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 3),
                        child: Text(effectiveBadge,
                            style: const TextStyle(
                                color: brand,
                                fontSize: 11,
                                fontWeight: FontWeight.w700))),
                  )),
            Positioned(
                top: 4,
                right: 4,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withValues(alpha: .94),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x14000000),
                        blurRadius: 6,
                        offset: Offset(0, 2),
                      ),
                    ],
                  ),
                  child: IconButton(
                    constraints:
                        const BoxConstraints.tightFor(width: 34, height: 34),
                    padding: EdgeInsets.zero,
                    tooltip: favorite ? 'Bỏ yêu thích' : 'Yêu thích',
                    onPressed: () => shop.toggleFavorite(product.id),
                    icon: Icon(
                        favorite ? Icons.favorite : Icons.favorite_border,
                        size: 18,
                        color: favorite ? brand : inkMuted),
                  ),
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
                            color: blush.withValues(alpha: .96),
                            borderRadius: BorderRadius.circular(8)),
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
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (showMetaRow) ...[
                    SizedBox(
                      height: metaHeight,
                      child: Row(children: [
                        Expanded(
                          child: Text(
                            product.brand.trim().isEmpty
                                ? ' '
                                : product.brand.trim().toUpperCase(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: metaStyle.copyWith(letterSpacing: 0.3),
                          ),
                        ),
                        if (product.ratingCount > 0) ...[
                          const SizedBox(width: 4),
                          const Icon(Icons.star_rounded,
                              size: 13, color: goldStar),
                          const SizedBox(width: 2),
                          Text(
                            '${product.ratingAvg.toStringAsFixed(1)} (${product.ratingCount})',
                            maxLines: 1,
                            style: metaStyle.copyWith(color: inkDark),
                          ),
                        ],
                      ]),
                    ),
                    const SizedBox(height: 3),
                  ],
                  InkWell(
                    onTap: () => pushProduct(context, shop, product),
                    child: SizedBox(
                        height: titleHeight,
                        child: Text(product.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: titleStyle)),
                  ),
                  const SizedBox(height: 2),
                  Text(
                      product.displayUnit.isEmpty ? ' ' : product.displayUnit,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11.5, color: inkMuted)),
                  const SizedBox(height: 5),
                  Text(vnd(product.price),
                      style: const TextStyle(
                          fontSize: 16.5,
                          color: brand,
                          fontWeight: FontWeight.w800)),
                  SizedBox(
                    height: _lineHeight(
                            context, const TextStyle(fontSize: 11.5)) +
                        4,
                    child: Row(children: [
                      Flexible(
                        child: Text(
                            discounted ? vnd(product.originalPrice) : ' ',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 11.5,
                                color: inkMuted,
                                decoration: TextDecoration.lineThrough)),
                      ),
                      if (discounted && discountPct > 0) ...[
                        const SizedBox(width: 6),
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: blush,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 5, vertical: 1),
                            child: Text('Giảm $discountPct%',
                                style: const TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: brand)),
                          ),
                        ),
                      ],
                    ]),
                  ),
                  const SizedBox(height: 3),
                  SizedBox(
                    height: _lineHeight(
                            context, const TextStyle(fontSize: 11.5)) +
                        2,
                    child: product.stock > 0
                        ? const Row(children: [
                            Icon(Icons.check_circle_rounded,
                                size: 13, color: Color(0xff2e7d32)),
                            SizedBox(width: 4),
                            Flexible(
                              child: Text('Còn hàng',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xff2e7d32))),
                            ),
                          ])
                        : const SizedBox.shrink(),
                  ),
                  const Spacer(),
                  const SizedBox(height: 6),
                  if (product.stock <= 0 && (shop.cart[product.id] ?? 0) == 0)
                    Container(
                        height: 44,
                        decoration: BoxDecoration(
                          color: const Color(0xfff5eef0),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Center(
                            child: Text('Hết hàng',
                                style: TextStyle(
                                    fontSize: 13,
                                    color: inkMuted,
                                    fontWeight: FontWeight.w600))))
                  else
                    QuantityControl(shop: shop, product: product),
                ]),
          )),
        ]),
      ),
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
                  const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (MediaQuery.textScalerOf(context).scale(14) <= 21 &&
                    product.purchasable &&
                    accepting) ...[
                  const Icon(Icons.add_shopping_cart_rounded, size: 15),
                  const SizedBox(width: 5),
                ],
                Flexible(
                  child: Text(
                      !product.purchasable
                          ? 'Đang cập nhật quy cách'
                          : accepting
                              ? 'Thêm vào giỏ'
                              : 'Tạm ngưng nhận đơn',
                      textAlign: TextAlign.center),
                ),
              ],
            ),
          ));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      DecoratedBox(
        decoration: BoxDecoration(
          color: blush,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: sakuraBorder),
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
                style: const TextStyle(
                    fontSize: 14, color: inkDark, fontWeight: FontWeight.w700)),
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
  ProductSearch(this.shop, {String? initialQuery})
      : super(searchFieldLabel: 'Tìm tên, thương hiệu, quy cách...') {
    query = initialQuery ?? shop.lastSearchQuery;
  }
  final Shop shop;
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
    shop.lastSearchQuery = query.trim();
    return DiscoverySearchResults(
        shop: shop,
        query: query,
        suggestions: suggest,
        onSubmit: () => showResults(context),
        imageBuilder: (src) => ProductImage(src: src),
        onOpen: (product) => pushProduct(context, shop, product));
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
