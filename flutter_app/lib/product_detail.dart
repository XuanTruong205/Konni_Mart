// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';

import 'api.dart';
import 'cart.dart';
import 'catalog.dart' show ProductGrid, ProductSearch;
import 'checkout.dart';
import 'orders.dart' show PendingOrderCard;
import 'product_detail_sections.dart';
import 'purchase_ui.dart';
import 'shop.dart';
import 'variant_comparison.dart';

class ProductPage extends StatefulWidget {
  const ProductPage({super.key, required this.shop, required this.product});
  final Shop shop;
  final Product product;

  @override
  State<ProductPage> createState() => _ProductPageState();
}

class _ProductPageState extends State<ProductPage> {
  Shop get shop => widget.shop;
  Product? get current => shop.product(widget.product.id);
  int quantity = 1;
  int imageIndex = 0;
  late String acceptedMetadataVersion;
  late int acceptedPrice;
  late String acceptedUnit, acceptedBranch;
  late Future<ReviewResult> reviews;
  bool busy = false, navigating = false, expanded = false, unsaved = false;
  String? feedback;
  final scroll = ScrollController();
  final pageController = PageController();

  @override
  void dispose() {
    scroll.dispose();
    pageController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    acceptedPrice = widget.product.price;
    acceptedMetadataVersion = widget.product.metadataVersion;
    acceptedUnit = widget.product.unit;
    acceptedBranch = shop.catalog?.branchId ?? '';
    reviews = _reviews();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(shop.refresh());
    });
  }

  Future<ReviewResult> _reviews() async {
    try {
      final result = object(await shop.api.request(
          '/products/' + Uri.encodeComponent(widget.product.id) + '/reviews'));
      if (result['reviews'] is! List) {
        throw const ApiError('Chưa đọc được đánh giá.');
      }
      return ReviewResult(rows(result['reviews']));
    } catch (_) {
      // The section is lazy. Represent failure as data so an early response is
      // handled even before the reviews widget enters the viewport.
      return const ReviewResult([], failed: true);
    }
  }

  bool get branchChanged => acceptedBranch != shop.catalog?.branchId;
  bool get productChanged =>
      current != null &&
      (acceptedPrice != current!.price ||
          acceptedUnit != current!.unit ||
          acceptedMetadataVersion != current!.metadataVersion);

  String? _reason({bool adding = false}) {
    final item = current;
    if (shop.checkoutLocked) {
      return 'Hãy kiểm tra đơn đang gửi trước khi mua tiếp.';
    }
    if (branchChanged) {
      return 'Chi nhánh vừa thay đổi. Hãy kiểm tra lại sản phẩm.';
    }
    if (item == null) {
      if (shop.loading) return 'Đang kiểm tra sản phẩm tại cửa hàng.';
      if (shop.error != null) {
        return 'Chưa kiểm tra được sản phẩm. Hãy tải lại.';
      }
      return 'Sản phẩm hiện ngừng bán.';
    }
    if (shop.catalog?.acceptingOrders != true) {
      return shop.catalog!.pauseReason.isNotEmpty
          ? shop.catalog!.pauseReason
          : 'Cửa hàng đang tạm ngưng nhận đơn.';
    }
    if (productChanged) {
      return 'Giá hoặc quy cách vừa thay đổi. Hãy kiểm tra thông tin mới.';
    }
    if (shop.error != null) {
      return 'Chưa cập nhật được thông tin. Hãy tải lại trước khi mua.';
    }
    if (!item.purchasable) {
      return 'Thông tin quy cách chưa đầy đủ. Vui lòng liên hệ cửa hàng.';
    }
    if (item.stock <= 0) return 'Sản phẩm đang hết hàng.';
    if (quantity > item.stock) {
      return 'Chỉ còn ${item.stock} sản phẩm. Hãy điều chỉnh số lượng.';
    }
    if (adding && (shop.cart[item.id] ?? 0) + quantity > item.stock) {
      final remaining = math.max(0, item.stock - (shop.cart[item.id] ?? 0));
      return remaining == 0
          ? 'Giỏ đã có đủ số lượng còn lại của món này.'
          : 'Bạn có thể thêm tối đa $remaining sản phẩm vào giỏ.';
    }
    return null;
  }

  void _accept() {
    final item = current;
    if (item == null) return;
    setState(() {
      if (branchChanged) quantity = 1;
      acceptedPrice = item.price;
      acceptedMetadataVersion = item.metadataVersion;
      acceptedUnit = item.unit;
      acceptedBranch = shop.catalog?.branchId ?? '';
      feedback = null;
    });
  }

  Future<void> _purchase({required bool buyNow}) async {
    if (busy || navigating) return;
    setState(() {
      busy = true;
      feedback = null;
      unsaved = false;
    });
    try {
      await shop.refresh();
      if (!mounted) return;
      final reason = _reason(adding: !buyNow);
      if (reason != null) {
        setState(() => feedback = reason);
        return;
      }
      final item = current!;
      if (buyNow) {
        setState(() {
          busy = false;
          navigating = true;
        });
        await Navigator.of(context).push<void>(MaterialPageRoute(
            builder: (_) =>
                CheckoutPage(shop: shop, buyNow: (item.id, quantity))));
      } else {
        final result = await shop.addToCart(item.id, quantity,
            expectedBranch: acceptedBranch,
            expectedPrice: acceptedPrice,
            expectedUnit: acceptedUnit);
        if (mounted) {
          setState(() {
            unsaved = !result.persisted;
            feedback = result.persisted
                ? 'Đã thêm ${result.quantity} sản phẩm vào giỏ.'
                : 'Đã thêm vào giỏ tạm thời. Chưa lưu được trên thiết bị.';
          });
        }
      }
    } catch (cause) {
      if (mounted) {
        setState(() => feedback = cause is ApiError
            ? cause.message
            : 'Chưa hoàn tất thao tác. Hãy thử lại.');
      }
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
          navigating = false;
        });
      }
    }
  }

  Future<void> _retrySave() async {
    if (busy) return;
    setState(() => busy = true);
    final saved = await shop.persistCart();
    if (mounted) {
      setState(() {
        busy = false;
        unsaved = !saved;
        feedback = saved
            ? 'Đã lưu giỏ hàng trên thiết bị.'
            : 'Chưa lưu được. Giỏ tạm thời vẫn được giữ.';
      });
    }
  }

  Future<void> _openCart() async {
    if (busy || navigating) return;
    setState(() => navigating = true);
    await Navigator.of(context)
        .push<void>(MaterialPageRoute(builder: (_) => CartRoute(shop: shop)));
    if (mounted) setState(() => navigating = false);
  }

  Future<void> _openSearch() async {
    if (busy || navigating) return;
    await showSearch<void>(
        maintainState: true, context: context, delegate: ProductSearch(shop));
  }

  Future<void> _favorite() async {
    final saved = await shop.toggleFavorite(widget.product.id);
    if (!saved && mounted) {
      setState(() => feedback =
          'Đã thay đổi yêu thích tạm thời. Chưa lưu được trên thiết bị.');
    }
  }

  Future<void> _refresh() async {
    await shop.refresh();
    if (mounted) {
      setState(() {
        reviews = _reviews();
      });
    }
  }

  void _selectGalleryImage(int index) {
    setState(() => imageIndex = index);
    if (pageController.hasClients) {
      if (MediaQuery.disableAnimationsOf(context)) {
        pageController.jumpToPage(index);
      } else {
        unawaited(pageController.animateToPage(
          index,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        ));
      }
    }
  }

  List<Product> _relatedProducts(Product item) {
    final seen = <String>{item.id};
    final out = <Product>[];
    void addMatching(bool Function(Product p) match) {
      for (final p in shop.products) {
        if (out.length >= 4) break;
        if (p.stock > 0 && !seen.contains(p.id) && match(p)) {
          seen.add(p.id);
          out.add(p);
        }
      }
    }

    if (item.categoryId.isNotEmpty) {
      addMatching((p) => p.categoryId == item.categoryId);
    }
    if (item.brand.isNotEmpty) {
      addMatching(
          (p) => p.brand.toLowerCase() == item.brand.toLowerCase());
    }
    return out;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: shop,
      builder: (context, _) {
        final item = current ?? widget.product;
        final images = item.images;
        final safeImageIdx =
            images.isEmpty ? 0 : math.min(imageIndex, images.length - 1);
        final discount = item.originalPrice > item.price;
        final discountPct = discount
            ? ((1 - item.price / item.originalPrice) * 100).floor()
            : 0;
        final count = shop.cart[item.id] ?? 0;
        final locked = busy || navigating || shop.loading;
        final reason = _reason();
        final addReason = _reason(adding: true);
        final related = _relatedProducts(item);
        final subtotal = item.price * quantity;
        final isFav = shop.favorites.contains(item.id);
        final variantOptions = shop.catalog?.variantsOf(item) ?? [item];

        return Scaffold(
          key: Key('detail-sku-${item.id}'),
          backgroundColor: cream,
          appBar: AppBar(
            backgroundColor: cream,
            surfaceTintColor: Colors.transparent,
            toolbarHeight: 54,
            bottom: const PreferredSize(
              preferredSize: Size.fromHeight(1),
              child: Divider(height: 1, color: sakuraBorder),
            ),
            title: const Text(
              'Chi tiết sản phẩm',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 16.5,
                fontWeight: FontWeight.w800,
                color: inkDark,
              ),
            ),
            actions: [
              IconButton(
                tooltip: 'Tìm kiếm sản phẩm',
                onPressed: busy || navigating ? null : _openSearch,
                icon: const Icon(Icons.search_rounded, size: 23, color: inkDark),
              ),
              IconButton(
                tooltip: 'Mở giỏ hàng',
                onPressed: busy || navigating ? null : _openCart,
                icon: Badge(
                  backgroundColor: brand,
                  isLabelVisible: shop.count > 0,
                  label: Text('${shop.count}'),
                  child: const Icon(Icons.shopping_basket_outlined,
                      size: 23, color: inkDark),
                ),
              ),
            ],
          ),
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: RefreshIndicator(
                color: brand,
                onRefresh: _refresh,
                child: ListView(
                  key: PageStorageKey('product-${widget.product.id}'),
                  controller: scroll,
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.only(bottom: 28),
                  children: [
                    if (shop.loading)
                      const LinearProgressIndicator(
                        minHeight: 2,
                        color: brand,
                        backgroundColor: blush,
                      ),
                    if (shop.checkoutLocked)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                        child: PendingOrderCard(shop: shop),
                      ),
                    ProductDetailGallery(
                      item: item,
                      images: images,
                      imageIndex: safeImageIdx,
                      pageController: pageController,
                      onPageChanged: (i) => setState(() => imageIndex = i),
                      onThumbnailTap: _selectGalleryImage,
                      isFavorite: isFav,
                      onToggleFavorite: _favorite,
                      onOpenZoom: () => Navigator.of(context).push<void>(
                        MaterialPageRoute(
                          fullscreenDialog: true,
                          builder: (_) => ProductDetailImageViewer(
                            images: images,
                            initialIndex: safeImageIdx,
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                      child: PurchasePanel(
                        padding: const EdgeInsets.all(16),
                        elevationShadow: true,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (item.brand.isNotEmpty ||
                                item.skuCode.isNotEmpty) ...[
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  if (item.brand.isNotEmpty)
                                    DecoratedBox(
                                      decoration: BoxDecoration(
                                        color: blush,
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 8, vertical: 3),
                                        child: Text(
                                          item.brand.toUpperCase(),
                                          style: const TextStyle(
                                            fontSize: 11,
                                            letterSpacing: 0.6,
                                            fontWeight: FontWeight.w800,
                                            color: brand,
                                          ),
                                        ),
                                      ),
                                    ),
                                  if (item.skuCode.isNotEmpty)
                                    Text(
                                      'Mã SP: ${item.skuCode}',
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        color: inkMuted,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 8),
                            ],
                            Text(
                              item.name,
                              style: const TextStyle(
                                fontSize: 21,
                                height: 1.28,
                                fontWeight: FontWeight.w800,
                                color: inkDark,
                              ),
                            ),
                            if (item.ratingCount > 0 ||
                                item.displayUnit.isNotEmpty ||
                                item.origin.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 10,
                                runSpacing: 6,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  if (item.ratingCount > 0)
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(Icons.star_rounded,
                                            size: 16, color: goldStar),
                                        const SizedBox(width: 3),
                                        Flexible(
                                          child: Text(
                                            '${item.ratingAvg.toStringAsFixed(1)} (${item.ratingCount} đánh giá)',
                                            style: const TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w700,
                                              color: inkDark,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  if (item.displayUnit.isNotEmpty ||
                                      item.origin.isNotEmpty)
                                    Text(
                                      [item.displayUnit, item.origin]
                                          .where((s) => s.isNotEmpty)
                                          .join(' · '),
                                      style: const TextStyle(
                                          fontSize: 13.5, color: inkMuted),
                                    ),
                                ],
                              ),
                            ],
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 10,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  vnd(item.price),
                                  style: const TextStyle(
                                    fontSize: 26,
                                    fontWeight: FontWeight.w800,
                                    color: brand,
                                  ),
                                ),
                                if (discount)
                                  Text(
                                    vnd(item.originalPrice),
                                    style: const TextStyle(
                                      fontSize: 14,
                                      color: inkMuted,
                                      decoration: TextDecoration.lineThrough,
                                    ),
                                  ),
                                if (discount && discountPct > 0)
                                  DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: blush,
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(color: sakuraBorder),
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 8, vertical: 4),
                                      child: Text(
                                        'Giảm $discountPct%',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: brand,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            _stockBadge(item),
                            ProductVariantCards(
                              item: item,
                              options: variantOptions,
                              checkoutLocked: shop.checkoutLocked,
                              onCompare: () => Navigator.of(context).push<void>(
                                MaterialPageRoute(
                                  builder: (_) => VariantComparison(
                                    shop: shop,
                                    groupId: item.groupId,
                                    currentId: item.id,
                                  ),
                                ),
                              ),
                              onSelectVariant: (option) => Navigator.of(context)
                                  .pushReplacement<void, void>(
                                MaterialPageRoute(
                                  builder: (_) =>
                                      ProductPage(shop: shop, product: option),
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),
                            const Divider(height: 1, color: sakuraBorder),
                            const SizedBox(height: 14),
                            _quantityPicker(locked, item),
                            if (count > 0)
                              Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: Text(
                                  'Đã có $count sản phẩm trong giỏ',
                                  style: const TextStyle(
                                      fontSize: 13, color: inkMuted),
                                ),
                              ),
                            if (addReason != null && reason == null)
                              Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: Text(
                                  addReason,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    color: brand,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const ProductTrustStrip(),
                    ProductDescriptionCard(
                      item: item,
                      expanded: expanded,
                      onToggleExpand: () =>
                          setState(() => expanded = !expanded),
                      storageText: _storage(item.storageMode),
                    ),
                    _profileFacts(item),
                    ProductDeliveryCard(shop: shop),
                    ProductReviewsCard(
                      item: item,
                      future: reviews,
                      onRetry: () => setState(() {
                        reviews = _reviews();
                      }),
                    ),
                    if (related.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Row(
                              children: [
                                Icon(Icons.auto_awesome_outlined,
                                    size: 18, color: brand),
                                SizedBox(width: 7),
                                Expanded(
                                  child: Text(
                                    'Sản phẩm liên quan',
                                    style: TextStyle(
                                      fontSize: 17.5,
                                      fontWeight: FontWeight.w800,
                                      color: inkDark,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            ProductGrid(products: related, shop: shop),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          bottomNavigationBar: PurchaseBar(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (reason != null || feedback != null) _feedback(reason),
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 3,
                    children: [
                      const Text(
                        'Tổng cộng:',
                        style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: inkMuted),
                      ),
                      Text(
                        vnd(subtotal),
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: brand,
                        ),
                      ),
                    ],
                  ),
                ),
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          key: const Key('detail-add'),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 48),
                            visualDensity: VisualDensity.standard,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 12),
                            backgroundColor: sakuraLight,
                            foregroundColor: brand,
                            side: const BorderSide(color: Color(0xffe4bcc5)),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            textStyle: Theme.of(context)
                                .textTheme
                                .labelLarge!
                                .copyWith(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                          onPressed: locked || addReason != null
                              ? null
                              : () => _purchase(buyNow: false),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              if (MediaQuery.textScalerOf(context).scale(14) <=
                                  21) ...[
                                Icon(
                                  busy
                                      ? Icons.hourglass_top_rounded
                                      : Icons.add_shopping_cart_rounded,
                                  size: 17,
                                ),
                                const SizedBox(width: 6),
                              ],
                              Flexible(
                                child: Text(
                                  busy ? 'Đang kiểm tra…' : 'Thêm vào giỏ',
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton(
                          key: const Key('detail-buy'),
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 48),
                            visualDensity: VisualDensity.standard,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 12),
                            backgroundColor: brand,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            textStyle: Theme.of(context)
                                .textTheme
                                .labelLarge!
                                .copyWith(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                          onPressed: locked || reason != null
                              ? null
                              : () => _purchase(buyNow: true),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              if (MediaQuery.textScalerOf(context).scale(14) <=
                                  21) ...[
                                const Icon(Icons.flash_on_rounded, size: 17),
                                const SizedBox(width: 4),
                              ],
                              const Flexible(
                                child: Text(
                                  'Mua ngay',
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      });

  Widget _stockBadge(Product item) {
    final unavailable = current == null;
    final outOfStock = item.stock <= 0;
    final label = unavailable
        ? 'Ngừng bán'
        : outOfStock
            ? 'Hết hàng'
            : 'Còn hàng';
    final color = unavailable || outOfStock ? brand : const Color(0xff2e7d32);
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              unavailable || outOfStock
                  ? Icons.error_outline_rounded
                  : Icons.check_circle_rounded,
              size: 16,
              color: color,
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ],
        ),
        if (!unavailable && !outOfStock)
          Text(
            '(Còn ${item.stock} sản phẩm)',
            style: const TextStyle(fontSize: 12.5, color: inkMuted),
          ),
      ],
    );
  }

  Widget _feedback(String? reason) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: purchaseTint,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: sakuraBorder),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 10, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Semantics(
                  liveRegion: true,
                  child: Text(
                    reason ?? feedback!,
                    style: const TextStyle(
                        fontSize: 13, height: 1.4, color: inkDark),
                  ),
                ),
                Wrap(spacing: 6, children: [
                  if (!busy &&
                      (shop.pending != null || shop.unavailablePending != null))
                    TextButton(
                      onPressed: () {
                        if (!scroll.hasClients) return;
                        if (MediaQuery.disableAnimationsOf(context)) {
                          scroll.jumpTo(0);
                        } else {
                          scroll.animateTo(0,
                              duration: const Duration(milliseconds: 220),
                              curve: Curves.easeOut);
                        }
                      },
                      child: const Text('Xem đơn đang kiểm tra'),
                    ),
                  if (!busy &&
                      current != null &&
                      (branchChanged || productChanged))
                    TextButton(
                      onPressed: _accept,
                      child: const Text('Đã xem thông tin mới'),
                    ),
                  if (!busy &&
                      current != null &&
                      quantity > current!.stock &&
                      current!.stock > 0)
                    TextButton(
                      onPressed: () =>
                          setState(() => quantity = current!.stock),
                      child: Text('Chọn ${current!.stock} sản phẩm'),
                    ),
                  if (!busy && shop.error != null)
                    TextButton(
                      onPressed: _refresh,
                      child: const Text('Tải lại sản phẩm'),
                    ),
                  if (reason == null && feedback != null && unsaved)
                    TextButton(
                      onPressed: busy ? null : _retrySave,
                      child: const Text('Thử lưu lại'),
                    ),
                  if (reason == null && feedback != null)
                    TextButton(
                      onPressed: busy ? null : _openCart,
                      child: const Text('Xem giỏ'),
                    ),
                  if (reason == null && feedback != null)
                    TextButton(
                      onPressed:
                          busy ? null : () => setState(() => feedback = null),
                      child: const Text('Đóng'),
                    ),
                ]),
              ],
            ),
          ),
        ),
      );

  Widget _profileFacts(Product item) {
    if (item.targetMarket.isEmpty &&
        item.importChannel.isEmpty &&
        item.barcode.isEmpty &&
        item.variantAttributes.isEmpty) {
      return const SizedBox.shrink();
    }
    String label(String key) => switch (key) {
          'size' => 'Size',
          'stage' => 'Số / giai đoạn',
          'pack' => 'Đóng gói',
          'color' => 'Màu sắc',
          'flavour' => 'Hương vị',
          'material' => 'Chất liệu',
          'capacity' => 'Dung tích',
          'age' => 'Độ tuổi sử dụng',
          _ => key
        };
    return DetailSectionCard(
      'Thông tin trên nhãn',
      icon: Icons.verified_outlined,
      child: Column(children: [
        if (item.targetMarket.isNotEmpty)
          DetailAttributeRow('Thị trường', item.targetMarket),
        if (item.importChannel.isNotEmpty)
          DetailAttributeRow('Nguồn nhập', item.importChannel),
        if (item.barcode.isNotEmpty)
          DetailAttributeRow('Mã vạch', item.barcode),
        for (final entry in item.variantAttributes.entries)
          DetailAttributeRow(label(entry.key), entry.value),
      ]),
    );
  }

  Widget _quantityPicker(bool locked, Product item) {
    final picker = DecoratedBox(
      decoration: BoxDecoration(
        color: sakuraLight,
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: sakuraBorder),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        IconButton(
          tooltip: 'Giảm số lượng chọn',
          constraints: const BoxConstraints.tightFor(width: 44, height: 40),
          padding: EdgeInsets.zero,
          onPressed: !locked && quantity > 1
              ? () => setState(() {
                    quantity--;
                    feedback = null;
                  })
              : null,
          icon: const Icon(Icons.remove_rounded, size: 18),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Semantics(
            liveRegion: true,
            label: 'Số lượng chọn $quantity',
            excludeSemantics: true,
            child: Text(
              '$quantity',
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: inkDark,
              ),
            ),
          ),
        ),
        IconButton(
          tooltip: 'Tăng số lượng chọn',
          constraints: const BoxConstraints.tightFor(width: 44, height: 40),
          padding: EdgeInsets.zero,
          onPressed: !locked && quantity < item.stock
              ? () => setState(() {
                    quantity++;
                    feedback = null;
                  })
              : null,
          icon: const Icon(Icons.add_rounded, size: 18),
        ),
      ]),
    );

    return MediaQuery.textScalerOf(context).scale(14) > 21
        ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Số lượng',
                style: TextStyle(
                    fontSize: 15, fontWeight: FontWeight.w700, color: inkDark)),
            const SizedBox(height: 10),
            picker,
          ])
        : Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            const Flexible(
              child: Text('Số lượng',
                  style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: inkDark)),
            ),
            const SizedBox(width: 10),
            picker,
          ]);
  }
}

String _storage(String value) => switch (value) {
      'ambient' => 'Nhiệt độ thường',
      'chilled' => 'Bảo quản mát',
      'frozen' => 'Bảo quản đông',
      _ => '',
    };
