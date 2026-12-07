import 'variant_comparison.dart';
// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';

import 'api.dart';
import 'cart.dart';
import 'catalog.dart' show ProductGrid, ProductImage;
import 'checkout.dart';
import 'home.dart' show HomeDeliveryArea;
import 'orders.dart' show PendingOrderCard;
import 'purchase_ui.dart';
import 'shop.dart';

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
  late Future<_ReviewResult> reviews;
  bool busy = false, navigating = false, expanded = false, unsaved = false;
  String? feedback;
  final scroll = ScrollController();

  @override
  void dispose() {
    scroll.dispose();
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

  Future<_ReviewResult> _reviews() async {
    try {
      final result = object(await shop.api.request(
          '/products/' + Uri.encodeComponent(widget.product.id) + '/reviews'));
      if (result['reviews'] is! List)
        throw const ApiError('Chưa đọc được đánh giá.');
      return _ReviewResult(rows(result['reviews']));
    } catch (_) {
      // The section is lazy. Represent failure as data so an early response is
      // handled even before the reviews widget enters the viewport.
      return const _ReviewResult([], failed: true);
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
    if (shop.checkoutLocked)
      return 'Hãy kiểm tra đơn đang gửi trước khi mua tiếp.';
    if (branchChanged)
      return 'Chi nhánh vừa thay đổi. Hãy kiểm tra lại sản phẩm.';
    if (item == null) {
      if (shop.loading) return 'Đang kiểm tra sản phẩm tại cửa hàng.';
      if (shop.error != null)
        return 'Chưa kiểm tra được sản phẩm. Hãy tải lại.';
      return 'Sản phẩm hiện ngừng bán.';
    }
    if (shop.catalog?.acceptingOrders != true)
      return shop.catalog!.pauseReason.isNotEmpty
          ? shop.catalog!.pauseReason
          : 'Cửa hàng đang tạm ngưng nhận đơn.';
    if (productChanged)
      return 'Giá hoặc quy cách vừa thay đổi. Hãy kiểm tra thông tin mới.';
    if (shop.error != null)
      return 'Chưa cập nhật được thông tin. Hãy tải lại trước khi mua.';
    if (!item.purchasable)
      return 'Thông tin quy cách chưa đầy đủ. Vui lòng liên hệ cửa hàng.';
    if (item.stock <= 0) return 'Sản phẩm đang hết hàng.';
    if (quantity > item.stock)
      return 'Chỉ còn ${item.stock} sản phẩm. Hãy điều chỉnh số lượng.';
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
        if (mounted)
          setState(() {
            unsaved = !result.persisted;
            feedback = result.persisted
                ? 'Đã thêm ${result.quantity} sản phẩm vào giỏ.'
                : 'Đã thêm vào giỏ tạm thời. Chưa lưu được trên thiết bị.';
          });
      }
    } catch (cause) {
      if (mounted)
        setState(() => feedback = cause is ApiError
            ? cause.message
            : 'Chưa hoàn tất thao tác. Hãy thử lại.');
    } finally {
      if (mounted)
        setState(() {
          busy = false;
          navigating = false;
        });
    }
  }

  Future<void> _retrySave() async {
    if (busy) return;
    setState(() => busy = true);
    final saved = await shop.persistCart();
    if (mounted)
      setState(() {
        busy = false;
        unsaved = !saved;
        feedback = saved
            ? 'Đã lưu giỏ hàng trên thiết bị.'
            : 'Chưa lưu được. Giỏ tạm thời vẫn được giữ.';
      });
  }

  Future<void> _openCart() async {
    if (busy || navigating) return;
    setState(() => navigating = true);
    await Navigator.of(context)
        .push<void>(MaterialPageRoute(builder: (_) => CartRoute(shop: shop)));
    if (mounted) setState(() => navigating = false);
  }

  Future<void> _favorite() async {
    final saved = await shop.toggleFavorite(widget.product.id);
    if (!saved && mounted)
      setState(() => feedback =
          'Đã thay đổi yêu thích tạm thời. Chưa lưu được trên thiết bị.');
  }

  Future<void> _refresh() async {
    await shop.refresh();
    if (mounted)
      setState(() {
        reviews = _reviews();
      });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: shop,
      builder: (context, _) {
        final item = current ?? widget.product;
        final discount = item.originalPrice > item.price;
        final count = shop.cart[item.id] ?? 0;
        final locked = busy || navigating || shop.loading;
        final reason = _reason();
        final addReason = _reason(adding: true);
        final related = shop.products
            .where((p) =>
                p.id != item.id &&
                p.categoryId == item.categoryId &&
                p.stock > 0)
            .take(4)
            .toList();
        final subtotal = item.price * quantity;
        return Scaffold(
          key: Key('detail-sku-${item.id}'),
          appBar: AppBar(
              toolbarHeight: 52,
              title: const Text('Chi tiết sản phẩm',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              actions: [
                IconButton(
                    tooltip: 'Mở giỏ hàng',
                    onPressed: busy || navigating ? null : _openCart,
                    icon: Badge(
                        isLabelVisible: shop.count > 0,
                        label: Text('${shop.count}'),
                        child: const Icon(Icons.shopping_basket_outlined,
                            size: 23)))
              ]),
          body: Center(
              child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 600),
                  child: RefreshIndicator(
                      onRefresh: _refresh,
                      child: ListView(
                          key: PageStorageKey('product-${widget.product.id}'),
                          controller: scroll,
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.only(bottom: 24),
                          children: [
                            if (shop.loading)
                              const LinearProgressIndicator(minHeight: 2),
                            if (shop.checkoutLocked)
                              Padding(
                                  padding:
                                      const EdgeInsets.fromLTRB(16, 8, 16, 0),
                                  child: PendingOrderCard(shop: shop)),
                            Padding(
                                padding:
                                    const EdgeInsets.fromLTRB(16, 8, 16, 0),
                                child: LayoutBuilder(
                                    builder: (context, constraints) => Material(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(16),
                                        clipBehavior: Clip.antiAlias,
                                        child: InkWell(
                                            key: const Key('detail-image'),
                                            onTap: () => Navigator.of(context)
                                                .push<void>(MaterialPageRoute(
                                                    fullscreenDialog: true,
                                                    builder: (_) =>
                                                        _ImageViewer(
                                                            src: _selectedImage(
                                                                item)))),
                                            child: Semantics(
                                                label: 'Phóng to ảnh ${item.name}',
                                                button: true,
                                                child: SizedBox(height: math.min(constraints.maxWidth, MediaQuery.sizeOf(context).height * .40).clamp(140, 400), width: double.infinity, child: ProductImage(key: Key('detail-gallery-$imageIndex'), src: _selectedImage(item), fit: BoxFit.contain))))))),
                            _galleryControls(item),
                            Padding(
                                padding:
                                    const EdgeInsets.fromLTRB(16, 16, 16, 0),
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Expanded(
                                                child: Text(item.name,
                                                    style: const TextStyle(
                                                        fontSize: 22,
                                                        height: 1.25,
                                                        fontWeight:
                                                            FontWeight.w700))),
                                            IconButton(
                                                tooltip: shop.favorites
                                                        .contains(item.id)
                                                    ? 'Bỏ yêu thích'
                                                    : 'Yêu thích',
                                                onPressed: _favorite,
                                                icon: Icon(
                                                    shop.favorites
                                                            .contains(item.id)
                                                        ? Icons.favorite
                                                        : Icons.favorite_border,
                                                    size: 23,
                                                    color: brand)),
                                          ]),
                                      const SizedBox(height: 6),
                                      if (item.unit.isNotEmpty ||
                                          item.origin.isNotEmpty)
                                        Text(
                                            [item.unit, item.origin]
                                                .where((s) => s.isNotEmpty)
                                                .join(' · '),
                                            style: const TextStyle(
                                                fontSize: 14,
                                                color: Color(0xff76666c))),
                                      const SizedBox(height: 12),
                                      Wrap(
                                          spacing: 10,
                                          runSpacing: 6,
                                          crossAxisAlignment:
                                              WrapCrossAlignment.center,
                                          children: [
                                            Text(vnd(item.price),
                                                style: const TextStyle(
                                                    fontSize: 26,
                                                    fontWeight: FontWeight.w800,
                                                    color: brand)),
                                            if (discount)
                                              Text(vnd(item.originalPrice),
                                                  style: const TextStyle(
                                                      fontSize: 14,
                                                      color: Color(0xff76666c),
                                                      decoration: TextDecoration
                                                          .lineThrough)),
                                            if (discount)
                                              DecoratedBox(
                                                  decoration: BoxDecoration(
                                                      color: blush,
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              5)),
                                                  child: Padding(
                                                      padding: const EdgeInsets
                                                          .symmetric(
                                                          horizontal: 7,
                                                          vertical: 4),
                                                      child: Text(
                                                          'Giảm ${((1 - item.price / item.originalPrice) * 100).floor()}%',
                                                          style: const TextStyle(
                                                              fontSize: 12,
                                                              color: brand,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w600)))),
                                          ]),
                                      const SizedBox(height: 8),
                                      Text(
                                          current == null
                                              ? 'Ngừng bán'
                                              : item.stock <= 0
                                                  ? 'Hết hàng'
                                                  : 'Còn hàng',
                                          style: TextStyle(
                                              fontSize: 13,
                                              color: current == null ||
                                                      item.stock <= 0
                                                  ? brand
                                                  : const Color(0xff76666c))),
                                      _variantChoices(item),
                                      const SizedBox(height: 18),
                                      PurchasePanel(
                                          padding: const EdgeInsets.all(12),
                                          child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.stretch,
                                              children: [
                                                _quantityPicker(locked, item),
                                                if (count > 0)
                                                  Padding(
                                                      padding:
                                                          const EdgeInsets.only(
                                                              top: 8),
                                                      child: Text(
                                                          'Đã có $count sản phẩm trong giỏ',
                                                          style: const TextStyle(
                                                              fontSize: 13,
                                                              color: Color(
                                                                  0xff76666c)))),
                                                if (addReason != null &&
                                                    reason == null)
                                                  Padding(
                                                      padding:
                                                          const EdgeInsets.only(
                                                              top: 8),
                                                      child: Text(addReason,
                                                          style:
                                                              const TextStyle(
                                                                  fontSize: 13,
                                                                  color:
                                                                      brand))),
                                              ])),
                                    ])),
                            _profileFacts(item),
                            _Section('Giao hàng',
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      HomeDeliveryArea(
                                          shop: shop, padding: EdgeInsets.zero),
                                      const Text(
                                          'Phí giao và khung giờ được xác nhận khi đặt hàng.',
                                          style: TextStyle(
                                              fontSize: 13,
                                              height: 1.5,
                                              color: Color(0xff76666c))),
                                    ])),
                            if (item.description.isNotEmpty)
                              _Section('Thông tin sản phẩm',
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        _description(item.description),
                                        const SizedBox(height: 12),
                                        if (item.unit.isNotEmpty)
                                          _attribute(
                                              'Quy cách', item.displayUnit),
                                        if (item.origin.isNotEmpty)
                                          _attribute('Nguồn gốc', item.origin),
                                        if (item.brand.isNotEmpty)
                                          _attribute('Thương hiệu', item.brand),
                                        if (_storage(item.storageMode)
                                            .isNotEmpty)
                                          _attribute('Bảo quản',
                                              _storage(item.storageMode)),
                                      ])),
                            if (item.description.isEmpty &&
                                (item.unit.isNotEmpty ||
                                    item.origin.isNotEmpty ||
                                    item.brand.isNotEmpty ||
                                    _storage(item.storageMode).isNotEmpty))
                              _Section('Thông tin sản phẩm',
                                  child: Column(children: [
                                    if (item.unit.isNotEmpty)
                                      _attribute('Quy cách', item.unit),
                                    if (item.origin.isNotEmpty)
                                      _attribute('Nguồn gốc', item.origin),
                                    if (item.brand.isNotEmpty)
                                      _attribute('Thương hiệu', item.brand),
                                    if (_storage(item.storageMode).isNotEmpty)
                                      _attribute('Bảo quản',
                                          _storage(item.storageMode)),
                                  ])),
                            _Section('Đánh giá',
                                child: FutureBuilder<_ReviewResult>(
                                    future: reviews,
                                    builder: (context, snapshot) {
                                      if (snapshot.connectionState !=
                                          ConnectionState.done)
                                        return const Padding(
                                            padding: EdgeInsets.symmetric(
                                                vertical: 8),
                                            child: LinearProgressIndicator(
                                                minHeight: 2));
                                      if (snapshot.hasError ||
                                          snapshot.data?.failed == true)
                                        return Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              const Text(
                                                  'Chưa tải được đánh giá.',
                                                  style:
                                                      TextStyle(fontSize: 14)),
                                              TextButton(
                                                  onPressed: () => setState(() {
                                                        reviews = _reviews();
                                                      }),
                                                  child: const Text(
                                                      'Tải lại đánh giá')),
                                            ]);
                                      final entries =
                                          (snapshot.data?.items ?? <Json>[]);
                                      if (entries.isEmpty)
                                        return const Text(
                                            'Sản phẩm chưa có đánh giá.',
                                            style: TextStyle(
                                                fontSize: 14,
                                                color: Color(0xff76666c)));
                                      return Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            for (final review in entries)
                                              Padding(
                                                  padding:
                                                      const EdgeInsets.only(
                                                          bottom: 16),
                                                  child: Column(
                                                      crossAxisAlignment:
                                                          CrossAxisAlignment
                                                              .start,
                                                      children: [
                                                        Text(
                                                            str(review['displayName'] ??
                                                                        review[
                                                                            'display_name'])
                                                                    .isEmpty
                                                                ? 'Khách hàng'
                                                                : str(review[
                                                                        'displayName'] ??
                                                                    review[
                                                                        'display_name']),
                                                            style: const TextStyle(
                                                                fontSize: 14,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w600)),
                                                        if (integer(review[
                                                                    'rating']) >=
                                                                1 &&
                                                            integer(review[
                                                                    'rating']) <=
                                                                5)
                                                          Text(
                                                              '${integer(review['rating'])}/5 sao',
                                                              style:
                                                                  const TextStyle(
                                                                      fontSize:
                                                                          13,
                                                                      color:
                                                                          brand)),
                                                        if (str(review[
                                                                'comment'])
                                                            .isNotEmpty)
                                                          Text(
                                                              str(review[
                                                                  'comment']),
                                                              style:
                                                                  const TextStyle(
                                                                      fontSize:
                                                                          14,
                                                                      height:
                                                                          1.5)),
                                                      ])),
                                          ]);
                                    })),
                            if (related.isNotEmpty)
                              _Section('Cùng danh mục',
                                  child: ProductGrid(
                                      products: related, shop: shop)),
                          ])))),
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
                        spacing: 8,
                        runSpacing: 3,
                        children: [
                          const Text('Tiền hàng',
                              style: TextStyle(
                                  fontSize: 13, color: Color(0xff76666c))),
                          Text(vnd(subtotal),
                              style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: brand)),
                        ])),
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
                                      horizontal: 8, vertical: 12),
                                  backgroundColor: blush,
                                  side: const BorderSide(
                                      color: Color(0xffe4bcc5)),
                                  textStyle: Theme.of(context)
                                      .textTheme
                                      .labelLarge!
                                      .copyWith(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w700)),
                              onPressed: locked || addReason != null
                                  ? null
                                  : () => _purchase(buyNow: false),
                              child: Text(
                                  busy ? 'Đang kiểm tra…' : 'Thêm vào giỏ',
                                  textAlign: TextAlign.center))),
                      const SizedBox(width: 10),
                      Expanded(
                          child: FilledButton(
                              key: const Key('detail-buy'),
                              style: FilledButton.styleFrom(
                                  minimumSize: const Size(0, 48),
                                  visualDensity: VisualDensity.standard,
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 12),
                                  textStyle: Theme.of(context)
                                      .textTheme
                                      .labelLarge!
                                      .copyWith(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w700)),
                              onPressed: locked || reason != null
                                  ? null
                                  : () => _purchase(buyNow: true),
                              child: const Text('Mua ngay',
                                  textAlign: TextAlign.center))),
                    ])),
              ])),
        );
      });

  Widget _feedback(String? reason) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: DecoratedBox(
          decoration: BoxDecoration(
              color: purchaseTint, borderRadius: BorderRadius.circular(8)),
          child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Semantics(
                        liveRegion: true,
                        child: Text(reason ?? feedback!,
                            style: const TextStyle(fontSize: 13, height: 1.4))),
                    Wrap(spacing: 6, children: [
                      if (!busy &&
                          (shop.pending != null ||
                              shop.unavailablePending != null))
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
                            child: const Text('Xem đơn đang kiểm tra')),
                      if (!busy &&
                          current != null &&
                          (branchChanged || productChanged))
                        TextButton(
                            onPressed: _accept,
                            child: const Text('Đã xem thông tin mới')),
                      if (!busy &&
                          current != null &&
                          quantity > current!.stock &&
                          current!.stock > 0)
                        TextButton(
                            onPressed: () =>
                                setState(() => quantity = current!.stock),
                            child: Text('Chọn ${current!.stock} sản phẩm')),
                      if (!busy && shop.error != null)
                        TextButton(
                            onPressed: _refresh,
                            child: const Text('Tải lại sản phẩm')),
                      if (reason == null && feedback != null && unsaved)
                        TextButton(
                            onPressed: busy ? null : _retrySave,
                            child: const Text('Thử lưu lại')),
                      if (reason == null && feedback != null)
                        TextButton(
                            onPressed: busy ? null : _openCart,
                            child: const Text('Xem giỏ')),
                      if (reason == null && feedback != null)
                        TextButton(
                            onPressed: busy
                                ? null
                                : () => setState(() => feedback = null),
                            child: const Text('Đóng')),
                    ]),
                  ]))));

  String _selectedImage(Product item) => item.images.isEmpty
      ? ''
      : item.images[math.min(imageIndex, item.images.length - 1)];

  Widget _galleryControls(Product item) {
    if (item.images.length < 2) return const SizedBox.shrink();
    return Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(
              'Ảnh ${math.min(imageIndex + 1, item.images.length)} / ${item.images.length}'),
          const SizedBox(height: 8),
          SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (var i = 0; i < item.images.length; i++)
                  Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Semantics(
                          label: 'Xem ảnh ${i + 1}',
                          selected: i == imageIndex,
                          button: true,
                          child: InkWell(
                              key: Key('gallery-image-$i'),
                              onTap: () => setState(() => imageIndex = i),
                              child: Container(
                                  width: 64,
                                  height: 64,
                                  padding: const EdgeInsets.all(3),
                                  decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                          color: i == imageIndex
                                              ? brand
                                              : Colors.black12,
                                          width: i == imageIndex ? 2 : 1)),
                                  child: ProductImage(
                                      src: item.images[i],
                                      fit: BoxFit.contain))))),
              ])),
        ]));
  }

  Widget _variantChoices(Product item) {
    if (item.groupId.isEmpty) return const SizedBox.shrink();
    final options = shop.catalog?.variantsOf(item) ?? [item];
    return Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Chọn quy cách', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          if (options.length > 1)
            TextButton(
                onPressed: () => Navigator.of(context).push<void>(
                    MaterialPageRoute(
                        builder: (_) => VariantComparison(
                            shop: shop,
                            groupId: item.groupId,
                            currentId: item.id))),
                child: const Text('So sánh quy cách')),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final option in options)
              OutlinedButton(
                  key: Key('variant-${option.id}'),
                  style: OutlinedButton.styleFrom(
                      side: BorderSide(
                          color: option.id == item.id ? brand : Colors.black26),
                      backgroundColor: option.id == item.id ? blush : null),
                  onPressed: option.id == item.id ||
                          option.variantLabel.isEmpty ||
                          shop.checkoutLocked
                      ? null
                      : () => Navigator.of(context).pushReplacement<void, void>(
                          MaterialPageRoute(
                              builder: (_) =>
                                  ProductPage(shop: shop, product: option))),
                  child: Text(
                      '${option.variantLabel.isEmpty ? 'Đang cập nhật quy cách' : option.displayUnit}${option.stock <= 0 ? ' · Hết hàng' : ''}',
                      textAlign: TextAlign.center)),
          ]),
        ]));
  }

  Widget _profileFacts(Product item) {
    if (item.targetMarket.isEmpty &&
        item.importChannel.isEmpty &&
        item.barcode.isEmpty &&
        item.variantAttributes.isEmpty) return const SizedBox.shrink();
    String label(String key) => switch (key) {
          'size' => 'Size',
          'stage' => 'Số / giai đoạn',
          'pack' => 'Đóng gói',
          'color' => 'Màu sắc',
          'flavour' => 'Hương vị',
          _ => key
        };
    return _Section('Thông tin trên nhãn',
        child: Column(children: [
          if (item.targetMarket.isNotEmpty)
            _attribute('Thị trường', item.targetMarket),
          if (item.importChannel.isNotEmpty)
            _attribute('Nguồn nhập', item.importChannel),
          if (item.barcode.isNotEmpty) _attribute('Mã vạch', item.barcode),
          for (final entry in item.variantAttributes.entries)
            _attribute(label(entry.key), entry.value),
        ]));
  }

  Widget _quantityPicker(bool locked, Product item) {
    final picker = DecoratedBox(
        decoration:
            BoxDecoration(color: blush, borderRadius: BorderRadius.circular(9)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          IconButton(
              tooltip: 'Giảm số lượng chọn',
              constraints: const BoxConstraints.tightFor(width: 44, height: 44),
              padding: EdgeInsets.zero,
              onPressed: !locked && quantity > 1
                  ? () => setState(() {
                        quantity--;
                        feedback = null;
                      })
                  : null,
              icon: const Icon(Icons.remove, size: 18)),
          Padding(
              padding: const EdgeInsets.symmetric(horizontal: 7),
              child: Semantics(
                  liveRegion: true,
                  label: 'Số lượng chọn $quantity',
                  excludeSemantics: true,
                  child: Text('$quantity',
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w600)))),
          IconButton(
              tooltip: 'Tăng số lượng chọn',
              constraints: const BoxConstraints.tightFor(width: 44, height: 44),
              padding: EdgeInsets.zero,
              onPressed: !locked && quantity < item.stock
                  ? () => setState(() {
                        quantity++;
                        feedback = null;
                      })
                  : null,
              icon: const Icon(Icons.add, size: 18)),
        ]));
    return LayoutBuilder(
        builder: (context, constraints) => MediaQuery.textScalerOf(context)
                    .scale(14) >
                21
            ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Số lượng',
                    style:
                        TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                const SizedBox(height: 10),
                picker
              ])
            : Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                const Flexible(
                    child: Text('Số lượng',
                        style: TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w600))),
                const SizedBox(width: 10),
                picker
              ]));
  }

  Widget _description(String text) =>
      LayoutBuilder(builder: (context, constraints) {
        const style = TextStyle(fontSize: 15, height: 1.55);
        final painter = TextPainter(
            text: TextSpan(
                text: text,
                style: DefaultTextStyle.of(context).style.merge(style)),
            textDirection: Directionality.of(context),
            textScaler: MediaQuery.textScalerOf(context),
            maxLines: 4)
          ..layout(maxWidth: constraints.maxWidth);
        final more = painter.didExceedMaxLines;
        painter.dispose();
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(text,
              maxLines: expanded ? null : 4,
              overflow: expanded ? TextOverflow.visible : TextOverflow.ellipsis,
              style: style),
          if (more)
            TextButton(
                onPressed: () => setState(() => expanded = !expanded),
                child: Text(expanded ? 'Thu gọn' : 'Xem thêm')),
        ]);
      });

  Widget _attribute(String label, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: LayoutBuilder(
          builder: (context, constraints) => MediaQuery.textScalerOf(context)
                      .scale(14) >
                  21
              ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(label,
                      style: const TextStyle(
                          fontSize: 13, color: Color(0xff76666c))),
                  Text(value, style: const TextStyle(fontSize: 14))
                ])
              : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(
                      width: 110,
                      child: Text(label,
                          style: const TextStyle(
                              fontSize: 13, color: Color(0xff76666c)))),
                  Expanded(
                      child: Text(value, style: const TextStyle(fontSize: 14)))
                ])));
}

String _storage(String value) => switch (value) {
      'ambient' => 'Nhiệt độ thường',
      'chilled' => 'Bảo quản mát',
      'frozen' => 'Bảo quản đông',
      _ => '',
    };

class _Section extends StatelessWidget {
  const _Section(this.title, {required this.child});
  final String title;
  final Widget child;
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Divider(height: 1, color: Color(0xffecdde1)),
        const SizedBox(height: 18),
        Text(title,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
        const SizedBox(height: 12),
        child,
      ]));
}

class _ImageViewer extends StatelessWidget {
  const _ImageViewer({required this.src});
  final String src;
  @override
  Widget build(BuildContext context) => Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
          title: const Text('Ảnh sản phẩm',
              maxLines: 1, overflow: TextOverflow.ellipsis),
          leading: CloseButton(onPressed: () => Navigator.pop(context))),
      body: SafeArea(
          child: Center(
              child: InteractiveViewer(
                  key: const Key('detail-zoom'),
                  minScale: 1,
                  maxScale: 4,
                  child: SizedBox(
                      width: MediaQuery.sizeOf(context).width,
                      height: MediaQuery.sizeOf(context).height * .75,
                      child: ProductImage(src: src, fit: BoxFit.contain))))));
}

class _ReviewResult {
  const _ReviewResult(this.items, {this.failed = false});
  final List<Json> items;
  final bool failed;
}
