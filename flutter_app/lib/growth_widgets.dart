// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import 'api.dart';
import 'catalog.dart';
import 'purchase_ui.dart';
import 'shop.dart';

/// Formats a compact badge label for a voucher ticket stub (e.g. "FREESHIP", "-15%", "-30K").
String voucherStubLabel(Json offer) {
  final type = str(offer['type'] ?? offer['promo_type']).toLowerCase();
  final value = integer(
      offer['value'] ?? offer['discount_value'] ?? offer['amount'] ?? offer['discount']);
  if (type == 'freeship' || type == 'free_shipping') return 'FREESHIP';
  if (type == 'percent' || type == 'percentage') {
    return value > 0 ? '-$value%' : 'GIẢM %';
  }
  if (value >= 1000) {
    final k = (value / 1000).round();
    return '-${k}K';
  }
  final title = str(offer['title']).toUpperCase();
  if (title.contains('FREESHIP') || title.contains('MIỄN PHÍ')) {
    return 'FREESHIP';
  }
  return 'ƯU ĐÃI';
}

/// Ticket-stub voucher card with top/bottom circular notches and dashed perforation.
class VoucherTicketCard extends StatelessWidget {
  const VoucherTicketCard({
    super.key,
    required this.shop,
    required this.offer,
    this.compact = false,
    this.selected = false,
    this.actionLabel,
    this.onAction,
  });

  final Shop shop;
  final Json offer;
  final bool compact;
  final bool selected;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final code = str(offer['code']).trim().toUpperCase();
    final minimum =
        integer(offer['minimum'] ?? offer['min_subtotal_vnd'] ?? offer['minOrder']);
    final maximum = integer(offer['maximum'] ?? offer['max_discount_vnd']);
    final saved = shop.isVoucherSaved(code);
    final stubText = voucherStubLabel(offer);
    final isFreeship = stubText == 'FREESHIP';
    final stubBg = isFreeship ? const Color(0xff16794f) : brand;
    final title = str(offer['title']).trim().isNotEmpty
        ? str(offer['title']).trim()
        : (isFreeship ? 'Miễn phí giao hàng' : 'Mã $code');
    final condition = minimum > 0
        ? 'Đơn từ ${vnd(minimum)}${maximum > 0 && !compact ? ' · Tối đa ${vnd(maximum)}' : ''}'
        : 'Áp dụng cho mọi đơn hàng';

    final btnText = actionLabel ?? (saved ? 'Đã lưu' : 'Lưu mã');
    final btnDisabled = onAction == null && (shop.checkoutLocked || saved);

    return ClipPath(
      clipper: _TicketNotchClipper(stubWidth: compact ? 64 : 76),
      child: Container(
        decoration: BoxDecoration(
          color: selected ? const Color(0xfffff5f7) : Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? brand : const Color(0xffe8dfe2),
            width: selected ? 1.3 : 1,
          ),
        ),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                width: compact ? 64 : 76,
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
                color: stubBg,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      isFreeship
                          ? Icons.local_shipping_outlined
                          : Icons.confirmation_number_outlined,
                      color: Colors.white,
                      size: compact ? 16 : 18,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      stubText,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: compact ? 10 : 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ],
                ),
              ),
              CustomPaint(
                size: const Size(1, double.infinity),
                painter: _DashedVerticalDividerPainter(
                  color: const Color(0xffe2d8dc),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                      compact ? 10 : 12, 8, compact ? 8 : 10, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              title,
                              maxLines: compact ? 1 : 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: compact ? 12.5 : 13.5,
                                fontWeight: FontWeight.w700,
                                color: const Color(0xff231c1e),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              condition,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11,
                                color: Color(0xff776c70),
                              ),
                            ),
                            if (!compact && code.isNotEmpty) ...[
                              const SizedBox(height: 3),
                              Text(
                                'Mã: $code',
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: brand,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      SizedBox(
                        height: 30,
                        child: FilledButton(
                          onPressed: btnDisabled
                              ? null
                              : () async {
                                  if (onAction != null) {
                                    onAction!();
                                    return;
                                  }
                                  await shop.saveVoucher(code);
                                  if (!context.mounted) return;
                                  showAppToast(
                                    context,
                                    message:
                                        'Đã lưu mã $code — tự áp khi thanh toán',
                                    icon: Icons.confirmation_number_outlined,
                                  );
                                },
                          style: FilledButton.styleFrom(
                            backgroundColor:
                                saved && actionLabel == null
                                    ? const Color(0xfff4eff1)
                                    : brand,
                            foregroundColor:
                                saved && actionLabel == null
                                    ? const Color(0xff6b6064)
                                    : Colors.white,
                            disabledBackgroundColor: const Color(0xfff4eff1),
                            disabledForegroundColor: const Color(0xff6b6064),
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            minimumSize: const Size(64, 30),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(99),
                            ),
                            elevation: 0,
                          ),
                          child: Text(
                            btnText,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Horizontal 1-tap Voucher Wallet strip for Home & Product Detail.
class VoucherTicketStrip extends StatelessWidget {
  const VoucherTicketStrip({
    super.key,
    required this.shop,
    this.title = 'Kho Voucher 1 chạm',
    this.compact = false,
  });

  final Shop shop;
  final String title;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final promos = shop.catalog?.promotions ?? const <Json>[];
    if (promos.isEmpty) return const SizedBox.shrink();

    final sorted = [...promos]..sort((a, b) {
        final aSaved = shop.isVoucherSaved(str(a['code']));
        final bSaved = shop.isVoucherSaved(str(b['code']));
        if (aSaved != bSaved) return aSaved ? 1 : -1;
        return integer(a['minimum']).compareTo(integer(b['minimum']));
      });

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Icon(Icons.confirmation_number_outlined,
                size: 16, color: brand),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: compact ? 13.5 : 15,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xff231c1e),
                ),
              ),
            ),
            InkWell(
              onTap: () => showVoucherPickerSheet(context, shop),
              borderRadius: BorderRadius.circular(6),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Text(
                  promos.length > 1
                      ? 'Xem ${promos.length} mã ưu đãi'
                      : 'Chi tiết',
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
        const SizedBox(height: 8),
        if (sorted.length == 1)
          VoucherTicketCard(shop: shop, offer: sorted.first, compact: compact)
        else
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (var i = 0; i < sorted.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  SizedBox(
                    width: compact ? 268 : 284,
                    child: VoucherTicketCard(
                      shop: shop,
                      offer: sorted[i],
                      compact: true,
                    ),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

Future<void> showVoucherPickerSheet(
  BuildContext context,
  Shop shop, {
  int? subtotal,
  String? activeCode,
  ValueChanged<String>? onSelectCode,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: Colors.white,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
        child: ListenableBuilder(
          listenable: shop,
          builder: (ctx, _) {
            final promos = shop.catalog?.promotions ?? const <Json>[];
            final effectiveSubtotal = subtotal ?? shop.subtotal;
            final best = effectiveSubtotal > 0
                ? shop.bestVoucherFor(effectiveSubtotal)
                : null;
            final bestCode = str(best?['code']).trim().toUpperCase();

            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Ưu đãi của cửa hàng',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: Color(0xff231c1e),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Đóng',
                      onPressed: () => Navigator.pop(ctx),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                if (bestCode.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 7),
                      decoration: BoxDecoration(
                        color: const Color(0xffeef9f3),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xffb8e6cd)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.auto_awesome_rounded,
                              size: 15, color: Color(0xff16794f)),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Gợi ý lợi nhất cho đơn này: $bestCode',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: Color(0xff16794f),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      children: [
                        for (var i = 0; i < promos.length; i++) ...[
                          if (i > 0) const SizedBox(height: 10),
                          Builder(builder: (_) {
                            final offer = promos[i];
                            final code =
                                str(offer['code']).trim().toUpperCase();
                            final isSelected = activeCode != null &&
                                activeCode.trim().toUpperCase() == code;
                            return VoucherTicketCard(
                              shop: shop,
                              offer: offer,
                              selected: isSelected || code == bestCode,
                              actionLabel: onSelectCode != null
                                  ? (isSelected ? 'Đang dùng' : 'Dùng mã')
                                  : null,
                              onAction: onSelectCode != null
                                  ? () {
                                      Navigator.pop(ctx);
                                      onSelectCode(code);
                                    }
                                  : null,
                            );
                          }),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  'Mã đã lưu sẽ được tự động chọn mức giảm lợi nhất khi thanh toán.',
                  style: TextStyle(color: Color(0xff776c70), fontSize: 12),
                ),
              ],
            );
          },
        ),
      ),
    ),
  );
}

/// Contextual cross-sell engine using real catalog products.
/// Example pairings:
/// - Sữa Meiji / Morinaga / Glico -> Bình sữa Pigeon, Nước rửa bình, Ăn dặm, Khăn ướt
/// - Bỉm Merries / Moony -> Khăn ướt, Sữa tắm gội Pigeon, Kem hăm, Nước giặt
/// - Mỹ phẩm / Chăm sóc da -> Tẩy trang, Sữa rửa mặt, Kem chống nắng, Gia dụng Nhật
List<Product> smartCrossSellProducts(
  Shop shop,
  Iterable<Product> anchors, {
  Set<String> excludeIds = const {},
  int limit = 6,
}) {
  final anchorList = anchors.toList();
  if (anchorList.isEmpty || shop.products.isEmpty) return const [];

  final excluded = <String>{
    ...excludeIds,
    for (final a in anchorList) a.id,
  };
  final anchorGroups = <String>{
    for (final a in anchorList)
      if (a.groupId.isNotEmpty) a.groupId,
  };

  final combinedText = anchorList
      .map((a) => '${a.name} ${a.brand} ${a.tags.join(' ')} ${a.categoryId}')
      .join(' ')
      .toLowerCase();

  // 1. Prioritize Admin-configured cross-sell rules from /api/v1/catalog
  final prioritized = <Product>[];
  final addedIds = <String>{...excluded};
  final adminRules = shop.catalog?.crossSellRules ?? const <Json>[];
  for (final rule in adminRules) {
    final anchorProdId = str(rule['anchorProductId'] ?? rule['anchor_product_id']);
    final rawKeywords = rule['anchorKeywords'] ?? rule['anchor_keywords'];
    final keywords = rawKeywords is List
        ? rawKeywords.map((e) => str(e).trim().toLowerCase()).where((e) => e.isNotEmpty).toList()
        : const <String>[];
    final matchesAnchor =
        (anchorProdId.isNotEmpty && anchorList.any((a) => a.id == anchorProdId)) ||
        (keywords.isNotEmpty && keywords.any((kw) => combinedText.contains(kw)));
    if (!matchesAnchor) continue;
    final rawSuggested = rule['suggestedProductIds'] ?? rule['suggested_product_ids'];
    if (rawSuggested is List) {
      for (final rawId in rawSuggested) {
        final pid = str(rawId);
        if (pid.isEmpty || addedIds.contains(pid)) continue;
        final prod = shop.product(pid);
        if (prod != null && prod.stock > 0 && prod.purchasable) {
          prioritized.add(prod);
          addedIds.add(pid);
          if (prioritized.length >= limit) return prioritized;
        }
      }
    }
  }

  final targetKeywords = <String>[];
  if (combinedText.contains('sữa') ||
      combinedText.contains('meiji') ||
      combinedText.contains('morinaga') ||
      combinedText.contains('glico') ||
      combinedText.contains('ezcube')) {
    targetKeywords.addAll([
      'bình',
      'pigeon',
      'rửa bình',
      'núm',
      'ăn dặm',
      'wakodo',
      'khăn',
      'bỉm',
    ]);
  }
  if (combinedText.contains('bỉm') ||
      combinedText.contains('tã') ||
      combinedText.contains('merries') ||
      combinedText.contains('moony') ||
      combinedText.contains('goon')) {
    targetKeywords.addAll([
      'khăn',
      'tắm',
      'gội',
      'pigeon',
      'hăm',
      'giặt',
      'sữa',
      'ăn dặm',
    ]);
  }
  if (combinedText.contains('tắm') ||
      combinedText.contains('gội') ||
      combinedText.contains('mỹ phẩm') ||
      combinedText.contains('dưỡng') ||
      combinedText.contains('kem')) {
    targetKeywords.addAll([
      'khăn',
      'bỉm',
      'giặt',
      'kao',
      'rửa',
      'chăm sóc',
      'sữa',
    ]);
  }
  if (targetKeywords.isEmpty) {
    targetKeywords.addAll([
      'khăn',
      'pigeon',
      'wakodo',
      'ăn dặm',
      'kao',
      'bình',
      'tắm',
    ]);
  }

  final candidates = shop.products
      .where((p) =>
          p.stock > 0 &&
          p.purchasable &&
          !addedIds.contains(p.id) &&
          (p.groupId.isEmpty || !anchorGroups.contains(p.groupId)))
      .toList();

  int scoreOf(Product p) {
    final text =
        '${p.name} ${p.brand} ${p.tags.join(' ')} ${p.categoryId}'.toLowerCase();
    var score = 0;
    for (var i = 0; i < targetKeywords.length; i++) {
      if (text.contains(targetKeywords[i])) {
        score += (targetKeywords.length - i) * 10;
      }
    }
    // Prefer complementary categories over exact same category
    final sameCat = anchorList.any(
        (a) => a.categoryId.isNotEmpty && a.categoryId == p.categoryId);
    if (!sameCat) score += 8;
    if (p.originalPrice > p.price) score += 6;
    if (p.ratingCount > 0) score += 3;
    return score;
  }

  candidates.sort((a, b) => scoreOf(b).compareTo(scoreOf(a)));
  return [...prioritized, ...candidates].take(limit).toList();
}

/// Japanese Minimalist horizontal cross-sell strip ("Mua kèm deal sốc / Thường mua cùng nhau").
class SmartCrossSellSection extends StatelessWidget {
  const SmartCrossSellSection({
    super.key,
    required this.shop,
    required this.products,
    this.title = 'Thường mua cùng nhau',
    this.subtitle = 'Gợi ý ghép đơn tiện lợi, tiết kiệm phí giao',
  });

  final Shop shop;
  final List<Product> products;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    if (products.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Icon(Icons.auto_awesome_outlined, size: 17, color: brand),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: Color(0xff231c1e),
                    ),
                  ),
                  if (subtitle.isNotEmpty)
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: Color(0xff776c70),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < products.length; i++) ...[
                if (i > 0) const SizedBox(width: 10),
                _CrossSellCard(shop: shop, product: products[i]),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _CrossSellCard extends StatelessWidget {
  const _CrossSellCard({required this.shop, required this.product});
  final Shop shop;
  final Product product;

  @override
  Widget build(BuildContext context) {
    final inCart = shop.cart[product.id] ?? 0;
    final hasDiscount = product.originalPrice > product.price;
    final discountPct = hasDiscount
        ? ((1 - product.price / product.originalPrice) * 100).floor()
        : 0;

    return SizedBox(
      width: 148,
      child: Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: Color(0xffece7e9)),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              onTap: () => pushProduct(context, shop, product),
              child: Stack(
                children: [
                  Container(
                    height: 92,
                    width: double.infinity,
                    color: const Color(0xfffaf8f9),
                    padding: const EdgeInsets.all(6),
                    child: ProductImage(src: product.image, fit: BoxFit.contain),
                  ),
                  if (discountPct > 0)
                    Positioned(
                      top: 6,
                      left: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 5, vertical: 1.5),
                        decoration: BoxDecoration(
                          color: brand,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          '-$discountPct%',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 7, 8, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  InkWell(
                    onTap: () => pushProduct(context, shop, product),
                    child: SizedBox(
                      height: 32,
                      child: Text(
                        product.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          height: 1.25,
                          fontWeight: FontWeight.w600,
                          color: Color(0xff231c1e),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    vnd(product.price),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: brand,
                    ),
                  ),
                  const SizedBox(height: 6),
                  SizedBox(
                    width: double.infinity,
                    height: 30,
                    child: OutlinedButton(
                      onPressed: shop.checkoutLocked || inCart >= product.stock
                          ? null
                          : () async {
                              final result = await shop.addToCart(
                                product.id,
                                1,
                                expectedBranch: shop.catalog?.branchId ?? '',
                                expectedPrice: product.price,
                                expectedUnit: product.displayUnit,
                              );
                              if (!context.mounted || result.quantity <= 0) {
                                return;
                              }
                              showAddedToCartToast(
                                context,
                                productName: product.name,
                                addedQuantity: result.quantity,
                                totalInCart: shop.count,
                              );
                            },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: brand,
                        side: const BorderSide(color: Color(0xffe8cdd3)),
                        padding: EdgeInsets.zero,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      child: Text(
                        inCart > 0 ? 'Đã thêm ($inCart)' : '+ Mua kèm',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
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
  }
}

class _TicketNotchClipper extends CustomClipper<Path> {
  const _TicketNotchClipper({required this.stubWidth});
  final double stubWidth;

  @override
  Path getClip(Size size) {
    const r = 6.0;
    final x = stubWidth.clamp(r * 2, size.width - r * 2);
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(
          Offset.zero & size, const Radius.circular(10)));
    final topNotch = Path()
      ..addOval(Rect.fromCircle(center: Offset(x, 0), radius: r));
    final bottomNotch = Path()
      ..addOval(Rect.fromCircle(center: Offset(x, size.height), radius: r));
    return Path.combine(
      PathOperation.difference,
      Path.combine(PathOperation.difference, path, topNotch),
      bottomNotch,
    );
  }

  @override
  bool shouldReclip(covariant _TicketNotchClipper oldClipper) =>
      oldClipper.stubWidth != stubWidth;
}

class _DashedVerticalDividerPainter extends CustomPainter {
  const _DashedVerticalDividerPainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    const dash = 4.0;
    const gap = 3.0;
    var y = 8.0;
    while (y < size.height - 8) {
      canvas.drawLine(Offset(0, y), Offset(0, y + dash), paint);
      y += dash + gap;
    }
  }

  @override
  bool shouldRepaint(covariant _DashedVerticalDividerPainter oldDelegate) =>
      oldDelegate.color != color;
}
