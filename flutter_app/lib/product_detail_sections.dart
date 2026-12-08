// ignore_for_file: deprecated_member_use
import 'dart:math' as math;
import 'package:flutter/material.dart';

import 'api.dart';
import 'catalog.dart' show ProductImage;
import 'home.dart' show HomeDeliveryArea;
import 'purchase_ui.dart';
import 'shop.dart';

class ReviewResult {
  const ReviewResult(this.items, {this.failed = false});
  final List<Json> items;
  final bool failed;
}

class ProductDetailGallery extends StatelessWidget {
  const ProductDetailGallery({
    super.key,
    required this.item,
    required this.images,
    required this.imageIndex,
    required this.pageController,
    required this.onPageChanged,
    required this.onThumbnailTap,
    required this.isFavorite,
    required this.onToggleFavorite,
    required this.onOpenZoom,
  });

  final Product item;
  final List<String> images;
  final int imageIndex;
  final PageController pageController;
  final ValueChanged<int> onPageChanged;
  final ValueChanged<int> onThumbnailTap;
  final bool isFavorite;
  final VoidCallback onToggleFavorite;
  final VoidCallback onOpenZoom;

  @override
  Widget build(BuildContext context) {
    final total = images.isEmpty ? 1 : images.length;
    final activeIndex = math.min(imageIndex, total - 1);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
          child: LayoutBuilder(builder: (context, constraints) {
            final largeText = MediaQuery.textScalerOf(context).scale(14) > 21;
            final maxFraction = largeText ? .26 : .42;
            final boxHeight = math
                .min(constraints.maxWidth,
                    MediaQuery.sizeOf(context).height * maxFraction)
                .clamp(140.0, largeText ? 230.0 : 400.0);
            return DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                boxShadow: konniCardShadow,
              ),
              child: Material(
                color: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                  side: const BorderSide(color: sakuraBorder),
                ),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  children: [
                    InkWell(
                      key: const Key('detail-image'),
                      onTap: onOpenZoom,
                      child: Semantics(
                        label: 'Phóng to ảnh ${item.name}',
                        button: true,
                        child: SizedBox(
                          height: boxHeight,
                          width: double.infinity,
                          child: ColoredBox(
                            color: const Color(0xfffffafb),
                            child: PageView.builder(
                              controller: pageController,
                              itemCount: total,
                              onPageChanged: onPageChanged,
                              itemBuilder: (context, index) => Padding(
                                padding: const EdgeInsets.all(10),
                                child: ProductImage(
                                  key: Key('detail-gallery-$index'),
                                  src: images.isEmpty ? '' : images[index],
                                  fit: BoxFit.contain,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      top: 10,
                      right: 10,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white.withValues(alpha: .94),
                          border: Border.all(color: sakuraBorder),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x14000000),
                              blurRadius: 8,
                              offset: Offset(0, 2),
                            ),
                          ],
                        ),
                        child: IconButton(
                          constraints: const BoxConstraints.tightFor(
                              width: 40, height: 40),
                          padding: EdgeInsets.zero,
                          tooltip: isFavorite ? 'Bỏ yêu thích' : 'Yêu thích',
                          onPressed: onToggleFavorite,
                          icon: Icon(
                            isFavorite ? Icons.favorite : Icons.favorite_border,
                            size: 21,
                            color: isFavorite ? brand : inkMuted,
                          ),
                        ),
                      ),
                    ),
                    if (images.length > 1)
                      Positioned(
                        right: 12,
                        bottom: 12,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: inkDark.withValues(alpha: .72),
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 4),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.photo_library_outlined,
                                    color: Colors.white, size: 13),
                                const SizedBox(width: 5),
                                Text(
                                  'Ảnh ${activeIndex + 1} / ${images.length}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            );
          }),
        ),
        if (images.length > 1)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (var i = 0; i < images.length; i++)
                  Padding(
                    padding:
                        EdgeInsets.only(right: i + 1 < images.length ? 8 : 0),
                    child: Semantics(
                      label: 'Xem ảnh ${i + 1}',
                      selected: i == activeIndex,
                      button: true,
                      child: Material(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          key: Key('gallery-image-$i'),
                          onTap: () => onThumbnailTap(i),
                          child: Container(
                            width: 62,
                            height: 62,
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color:
                                    i == activeIndex ? brand : sakuraBorder,
                                width: i == activeIndex ? 2 : 1,
                              ),
                            ),
                            child: ProductImage(
                              src: images[i],
                              fit: BoxFit.contain,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ]),
            ),
          ),
      ],
    );
  }
}

class ProductDetailImageViewer extends StatefulWidget {
  const ProductDetailImageViewer({
    super.key,
    required this.images,
    required this.initialIndex,
  });

  final List<String> images;
  final int initialIndex;

  @override
  State<ProductDetailImageViewer> createState() =>
      _ProductDetailImageViewerState();
}

class _ProductDetailImageViewerState extends State<ProductDetailImageViewer> {
  late final PageController _controller;
  late int _index;

  @override
  void initState() {
    super.initState();
    final maxIdx = math.max(0, widget.images.length - 1);
    _index = widget.initialIndex.clamp(0, maxIdx);
    _controller = PageController(initialPage: _index);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final total = math.max(1, widget.images.length);
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        title: Text(
          total > 1 ? 'Ảnh sản phẩm (${_index + 1}/$total)' : 'Ảnh sản phẩm',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        leading: CloseButton(onPressed: () => Navigator.pop(context)),
      ),
      body: SafeArea(
        child: PageView.builder(
          controller: _controller,
          itemCount: total,
          onPageChanged: (i) => setState(() => _index = i),
          itemBuilder: (context, i) => Center(
            child: InteractiveViewer(
              key: i == _index ? const Key('detail-zoom') : null,
              minScale: 1,
              maxScale: 4,
              child: SizedBox(
                width: MediaQuery.sizeOf(context).width,
                height: MediaQuery.sizeOf(context).height * .75,
                child: ProductImage(
                  src: widget.images.isEmpty ? '' : widget.images[i],
                  fit: BoxFit.contain,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ProductVariantCards extends StatelessWidget {
  const ProductVariantCards({
    super.key,
    required this.item,
    required this.options,
    required this.checkoutLocked,
    required this.onCompare,
    required this.onSelectVariant,
  });

  final Product item;
  final List<Product> options;
  final bool checkoutLocked;
  final VoidCallback onCompare;
  final ValueChanged<Product> onSelectVariant;

  @override
  Widget build(BuildContext context) {
    if (item.groupId.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: blush,
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: const Icon(Icons.layers_outlined,
                        size: 15, color: brand),
                  ),
                  const SizedBox(width: 8),
                  const Flexible(
                    child: Text(
                      'Chọn quy cách',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        color: inkDark,
                      ),
                    ),
                  ),
                ],
              ),
              if (options.length > 1)
                TextButton.icon(
                  onPressed: onCompare,
                  style: TextButton.styleFrom(
                    foregroundColor: brand,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  icon: const Icon(Icons.compare_arrows_rounded, size: 16),
                  label: const Text('So sánh quy cách',
                      style:
                          TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                ),
            ],
          ),
          const SizedBox(height: 10),
          LayoutBuilder(builder: (context, constraints) {
            final singleColumn =
                MediaQuery.textScalerOf(context).scale(14) > 21 ||
                    constraints.maxWidth < 340;
            final columns = singleColumn ? 1 : 2;
            return Column(children: [
              for (var start = 0; start < options.length; start += columns)
                Padding(
                  padding: EdgeInsets.only(
                      bottom: start + columns < options.length ? 8 : 0),
                  child: IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var col = 0; col < columns; col++) ...[
                          if (col > 0) const SizedBox(width: 8),
                          Expanded(
                            child: start + col < options.length
                                ? _variantCard(options[start + col])
                                : const SizedBox.shrink(),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
            ]);
          }),
        ],
      ),
    );
  }

  Widget _variantCard(Product option) {
    final selected = option.id == item.id;
    final incomplete = option.variantLabel.isEmpty;
    final outOfStock = option.stock <= 0;
    final disabled = selected || incomplete || checkoutLocked;
    final title =
        incomplete ? 'Đang cập nhật quy cách' : option.displayUnit;
    final attrs = option.variantAttributes.values
        .where((v) => v.trim().isNotEmpty && v.trim() != option.variantLabel)
        .take(2)
        .join(' · ');

    return Material(
      color: selected ? sakuraLight : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: selected ? brand : sakuraBorder,
          width: selected ? 1.8 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: Key('variant-${option.id}'),
        onTap: disabled ? null : () => onSelectVariant(option),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (option.image.isNotEmpty) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: SizedBox(
                    width: 40,
                    height: 40,
                    child: ProductImage(src: option.image, fit: BoxFit.contain),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              height: 1.25,
                              fontWeight: FontWeight.w700,
                              color: outOfStock && !selected
                                  ? inkMuted
                                  : inkDark,
                            ),
                          ),
                        ),
                        if (selected) ...[
                          const SizedBox(width: 4),
                          const Icon(Icons.check_circle_rounded,
                              size: 16, color: brand),
                        ],
                      ],
                    ),
                    if (attrs.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        attrs,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11, color: inkMuted),
                      ),
                    ],
                    const SizedBox(height: 4),
                    Text(
                      option.purchasable ? vnd(option.price) : 'Liên hệ',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: selected ? brand : inkDark,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      outOfStock ? 'Hết hàng' : 'Còn hàng (${option.stock})',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: outOfStock ? brand : const Color(0xff2e7d32),
                      ),
                    ),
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

class ProductTrustStrip extends StatelessWidget {
  const ProductTrustStrip({super.key});

  static const _items = [
    (Icons.verified_user_outlined, 'Cam kết hàng\nchính hãng'),
    (Icons.local_shipping_outlined, 'Giao hàng\nnhanh chóng'),
    (Icons.support_agent_outlined, 'Hỗ trợ\ntận tâm'),
    (Icons.published_with_changes_outlined, 'Đổi trả\nlinh hoạt'),
  ];

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        decoration: BoxDecoration(
          color: sakuraLight,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: sakuraBorder),
        ),
        child: LayoutBuilder(builder: (context, constraints) {
          final twoByTwo =
              MediaQuery.textScalerOf(context).scale(14) > 18 ||
                  constraints.maxWidth < 400;
          if (twoByTwo) {
            return Column(
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: _badge(_items[0].$1, _items[0].$2)),
                    const SizedBox(width: 8),
                    Expanded(child: _badge(_items[1].$1, _items[1].$2)),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: _badge(_items[2].$1, _items[2].$2)),
                    const SizedBox(width: 8),
                    Expanded(child: _badge(_items[3].$1, _items[3].$2)),
                  ],
                ),
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < _items.length; i++)
                Expanded(child: _badge(_items[i].$1, _items[i].$2)),
            ],
          );
        }),
      ),
    );
  }

  Widget _badge(IconData icon, String label) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              border: Border.all(color: sakuraBorder),
            ),
            child: Icon(icon, size: 18, color: brand),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 11.5,
              height: 1.25,
              fontWeight: FontWeight.w600,
              color: inkDark,
            ),
          ),
        ],
      );
}

class DetailSectionCard extends StatelessWidget {
  const DetailSectionCard(
    this.title, {
    super.key,
    required this.icon,
    required this.child,
    this.trailing,
  });

  final String title;
  final IconData icon;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      child: PurchasePanel(
        padding: const EdgeInsets.all(16),
        elevationShadow: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: blush,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(icon, size: 16, color: brand),
                    ),
                    const SizedBox(width: 9),
                    Flexible(
                      child: Text(
                        title,
                        style: const TextStyle(
                          fontSize: 16.5,
                          fontWeight: FontWeight.w800,
                          color: inkDark,
                        ),
                      ),
                    ),
                  ],
                ),
                if (trailing != null) trailing!,
              ],
            ),
            const SizedBox(height: 12),
            const Divider(height: 1, color: sakuraBorder),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}

class DetailAttributeRow extends StatelessWidget {
  const DetailAttributeRow(this.label, this.value, {super.key});
  final String label, value;

  @override
  Widget build(BuildContext context) {
    final stacked = MediaQuery.textScalerOf(context).scale(14) > 21;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: stacked
          ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label,
                  style: const TextStyle(fontSize: 12.5, color: inkMuted)),
              const SizedBox(height: 2),
              Text(value,
                  style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: inkDark)),
            ])
          : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(
                width: 112,
                child: Text(label,
                    style: const TextStyle(fontSize: 13, color: inkMuted)),
              ),
              Expanded(
                child: Text(value,
                    style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: inkDark)),
              ),
            ]),
    );
  }
}

class ProductDeliveryCard extends StatelessWidget {
  const ProductDeliveryCard({super.key, required this.shop});
  final Shop shop;

  @override
  Widget build(BuildContext context) {
    final zone = shop.deliveryPreference;
    final fee = zone == null
        ? 0
        : integer(zone['fee_vnd'] ?? zone['shipping_fee_vnd']);
    final freeAbove = zone == null
        ? 0
        : integer(zone['free_shipping_threshold_vnd'] ??
            zone['free_above_vnd']);
    final eta = zone == null
        ? ''
        : str(zone['eta_text'] ??
                zone['estimated_time'] ??
                zone['delivery_window'])
            .trim();

    return DetailSectionCard(
      'Giao hàng',
      icon: Icons.local_shipping_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          HomeDeliveryArea(shop: shop, padding: EdgeInsets.zero),
          if (zone != null) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _chip(
                  Icons.payments_outlined,
                  fee <= 0 ? 'Phí giao: Miễn phí' : 'Phí giao: ${vnd(fee)}',
                ),
                if (freeAbove > 0)
                  _chip(
                    Icons.card_giftcard_outlined,
                    'Miễn phí từ ${vnd(freeAbove)}',
                  ),
                if (eta.isNotEmpty)
                  _chip(Icons.schedule_outlined, 'Dự kiến: $eta'),
              ],
            ),
          ],
          const SizedBox(height: 8),
          const Text(
            'Phí giao và khung giờ được xác nhận khi đặt hàng.',
            style: TextStyle(fontSize: 13, height: 1.5, color: inkMuted),
          ),
        ],
      ),
    );
  }

  Widget _chip(IconData icon, String label) => DecoratedBox(
        decoration: BoxDecoration(
          color: sakuraLight,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: sakuraBorder),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: brand),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  label,
                  style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: inkDark),
                ),
              ),
            ],
          ),
        ),
      );
}

class ProductDescriptionCard extends StatelessWidget {
  const ProductDescriptionCard({
    super.key,
    required this.item,
    required this.expanded,
    required this.onToggleExpand,
    required this.storageText,
  });

  final Product item;
  final bool expanded;
  final VoidCallback onToggleExpand;
  final String storageText;

  @override
  Widget build(BuildContext context) {
    final hasAttributes = item.unit.isNotEmpty ||
        item.origin.isNotEmpty ||
        item.brand.isNotEmpty ||
        storageText.isNotEmpty;
    if (item.description.isEmpty && !hasAttributes) {
      return const SizedBox.shrink();
    }
    return DetailSectionCard(
      'Thông tin sản phẩm',
      icon: Icons.description_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (item.description.isNotEmpty) ...[
            LayoutBuilder(builder: (context, constraints) {
              const style =
                  TextStyle(fontSize: 14.5, height: 1.55, color: inkDark);
              final painter = TextPainter(
                  text: TextSpan(
                      text: item.description,
                      style: DefaultTextStyle.of(context).style.merge(style)),
                  textDirection: Directionality.of(context),
                  textScaler: MediaQuery.textScalerOf(context),
                  maxLines: 4)
                ..layout(maxWidth: constraints.maxWidth);
              final more = painter.didExceedMaxLines;
              painter.dispose();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.description,
                    maxLines: expanded ? null : 4,
                    overflow:
                        expanded ? TextOverflow.visible : TextOverflow.ellipsis,
                    style: style,
                  ),
                  if (more)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: onToggleExpand,
                        style: TextButton.styleFrom(
                          foregroundColor: brand,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 4, vertical: 6),
                        ),
                        icon: Icon(
                          expanded
                              ? Icons.keyboard_arrow_up_rounded
                              : Icons.keyboard_arrow_down_rounded,
                          size: 18,
                        ),
                        label: Text(expanded ? 'Thu gọn' : 'Xem thêm'),
                      ),
                    ),
                ],
              );
            }),
            if (hasAttributes) const SizedBox(height: 10),
          ],
          if (item.unit.isNotEmpty)
            DetailAttributeRow(
                'Quy cách', item.description.isNotEmpty ? item.displayUnit : item.unit),
          if (item.origin.isNotEmpty)
            DetailAttributeRow('Nguồn gốc', item.origin),
          if (item.brand.isNotEmpty)
            DetailAttributeRow('Thương hiệu', item.brand),
          if (storageText.isNotEmpty)
            DetailAttributeRow('Bảo quản', storageText),
        ],
      ),
    );
  }
}

class ProductReviewsCard extends StatelessWidget {
  const ProductReviewsCard({
    super.key,
    required this.item,
    required this.future,
    required this.onRetry,
  });

  final Product item;
  final Future<ReviewResult> future;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return DetailSectionCard(
      'Đánh giá',
      icon: Icons.star_outline_rounded,
      trailing: item.ratingCount > 0
          ? Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: sakuraLight,
                borderRadius: BorderRadius.circular(99),
                border: Border.all(color: sakuraBorder),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.star_rounded, size: 14, color: goldStar),
                  const SizedBox(width: 3),
                  Text(
                    '${item.ratingAvg.toStringAsFixed(1)} (${item.ratingCount})',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: inkDark,
                    ),
                  ),
                ],
              ),
            )
          : null,
      child: FutureBuilder<ReviewResult>(
        future: future,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: LinearProgressIndicator(minHeight: 2),
            );
          }
          if (snapshot.hasError || snapshot.data?.failed == true) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Chưa tải được đánh giá.',
                    style: TextStyle(fontSize: 14, color: inkDark)),
                const SizedBox(height: 6),
                OutlinedButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh_rounded, size: 16),
                  label: const Text('Tải lại đánh giá'),
                ),
              ],
            );
          }
          final entries = snapshot.data?.items ?? <Json>[];
          if (entries.isEmpty) {
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
              decoration: BoxDecoration(
                color: sakuraLight,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: sakuraBorder),
              ),
              child: const Row(
                children: [
                  Icon(Icons.rate_review_outlined, size: 20, color: inkMuted),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Sản phẩm chưa có đánh giá.',
                      style: TextStyle(fontSize: 13.5, color: inkMuted),
                    ),
                  ),
                ],
              ),
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < entries.length; i++) ...[
                if (i > 0) const Divider(height: 20, color: sakuraBorder),
                _reviewItem(entries[i]),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _reviewItem(Json review) {
    final rawName = str(review['displayName'] ?? review['display_name']).trim();
    final name = rawName.isEmpty ? 'Khách hàng' : rawName;
    final rating = integer(review['rating']);
    final comment = str(review['comment']).trim();
    final rawImages = review['images'] ?? review['image_urls'];
    final reviewImages = rawImages is List
        ? rawImages
            .map((e) => productImageUrl(e, null))
            .where((u) => u.isNotEmpty)
            .take(4)
            .toList()
        : const <String>[];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            CircleAvatar(
              radius: 15,
              backgroundColor: blush,
              foregroundColor: brand,
              child: Text(
                name.substring(0, 1).toUpperCase(),
                style:
                    const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontSize: 14, fontWeight: FontWeight.w700, color: inkDark),
              ),
            ),
            if (rating >= 1 && rating <= 5)
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: sakuraLight,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.star_rounded, size: 13, color: goldStar),
                    const SizedBox(width: 3),
                    Text(
                      '$rating/5 sao',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: brand,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
        if (comment.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            comment,
            style: const TextStyle(fontSize: 14, height: 1.5, color: inkDark),
          ),
        ],
        if (reviewImages.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final src in reviewImages)
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: SizedBox(
                    width: 60,
                    height: 60,
                    child: ProductImage(src: src, fit: BoxFit.cover),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}
