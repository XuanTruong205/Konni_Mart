import 'discovery_search.dart';
// Material remains available through the Flutter SDK for older toolchains.
// ignore_for_file: deprecated_member_use
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'api.dart';
import 'cart.dart' show CartRoute;
import 'motion_ui.dart' hide KonniMotion;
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
        color: KonniColors.surfaceStage,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(999),
          side: const BorderSide(color: KonniColors.border),
        ),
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
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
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
    if (src.length <= 480000 &&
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
            filterQuality: FilterQuality.low,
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
        filterQuality: FilterQuality.low,
        loadingBuilder: (context, child, loadingProgress) {
          if (loadingProgress == null) return child;
          return const ColoredBox(color: Color(0xfff3f4f6));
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

void pushProduct(BuildContext context, Shop shop, Product product) =>
    Navigator.push<void>(
      context,
      MaterialPageRoute(
          builder: (_) => ProductPage(shop: shop, product: product)),
    );

double _lineHeight(BuildContext context, TextStyle style) {
  final fontSize = style.fontSize ?? 14.0;
  final height = style.height ?? 1.25;
  return MediaQuery.textScalerOf(context).scale(fontSize) * height + 1.0;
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
      fontSize: 13,
      height: 1.28,
      letterSpacing: -0.15,
      fontWeight: FontWeight.w600,
      color: Color(0xff111827),
    );
    const metaStyle = TextStyle(
      fontSize: 11,
      height: 1.25,
      fontWeight: FontWeight.w500,
      color: Color(0xff6b7280),
    );
    final priceStyle = KonniText.price(
      fontSize: 15,
      color: KonniColors.brand,
    );
    const subStyle = TextStyle(fontSize: 11.5, height: 1.25);
    final titleHeight = _lineHeight(context, titleStyle) * 2;
    final metaHeight = showMetaRow ? _lineHeight(context, metaStyle) : 0.0;
    final priceRowHeight = _lineHeight(context, priceStyle);
    final subRowHeight = _lineHeight(context, subStyle) + 2;
    final canQuickAdd = !shop.checkoutLocked &&
        shop.catalog?.acceptingOrders == true &&
        product.purchasable &&
        product.stock > 0 &&
        !(quantity > 0 && quantity >= product.stock);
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
        (badgeText != null && badgeText!.isNotEmpty) ? badgeText! : tagLabel;

    return RepaintBoundary(
      child: Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: KonniColors.border, width: 0.8),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Stack(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(KonniRadius.productImage),
                child: InkWell(
                  onTap: () => pushProduct(context, shop, product),
                  child: ColoredBox(
                    color: KonniColors.surfaceStage,
                    child: AspectRatio(
                      aspectRatio: 1.08,
                      child: Padding(
                        padding: const EdgeInsets.all(6),
                        child: ProductImage(
                          src: product.image,
                          fit: BoxFit.contain,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (discounted && discountPct > 0)
              Positioned(
                  top: 14,
                  left: 14,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                        color: brand,
                        borderRadius: BorderRadius.circular(99)),
                    child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 9, vertical: 3.5),
                        child: Text('-$discountPct%',
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                height: 1.1,
                                fontWeight: FontWeight.w700))),
                  ))
            else if (effectiveBadge.isNotEmpty)
              Positioned(
                  top: 14,
                  left: 14,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                        color: blush,
                        borderRadius: BorderRadius.circular(99),
                        border: Border.all(color: sakuraBorder)),
                    child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 9, vertical: 3.5),
                        child: Text(effectiveBadge,
                            style: const TextStyle(
                                color: brand,
                                fontSize: 10.5,
                                height: 1.1,
                                fontWeight: FontWeight.w700))),
                  )),
            Positioned(
                top: 14,
                right: 14,
                child: SizedBox(
                  width: 30,
                  height: 30,
                  child: DecoratedBox(
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Color(0x14000000),
                          blurRadius: 6,
                          offset: Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Material(
                      color: Colors.white,
                      shape: const CircleBorder(),
                      clipBehavior: Clip.antiAlias,
                      child: DuoHeartPop(
                        isFavorite: favorite,
                        size: 16.5,
                        tooltip: favorite ? 'Bỏ yêu thích' : 'Yêu thích',
                        onTap: () {
                          final wasFav = favorite;
                          shop.toggleFavorite(product.id);
                          showAppToast(
                            context,
                            message: wasFav
                                ? 'Đã bỏ "${product.name}" khỏi Yêu thích'
                                : 'Đã lưu "${product.name}" vào Yêu thích',
                            icon: wasFav
                                ? Icons.favorite_border_rounded
                                : Icons.favorite_rounded,
                            iconColor: wasFav
                                ? KonniColors.inkSubtle
                                : brand,
                          );
                        },
                      ),
                    ),
                  ),
                )),
            if (canQuickAdd)
              Positioned(
                right: 10,
                bottom: 4,
                child: _QuickAddFab(
                  quantity: quantity,
                  label: 'Thêm nhanh ${product.name}',
                  onTap: () => handleSmartQuickAdd(
                    context,
                    shop: shop,
                    product: product,
                  ),
                ),
              ),
            if (quantity > 0 && quantity >= product.stock)
              Positioned(
                  left: 12,
                  right: 12,
                  bottom: 6,
                  child: Semantics(
                      liveRegion: true,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                            color: blush.withValues(alpha: .96),
                            borderRadius: BorderRadius.circular(10)),
                        child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 4),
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
            padding: const EdgeInsets.fromLTRB(11, 8, 11, 11),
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
                            style: metaStyle.copyWith(letterSpacing: 0.2),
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
                  const SizedBox(height: 6),
                  SizedBox(
                    height: priceRowHeight,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        vnd(product.price),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: priceStyle,
                      ),
                    ),
                  ),
                  const SizedBox(height: 1),
                  SizedBox(
                    height: subRowHeight,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                          discounted ? vnd(product.originalPrice) : ' ',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: subStyle.copyWith(
                              color: const Color(0xff6b7280),
                              decoration: TextDecoration.lineThrough)),
                    ),
                  ),
                  const SizedBox(height: 2),
                  SizedBox(
                    height: subRowHeight,
                    child: product.stock > 0
                        ? const Row(children: [
                            Icon(Icons.check_circle_rounded,
                                size: 13.5, color: Color(0xff249e6b)),
                            SizedBox(width: 4),
                            Flexible(
                              child: Text('Còn hàng',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      fontSize: 11.5,
                                      height: 1.25,
                                      fontWeight: FontWeight.w500,
                                      color: Color(0xff249e6b))),
                            ),
                          ])
                        : const SizedBox.shrink(),
                  ),
                  const Spacer(),
                  const SizedBox(height: 7),
                  if (product.stock <= 0 && (shop.cart[product.id] ?? 0) == 0)
                    Container(
                        height: 44,
                        decoration: BoxDecoration(
                          color: const Color(0xfff3f4f6),
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: const Center(
                            child: Text('Hết hàng',
                                style: TextStyle(
                                    fontSize: 12.5,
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

class _QuickAddFab extends StatefulWidget {
  const _QuickAddFab({
    required this.quantity,
    required this.label,
    required this.onTap,
  });

  final int quantity;
  final String label;
  final VoidCallback onTap;

  @override
  State<_QuickAddFab> createState() => _QuickAddFabState();
}

class _QuickAddFabState extends State<_QuickAddFab> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final hasQty = widget.quantity > 0;
    return Semantics(
      button: true,
      label: widget.label,
      child: GestureDetector(
        onTapDown: (_) => setState(() => _pressed = true),
        onTapCancel: () => setState(() => _pressed = false),
        onTapUp: (_) {
          setState(() => _pressed = false);
          widget.onTap();
        },
        behavior: HitTestBehavior.opaque,
        child: SizedBox(
          width: 40,
          height: 40,
          child: Center(
            child: AnimatedScale(
              scale: _pressed ? 0.88 : 1.0,
              duration: KonniMotion.fast,
              curve: KonniMotion.curve,
              child: Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: hasQty ? KonniColors.ink : KonniColors.brand,
                  shape: BoxShape.circle,
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x26111827),
                      blurRadius: 6,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
                alignment: Alignment.center,
                child: hasQty
                    ? Text(
                        '${widget.quantity}',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      )
                    : const Icon(
                        Icons.add_rounded,
                        size: 19,
                        color: Colors.white,
                      ),
              ),
            ),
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

class FavoritesPage extends StatelessWidget {
  const FavoritesPage({super.key, required this.shop});
  final Shop shop;

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: const Color(0xfff4f5f7),
        appBar: AppBar(
          title: const Text('Sản phẩm yêu thích',
              style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700)),
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          bottom: const PreferredSize(
            preferredSize: Size.fromHeight(1),
            child: Divider(height: 1, color: Color(0xffe5e7eb)),
          ),
        ),
        body: ListenableBuilder(
            listenable: shop,
            builder: (context, _) {
              final products = shop.products
                  .where((p) => shop.favorites.contains(p.id))
                  .toList();
              final suggestions = products.isEmpty
                  ? shop.products.where((p) => p.stock > 0).take(6).toList()
                  : const <Product>[];
              return ListView(
                padding: const EdgeInsets.only(bottom: 28),
                children: [
                  if (products.isEmpty) ...[
                    Container(
                      color: Colors.white,
                      padding: const EdgeInsets.fromLTRB(20, 28, 20, 24),
                      child: Column(
                        children: [
                          const Icon(Icons.favorite_border_rounded,
                              size: 32, color: Color(0xff6b7280)),
                          const SizedBox(height: 10),
                          const Text(
                            'Bạn chưa lưu sản phẩm yêu thích.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: Color(0xff111827)),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'Chạm vào biểu tượng trái tim trên sản phẩm để lưu lại.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                                fontSize: 13, color: Color(0xff6b7280)),
                          ),
                          const SizedBox(height: 14),
                          OutlinedButton(
                            onPressed: () => Navigator.maybePop(context),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: brand,
                              side: const BorderSide(color: brand),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10)),
                            ),
                            child: const Text('Tiếp tục mua sắm',
                                style: TextStyle(fontWeight: FontWeight.w600)),
                          ),
                        ],
                      ),
                    ),
                    if (suggestions.isNotEmpty) ...[
                      const Padding(
                        padding: EdgeInsets.fromLTRB(16, 18, 16, 10),
                        child: Text(
                          'Gợi ý cho mẹ & bé',
                          style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: Color(0xff111827)),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: ProductGrid(products: suggestions, shop: shop),
                      ),
                    ],
                  ] else ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                      child: Text(
                        '${products.length} sản phẩm đã lưu',
                        style: const TextStyle(
                            fontSize: 13, color: Color(0xff6b7280)),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: ProductGrid(products: products, shop: shop),
                    ),
                  ],
                ],
              );
            }),
      );
}
