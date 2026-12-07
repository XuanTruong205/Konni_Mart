// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import 'api.dart';
import 'catalog.dart';
import 'orders.dart';
import 'purchase_ui.dart';
import 'shop.dart';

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
  String _lastOrder = '';
  String? _cmsBranch;
  Json? _displayedCms;
  final _scroll = ScrollController();

  void _applyCms() {
    final catalog = shop.catalog;
    if (catalog == null) return;
    setState(() {
      _cmsBranch = catalog.branchId;
      _displayedCms = object(jsonDecode(jsonEncode(catalog.cms)));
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

  @override
  Widget build(BuildContext context) {
    final catalog = shop.catalog;
    if (catalog == null) {
      return RefreshIndicator(
          onRefresh: _refresh,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(
                  child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: PendingOrderCard(shop: shop))),
              SliverFillRemaining(
                  hasScrollBody: false, child: CatalogAvailability(shop: shop)),
            ],
          ));
    }
    if (_displayedCms == null || _cmsBranch != catalog.branchId) {
      _cmsBranch = catalog.branchId;
      _displayedCms = object(jsonDecode(jsonEncode(catalog.cms)));
    }
    final cms = _displayedCms!;
    final cmsChanged = jsonEncode(cms) != jsonEncode(catalog.cms);
    final discounts = shop.products
        .where((product) =>
            product.stock > 0 && product.originalPrice > product.price)
        .take(4)
        .toList();
    final featuredIds = cms['featuredProductIds'];
    final featured = (featuredIds is List && featuredIds.isNotEmpty
            ? featuredIds.map(str).map(shop.product).whereType<Product>()
            : shop.products)
        .where((product) =>
            product.stock > 0 &&
            !discounts.any((item) => item.id == product.id))
        .take(4)
        .toList();
    final activeOrders =
        shop.recentOrders.where((order) => !orderIsClosed(order)).toList();
    final latest = shop.lastOrder;
    if (latest != null &&
        !orderIsClosed(latest) &&
        !shop.recentOrders.any((order) => orderId(order) == orderId(latest))) {
      activeOrders.insert(0, latest);
    }
    final boughtIds = <String>{};
    for (final order in shop.recentOrders.where((order) =>
        orderIsClosed(order) &&
        object(order['statuses'])['order'] != 'cancelled' &&
        order['status'] != 'cancelled')) {
      for (final line in rows(order['lines'] ?? order['items'])) {
        boughtIds.add(str(line['productId'] ?? line['product_id']));
      }
    }
    final rebuy = boughtIds
        .map(shop.product)
        .whereType<Product>()
        .where((product) => product.stock > 0)
        .take(4)
        .toList();
    final blocks = cms['blocks'] is List
        ? rows(cms['blocks'])
        : <Json>[
            {'id': 'categories', 'visible': true, 'order': 0},
            {'id': 'sale', 'visible': true, 'order': 1},
            {'id': 'featured', 'visible': true, 'order': 2},
            {'id': 'hero', 'visible': true, 'order': 3},
            {'id': 'benefits', 'visible': true, 'order': 4},
          ];
    blocks.sort((a, b) => integer(a['order']).compareTo(integer(b['order'])));
    final banners = rows(cms['banners'])
        .where((banner) => banner['active'] == true)
        .toList();
    return Stack(children: [
      Positioned.fill(
          child: RefreshIndicator(
        onRefresh: _refresh,
        child: CustomScrollView(
          key: PageStorageKey('home-${catalog.branchId}'),
          controller: _scroll,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(child: HomeDeliveryArea(shop: shop)),
            SliverAppBar(
              primary: false,
              automaticallyImplyLeading: false,
              pinned: true,
              toolbarHeight: 64,
              titleSpacing: 16,
              backgroundColor: cream,
              surfaceTintColor: Colors.transparent,
              title: BrowseSearch(
                  shop: shop, label: 'Tìm tên, thương hiệu hoặc quy cách'),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              sliver: SliverList.list(children: [
                PendingOrderCard(shop: shop),
                if (shop.pending == null &&
                    shop.unavailablePending == null &&
                    activeOrders.isNotEmpty)
                  Padding(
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
                  ),
                if (shop.homeHistoryError != null)
                  _HomeNotice(shop.homeHistoryError!,
                      action: shop.refreshHomeContext),
                if (shop.error != null)
                  _HomeNotice(
                      'Chưa cập nhật được sản phẩm. Giá và tồn có thể đã thay đổi.',
                      action: _refresh),
                if (!catalog.acceptingOrders)
                  _HomeNotice(catalog.pauseReason.isEmpty
                      ? 'Cửa hàng đang tạm ngưng nhận đơn mới.'
                      : 'Tạm ngưng nhận đơn. ${catalog.pauseReason}'),
                for (final block
                    in blocks.where((item) => item['visible'] == true))
                  ...switch (block['id']) {
                    'categories' => [
                        HomeCategories(shop: shop, onBrowse: widget.onBrowse),
                      ],
                    'sale' => [
                        if (discounts.isNotEmpty) ...[
                          SectionHeading('Giá tốt hôm nay',
                              action: () => widget.onBrowse(offers: true)),
                          ProductGrid(products: discounts, shop: shop),
                        ],
                        if (catalog.promotions.isNotEmpty)
                          Padding(
                              padding: const EdgeInsets.only(top: 12),
                              child: HomePromotions(shop: shop)),
                        if (rebuy.isNotEmpty) ...[
                          const SectionHeading('Sản phẩm đã mua'),
                          ProductGrid(products: rebuy, shop: shop),
                        ],
                      ],
                    'featured' when featured.isNotEmpty => [
                        SectionHeading(
                            featuredIds is List && featuredIds.isEmpty
                                ? 'Sản phẩm tại cửa hàng'
                                : 'Konni lựa chọn',
                            action: () => widget.onBrowse()),
                        ProductGrid(products: featured, shop: shop),
                      ],
                    'hero' => [
                        if (str(cms['heroEyebrow']).isNotEmpty)
                          Padding(
                              padding:
                                  const EdgeInsets.only(top: 12, bottom: 6),
                              child: Text(str(cms['heroEyebrow']),
                                  style: const TextStyle(
                                      color: brand,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w500))),
                        if (str(cms['heroTitle']).isNotEmpty)
                          Text(str(cms['heroTitle']),
                              key: const Key('home-hero-title'),
                              style: const TextStyle(
                                  fontSize: 25,
                                  height: 1.2,
                                  fontWeight: FontWeight.w700)),
                        if (str(cms['heroSubtitle']).isNotEmpty)
                          Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Text(str(cms['heroSubtitle']),
                                  style: const TextStyle(
                                      fontSize: 14,
                                      height: 1.5,
                                      color: Color(0xff76666c)))),
                        for (final banner in banners)
                          Padding(
                            padding: const EdgeInsets.only(top: 18),
                            child: Material(
                              color: blush,
                              borderRadius: BorderRadius.circular(16),
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                onTap: () => _openBanner(banner),
                                child: Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: Row(children: [
                                    Expanded(
                                        child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                            str(banner['title']).isEmpty
                                                ? 'Khám phá tại Konni'
                                                : str(banner['title']),
                                            style: const TextStyle(
                                                fontSize: 18,
                                                fontWeight: FontWeight.w700)),
                                        const SizedBox(height: 8),
                                        const Text('Khám phá sản phẩm',
                                            style: TextStyle(
                                                color: brand,
                                                fontWeight: FontWeight.w600)),
                                      ],
                                    )),
                                    if (str(banner['image']).isNotEmpty) ...[
                                      const SizedBox(width: 14),
                                      ClipRRect(
                                          borderRadius:
                                              BorderRadius.circular(12),
                                          child: SizedBox(
                                              width: 88,
                                              height: 88,
                                              child: ProductImage(
                                                  src: str(banner['image'])))),
                                    ],
                                  ]),
                                ),
                              ),
                            ),
                          ),
                      ],
                    'benefits' => [
                        const SizedBox(height: 24),
                        const Divider(color: Color(0xffecdde1)),
                        const SizedBox(height: 12),
                        Text(catalog.storeName,
                            style: const TextStyle(
                                fontSize: 16, fontWeight: FontWeight.w600)),
                        if (catalog.storeAddress.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          SelectableText(catalog.storeAddress,
                              style:
                                  const TextStyle(fontSize: 14, height: 1.5)),
                        ],
                        const SizedBox(height: 6),
                        Text(
                            str(cms['deliveryPolicyNote']).isNotEmpty
                                ? str(cms['deliveryPolicyNote'])
                                : 'Phí giao và tổng tiền được xác nhận trước khi đặt đơn.',
                            style: const TextStyle(
                                color: Color(0xff76666c), height: 1.5)),
                        if (catalog.deliveryZones.isEmpty) ...[
                          const SizedBox(height: 6),
                          const Text(
                              'Cửa hàng chưa công bố khu vực giao. Liên hệ cửa hàng để được hỗ trợ.',
                              style: TextStyle(
                                  color: Color(0xff76666c), height: 1.5)),
                        ],
                        if (str(cms['announcement']).isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text(str(cms['announcement']),
                              style: const TextStyle(
                                  color: Color(0xff76666c), height: 1.5)),
                        ],
                        if (catalog.supportPhone.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          SelectableText(
                              'Liên hệ cửa hàng  ${catalog.supportPhone}',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w500)),
                        ],
                      ],
                    _ => <Widget>[],
                  },
                if (shop.products.isNotEmpty &&
                    shop.products.every((product) => product.stock <= 0)) ...[
                  const SectionHeading('Sản phẩm tại cửa hàng'),
                  ProductGrid(
                      products: shop.products.take(4).toList(), shop: shop),
                ],
                if (shop.products.isEmpty)
                  PurchaseEmpty('Cửa hàng đang cập nhật sản phẩm',
                      icon: Icons.shopping_basket_outlined,
                      action: TextButton(
                          onPressed: _refresh, child: const Text('Tải lại'))),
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
                child: Material(
                  elevation: 3,
                  color: cream,
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        const Text('Trang chủ có nội dung mới.'),
                        TextButton(
                            onPressed: () {
                              _applyCms();
                              if (_scroll.hasClients) _scroll.jumpTo(0);
                            },
                            child: const Text('Cập nhật nội dung')),
                      ])),
                ))),
    ]);
  }
}

class HomeDeliveryArea extends StatelessWidget {
  const HomeDeliveryArea(
      {super.key,
      required this.shop,
      this.padding = const EdgeInsets.symmetric(horizontal: 16)});
  final Shop shop;
  final EdgeInsetsGeometry padding;

  Future<void> _choose(BuildContext context) => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (context) => _DeliveryAreaSheet(shop: shop),
      );

  @override
  Widget build(BuildContext context) {
    final zone = shop.deliveryPreference;
    return Padding(
      padding: padding,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => _choose(context),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(children: [
            const Icon(Icons.location_on_outlined, size: 18, color: brand),
            const SizedBox(width: 6),
            Expanded(
                child: Text(
                    zone == null
                        ? 'Chọn khu vực giao hàng'
                        : 'Giao đến · ${zone['name']}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w500))),
            const Icon(Icons.keyboard_arrow_down, size: 18),
          ]),
        ),
      ),
    );
  }
}

class _DeliveryAreaSheet extends StatefulWidget {
  const _DeliveryAreaSheet({required this.shop});
  final Shop shop;
  @override
  State<_DeliveryAreaSheet> createState() => _DeliveryAreaSheetState();
}

class _DeliveryAreaSheetState extends State<_DeliveryAreaSheet> {
  String? error;
  bool saving = false;
  Future<void> _select(Json zone) async {
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await widget.shop.selectDeliveryArea(zone);
      if (mounted) Navigator.pop(context);
    } catch (cause) {
      if (mounted)
        setState(() {
          error = cause.toString();
          saving = false;
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final zones = widget.shop.catalog?.deliveryZones
            .where((zone) => zone['active'] != false)
            .toList() ??
        [];
    final selected = widget.shop.deliveryPreference;
    return SafeArea(
        child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              const Expanded(
                  child: Text('Bạn nhận hàng ở đâu?',
                      style: TextStyle(
                          fontSize: 20, fontWeight: FontWeight.w700))),
              IconButton(
                  tooltip: 'Đóng',
                  onPressed: saving ? null : () => Navigator.pop(context),
                  icon: const Icon(Icons.close)),
            ]),
            const Text(
                'Chọn khu vực trước. Địa chỉ chi tiết được điền khi đặt hàng.',
                style: TextStyle(color: Color(0xff76666c), height: 1.5)),
            const SizedBox(height: 12),
            if (error != null)
              Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(error!, style: const TextStyle(color: brand))),
            if (zones.isEmpty)
              const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                      'Cửa hàng chưa công bố khu vực giao. Bạn vẫn có thể xem sản phẩm.')),
            Flexible(
                child: SingleChildScrollView(
                    child: Column(children: [
              for (final zone in zones)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(str(zone['name'])),
                  trailing: zone['id'] == selected?['id'] &&
                          zone['name'] == selected?['name']
                      ? const Icon(Icons.check, color: brand)
                      : null,
                  onTap: saving ? null : () => _select(zone),
                ),
            ]))),
            const Divider(),
            TextButton(
                onPressed: saving ? null : () => Navigator.pop(context),
                child: const Text('Tiếp tục xem sản phẩm')),
          ]),
    ));
  }
}

class HomeCategories extends StatelessWidget {
  const HomeCategories({super.key, required this.shop, required this.onBrowse});
  final Shop shop;
  final void Function({String categoryId, bool offers}) onBrowse;

  @override
  Widget build(BuildContext context) {
    final categories = shop.catalog!.categories
        .where((category) =>
            category['active'] != false &&
            (shop.products.isEmpty ||
                shop.products
                    .any((product) => product.categoryId == category['id'])))
        .toList();
    if (categories.isEmpty) return const SizedBox.shrink();
    final visible = categories.take(categories.length > 8 ? 7 : 8).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SizedBox(height: 10),
      LayoutBuilder(builder: (context, constraints) {
        final columns = constraints.maxWidth >= 600 ? 8 : 4;
        final width = (constraints.maxWidth - (columns - 1) * 8) / columns;
        return Wrap(spacing: 8, runSpacing: 12, children: [
          for (final category in visible)
            _CategoryShortcut(
              width: width,
              name: str(category['name']),
              image: str(category['image']),
              onTap: () => onBrowse(categoryId: str(category['id'])),
            ),
          if (categories.length > 8)
            _CategoryShortcut(
                width: width, name: 'Tất cả', onTap: () => onBrowse()),
        ]);
      }),
      const SizedBox(height: 12),
    ]);
  }
}

class _CategoryShortcut extends StatelessWidget {
  const _CategoryShortcut(
      {required this.width,
      required this.name,
      required this.onTap,
      this.image});
  final double width;
  final String name;
  final String? image;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => SizedBox(
      width: width,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: image == null || image!.isEmpty
            ? Container(
                constraints: const BoxConstraints(minHeight: 68),
                padding:
                    const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
                decoration: BoxDecoration(
                    color: blush, borderRadius: BorderRadius.circular(12)),
                alignment: Alignment.center,
                child: Text(name,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontSize: 12,
                        height: 1.3,
                        fontWeight: FontWeight.w500)))
            : Column(children: [
                ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: SizedBox(
                      width: 54,
                      height: 48,
                      child: image == null
                          ? const ColoredBox(
                              color: blush,
                              child: Icon(Icons.grid_view_outlined,
                                  color: brand, size: 24))
                          : ProductImage(src: image!),
                    )),
                const SizedBox(height: 5),
                Text(name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontSize: 12,
                        height: 1.25,
                        fontWeight: FontWeight.w500)),
              ]),
      ));
}

class HomePromotions extends StatelessWidget {
  const HomePromotions({super.key, required this.shop});
  final Shop shop;

  void _all(BuildContext context) => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (context) => SafeArea(
            child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: ListenableBuilder(
              listenable: shop,
              builder: (context, _) => Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        const Expanded(
                            child: Text('Ưu đãi của cửa hàng',
                                style: TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.w700))),
                        IconButton(
                            tooltip: 'Đóng',
                            onPressed: () => Navigator.pop(context),
                            icon: const Icon(Icons.close)),
                      ]),
                      Flexible(
                          child: SingleChildScrollView(
                              child: Column(children: [
                        for (final offer in shop.catalog!.promotions) ...[
                          _OfferRow(shop: shop, offer: offer),
                          const Divider(color: Color(0xffecdde1), height: 24),
                        ],
                      ]))),
                      const Text(
                          'Mã được kiểm tra khi tính tổng tiền đơn hàng.',
                          style: TextStyle(
                              color: Color(0xff76666c), fontSize: 13)),
                    ],
                  )),
        )),
      );

  @override
  Widget build(BuildContext context) {
    final offers = [...shop.catalog!.promotions]..sort((a, b) {
        if (a['code'] != b['code']) {
          if (a['code'] == shop.coupon) return -1;
          if (b['code'] == shop.coupon) return 1;
        }
        final aEligible = shop.subtotal >= integer(a['minimum']);
        final bEligible = shop.subtotal >= integer(b['minimum']);
        if (aEligible != bEligible) return aEligible ? -1 : 1;
        return integer(a['minimum']).compareTo(integer(b['minimum']));
      });
    return Material(
      color: blush,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 5, 8, 5),
        child: InkWell(
            onTap: () => _all(context),
            child: _OfferRow(shop: shop, offer: offers.first, compact: true)),
      ),
    );
  }
}

class _OfferRow extends StatelessWidget {
  const _OfferRow(
      {required this.shop, required this.offer, this.compact = false});
  final Shop shop;
  final Json offer;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final minimum = integer(offer['minimum']);
    final maximum = integer(offer['maximum']);
    final remaining = minimum - shop.subtotal;
    final saved = shop.coupon == offer['code'];
    return Row(children: [
      Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(
            compact && offer['type'] == 'freeship'
                ? 'Miễn phí giao hàng'
                : str(offer['title']),
            maxLines: compact ? 2 : null,
            overflow: compact ? TextOverflow.ellipsis : null,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
        const SizedBox(height: 3),
        Text(
            shop.subtotal > 0 && remaining > 0
                ? 'Thêm ${vnd(remaining)} để đạt mức đơn'
                : minimum > 0
                    ? 'Đơn từ ${vnd(minimum)}'
                    : 'Mã ${offer['code']}',
            style: const TextStyle(fontSize: 12, color: Color(0xff76666c))),
        if (compact && shop.catalog!.promotions.length > 1)
          Text('Xem ${shop.catalog!.promotions.length} mã ưu đãi',
              style: const TextStyle(fontSize: 12, color: brand)),
        if (!compact && maximum > 0)
          Text('Giảm tối đa ${vnd(maximum)}',
              style: const TextStyle(fontSize: 12, color: Color(0xff76666c))),
      ])),
      const SizedBox(width: 8),
      TextButton(
        onPressed: shop.checkoutLocked || saved
            ? null
            : () => shop.setCoupon(str(offer['code'])),
        child: Text(saved ? 'Đã lưu' : 'Lưu mã'),
      ),
    ]);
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
            child: Text(message,
                style: const TextStyle(fontSize: 13, height: 1.5)),
          ),
        ),
      );
}
