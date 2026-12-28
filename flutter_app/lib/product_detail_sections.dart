// ignore_for_file: deprecated_member_use
import 'dart:math' as math;
import 'package:flutter/material.dart';

import 'api.dart';
import 'catalog.dart' show ProductImage;
import 'motion_ui.dart';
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
    this.heroTag,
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
  final String? heroTag;

  @override
  Widget build(BuildContext context) {
    final total = images.isEmpty ? 1 : images.length;
    final activeIndex = math.min(imageIndex, total - 1);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(builder: (context, constraints) {
          final largeText = MediaQuery.textScalerOf(context).scale(14) > 21;
          final maxFraction = largeText ? .25 : .36;
          final boxHeight = math
              .min(constraints.maxWidth * 0.86,
                  MediaQuery.sizeOf(context).height * maxFraction)
              .clamp(140.0, largeText ? 220.0 : 340.0);
          return Stack(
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
                      color: const Color(0xfff4f5f7),
                      child: PageView.builder(
                        controller: pageController,
                        itemCount: total,
                        onPageChanged: onPageChanged,
                        itemBuilder: (context, index) {
                          Widget img = ProductImage(
                            key: Key('detail-gallery-$index'),
                            src: images.isEmpty ? '' : images[index],
                            fit: BoxFit.contain,
                          );
                          if (index == 0 &&
                              heroTag != null &&
                              !MediaQuery.disableAnimationsOf(context)) {
                            img = Hero(tag: heroTag!, child: img);
                          }
                          return Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 10),
                            child: img,
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 12,
                right: 12,
                child: SizedBox(
                  width: 34,
                  height: 34,
                  child: DecoratedBox(
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Color(0x16000000),
                          blurRadius: 8,
                          offset: Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Material(
                      color: Colors.white,
                      shape: const CircleBorder(),
                      clipBehavior: Clip.antiAlias,
                      child: DuoHeartPop(
                        isFavorite: isFavorite,
                        onTap: onToggleFavorite,
                        tooltip: isFavorite ? 'Bỏ yêu thích' : 'Yêu thích',
                        size: 18,
                        inactiveColor: const Color(0xff374151),
                      ),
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
                      color: const Color(0x992c2124),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.photo_library_outlined,
                              color: Colors.white, size: 12.5),
                          const SizedBox(width: 5),
                          Text(
                            'Ảnh ${activeIndex + 1} / ${images.length}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          );
        }),
        if (images.length > 1)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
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
                        color: const Color(0xfff4f5f7),
                        borderRadius: BorderRadius.circular(10),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          key: Key('gallery-image-$i'),
                          onTap: () => onThumbnailTap(i),
                          child: Container(
                            width: 54,
                            height: 54,
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: i == activeIndex
                                    ? brand
                                    : const Color(0xffe5e7eb),
                                width: i == activeIndex ? 1.5 : 1,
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
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.inventory_2_outlined,
                      size: 16.5, color: Color(0xff111827)),
                  SizedBox(width: 7),
                  Flexible(
                    child: Text(
                      'Chọn dung tích và quy cách',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xff111827),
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
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  icon: const Icon(Icons.compare_arrows_rounded, size: 15),
                  label: const Text('So sánh quy cách',
                      style:
                          TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                ),
            ],
          ),
          const SizedBox(height: 10),
          LayoutBuilder(builder: (context, constraints) {
            final singleColumn =
                MediaQuery.textScalerOf(context).scale(14) > 21 ||
                    constraints.maxWidth < 310;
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
                          if (col > 0) const SizedBox(width: 10),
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
    final parts = option.variantLabel
        .split('·')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    final title = incomplete
        ? 'Đang cập nhật'
        : parts.isNotEmpty
            ? parts.first
            : option.displayUnit;
    final subtitleParts = <String>[
      if (parts.length > 1) ...parts.skip(1),
      if (parts.length <= 1 &&
          option.unit.trim().isNotEmpty &&
          option.unit.trim() != title)
        option.unit.trim(),
      if (parts.length <= 1)
        ...option.variantAttributes.values
            .map((v) => v.trim())
            .where((v) => v.isNotEmpty && v != title && v != option.unit.trim())
            .take(1),
    ];
    final subtitle = subtitleParts.join(' · ');

    return Material(
      color: selected ? const Color(0xffffffff) : const Color(0xfff4f5f7),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: selected ? brand : const Color(0xffe5e7eb),
          width: selected ? 1.4 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: Key('variant-${option.id}'),
        onTap: disabled ? null : () => onSelectVariant(option),
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(9, 9, 10, 9),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  if (option.image.isNotEmpty) ...[
                    ClipRRect(
                      borderRadius: BorderRadius.circular(7),
                      child: SizedBox(
                        width: 36,
                        height: 46,
                        child: ProductImage(
                            src: option.image, fit: BoxFit.contain),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Padding(
                          padding: EdgeInsets.only(right: selected ? 18 : 0),
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13.5,
                              height: 1.2,
                              fontWeight: FontWeight.w700,
                              color: outOfStock && !selected
                                  ? inkMuted
                                  : const Color(0xff111827),
                            ),
                          ),
                        ),
                        if (subtitle.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              height: 1.2,
                              color: Color(0xff6b7280),
                            ),
                          ),
                        ],
                        const SizedBox(height: 4),
                        Text(
                          option.purchasable ? vnd(option.price) : 'Liên hệ',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: selected ? brand : const Color(0xff111827),
                          ),
                        ),
                        if (outOfStock) ...[
                          const SizedBox(height: 2),
                          const Text(
                            'Hết hàng',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              color: brand,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (selected)
              const Positioned(
                top: 6,
                right: 6,
                child: Icon(Icons.check_circle_rounded,
                    size: 16.5, color: brand),
              ),
          ],
        ),
      ),
    );
  }
}

class ProductTrustStrip extends StatelessWidget {
  const ProductTrustStrip({super.key});

  static const _items = [
    (Icons.verified_user_outlined, 'Cam kết\nhàng chính hãng'),
    (Icons.local_shipping_outlined, 'Giao hàng\nnhanh chóng'),
    (Icons.support_agent_outlined, 'Hỗ trợ\n24/7'),
    (Icons.published_with_changes_outlined, 'Đổi trả\nlinh hoạt'),
  ];

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
        decoration: BoxDecoration(
          color: const Color(0xfffef3f2),
          borderRadius: BorderRadius.circular(14),
        ),
        child: LayoutBuilder(builder: (context, constraints) {
          final twoByTwo =
              MediaQuery.textScalerOf(context).scale(14) > 18 ||
                  constraints.maxWidth < 300;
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
          Icon(icon, size: 22, color: brand),
          const SizedBox(height: 5),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 10.5,
              height: 1.25,
              fontWeight: FontWeight.w500,
              color: Color(0xff1f2937),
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
    this.expiryText = '',
  });

  final Product item;
  final bool expanded;
  final VoidCallback onToggleExpand;
  final String storageText;
  final String expiryText;

  @override
  Widget build(BuildContext context) {
    final hasAttributes = item.unit.isNotEmpty ||
        item.origin.isNotEmpty ||
        item.brand.isNotEmpty ||
        storageText.isNotEmpty ||
        expiryText.isNotEmpty;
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
          if (expiryText.isNotEmpty)
            DetailAttributeRow('Hạn sử dụng', expiryText),
          if (storageText.isNotEmpty)
            DetailAttributeRow('Bảo quản', storageText),
        ],
      ),
    );
  }
}

enum _ReviewFilter { all, withPhotos, freshDate }

class ProductReviewsCard extends StatefulWidget {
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
  State<ProductReviewsCard> createState() => _ProductReviewsCardState();
}

class _ProductReviewsCardState extends State<ProductReviewsCard> {
  _ReviewFilter _filter = _ReviewFilter.all;

  List<String> _extractImages(Json review) {
    final rawImages = review['images'] ?? review['image_urls'];
    if (rawImages is! List) return const <String>[];
    return rawImages
        .map((e) => productImageUrl(e, null))
        .where((u) => u.isNotEmpty)
        .take(4)
        .toList();
  }

  bool _isFreshDate(Json review) {
    if (review['fresh_date_verified'] == true ||
        review['freshDateVerified'] == true) {
      return true;
    }
    final comment = str(review['comment']).toLowerCase();
    return RegExp(
      r'date\s*mới|hạn\s*(sử\s*dụng|dùng)\s*(mới|xa|dài)|hsd\s*(mới|xa)',
    ).hasMatch(comment);
  }

  void _openPhotoViewer(BuildContext context, List<String> images, int initial) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black87,
      builder: (ctx) => Dialog.fullscreen(
        backgroundColor: Colors.black,
        child: Stack(
          children: [
            PageView.builder(
              controller: PageController(initialPage: initial),
              itemCount: images.length,
              itemBuilder: (_, idx) => InteractiveViewer(
                minScale: 1,
                maxScale: 4,
                child: Center(
                  child: ProductImage(src: images[idx], fit: BoxFit.contain),
                ),
              ),
            ),
            Positioned(
              top: 12,
              right: 12,
              child: SafeArea(
                child: IconButton(
                  tooltip: 'Đóng ảnh',
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.black54,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () => Navigator.pop(ctx),
                  icon: const Icon(Icons.close_rounded),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _filterChip(_ReviewFilter value, String label) {
    final active = _filter == value;
    return InkWell(
      onTap: () => setState(() => _filter = value),
      borderRadius: BorderRadius.circular(99),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: active ? const Color(0xfffef3f2) : const Color(0xfff4f5f7),
          borderRadius: BorderRadius.circular(99),
          border: Border.all(
            color: active ? brand : const Color(0xffe5e7eb),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            color: active ? brand : inkDark,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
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
        future: widget.future,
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
                  onPressed: widget.onRetry,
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

          final withPhotosCount =
              entries.where((r) => _extractImages(r).isNotEmpty).length;
          final freshDateCount = entries.where(_isFreshDate).length;
          final filtered = entries.where((r) {
            if (_filter == _ReviewFilter.withPhotos) {
              return _extractImages(r).isNotEmpty;
            }
            if (_filter == _ReviewFilter.freshDate) {
              return _isFreshDate(r);
            }
            return true;
          }).toList();

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  _filterChip(_ReviewFilter.all, 'Tất cả (${entries.length})'),
                  _filterChip(_ReviewFilter.withPhotos,
                      'Có hình ảnh ($withPhotosCount)'),
                  _filterChip(_ReviewFilter.freshDate,
                      'Hạn sử dụng mới ($freshDateCount)'),
                ],
              ),
              const SizedBox(height: 12),
              if (filtered.isEmpty)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                  decoration: BoxDecoration(
                    color: const Color(0xfff4f5f7),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xffe5e7eb)),
                  ),
                  child: const Text(
                    'Chưa có đánh giá phù hợp bộ lọc này.',
                    style: TextStyle(fontSize: 13, color: inkMuted),
                  ),
                )
              else
                for (var i = 0; i < filtered.length; i++) ...[
                  if (i > 0) const Divider(height: 20, color: sakuraBorder),
                  _reviewItem(context, filtered[i]),
                ],
            ],
          );
        },
      ),
    );
  }

  Widget _reviewItem(BuildContext context, Json review) {
    final rawName = str(review['displayName'] ?? review['display_name']).trim();
    final name = rawName.isEmpty ? 'Khách hàng' : rawName;
    final rating = integer(review['rating']);
    final comment = str(review['comment']).trim();
    final staffReply =
        str(review['staffReply'] ?? review['staff_reply']).trim();
    final variantLabel =
        str(review['variantLabel'] ?? review['variant_label']).trim();
    final freshDate = _isFreshDate(review);
    final reviewImages = _extractImages(review);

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
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: inkDark),
                  ),
                  const Text(
                    'Đã mua tại Konni Mart',
                    style: TextStyle(
                      fontSize: 11,
                      color: Color(0xff16794f),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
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
        if (freshDate || variantLabel.isNotEmpty) ...[
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              if (freshDate)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: const Color(0xffeef9f3),
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(color: const Color(0xffb8e6cd)),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.verified_outlined,
                          size: 12, color: Color(0xff16794f)),
                      SizedBox(width: 3),
                      Text(
                        'Date mới',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Color(0xff16794f),
                        ),
                      ),
                    ],
                  ),
                ),
              if (variantLabel.isNotEmpty)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: const Color(0xfff4f5f7),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text(
                    'Phân loại: $variantLabel',
                    style: const TextStyle(fontSize: 11, color: inkMuted),
                  ),
                ),
            ],
          ),
        ],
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
              for (var idx = 0; idx < reviewImages.length; idx++)
                InkWell(
                  onTap: () => _openPhotoViewer(context, reviewImages, idx),
                  borderRadius: BorderRadius.circular(8),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: SizedBox(
                      width: 64,
                      height: 64,
                      child: ProductImage(
                          src: reviewImages[idx], fit: BoxFit.cover),
                    ),
                  ),
                ),
            ],
          ),
        ],
        if (staffReply.isNotEmpty) ...[
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
            decoration: BoxDecoration(
              color: const Color(0xfff4f5f7),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xffe5e7eb)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Phản hồi từ Konni Mart',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: brand,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  staffReply,
                  style: const TextStyle(
                      fontSize: 13, height: 1.45, color: inkDark),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
