import 'discovery_search.dart';
// Material remains available through the Flutter SDK for older toolchains.
// ignore_for_file: deprecated_member_use
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'api.dart';
import 'cart.dart' show CartRoute;
import 'motion_ui.dart';
import 'product_detail.dart' show ProductPage;
import 'purchase_ui.dart';
import 'quick_add_sheet.dart';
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
  Widget build(BuildContext context) => Material(
        color: KonniColors.surfaceMuted,
        borderRadius: BorderRadius.circular(999),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: () async {
            await showSearch<void>(
                maintainState: true,
                query: null,
                context: context,
                delegate: ProductSearch(shop));
            shop.rememberSearchQuery(shop.lastSearchQuery);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(children: [
              const Icon(Icons.search_rounded,
                  color: KonniColors.inkMuted, size: 20),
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
                              ? KonniColors.inkMuted
                              : KonniColors.ink))),
            ]),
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
                      fontSize: 18,
                      height: 1.25,
                      letterSpacing: -0.3,
                      color: KonniColors.ink,
                      fontWeight: FontWeight.w700)),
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

final Map<String, Uint8List> _decodedDataUriCache = <String, Uint8List>{};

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
    if (src.length <= 1000000 &&
        RegExp(r'^data:image/(png|jpe?g|webp|gif);base64,[A-Za-z0-9+/=]+$')
            .hasMatch(src)) {
      try {
        var bytes = _decodedDataUriCache[src];
        if (bytes == null) {
          bytes = base64Decode(src.substring(src.indexOf(',') + 1));
          if (_decodedDataUriCache.length >= 64) {
            _decodedDataUriCache.remove(_decodedDataUriCache.keys.first);
          }
          _decodedDataUriCache[src] = bytes;
        }
        return Image.memory(bytes,
            fit: fit,
            width: double.infinity,
            height: double.infinity,
            gaplessPlayback: true,
            filterQuality: FilterQuality.medium,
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
        gaplessPlayback: true,
        filterQuality: FilterQuality.medium,
        frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
          if (wasSynchronouslyLoaded || MediaQuery.disableAnimationsOf(context)) {
            return child;
          }
          return ColoredBox(
            color: const Color(0xfff3f4f6),
            child: AnimatedOpacity(
              opacity: frame == null ? 0.0 : 1.0,
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOut,
              child: child,
            ),
          );
        },
        errorBuilder: (context, error, stack) => placeholder);
  }
}

class ProductGrid extends StatelessWidget {
  const ProductGrid(
      {super.key, required this.products, required this.shop, this.badgeText});
  final List<Product> products;
  final Shop shop;
  final String? badgeText;

  int _columns(BuildContext context, double width) =>
      MediaQuery.textScalerOf(context).scale(14) > 21 && width < 620
          ? 1
          : width >= 1180
              ? 5
              : width >= 900
                  ? 4
                  : width >= 620
                      ? 3
                      : 2;

  Widget _row(int start, int columns, bool showMetaRow) => Padding(
        padding:
            EdgeInsets.only(bottom: start + columns < products.length ? 10 : 0),
        child: IntrinsicHeight(
            child:
                Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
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
        ])),
      );

  /// A scrolling catalogue must build rows at the sliver viewport boundary.
  /// Small embedded home sections can keep using the regular box widget.
  Widget asSliver() => SliverLayoutBuilder(builder: (context, constraints) {
        final columns = _columns(context, constraints.crossAxisExtent);
        final showMetaRow =
            products.any((p) => p.brand.isNotEmpty || p.ratingCount > 0);
        return SliverList.builder(
          itemCount: (products.length + columns - 1) ~/ columns,
          itemBuilder: (_, row) => _row(row * columns, columns, showMetaRow),
        );
      });

  @override
  Widget build(BuildContext context) =>
      LayoutBuilder(builder: (context, constraints) {
        final columns = _columns(context, constraints.maxWidth);
        final showMetaRow =
            products.any((p) => p.brand.isNotEmpty || p.ratingCount > 0);
        return Column(children: [
          for (var start = 0; start < products.length; start += columns)
            _row(start, columns, showMetaRow)
        ]);
      });
}

void pushProduct(
  BuildContext context,
  Shop shop,
  Product product, {
  String? heroTag,
}) =>
    Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => ProductPage(
          shop: shop,
          product: product,
          heroTag: heroTag,
        ),
      ),
    );

double _lineHeight(BuildContext context, TextStyle style) {
  final fontSize = style.fontSize ?? 14.0;
  final height = style.height ?? 1.25;
  return MediaQuery.textScalerOf(context).scale(fontSize) * height + 1.0;
}

class ProductTile extends StatefulWidget {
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
  State<ProductTile> createState() => _ProductTileState();
}

class _ProductTileState extends State<ProductTile> {
  static int _heroSeq = 0;
  late final String _heroTag =
      'konni-prod-${widget.product.id}-${++_heroSeq}';

  @override
  Widget build(BuildContext context) {
    final shop = widget.shop;
    final product = widget.product;
    final showMetaRow = widget.showMetaRow;
    final badgeText = widget.badgeText;
    final discounted = product.originalPrice > product.price;
    final discountPct = discounted
        ? ((1 - product.price / product.originalPrice) * 100).floor()
        : 0;
    final quantity = shop.cart[product.id] ?? 0;
    final favorite = shop.favorites.contains(product.id);
    const titleStyle = TextStyle(
      fontSize: 13.5,
      height: 1.26,
      letterSpacing: -0.15,
      fontWeight: FontWeight.w600,
      color: KonniColors.ink,
    );
    const metaStyle = TextStyle(
      fontSize: 11,
      height: 1.22,
      fontWeight: FontWeight.w500,
      color: KonniColors.inkMuted,
    );
    final priceStyle = KonniText.price(
      fontSize: 15,
      color: KonniColors.brand,
    );
    const subStyle = TextStyle(fontSize: 11.5, height: 1.22);
    final titleHeight = _lineHeight(context, titleStyle) * 2;
    final metaHeight = showMetaRow ? _lineHeight(context, metaStyle) : 0.0;
    final priceRowHeight = _lineHeight(context, priceStyle);
    final tagLabel = () {
      for (final tag in product.tags) {
        final low = tag.toLowerCase();
        if (low.contains('best') ||
            low.contains('ban chay') ||
            low.contains('bán chạy')) {
          return 'Bán chạy';
        }
        if (low.contains('new') || low.contains('moi') || low.contains('mới')) {
          return 'Mới';
        }
      }
      return '';
    }();
    final effectiveBadge =
        (badgeText != null && badgeText.isNotEmpty) ? badgeText : tagLabel;

    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    Widget heroImage = ProductImage(
      src: product.image,
      fit: BoxFit.contain,
    );
    if (!reduceMotion) {
      heroImage = Hero(tag: _heroTag, child: heroImage);
    }

    return RepaintBoundary(
      child: KonniSpringTap(
        pressScale: 0.968,
        child: ColoredBox(
          color: Colors.white,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Stack(
                children: [
                  ClipRRect(
                    borderRadius:
                        BorderRadius.circular(KonniRadius.productImage),
                    child: Material(
                      color: KonniColors.surfaceStage,
                      child: InkWell(
                        onTap: () => pushProduct(
                          context,
                          shop,
                          product,
                          heroTag: _heroTag,
                        ),
                        child: AspectRatio(
                          aspectRatio: 1.04,
                          child: Padding(
                            padding: const EdgeInsets.all(10),
                            child: heroImage,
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
                        color: KonniColors.brand,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8.5, vertical: 3.5),
                        child: Text(
                          '-$discountPct%',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10.5,
                            height: 1.1,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  )
                else if (effectiveBadge.isNotEmpty)
                  Positioned(
                    top: 8,
                    left: 8,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.94),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8.5, vertical: 3.5),
                        child: Text(
                          effectiveBadge,
                          style: const TextStyle(
                            color: KonniColors.brand,
                            fontSize: 10.5,
                            height: 1.1,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
                if (favorite)
                  Positioned(
                    top: 0,
                    right: 0,
                    child: SizedBox(
                      width: 44,
                      height: 44,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          IgnorePointer(
                            child: Container(
                              width: 28,
                              height: 28,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.92),
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                          Positioned.fill(
                            child: DuoHeartPop(
                              key: ValueKey('favorite-toggle-${product.id}'),
                              isFavorite: true,
                              size: 15.5,
                              tooltip: 'Bỏ yêu thích',
                              onTap: () {
                                shop.toggleFavorite(product.id);
                                showAppToast(
                                  context,
                                  message:
                                      'Đã bỏ "${product.name}" khỏi Yêu thích',
                                  icon: Icons.favorite_border_rounded,
                                  iconColor: KonniColors.inkSubtle,
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (quantity > 0 && quantity >= product.stock)
                  Positioned(
                    left: 8,
                    top: discounted || effectiveBadge.isNotEmpty ? 34 : 8,
                    child: Semantics(
                      liveRegion: true,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.95),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 7, vertical: 3),
                          child: Text(
                            product.stock <= 0
                                ? 'Sản phẩm vừa hết hàng'
                                : 'Đã đạt số lượng còn lại',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 10,
                              color: KonniColors.brand,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                Positioned(
                  right: 6,
                  bottom: 6,
                  child: KonniCornerQuickAdd(shop: shop, product: product),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(2, 8, 2, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (showMetaRow) ...[
                    SizedBox(
                      height: metaHeight,
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              product.brand.trim().isEmpty
                                  ? ' '
                                  : product.brand.trim(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: metaStyle,
                            ),
                          ),
                          if (product.ratingCount > 0) ...[
                            const SizedBox(width: 4),
                            const Icon(Icons.star_rounded,
                                size: 12.5, color: goldStar),
                            const SizedBox(width: 2),
                            Text(
                              '${product.ratingAvg.toStringAsFixed(1)} (${product.ratingCount})',
                              maxLines: 1,
                              style: metaStyle.copyWith(color: KonniColors.ink),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 2),
                  ],
                  InkWell(
                    onTap: () => pushProduct(
                      context,
                      shop,
                      product,
                      heroTag: _heroTag,
                    ),
                    child: SizedBox(
                      height: titleHeight,
                      child: Text(
                        product.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: titleStyle,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  SizedBox(
                    height: priceRowHeight,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Flexible(
                          child: Text(
                            vnd(product.price),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: priceStyle,
                          ),
                        ),
                        if (discounted) ...[
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              vnd(product.originalPrice),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: subStyle.copyWith(
                                color: KonniColors.inkMuted,
                                decoration: TextDecoration.lineThrough,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (product.soldCount > 0) ...[
                    const SizedBox(height: 3),
                    Text(
                      'Đã bán ${formatCompactSoldCount(product.soldCount)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: subStyle.copyWith(
                        fontSize: 11,
                        color: KonniColors.inkMuted,
                        fontWeight: FontWeight.w500,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
        ),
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
                : () {
                    if (variantsForProduct(shop, product).length > 1) {
                      showQuickAddSheet(
                        context,
                        shop: shop,
                        initialProduct: product,
                      );
                      return;
                    }
                    HapticFeedback.lightImpact();
                    shop.setQuantity(product.id, 1);
                    showAddedToCartToast(
                      context,
                      productName: product.name,
                      onViewCart: () => Navigator.of(context).push<void>(
                        MaterialPageRoute(
                            builder: (_) => CartRoute(shop: shop)),
                      ),
                    );
                  },
            style: FilledButton.styleFrom(
              elevation: 0,
              minimumSize: const Size(0, 44),
              visualDensity: VisualDensity.standard,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
              backgroundColor: blush,
              foregroundColor: brand,
              side: const BorderSide(color: Color(0xfffecaca)),
              textStyle:
                  const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(99)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (MediaQuery.textScalerOf(context).scale(14) <= 21 &&
                    product.purchasable &&
                    accepting) ...[
                  const Icon(Icons.shopping_cart_outlined, size: 15.5),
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
          color: const Color(0xfffef3f2),
          borderRadius: BorderRadius.circular(99),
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
                : () {
                    final next = qty + 1;
                    shop.setQuantity(product.id, next);
                    showAddedToCartToast(
                      context,
                      productName: product.name,
                      totalInCart: next,
                      onViewCart: () => Navigator.of(context).push<void>(
                        MaterialPageRoute(
                            builder: (_) => CartRoute(shop: shop)),
                      ),
                    );
                  },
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
        onPickKeyword: (kw) {
          query = kw;
          showResults(context);
        },
        onOpen: (product) => pushProduct(context, shop, product));
  }
}

enum _FavoritesFilter {
  all('Tất cả'),
  inStock('Còn hàng'),
  onSale('Đang giảm giá');

  const _FavoritesFilter(this.label);
  final String label;
}

class FavoritesPage extends StatefulWidget {
  const FavoritesPage({super.key, required this.shop});
  final Shop shop;

  @override
  State<FavoritesPage> createState() => _FavoritesPageState();
}

class _FavoritesPageState extends State<FavoritesPage> {
  _FavoritesFilter _filter = _FavoritesFilter.all;

  Shop get shop => widget.shop;

  @override
  void initState() {
    super.initState();
    widget.shop.addListener(_syncFilterOnShopChange);
  }

  @override
  void didUpdateWidget(covariant FavoritesPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.shop != widget.shop) {
      oldWidget.shop.removeListener(_syncFilterOnShopChange);
      widget.shop.addListener(_syncFilterOnShopChange);
      _syncFilterOnShopChange();
    }
  }

  @override
  void dispose() {
    widget.shop.removeListener(_syncFilterOnShopChange);
    super.dispose();
  }

  void _syncFilterOnShopChange() {
    if (!mounted || _filter == _FavoritesFilter.all) return;
    final hasAnySaved =
        shop.products.any((p) => shop.favorites.contains(p.id));
    if (!hasAnySaved) {
      setState(() => _filter = _FavoritesFilter.all);
    }
  }

  bool _isInStock(Product p) => p.purchasable && p.stock > 0;
  bool _isOnSale(Product p) => p.originalPrice > p.price;

  List<Product> _buildSuggestions(List<Product> catalog) {
    final available = catalog.where(_isInStock).toList();
    available.sort((a, b) {
      final saleCmp =
          (_isOnSale(b) ? 1 : 0).compareTo(_isOnSale(a) ? 1 : 0);
      if (saleCmp != 0) return saleCmp;
      return b.soldCount.compareTo(a.soldCount);
    });
    return available.take(6).toList();
  }

  Future<void> _confirmClearAll(int count) async {
    if (shop.favorites.isEmpty) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xóa tất cả yêu thích?'),
        content: Text(
          count > 0
              ? 'Toàn bộ $count sản phẩm đã lưu sẽ được xóa khỏi danh sách yêu thích.'
              : 'Các sản phẩm đã lưu không còn bán sẽ được xóa khỏi danh sách.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            style: TextButton.styleFrom(
              foregroundColor: KonniColors.inkMuted,
              minimumSize: const Size(48, 44),
              shape: const StadiumBorder(),
            ),
            child: const Text('Giữ lại'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: KonniColors.brand,
              foregroundColor: Colors.white,
              minimumSize: const Size(48, 44),
              shape: const StadiumBorder(),
            ),
            child: const Text('Xóa hết'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final prevFavs = shop.favorites.toList();
    final prevOos = shop.outOfStockFavoriteIds.toList();
    final prevBackInStock = shop.backInStockFavoriteIds.toList();
    final saved = await shop.clearFavorites();
    if (!mounted) return;
    setState(() => _filter = _FavoritesFilter.all);
    showAppToast(
      context,
      message: saved
          ? 'Đã xóa tất cả yêu thích'
          : 'Chưa lưu được thay đổi xóa yêu thích',
      icon: saved ? Icons.favorite_border_rounded : Icons.error_outline_rounded,
      iconColor: saved ? KonniColors.inkSubtle : KonniColors.danger,
      actionLabel: 'Hoàn tác',
      onAction: () => shop.restoreFavorites(
        prevFavs,
        oosIds: prevOos,
        backInStockIds: prevBackInStock,
      ),
    );
  }

  Widget _buildFilterPill({
    required _FavoritesFilter value,
    required int count,
  }) {
    final selected = _filter == value;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      button: true,
      selected: selected,
      label: '${value.label}, $count sản phẩm',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: Key('favorites-filter-${value.name}'),
          borderRadius: BorderRadius.circular(999),
          onTap: () {
            if (_filter == value) return;
            HapticFeedback.selectionClick();
            setState(() => _filter = value);
          },
          child: AnimatedContainer(
            duration: reduceMotion ? Duration.zero : KonniMotion.fast,
            curve: KonniMotion.curve,
            constraints: const BoxConstraints(minHeight: 44),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: selected ? KonniColors.brand : KonniColors.surfaceMuted,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  value.label,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: selected ? Colors.white : KonniColors.ink,
                    height: 1.2,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  '$count',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: selected
                        ? Colors.white.withValues(alpha: 0.9)
                        : KonniColors.inkMuted,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    height: 1.2,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyHero({
    required bool hasStaleFavorites,
  }) =>
      KonniStaggerIn(
        index: 0,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
          child: Column(
            children: [
              SizedBox(
                width: 96,
                height: 96,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Container(
                      width: 92,
                      height: 92,
                      decoration: const BoxDecoration(
                        color: KonniColors.brandSoft,
                        shape: BoxShape.circle,
                      ),
                    ),
                    Container(
                      width: 62,
                      height: 62,
                      decoration: BoxDecoration(
                        color: KonniColors.canvas,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: KonniColors.brandBorder,
                          width: 1.5,
                        ),
                      ),
                      child: const Icon(
                        Icons.favorite_rounded,
                        size: 28,
                        color: KonniColors.brand,
                      ),
                    ),
                    Positioned(
                      right: 10,
                      top: 12,
                      child: Container(
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          color: KonniColors.canvas,
                          shape: BoxShape.circle,
                          border: Border.all(color: KonniColors.brandBorder),
                        ),
                        child: const Icon(
                          Icons.auto_awesome_rounded,
                          size: 13,
                          color: KonniColors.brand,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'Chưa có sản phẩm yêu thích',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.25,
                  color: KonniColors.ink,
                  height: 1.3,
                ),
              ),
              const SizedBox(height: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 300),
                child: const Text(
                  'Chạm vào biểu tượng trái tim trên sản phẩm bạn ưng ý để lưu lại và mua nhanh lần sau.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13.5,
                    color: KonniColors.inkMuted,
                    height: 1.45,
                  ),
                ),
              ),
              const SizedBox(height: 20),
              KonniSpringTap(
                child: FilledButton(
                  key: const Key('favorites-continue-shopping'),
                  onPressed: () => Navigator.maybePop(context),
                  style: FilledButton.styleFrom(
                    backgroundColor: KonniColors.brand,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(196, 48),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 26,
                      vertical: 12,
                    ),
                    shape: const StadiumBorder(),
                    textStyle: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  child: const Text('Tiếp tục mua sắm'),
                ),
              ),
              if (hasStaleFavorites) ...[
                const SizedBox(height: 12),
                TextButton(
                  key: const Key('favorites-clear-stale'),
                  onPressed: () => _confirmClearAll(0),
                  style: TextButton.styleFrom(
                    foregroundColor: KonniColors.inkMuted,
                    minimumSize: const Size(48, 44),
                    shape: const StadiumBorder(),
                  ),
                  child: const Text(
                    'Xóa danh sách sản phẩm ngừng bán',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ],
          ),
        ),
      );

  Widget _buildEmptyFilter(int totalCount) {
    final isStock = _filter == _FavoritesFilter.inStock;
    return KonniStaggerIn(
      key: ValueKey('empty-filter-${_filter.name}'),
      index: 0,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 36, 24, 28),
        child: Column(
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: const BoxDecoration(
                color: KonniColors.surfaceStage,
                shape: BoxShape.circle,
              ),
              child: Icon(
                isStock
                    ? Icons.inventory_2_outlined
                    : Icons.local_offer_outlined,
                size: 28,
                color: KonniColors.inkMuted,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              isStock
                  ? 'Chưa có sản phẩm còn hàng'
                  : 'Chưa có sản phẩm đang giảm giá',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: KonniColors.ink,
                height: 1.3,
              ),
            ),
            const SizedBox(height: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 290),
              child: Text(
                isStock
                    ? 'Các sản phẩm bạn đã lưu hiện đang tạm hết hàng.'
                    : 'Khi các sản phẩm đã lưu có ưu đãi mới, chúng sẽ xuất hiện tại đây.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13.5,
                  color: KonniColors.inkMuted,
                  height: 1.45,
                ),
              ),
            ),
            const SizedBox(height: 18),
            OutlinedButton(
              key: const Key('favorites-reset-filter'),
              onPressed: () => setState(() => _filter = _FavoritesFilter.all),
              style: OutlinedButton.styleFrom(
                foregroundColor: KonniColors.ink,
                side: const BorderSide(color: KonniColors.borderStrong),
                minimumSize: const Size(156, 46),
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                shape: const StadiumBorder(),
                textStyle: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              child: Text('Xem tất cả ($totalCount)'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLoadError() => KonniStaggerIn(
        index: 0,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 36, 24, 32),
          child: Column(
            children: [
              Container(
                width: 80,
                height: 80,
                decoration: const BoxDecoration(
                  color: KonniColors.surfaceStage,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.wifi_off_rounded,
                  size: 32,
                  color: KonniColors.inkMuted,
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'Chưa tải được danh sách sản phẩm',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.25,
                  color: KonniColors.ink,
                  height: 1.3,
                ),
              ),
              const SizedBox(height: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 300),
                child: Text(
                  shop.favorites.isNotEmpty
                      ? 'Sản phẩm yêu thích của bạn vẫn được giữ nguyên. Kiểm tra kết nối mạng và thử lại nhé.'
                      : 'Vui lòng kiểm tra kết nối mạng và thử tải lại.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13.5,
                    color: KonniColors.inkMuted,
                    height: 1.45,
                  ),
                ),
              ),
              const SizedBox(height: 20),
              KonniSpringTap(
                child: FilledButton(
                  key: const Key('favorites-retry-load'),
                  onPressed: shop.loading ? null : shop.refresh,
                  style: FilledButton.styleFrom(
                    backgroundColor: KonniColors.brand,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(168, 48),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 12,
                    ),
                    shape: const StadiumBorder(),
                    textStyle: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  child: const Text('Thử lại'),
                ),
              ),
            ],
          ),
        ),
      );

  Widget _buildErrorBanner() => Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
        child: Container(
          key: const Key('favorites-error-banner'),
          padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
          decoration: BoxDecoration(
            color: KonniColors.brandSoft,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: KonniColors.brandBorder),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.cloud_off_rounded,
                size: 18,
                color: KonniColors.brand,
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Chưa cập nhật được sản phẩm. Đang hiển thị dữ liệu lần trước.',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: KonniColors.ink,
                    height: 1.35,
                  ),
                ),
              ),
              TextButton(
                key: const Key('favorites-banner-retry'),
                onPressed: shop.loading ? null : shop.refresh,
                style: TextButton.styleFrom(
                  foregroundColor: KonniColors.brand,
                  minimumSize: const Size(48, 44),
                  shape: const StadiumBorder(),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  textStyle: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                child: const Text('Thử lại'),
              ),
            ],
          ),
        ),
      );

  Widget _buildSummaryHeader(int savedCount, int backInStockCount) {
    final summary = Wrap(
      spacing: 8,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: '$savedCount',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: KonniColors.ink,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              const TextSpan(
                text: ' sản phẩm đã lưu',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w500,
                  color: KonniColors.inkMuted,
                ),
              ),
            ],
          ),
        ),
        if (backInStockCount > 0)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              color: KonniColors.successSoft,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              '$backInStockCount có hàng lại',
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: KonniColors.success,
                height: 1.2,
              ),
            ),
          ),
      ],
    );

    Widget buildClearBtn({required bool stacked}) => TextButton.icon(
          key: const Key('favorites-clear-all'),
          onPressed: () => _confirmClearAll(savedCount),
          style: TextButton.styleFrom(
            foregroundColor: KonniColors.inkMuted,
            minimumSize: const Size(48, 44),
            alignment:
                stacked ? Alignment.centerLeft : Alignment.center,
            padding: stacked
                ? const EdgeInsets.only(right: 12, top: 8, bottom: 8)
                : const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            shape: const StadiumBorder(),
            textStyle: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          icon: Icon(
            Icons.delete_outline_rounded,
            size: MediaQuery.textScalerOf(context).scale(17).clamp(17.0, 26.0),
          ),
          label: const Text('Xóa hết'),
        );

    return LayoutBuilder(
      builder: (context, constraints) {
        final stackHeader =
            MediaQuery.textScalerOf(context).scale(14) > 20 ||
                constraints.maxWidth < 290;
        if (stackHeader) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              summary,
              const SizedBox(height: 2),
              buildClearBtn(stacked: true),
            ],
          );
        }
        return Row(
          children: [
            Expanded(child: summary),
            const SizedBox(width: 8),
            buildClearBtn(stacked: false),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: KonniColors.canvas,
        appBar: AppBar(
          backgroundColor: KonniColors.canvas,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          titleSpacing: ModalRoute.of(context)?.canPop == true ? 4 : 16,
          title: const Text(
            'Sản phẩm yêu thích',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.25,
              color: KonniColors.ink,
            ),
          ),
        ),
        body: SafeArea(
          top: false,
          child: ListenableBuilder(
            listenable: shop,
            builder: (context, _) {
              if (shop.loading && shop.products.isEmpty) {
                return const HomeSkeletonLoader();
              }

              final savedProducts = shop.products
                  .where((p) => shop.favorites.contains(p.id))
                  .toList();
              final backInStockCount = shop.backInStockFavorites
                  .where((p) => shop.favorites.contains(p.id) && _isInStock(p))
                  .length;
              final inStockCount = savedProducts.where(_isInStock).length;
              final onSaleCount = savedProducts.where(_isOnSale).length;
              final filtered = switch (_filter) {
                _FavoritesFilter.all => savedProducts,
                _FavoritesFilter.inStock =>
                  savedProducts.where(_isInStock).toList(),
                _FavoritesFilter.onSale =>
                  savedProducts.where(_isOnSale).toList(),
              };
              final suggestions =
                  shop.products.isNotEmpty && savedProducts.isEmpty
                      ? _buildSuggestions(shop.products)
                      : const <Product>[];

              return RefreshIndicator(
                color: KonniColors.brand,
                onRefresh: shop.refresh,
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1180),
                    child: CustomScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      slivers: [
                        if (shop.products.isEmpty && shop.error != null)
                          SliverToBoxAdapter(child: _buildLoadError())
                        else ...[
                          if (shop.error != null)
                            SliverToBoxAdapter(child: _buildErrorBanner()),
                          if (savedProducts.isEmpty) ...[
                            SliverToBoxAdapter(
                              child: _buildEmptyHero(
                                hasStaleFavorites: shop.favorites.isNotEmpty,
                              ),
                            ),
                            if (suggestions.isNotEmpty) ...[
                              const SliverToBoxAdapter(
                                child: KonniStaggerIn(
                                  index: 1,
                                  child: Padding(
                                    padding:
                                        EdgeInsets.fromLTRB(16, 12, 16, 12),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            'Gợi ý cho mẹ & bé',
                                            style: TextStyle(
                                              fontSize: 17,
                                              fontWeight: FontWeight.w700,
                                              letterSpacing: -0.2,
                                              color: KonniColors.ink,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              SliverPadding(
                                padding:
                                    const EdgeInsets.fromLTRB(16, 0, 16, 32),
                                sliver: ProductGrid(
                                  products: suggestions,
                                  shop: shop,
                                ).asSliver(),
                              ),
                            ] else
                              const SliverToBoxAdapter(
                                child: SizedBox(height: 32),
                              ),
                          ] else ...[
                            SliverToBoxAdapter(
                              child: KonniStaggerIn(
                                index: 0,
                                child: Padding(
                                  padding:
                                      const EdgeInsets.fromLTRB(16, 6, 12, 8),
                                  child: _buildSummaryHeader(
                                    savedProducts.length,
                                    backInStockCount,
                                  ),
                                ),
                              ),
                            ),
                            SliverToBoxAdapter(
                              child: KonniStaggerIn(
                                index: 1,
                                child: SingleChildScrollView(
                                  scrollDirection: Axis.horizontal,
                                  padding:
                                      const EdgeInsets.fromLTRB(16, 0, 16, 16),
                                  child: Row(
                                    children: [
                                      _buildFilterPill(
                                        value: _FavoritesFilter.all,
                                        count: savedProducts.length,
                                      ),
                                      const SizedBox(width: 8),
                                      _buildFilterPill(
                                        value: _FavoritesFilter.inStock,
                                        count: inStockCount,
                                      ),
                                      const SizedBox(width: 8),
                                      _buildFilterPill(
                                        value: _FavoritesFilter.onSale,
                                        count: onSaleCount,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            if (filtered.isEmpty)
                              SliverToBoxAdapter(
                                child: _buildEmptyFilter(savedProducts.length),
                              )
                            else
                              SliverPadding(
                                padding:
                                    const EdgeInsets.fromLTRB(16, 0, 16, 32),
                                sliver: ProductGrid(
                                  products: filtered,
                                  shop: shop,
                                ).asSliver(),
                              ),
                          ],
                        ],
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      );
}
