// Material remains available through the Flutter SDK for older toolchains.
// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import 'api.dart';
import 'catalog.dart';
import 'growth_widgets.dart';
import 'home_sections.dart';
import 'motion_ui.dart';
import 'orders.dart';
import 'purchase_ui.dart';
import 'shop.dart';
import 'short_video_widgets.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.shop, required this.onBrowse});
  final Shop shop;
  final void Function({String categoryId, bool offers}) onBrowse;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  Shop get shop => widget.shop;
  bool _waitingForRestore = true;
  bool _popupShownThisRoute = false;
  String _lastOrder = '';
  String? _cmsBranch;
  Json? _displayedCms;
  String _displayedCmsJson = '';
  Catalog? _lastCmsCheckCatalog;
  bool _cachedCmsChanged = false;
  final _scroll = ScrollController();

  void _applyCms() {
    final catalog = shop.catalog;
    if (catalog == null) return;
    final encoded = jsonEncode(catalog.cms);
    setState(() {
      _cmsBranch = catalog.branchId;
      _displayedCms = object(jsonDecode(encoded));
      _displayedCmsJson = encoded;
      _lastCmsCheckCatalog = catalog;
      _cachedCmsChanged = false;
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadHistory());
  }

  @override
  void didUpdateWidget(covariant HomePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((_waitingForRestore && !shop.restoring) ||
        _lastOrder != orderId(shop.lastOrder ?? {})) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _loadHistory());
    }
  }

  void _loadHistory() {
    if (!mounted || shop.restoring) return;
    _waitingForRestore = false;
    _lastOrder = orderId(shop.lastOrder ?? {});
    unawaited(shop.refreshHomeContext());
    _maybeShowCampaignPopup();
  }

  void _maybeShowCampaignPopup() {
    if (!mounted || _popupShownThisRoute) return;
    final popup = shop.catalog?.activePopup;
    if (popup == null || !shop.shouldShowPopup(popup)) return;
    _popupShownThisRoute = true;
    unawaited(shop.markPopupDismissed(popup));
    unawaited(showDialog<void>(
      context: context,
      builder: (ctx) {
        final title = str(popup['title']);
        final body = str(popup['body']);
        final image = str(popup['imageUrl']);
        final ctaLabel = str(popup['ctaLabel']).trim().isNotEmpty
            ? str(popup['ctaLabel']).trim()
            : 'Khám phá ngay';
        final ctaTarget = str(popup['ctaTarget']);
        final voucherCode = str(popup['voucherCode']).trim().toUpperCase();
        return Dialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          clipBehavior: Clip.antiAlias,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (image.isNotEmpty)
                  SizedBox(
                    height: 156,
                    child: ProductImage(src: image, fit: BoxFit.cover),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: inkDark,
                        ),
                      ),
                      if (body.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          body,
                          style: const TextStyle(
                              fontSize: 13.5, height: 1.4, color: inkMuted),
                        ),
                      ],
                      if (voucherCode.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: sakuraLight,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: sakuraBorder),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.confirmation_number_outlined,
                                  size: 18, color: brand),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Mã: $voucherCode',
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: brand,
                                  ),
                                ),
                              ),
                              TextButton(
                                onPressed: () {
                                  unawaited(shop.saveVoucher(voucherCode));
                                  showAppToast(context,
                                      message:
                                          'Đã lưu mã $voucherCode vào ví ưu đãi.');
                                },
                                child: const Text('Lưu mã'),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          TextButton(
                            onPressed: () => Navigator.pop(ctx),
                            child: const Text('Để sau'),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: FilledButton(
                              onPressed: () {
                                Navigator.pop(ctx);
                                if (ctaTarget == 'sale') {
                                  widget.onBrowse(offers: true);
                                } else if (ctaTarget.startsWith('product:')) {
                                  final p = shop.product(ctaTarget.substring(8));
                                  if (p != null) pushProduct(context, shop, p);
                                } else if (shop.catalog?.categories
                                        .any((c) => c['id'] == ctaTarget) ==
                                    true) {
                                  widget.onBrowse(categoryId: ctaTarget);
                                } else {
                                  widget.onBrowse();
                                }
                              },
                              child: Text(ctaLabel),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ));
  }

  Future<void> _refresh() async {
    await shop.refresh();
    if (mounted && shop.error == null) _applyCms();
    await shop.refreshHomeContext();
  }

  Future<void> _openOrder(Json order) async {
    await Navigator.of(context).push<void>(MaterialPageRoute(
      builder: (_) =>
          OrderDetailPage(shop: shop, id: orderId(order), initial: order),
    ));
    if (mounted) await shop.refreshHomeContext();
  }

  void _openBanner(Json banner) {
    final target = str(banner['target']);
    if (target == 'sale') {
      widget.onBrowse(offers: true);
    } else if (target.startsWith('product:')) {
      final product = shop.product(target.substring(8));
      if (product != null) {
        pushProduct(context, shop, product);
      } else {
        _unavailableBanner();
      }
    } else if (shop.catalog!.categories.any((item) => item['id'] == target)) {
      widget.onBrowse(categoryId: target);
    } else if (target.isEmpty || target == 'catalog' || target == 'all') {
      widget.onBrowse();
    } else {
      _unavailableBanner();
    }
  }

  void _unavailableBanner() {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Nội dung này đã thay đổi'),
        content:
            const Text('Bạn có thể xem các sản phẩm hiện có tại cửa hàng.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Đóng')),
          FilledButton(
              onPressed: () {
                Navigator.pop(context);
                widget.onBrowse();
              },
              child: const Text('Xem sản phẩm')),
        ],
      ),
    );
  }

  void _openBrandSearch(String brandName) async {
    await showSearch<void>(
      maintainState: true,
      context: context,
      delegate: ProductSearch(shop, initialQuery: brandName),
    );
    shop.rememberSearchQuery(shop.lastSearchQuery);
  }

  List<Product> _bestSellers(List<Product> stocked, List<Product> discounts) {
    final nonDiscounted = stocked
        .where((p) => !discounts.any((d) => d.id == p.id))
        .toList();
    final pool = nonDiscounted.length >= 6 ? nonDiscounted : stocked;
    final scored = [...pool]..sort((a, b) {
        final aTagged = a.tags.any((t) =>
            t.toLowerCase().contains('ban-chay') ||
            t.toLowerCase().contains('bestseller') ||
            t.toLowerCase() == 'hot');
        final bTagged = b.tags.any((t) =>
            t.toLowerCase().contains('ban-chay') ||
            t.toLowerCase().contains('bestseller') ||
            t.toLowerCase() == 'hot');
        if (aTagged != bTagged) return aTagged ? -1 : 1;
        final countCmp = b.ratingCount.compareTo(a.ratingCount);
        if (countCmp != 0) return countCmp;
        return b.ratingAvg.compareTo(a.ratingAvg);
      });
    // Diversify one lead SKU per category first so adjacent cards aren't identical variants.
    final diversified = <Product>[];
    final seenGroups = <String>{};
    for (final p in scored) {
      final key = p.groupId.isNotEmpty ? p.groupId : p.id;
      if (seenGroups.add(key)) diversified.add(p);
    }
    for (final p in scored) {
      if (!diversified.any((d) => d.id == p.id)) diversified.add(p);
    }
    return diversified.take(8).toList();
  }

  List<Product> _newArrivals(List<Product> stocked, List<Product> best) {
    final tagged = stocked.where((p) =>
        p.tags.any((t) => t.toLowerCase() == 'moi' || t.toLowerCase() == 'new'));
    final notInBest = stocked.reversed.where((p) => !best.any((b) => b.id == p.id));
    final ordered = <Product>[];
    final seen = <String>{};
    for (final p in [...tagged, ...notInBest, ...stocked.reversed]) {
      if (seen.add(p.id)) ordered.add(p);
      if (ordered.length >= 8) break;
    }
    return ordered;
  }

  @override
  Widget build(BuildContext context) {
    final catalog = shop.catalog;
    if (catalog == null) {
      return RefreshIndicator(
          onRefresh: _refresh,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              if (shop.pending != null || shop.unavailablePending != null)
                SliverToBoxAdapter(
                    child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                        child: PendingOrderCard(shop: shop))),
              SliverFillRemaining(
                  hasScrollBody: false, child: CatalogAvailability(shop: shop)),
            ],
          ));
    }
    if (_displayedCms == null || _cmsBranch != catalog.branchId) {
      _cmsBranch = catalog.branchId;
      _displayedCmsJson = jsonEncode(catalog.cms);
      _displayedCms = object(jsonDecode(_displayedCmsJson));
      _lastCmsCheckCatalog = catalog;
      _cachedCmsChanged = false;
    }
    final cms = _displayedCms!;
    if (!identical(_lastCmsCheckCatalog, catalog)) {
      _lastCmsCheckCatalog = catalog;
      _cachedCmsChanged = _displayedCmsJson != jsonEncode(catalog.cms);
    }
    final cmsChanged = _cachedCmsChanged;
    if (catalog.activePopup != null &&
        !_popupShownThisRoute &&
        shop.shouldShowPopup(catalog.activePopup)) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _maybeShowCampaignPopup());
    }

    final sectionsList = cms['sections'] is List && (cms['sections'] as List).isNotEmpty
        ? (rows(cms['sections'])
          ..sort((a, b) => integer(a['order']).compareTo(integer(b['order']))))
        : null;
    final blocksList = cms['blocks'] is List ? rows(cms['blocks']) : null;
    bool blockVisible(String id) {
      if (sectionsList != null) {
        final secId = switch (id) {
          'hero' => 'banners',
          'sale' => 'flash_sale',
          'benefits' => 'store_info',
          _ => id,
        };
        final match = sectionsList.where((s) => str(s['id']) == secId).firstOrNull;
        if (match != null) return match['visible'] != false;
      }
      if (blocksList == null) return true;
      return blocksList.any((b) => b['id'] == id && b['visible'] == true);
    }

    int sectionLimit(String secId, int fallback) {
      final match = sectionsList?.where((s) => str(s['id']) == secId).firstOrNull;
      final lim = integer(match?['limit']);
      return lim > 0 ? lim : fallback;
    }

    String sectionTitle(String secId, String fallback) {
      final match = sectionsList?.where((s) => str(s['id']) == secId).firstOrNull;
      final t = str(match?['title']).trim();
      return t.isNotEmpty ? t : fallback;
    }

    final showHeaderSearch = sectionsList == null ||
        (sectionsList
                .where((s) => str(s['id']) == 'header_search')
                .firstOrNull?['visible'] !=
            false);

    final stocked = shop.products
        .where((product) => product.stock > 0 && product.purchasable)
        .toList();
    final discounts = stocked
        .where((product) => product.originalPrice > product.price)
        .take(sectionLimit('flash_sale', 8))
        .toList();

    final productGroups = object(cms['productGroups']);
    List<Product> resolveGroup(String groupKey, List<Product> fallback) {
      final cfg = object(productGroups[groupKey]);
      final ids = cfg['productIds'];
      final limit = integer(cfg['limit']) > 0
          ? integer(cfg['limit'])
          : sectionLimit(groupKey, 8);
      if (ids is List && ids.isNotEmpty) {
        final picked = ids
            .map(str)
            .map(shop.product)
            .whereType<Product>()
            .where((p) => p.stock > 0 && p.purchasable)
            .take(limit)
            .toList();
        if (picked.isNotEmpty) return picked;
      }
      return fallback.take(limit).toList();
    }

    final featuredGroupCfg = object(productGroups['featured']);
    final featuredGroupIds = featuredGroupCfg['productIds'];
    final featuredIds = featuredGroupIds is List && featuredGroupIds.isNotEmpty
        ? featuredGroupIds
        : cms['featuredProductIds'];
    final explicitFeatured = featuredIds is List && featuredIds.isNotEmpty
        ? featuredIds.map(str).map(shop.product).whereType<Product>().toList()
        : shop.products;
    var featured = explicitFeatured
        .where((product) =>
            product.stock > 0 &&
            !discounts.any((item) => item.id == product.id))
        .take(sectionLimit('featured', 8))
        .toList();
    if (featured.isEmpty && explicitFeatured.isNotEmpty) {
      featured = explicitFeatured
          .where((p) => p.stock > 0)
          .take(sectionLimit('featured', 8))
          .toList();
    }
    if (featured.isEmpty && shop.products.isNotEmpty) {
      featured = shop.products.take(4).toList();
    }

    final bestSellers = stocked.length >= 3
        ? resolveGroup('best_sellers', _bestSellers(stocked, discounts))
        : resolveGroup('best_sellers', const []);
    final newArrivals = stocked.length >= 3
        ? resolveGroup('new_arrivals', _newArrivals(stocked, bestSellers))
        : resolveGroup('new_arrivals', const []);

    final recommendedGroup = object(productGroups['recommended']);
    final recommendedList = recommendedGroup['visible'] == true
        ? resolveGroup('recommended', const [])
        : const <Product>[];

    final activeOrders =
        shop.recentOrders.where((order) => !orderIsClosed(order)).toList();
    final latest = shop.lastOrder;
    if (latest != null &&
        !orderIsClosed(latest) &&
        !shop.recentOrders.any((order) => orderId(order) == orderId(latest))) {
      activeOrders.insert(0, latest);
    }

    final banners = rows(cms['banners'])
        .where((banner) => banner['active'] == true)
        .toList();

    final showHero = blockVisible('hero') &&
        (banners.isNotEmpty ||
            str(cms['heroEyebrow']).isNotEmpty ||
            str(cms['heroTitle']).isNotEmpty ||
            str(cms['heroSubtitle']).isNotEmpty);

    final hasExplicitVouchers =
        sectionsList?.any((s) => str(s['id']) == 'vouchers') ?? false;
    final hasExplicitVideos =
        sectionsList?.any((s) => str(s['id']) == 'short_videos') ?? false;
    final comboProducts = shop.products
        .where((p) =>
            p.name.toLowerCase().contains('combo') ||
            p.categoryId.toLowerCase().contains('combo') ||
            p.tags.any((t) => t.toLowerCase().contains('combo')))
        .take(sectionLimit('combos', 6))
        .toList();

    final orderAgainProducts = <Product>[];
    final seenRebuyIds = <String>{};
    for (final order in shop.recentOrders) {
      for (final line in rows(order['lines'] ?? order['items'])) {
        final pid = str(line['productId'] ?? line['product_id'] ?? line['id']);
        if (pid.isEmpty || !seenRebuyIds.add(pid)) continue;
        final product = shop.product(pid);
        if (product != null && product.stock > 0 && product.purchasable) {
          orderAgainProducts.add(product);
          if (orderAgainProducts.length >= 6) break;
        }
      }
      if (orderAgainProducts.length >= 6) break;
    }

    final fullName = str(
      shop.memberCustomer?['name'] ?? shop.memberCustomer?['fullName'],
    ).trim();
    final firstName =
        fullName.isNotEmpty ? fullName.split(RegExp(r'\s+')).last : '';
    final greetingText = firstName.isNotEmpty
        ? 'Chào $firstName, hôm nay mua gì?'
        : 'Hôm nay tìm gì cho gia đình?';

    List<Widget> buildOrderedSections() {
      final orderIds = sectionsList != null
          ? sectionsList
              .where((s) => s['visible'] != false)
              .map((s) => str(s['id']))
              .toList()
          : const [
              'categories',
              'banners',
              'flash_sale',
              'vouchers',
              'best_sellers',
              'short_videos',
              'combos',
              'new_arrivals',
              'featured',
              'brands',
            ];

      final out = <Widget>[];
      var placedOrderAgain = false;
      var placedCraving = false;
      for (final id in orderIds) {
        switch (id) {
          case 'banners':
            if (showHero) {
              out.add(HomeBannerCarousel(
                banners: banners,
                heroEyebrow: str(cms['heroEyebrow']),
                heroTitle: str(cms['heroTitle']),
                heroSubtitle: str(cms['heroSubtitle']),
                onOpenBanner: _openBanner,
                onBrowseAll: () => widget.onBrowse(),
              ));
              out.add(const SizedBox(height: 14));
            }
            if (!placedOrderAgain &&
                !orderIds.contains('flash_sale') &&
                orderAgainProducts.isNotEmpty) {
              placedOrderAgain = true;
              out.add(OrderAgainStrip(shop: shop, products: orderAgainProducts));
            }
            if (!placedCraving && !orderIds.contains('flash_sale')) {
              placedCraving = true;
              out.add(
                HomeCravingSection(shop: shop, onBrowse: widget.onBrowse),
              );
            }
            break;
          case 'categories':
            if (blockVisible('categories')) {
              out.add(HomeCategoryGrid(
                shop: shop,
                cms: cms,
                onBrowse: widget.onBrowse,
              ));
              out.add(const SizedBox(height: 10));
            }
            break;
          case 'flash_sale':
            if (blockVisible('sale') && discounts.isNotEmpty) {
              out.add(FlashSaleSection(
                shop: shop,
                title: sectionTitle('flash_sale', 'Flash Sale'),
                products: discounts,
                onSeeAll: () => widget.onBrowse(offers: true),
              ));
              out.add(const SizedBox(height: 8));
            }
            if (!placedOrderAgain && orderAgainProducts.isNotEmpty) {
              placedOrderAgain = true;
              out.add(OrderAgainStrip(shop: shop, products: orderAgainProducts));
            }
            if (!placedCraving) {
              placedCraving = true;
              out.add(
                HomeCravingSection(shop: shop, onBrowse: widget.onBrowse),
              );
            }
            if (!hasExplicitVouchers &&
                blockVisible('sale') &&
                catalog.promotions.isNotEmpty) {
              out.add(Padding(
                padding: const EdgeInsets.only(top: 6),
                child: HomePromotions(shop: shop),
              ));
            }
            break;
          case 'vouchers':
            if (catalog.promotions.isNotEmpty) {
              out.add(Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 4),
                child: HomePromotions(shop: shop),
              ));
            }
            break;
          case 'best_sellers':
            final cfg = object(productGroups['best_sellers']);
            if (cfg['visible'] != false && bestSellers.isNotEmpty) {
              out.add(HorizontalProductShelf(
                title: str(cfg['title']).trim().isNotEmpty
                    ? str(cfg['title']).trim()
                    : sectionTitle('best_sellers', 'Sản phẩm bán chạy'),
                icon: Icons.local_fire_department_rounded,
                products: bestSellers,
                shop: shop,
                onSeeAll: () => widget.onBrowse(),
              ));
              if (!hasExplicitVideos) {
                out.add(Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: ShortVideoShelf(shop: shop),
                ));
              }
            }
            break;
          case 'short_videos':
            out.add(Padding(
              padding: const EdgeInsets.only(top: 10),
              child: ShortVideoShelf(shop: shop),
            ));
            break;
          case 'combos':
            if (comboProducts.isNotEmpty) {
              out.add(HorizontalProductShelf(
                title: sectionTitle('combos', 'Combo đi sinh & Gói tiết kiệm'),
                icon: Icons.card_giftcard_rounded,
                products: comboProducts,
                shop: shop,
                badgeText: 'Combo',
                onSeeAll: () => widget.onBrowse(),
              ));
            }
            break;
          case 'new_arrivals':
            final cfg = object(productGroups['new_arrivals']);
            if (cfg['visible'] != false && newArrivals.isNotEmpty) {
              out.add(HorizontalProductShelf(
                title: str(cfg['title']).trim().isNotEmpty
                    ? str(cfg['title']).trim()
                    : sectionTitle('new_arrivals', 'Hàng mới về'),
                icon: Icons.auto_awesome_rounded,
                products: newArrivals,
                shop: shop,
                badgeText: 'Mới',
                onSeeAll: () => widget.onBrowse(),
              ));
            }
            break;
          case 'featured':
            if (blockVisible('featured') && featured.isNotEmpty) {
              out.add(SectionHeading(
                featuredIds is List && featuredIds.isEmpty
                    ? 'Sản phẩm tại cửa hàng'
                    : sectionTitle('featured', 'Sản phẩm nổi bật'),
                icon: Icons.recommend_outlined,
                badge: featuredIds is List && featuredIds.isEmpty
                    ? null
                    : 'Konni lựa chọn',
                action: () => widget.onBrowse(),
              ));
              out.add(ProductGrid(products: featured, shop: shop));
            }
            break;
          case 'brands':
            if (shop.products.isNotEmpty) {
              out.add(FeaturedBrandsSection(
                products: shop.products,
                cms: cms,
                title: sectionTitle('brands', 'Thương hiệu Nhật Bản'),
                onSelectBrand: _openBrandSearch,
              ));
            }
            break;
        }
      }
      return out;
    }

    Widget wrapSection(Widget child) => RepaintBoundary(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1120),
              child: child,
            ),
          ),
        );

    return Stack(children: [
      Positioned.fill(
          child: RefreshIndicator(
        onRefresh: _refresh,
        child: CustomScrollView(
          key: PageStorageKey('home-${catalog.branchId}'),
          controller: _scroll,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(
              child: wrapSection(
                KonniStaggerIn(
                  index: 0,
                  offsetY: 12,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        greetingText,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.45,
                          height: 1.18,
                          color: KonniColors.ink,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (showHeaderSearch) ...[
              SliverAppBar(
                primary: false,
                automaticallyImplyLeading: false,
                pinned: true,
                toolbarHeight: 56,
                titleSpacing: 16,
                backgroundColor: KonniColors.canvas,
                surfaceTintColor: Colors.transparent,
                title: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1120),
                    child: KonniStaggerIn(
                      index: 1,
                      offsetY: 10,
                      child: BrowseSearch(
                        shop: shop,
                        label: 'Tìm tên, thương hiệu hoặc quy cách',
                      ),
                    ),
                  ),
                ),
              ),
            ],
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 2, 16, 98),
              sliver: SliverList.list(children: [
                wrapSection(PendingOrderCard(shop: shop)),
                if (shop.pending == null &&
                    shop.unavailablePending == null &&
                    activeOrders.isNotEmpty)
                  wrapSection(Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: PurchasePanel(
                      color: purchaseTint,
                      padding: EdgeInsets.zero,
                      child: ListTile(
                        leading: const Icon(Icons.local_shipping_outlined,
                            color: brand, size: 22),
                        title: Text(orderStatus(activeOrders.first),
                            style: const TextStyle(
                                fontSize: 15, fontWeight: FontWeight.w600)),
                        subtitle: Text(
                            '${orderId(activeOrders.first)}${activeOrders.length > 1 ? ' · ${activeOrders.length} đơn đang xử lý' : ''}',
                            style: const TextStyle(fontSize: 12)),
                        trailing: const Icon(Icons.chevron_right, size: 20),
                        onTap: () => _openOrder(activeOrders.first),
                      ),
                    ),
                  )),
                if (shop.homeHistoryError != null)
                  wrapSection(_HomeNotice(shop.homeHistoryError!,
                      action: shop.refreshHomeContext)),
                if (shop.error != null)
                  wrapSection(_HomeNotice(
                      'Chưa cập nhật được sản phẩm. Giá và tồn có thể đã thay đổi.',
                      action: _refresh)),
                if (!catalog.acceptingOrders)
                  wrapSection(_HomeNotice(catalog.pauseReason.isEmpty
                      ? 'Cửa hàng đang tạm ngưng nhận đơn mới.'
                      : 'Tạm ngưng nhận đơn. ${catalog.pauseReason}')),
                for (final (secIdx, section) in buildOrderedSections().indexed)
                  section is SizedBox
                      ? section
                      : wrapSection(
                          KonniStaggerIn(
                            index: secIdx + 2,
                            stepMs: 42,
                            maxStaggerIndex: 7,
                            offsetY: 16,
                            child: section,
                          ),
                        ),
                if (recommendedList.isNotEmpty)
                  wrapSection(HorizontalProductShelf(
                    title: str(recommendedGroup['title']).trim().isNotEmpty
                        ? str(recommendedGroup['title']).trim()
                        : 'Sản phẩm đề xuất',
                    icon: Icons.thumb_up_alt_outlined,
                    products: recommendedList,
                    shop: shop,
                    onSeeAll: () => widget.onBrowse(),
                  )),
                if (shop.products.isEmpty)
                  wrapSection(Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: PurchaseEmpty(
                      'Cửa hàng đang cập nhật sản phẩm',
                      icon: Icons.shopping_basket_outlined,
                      message:
                          'Vui lòng tải lại sau ít phút để xem danh mục mới nhất.',
                      action: FilledButton.icon(
                        onPressed: _refresh,
                        icon: const Icon(Icons.refresh_rounded, size: 18),
                        label: const Text('Tải lại'),
                      ),
                    ),
                  )),
              ]),
            ),
          ],
        ),
      )),
      if (cmsChanged)
        Positioned(
            left: 16,
            right: 16,
            bottom: 12,
            child: SafeArea(
                top: false,
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: Material(
                      elevation: 4,
                      color: cream,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: const BorderSide(color: sakuraBorder),
                      ),
                      child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 10),
                          child: Row(children: [
                            const Icon(Icons.auto_awesome_outlined,
                                color: brand, size: 18),
                            const SizedBox(width: 8),
                            const Expanded(
                                child: Text('Trang chủ có nội dung mới.',
                                    style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600))),
                            TextButton(
                                onPressed: () {
                                  _applyCms();
                                  if (_scroll.hasClients) _scroll.jumpTo(0);
                                },
                                child: const Text('Cập nhật nội dung')),
                          ])),
                    ),
                  ),
                ))),
    ]);
  }
}

class HomePromotions extends StatelessWidget {
  const HomePromotions({super.key, required this.shop});
  final Shop shop;

  @override
  Widget build(BuildContext context) {
    if (shop.catalog?.promotions.isEmpty ?? true) {
      return const SizedBox.shrink();
    }
    return VoucherTicketStrip(
      shop: shop,
      title: 'Kho Voucher 1 chạm',
    );
  }
}

class _HomeNotice extends StatelessWidget {
  const _HomeNotice(this.message, {this.action});
  final String message;
  final Future<void> Function()? action;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: PurchasePanel(
          color: purchaseTint,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: InkWell(
            onTap: action,
            child: Row(
              children: [
                const Icon(Icons.info_outline_rounded, size: 18, color: brand),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(message,
                      style: const TextStyle(
                          fontSize: 13, color: inkDark, height: 1.45)),
                ),
                if (action != null)
                  const Icon(Icons.refresh_rounded, size: 18, color: brand),
              ],
            ),
          ),
        ),
      );
}
