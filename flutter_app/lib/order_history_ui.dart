// ignore_for_file: deprecated_member_use
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'api.dart';
import 'catalog.dart' show ProductImage;
import 'motion_ui.dart' show KonniShimmer, KonniSkeletonBox;
import 'purchase_ui.dart';
import 'shop.dart';

enum OrderGroup {
  all('Tất cả'),
  pending('Chờ xác nhận'),
  processing('Đang xử lý'),
  shipping('Đang giao'),
  delivered('Đã giao'),
  cancelled('Đã hủy');

  const OrderGroup(this.label);
  final String label;
  bool matches(Json order) => this == all || orderGroup(order) == this;
}

IconData orderGroupIcon(OrderGroup group) => switch (group) {
      OrderGroup.all => Icons.home_outlined,
      OrderGroup.pending => Icons.verified_outlined,
      OrderGroup.processing => Icons.inventory_2_outlined,
      OrderGroup.shipping => Icons.local_shipping_outlined,
      OrderGroup.delivered => Icons.check_circle_outline_rounded,
      OrderGroup.cancelled => Icons.cancel_outlined,
    };

OrderGroup? orderGroup(Json order) {
  final s = object(order['statuses']);
  final state = str(s['order'] ?? order['status']), f = str(s['fulfillment']);
  if (state == 'cancelled') return OrderGroup.cancelled;
  if (state == 'cancel_requested') return OrderGroup.processing;
  if (state == 'completed' || state == 'delivered' || f == 'delivered')
    return OrderGroup.delivered;
  if (['out_for_delivery', 'shipping', 'delivery_failed', 'returned_to_branch']
          .contains(f) ||
      ['shipping', 'out_for_delivery'].contains(state))
    return OrderGroup.shipping;
  if (state == 'pending') return OrderGroup.pending;
  if (state == 'confirmed') return OrderGroup.processing;
  return null;
}

bool orderCanCancel(Json order) {
  final explicit = object(order['capabilities'])['canCancel'];
  final states = object(order['statuses']);
  final state = str(states['order'] ?? order['status']),
      f = str(states['fulfillment']);
  return explicit != false &&
      ['pending', 'confirmed'].contains(state) &&
      ['', 'unassigned', 'picking', 'awaiting_customer', 'packed'].contains(f);
}

String orderBadgeLabel(Json order) {
  final s = object(order['statuses']);
  final state = str(s['order'] ?? order['status']), f = str(s['fulfillment']);
  if (state == 'cancelled' || state == 'cancel_requested')
    return statusLabel(state);
  if (state == 'completed' || f == 'delivered') return 'Đã giao';
  if (state == 'confirmed' &&
      !['', 'unassigned', 'picking', 'packed'].contains(f))
    return statusLabel(f);
  return state == 'pending'
      ? 'Chờ xác nhận'
      : state == 'confirmed'
          ? 'Đang xử lý'
          : orderGroup(order)?.label ?? 'Đang cập nhật trạng thái';
}

int orderCardTotal(Json order) {
  final amounts = object(order['amounts']),
      agreed = object(amounts['agreed']),
      fulfilled = object(amounts['fulfilled']);
  final states = object(order['statuses']);
  final actual = states['order'] == 'completed' ||
      ['packed', 'out_for_delivery', 'shipping', 'delivered']
          .contains(states['fulfillment']);
  return integer((actual ? fulfilled['payableVnd'] : null) ??
      agreed['payableVnd'] ??
      order['total'] ??
      fulfilled['payableVnd']);
}

String orderEventDate(Object? raw) {
  final d = DateTime.tryParse(str(raw))?.toUtc().add(const Duration(hours: 7));
  if (d == null) return '';
  return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}, ${d.toIso8601String().substring(11, 16)}';
}

class OrderStatusBadge extends StatelessWidget {
  const OrderStatusBadge({super.key, required this.order});
  final Json order;
  @override
  Widget build(BuildContext context) {
    final colors = switch (orderGroup(order)) {
      OrderGroup.pending => (const Color(0xfffff3da), const Color(0xff996717)),
      OrderGroup.processing => (
          const Color(0xffedf3ff),
          const Color(0xff486caa)
        ),
      OrderGroup.shipping => (const Color(0xffffefdf), const Color(0xffab6829)),
      OrderGroup.delivered => (
          const Color(0xffeaf7ef),
          const Color(0xff26804b)
        ),
      _ => (const Color(0xfff3f4f6), const Color(0xff6b7280)),
    };
    return Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
            color: colors.$1, borderRadius: BorderRadius.circular(20)),
        child: Text(orderBadgeLabel(order),
            style: TextStyle(
                fontSize: 11.5,
                height: 1.2,
                fontWeight: FontWeight.w600,
                color: colors.$2)));
  }
}

class OrderHistoryCard extends StatefulWidget {
  const OrderHistoryCard(
      {super.key,
      required this.order,
      required this.shop,
      required this.onDetail,
      this.onCancel,
      this.onRebuy,
      this.onReview,
      this.onTrack,
      this.busy = false});
  final Json order;
  final Shop shop;
  final VoidCallback onDetail;
  final VoidCallback? onCancel, onRebuy, onReview, onTrack;
  final bool busy;
  @override
  State<OrderHistoryCard> createState() => _OrderHistoryCardState();
}

class _OrderHistoryCardState extends State<OrderHistoryCard> {
  Json get order => widget.order;
  Shop get shop => widget.shop;
  bool get busy => widget.busy;
  VoidCallback get onDetail => widget.onDetail;
  VoidCallback? get onCancel => widget.onCancel;
  VoidCallback? get onRebuy => widget.onRebuy;
  VoidCallback? get onReview => widget.onReview;
  VoidCallback? get onTrack => widget.onTrack;
  bool expanded = false;
  @override
  Widget build(BuildContext context) {
    final id = orderId(order), lines = rows(order['lines'] ?? order['items']);
    final first = lines.firstOrNull;
    final large = MediaQuery.textScalerOf(context).scale(14) > 20;
    return Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xfffef3f2)),
            boxShadow: const [
              BoxShadow(
                  color: Color(0x08d92d20),
                  blurRadius: 18,
                  offset: Offset(0, 5))
            ]),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (large) ...[
            Text('Đơn hàng #' + id,
                style: const TextStyle(
                    fontSize: 13, fontWeight: FontWeight.w700, color: inkDark)),
            const SizedBox(height: 6),
            Align(
                alignment: Alignment.centerLeft,
                child: OrderStatusBadge(order: order))
          ] else
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                  child: Text('Đơn hàng #' + id,
                      style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: inkDark))),
              const SizedBox(width: 8),
              Flexible(child: OrderStatusBadge(order: order))
            ]),
          if (orderEventDate(order['createdAt'] ?? order['created_at'])
              .isNotEmpty)
            Padding(
                padding: const EdgeInsets.only(top: 5),
                child: Text(
                    'Đặt ngày ' +
                        orderEventDate(
                            order['createdAt'] ?? order['created_at']),
                    style: const TextStyle(fontSize: 11.5, color: inkMuted))),
          const Divider(color: sakuraBorder, height: 23),
          if (first != null) _product(first, large: large),
          if (lines.length > 1) ...[
            Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                    onPressed: () => setState(() => expanded = !expanded),
                    style: TextButton.styleFrom(
                        backgroundColor: const Color(0xfffef3f2),
                        foregroundColor: brand,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 5),
                        minimumSize: const Size(0, 28)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Text(
                          expanded
                              ? 'Thu gọn'
                              : '+ ${lines.length - 1} sản phẩm khác',
                          style: const TextStyle(
                              fontSize: 12, fontWeight: FontWeight.w600)),
                      const SizedBox(width: 5),
                      Icon(
                          expanded
                              ? Icons.keyboard_arrow_up
                              : Icons.keyboard_arrow_down,
                          size: 18)
                    ]))),
            if (expanded)
              for (final line in lines.skip(1))
                Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: _product(line, large: large)),
          ],
          const Divider(color: sakuraBorder, height: 23),
          Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 10,
              runSpacing: 5,
              children: [
                Text(
                    orderGroup(order) == OrderGroup.cancelled
                        ? 'Tổng lúc đặt'
                        : 'Tổng thanh toán',
                    style: const TextStyle(fontSize: 12.5, color: inkMuted)),
                Text(vnd(orderCardTotal(order)),
                    style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: brand))
              ]),
          const SizedBox(height: 12),
          Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 8,
              children: [
                if (onCancel != null)
                  _button('Hủy đơn', onCancel!, primary: false),
                _button('Chi tiết', onDetail,
                    primary:
                        onRebuy == null && onTrack == null && onReview == null),
                if (onReview != null)
                  _button('Đánh giá', onReview!, primary: false),
                if (onRebuy != null)
                  _button('Mua lại', onRebuy!, primary: true),
                if (onTrack != null)
                  _button('Theo dõi đơn', onTrack!, primary: true),
              ]),
          if (busy)
            const Padding(
                padding: EdgeInsets.only(top: 8),
                child: LinearProgressIndicator(minHeight: 2)),
        ]));
  }

  Widget _product(Json line, {required bool large}) {
    final qty =
        line['quantity'] ?? object(line['agreed'])['qty'] ?? line['qty'];
    final unit = str(line['unit']);
    final price = object(line['agreed'])['unitPriceVnd'] ?? line['price'];
    final priceText = price is num
        ? Text(vnd(integer(price)),
            style: const TextStyle(
                fontSize: 14, fontWeight: FontWeight.w800, color: brand))
        : null;
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Container(
              width: 72,
              height: 62,
              color: const Color(0xfffef3f2),
              child: ProductImage(
                  src: str(
                      line['image'] ?? line['imageUrl'] ?? line['image_url']),
                  fit: BoxFit.contain))),
      const SizedBox(width: 12),
      Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(str(line['name'] ?? line['productName']),
            maxLines: large ? null : 2,
            overflow: large ? null : TextOverflow.ellipsis,
            style: const TextStyle(
                fontSize: 13.5,
                height: 1.25,
                fontWeight: FontWeight.w700,
                color: inkDark)),
        if (unit.isNotEmpty)
          Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(unit,
                  style: const TextStyle(fontSize: 12, color: inkMuted))),
        const SizedBox(height: 6),
        if (large) ...[
          Text('Số lượng: ' + (qty == null ? '—' : str(qty)),
              style: const TextStyle(fontSize: 12, color: inkMuted)),
          if (priceText != null)
            Align(alignment: Alignment.centerRight, child: priceText)
        ] else
          Row(children: [
            Expanded(
                child: Text('Số lượng: ' + (qty == null ? '—' : str(qty)),
                    style: const TextStyle(fontSize: 12, color: inkMuted))),
            if (priceText != null) priceText
          ]),
      ])),
    ]);
  }

  Widget _button(String label, VoidCallback action, {required bool primary}) {
    final style = ButtonStyle(
        padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 15, vertical: 9)),
        minimumSize: WidgetStatePropertyAll(
            Size(orderGroup(order) == OrderGroup.delivered ? 92 : 132, 36)),
        shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
        textStyle: const WidgetStatePropertyAll(
            TextStyle(fontSize: 12, fontWeight: FontWeight.w600)));
    return primary
        ? FilledButton(
            onPressed: busy ? null : action,
            style: style.copyWith(
                backgroundColor: const WidgetStatePropertyAll(brand),
                foregroundColor: const WidgetStatePropertyAll(Colors.white)),
            child: Text(label))
        : OutlinedButton(
            onPressed: busy ? null : action,
            style: style.copyWith(
                foregroundColor: const WidgetStatePropertyAll(brand),
                side: const WidgetStatePropertyAll(
                    BorderSide(color: sakuraBorder))),
            child: Text(label));
  }
}

class OrderHistorySkeleton extends StatelessWidget {
  const OrderHistorySkeleton({super.key});
  @override
  Widget build(BuildContext context) {
    final card = Semantics(
      label: 'Đang tải đơn hàng',
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _bar(120, 14),
            const SizedBox(height: 16),
            Row(
              children: [
                _bar(76, 76, radius: 12),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _bar(160, 12),
                      const SizedBox(height: 9),
                      _bar(100, 12),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _bar(160, 18),
          ],
        ),
      ),
    );
    if (KonniShimmer.hasScope(context)) {
      return card;
    }
    return KonniShimmer(
      baseColor: const Color(0xfffde8e7),
      child: card,
    );
  }

  Widget _bar(double width, double height, {double radius = 7}) =>
      KonniSkeletonBox(
        width: width,
        height: height,
        color: const Color(0xfffde8e7),
        borderRadius: BorderRadius.circular(radius),
      );
}

class OrderHistoryEmpty extends StatelessWidget {
  const OrderHistoryEmpty(
      {super.key,
      required this.isFiltered,
      required this.isSearch,
      required this.onAction});
  final bool isFiltered, isSearch;
  final VoidCallback onAction;
  @override
  Widget build(BuildContext context) {
    final ctaLabel =
        isFiltered || isSearch ? 'Xóa bộ lọc' : 'Khám phá sản phẩm';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 24),
      child: Column(
        children: [
          const SizedBox(
            width: 196,
            height: 150,
            child: CustomPaint(painter: _ParcelPainter()),
          ),
          const SizedBox(height: 14),
          Text(
            isSearch
                ? 'Không tìm thấy mã đơn hàng'
                : isFiltered
                    ? 'Chưa có đơn ở trạng thái này'
                    : 'Bạn chưa có đơn hàng nào',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w800,
              color: Color(0xff111827),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            isSearch
                ? 'Kiểm tra lại mã đơn hoặc xóa bộ lọc để xem các đơn khác.'
                : isFiltered
                    ? 'Bạn có thể chuyển sang Tất cả để xem các đơn đã đặt.'
                    : 'Khám phá những sản phẩm Nhật Bản dành cho mẹ, bé và gia đình',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 13,
              height: 1.5,
              color: Color(0xff6b7280),
            ),
          ),
          const SizedBox(height: 20),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [KonniColors.brand, KonniColors.brandPressed],
              ),
              borderRadius: BorderRadius.circular(999),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x2ed92d20),
                  blurRadius: 14,
                  offset: Offset(0, 6),
                ),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: onAction,
                borderRadius: BorderRadius.circular(999),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 24, vertical: 13),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isFiltered || isSearch
                            ? Icons.filter_alt_off_outlined
                            : Icons.shopping_cart_outlined,
                        color: Colors.white,
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        ctaLabel,
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Icon(
                        Icons.arrow_forward_rounded,
                        color: Colors.white,
                        size: 18,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ParcelPainter extends CustomPainter {
  const _ParcelPainter();

  void _drawSakura(Canvas canvas, Offset center, double radius, double angle) {
    final petalPaint = Paint()..color = const Color(0xffe5e7eb);
    final centerPaint = Paint()..color = const Color(0xff4b5563);
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(angle);
    for (var i = 0; i < 5; i++) {
      canvas.save();
      canvas.rotate(i * 1.2566);
      final petal = Path()
        ..moveTo(0, 0)
        ..cubicTo(
          -radius * 0.45,
          -radius * 0.55,
          -radius * 0.3,
          -radius,
          0,
          -radius * 0.92,
        )
        ..cubicTo(
          radius * 0.3,
          -radius,
          radius * 0.45,
          -radius * 0.55,
          0,
          0,
        );
      canvas.drawPath(petal, petalPaint);
      canvas.restore();
    }
    canvas.drawCircle(Offset.zero, radius * 0.22, centerPaint);
    canvas.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width * 0.5;
    // Soft blush floor shadow
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx, 128), width: 132, height: 22),
      Paint()..color = const Color(0xfffee4e2),
    );

    // Subtle sparkle rays & sakura blossoms around the gift parcel
    _drawSakura(canvas, Offset(cx - 56, 62), 11, 0.2);
    _drawSakura(canvas, Offset(cx - 64, 98), 7, 0.8);
    _drawSakura(canvas, Offset(cx + 58, 74), 10, -0.4);
    _drawSakura(canvas, Offset(cx + 66, 102), 6.5, 0.5);

    final rayPaint = Paint()
      ..color = const Color(0xffe5e7eb)
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(cx - 18, 22), Offset(cx - 24, 12), rayPaint);
    canvas.drawLine(Offset(cx, 18), Offset(cx, 6), rayPaint);
    canvas.drawLine(Offset(cx + 18, 22), Offset(cx + 24, 12), rayPaint);

    // Open parcel interior
    final interior = Path()
      ..moveTo(cx - 42, 60)
      ..lineTo(cx, 46)
      ..lineTo(cx + 42, 60)
      ..lineTo(cx, 74)
      ..close();
    canvas.drawPath(interior, Paint()..color = const Color(0xff6b7280));

    // Back flaps
    final leftBackFlap = Path()
      ..moveTo(cx - 42, 60)
      ..lineTo(cx - 28, 38)
      ..lineTo(cx + 6, 48)
      ..lineTo(cx, 60)
      ..close();
    canvas.drawPath(leftBackFlap, Paint()..color = const Color(0xfffee4e2));

    final rightBackFlap = Path()
      ..moveTo(cx + 42, 60)
      ..lineTo(cx + 28, 38)
      ..lineTo(cx - 6, 48)
      ..lineTo(cx, 60)
      ..close();
    canvas.drawPath(rightBackFlap, Paint()..color = const Color(0xffe5e7eb));

    // Left front face
    final leftFace = Path()
      ..moveTo(cx - 42, 60)
      ..lineTo(cx, 74)
      ..lineTo(cx, 122)
      ..lineTo(cx - 42, 106)
      ..close();
    canvas.drawPath(leftFace, Paint()..color = const Color(0xfffef3f2));

    // Right front face
    final rightFace = Path()
      ..moveTo(cx, 74)
      ..lineTo(cx + 42, 60)
      ..lineTo(cx + 42, 106)
      ..lineTo(cx, 122)
      ..close();
    canvas.drawPath(rightFace, Paint()..color = const Color(0xffe5e7eb));

    // Front open flaps
    final frontLeftFlap = Path()
      ..moveTo(cx - 42, 60)
      ..lineTo(cx, 74)
      ..lineTo(cx - 8, 88)
      ..lineTo(cx - 50, 72)
      ..close();
    canvas.drawPath(frontLeftFlap, Paint()..color = const Color(0xfffef3f2));

    final frontRightFlap = Path()
      ..moveTo(cx, 74)
      ..lineTo(cx + 42, 60)
      ..lineTo(cx + 50, 72)
      ..lineTo(cx + 8, 88)
      ..close();
    canvas.drawPath(frontRightFlap, Paint()..color = const Color(0xfffef3f2));

    // Subtle crisp border
    final outline = Paint()
      ..color = const Color(0xff9ca3af)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1;
    canvas.drawPath(leftFace, outline);
    canvas.drawPath(rightFace, outline);
    canvas.drawPath(frontLeftFlap, outline);
    canvas.drawPath(frontRightFlap, outline);

    // KONNI MART label on front box face
    final tp = TextPainter(
      text: const TextSpan(
        text: 'KONNI MART',
        style: TextStyle(
          fontSize: 8.5,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.5,
          color: KonniColors.brand,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    canvas.save();
    canvas.translate(cx - tp.width * 0.5, 96);
    tp.paint(canvas, Offset.zero);
    canvas.restore();

    // Floating coral-red speech bubble with cart icon at top-right
    final bubbleCenter = Offset(cx + 40, 26);
    final bubbleTail = Path()
      ..moveTo(bubbleCenter.dx - 6, bubbleCenter.dy + 11)
      ..lineTo(bubbleCenter.dx - 11, bubbleCenter.dy + 19)
      ..lineTo(bubbleCenter.dx + 2, bubbleCenter.dy + 14)
      ..close();
    final bubblePaint = Paint()..color = KonniColors.brand;
    canvas.drawPath(bubbleTail, bubblePaint);
    canvas.drawCircle(bubbleCenter, 16, bubblePaint);

    // Crisp mini cart glyph inside floating badge
    final cartStroke = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final cart = Path()
      ..moveTo(bubbleCenter.dx - 8, bubbleCenter.dy - 5)
      ..lineTo(bubbleCenter.dx - 5, bubbleCenter.dy - 5)
      ..lineTo(bubbleCenter.dx - 3, bubbleCenter.dy + 3)
      ..lineTo(bubbleCenter.dx + 6, bubbleCenter.dy + 3)
      ..lineTo(bubbleCenter.dx + 8, bubbleCenter.dy - 2)
      ..lineTo(bubbleCenter.dx - 4.5, bubbleCenter.dy - 2);
    canvas.drawPath(cart, cartStroke);
    canvas.drawCircle(
      Offset(bubbleCenter.dx - 2, bubbleCenter.dy + 6.5),
      1.3,
      Paint()..color = Colors.white,
    );
    canvas.drawCircle(
      Offset(bubbleCenter.dx + 5, bubbleCenter.dy + 6.5),
      1.3,
      Paint()..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(covariant _ParcelPainter old) => false;
}

String _resolvedSupportPhone(Shop shop) {
  final config = object(shop.catalog?.cms['storeInfo']);
  final raw = str(config['phone']).trim().isNotEmpty
      ? str(config['phone']).trim()
      : (shop.catalog?.supportPhone ?? '').trim();
  return raw.isNotEmpty ? raw : '0906500104';
}

Future<void> _copySupportPhone(BuildContext context, String phone) async {
  await Clipboard.setData(ClipboardData(text: phone));
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Đã sao chép số điện thoại')),
    );
  }
}

Future<void> showOrderSupport(BuildContext context, Shop shop) async {
  final phone = _resolvedSupportPhone(shop);
  final config = object(shop.catalog?.cms['storeInfo']);
  final address = str(config['address']).trim().isNotEmpty
      ? str(config['address']).trim()
      : 'Hệ thống cửa hàng Konni Mart';
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (c) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xffe5e7eb),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: const BoxDecoration(
                    color: Color(0xfffef3f2),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.headset_mic_outlined,
                    color: KonniColors.brand,
                    size: 21,
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'Liên hệ KONNI MART',
                    style: TextStyle(
                      fontSize: 17.5,
                      fontWeight: FontWeight.w800,
                      color: Color(0xff111827),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Đóng',
                  onPressed: () => Navigator.pop(c),
                  icon: const Icon(Icons.close_rounded, color: inkMuted),
                ),
              ],
            ),
            const SizedBox(height: 10),
            const Text(
              'Mở chi tiết đơn hàng và chọn Cần hỗ trợ để gửi yêu cầu gắn với đơn của bạn.',
              style: TextStyle(fontSize: 13, height: 1.45, color: Color(0xff6b7280)),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xffffffff),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: sakuraBorder),
              ),
              child: Row(
                children: [
                  const Icon(Icons.storefront_outlined,
                      size: 18, color: KonniColors.brand,),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      address,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: inkDark,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: () => _copySupportPhone(c, phone),
                    borderRadius: BorderRadius.circular(999),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        color: const Color(0xfffef3f2),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.phone_outlined,
                              size: 18, color: KonniColors.brand,),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              phone,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                color: KonniColors.brandPressed,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: InkWell(
                    onTap: () {
                      _copySupportPhone(c, phone);
                    },
                    borderRadius: BorderRadius.circular(999),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [KonniColors.brand, KonniColors.brandPressed],
                        ),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.copy_outlined,
                              size: 17, color: Colors.white),
                          SizedBox(width: 6),
                          Text(
                            'Sao chép Zalo',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

typedef OrderTrackingTone = ({
  Color accent,
  Color softBg,
  Color text,
  String badgeLabel,
  bool isError,
  bool isDone,
});

OrderTrackingTone orderTrackingTone(Json order) {
  final states = object(order['statuses']);
  final status = str(states['order'] ?? order['status']);
  final fulfillment = str(states['fulfillment']);
  final pickup = order['fulfillmentMethod'] == 'counter_pickup';

  if (status == 'cancelled') {
    return (
      accent: KonniColors.danger,
      softBg: KonniColors.dangerSoft,
      text: KonniColors.danger,
      badgeLabel: 'Đã hủy',
      isError: true,
      isDone: false,
    );
  }
  if (fulfillment == 'delivery_failed') {
    return (
      accent: KonniColors.danger,
      softBg: KonniColors.dangerSoft,
      text: KonniColors.danger,
      badgeLabel: 'Giao chưa thành công',
      isError: true,
      isDone: false,
    );
  }
  if (fulfillment == 'returned_to_branch') {
    return (
      accent: KonniColors.danger,
      softBg: KonniColors.dangerSoft,
      text: KonniColors.danger,
      badgeLabel: 'Đang hoàn về cửa hàng',
      isError: true,
      isDone: false,
    );
  }
  if (status == 'completed' || fulfillment == 'delivered') {
    return (
      accent: KonniColors.success,
      softBg: KonniColors.successSoft,
      text: KonniColors.success,
      badgeLabel: 'Hoàn tất',
      isError: false,
      isDone: true,
    );
  }
  if (fulfillment == 'shipping' || fulfillment == 'out_for_delivery') {
    return (
      accent: const Color(0xffea580c),
      softBg: const Color(0xfffff7ed),
      text: const Color(0xffc2410c),
      badgeLabel: pickup ? 'Sẵn sàng tại quầy' : 'Đang giao',
      isError: false,
      isDone: false,
    );
  }
  if (status == 'cancel_requested') {
    return (
      accent: KonniColors.gold,
      softBg: const Color(0xfffff7ed),
      text: const Color(0xffb45309),
      badgeLabel: 'Đang yêu cầu hủy',
      isError: false,
      isDone: false,
    );
  }
  if (status == 'confirmed') {
    return (
      accent: KonniColors.gold,
      softBg: const Color(0xfffff7ed),
      text: const Color(0xffb45309),
      badgeLabel: 'Đang xử lý',
      isError: false,
      isDone: false,
    );
  }
  return (
    accent: KonniColors.gold,
    softBg: const Color(0xfffff7ed),
    text: const Color(0xffb45309),
    badgeLabel: 'Chờ xác nhận',
    isError: false,
    isDone: false,
  );
}

int orderHorizontalStage(Json order) {
  final states = object(order['statuses']);
  final status = str(states['order'] ?? order['status']);
  final fulfillment = str(states['fulfillment']);
  if (status == 'completed' || fulfillment == 'delivered') return 3;
  if ([
    'shipping',
    'out_for_delivery',
    'delivery_failed',
    'returned_to_branch',
  ].contains(fulfillment)) {
    return 2;
  }
  if (['picking', 'packed', 'awaiting_customer'].contains(fulfillment) ||
      status == 'confirmed') {
    return 1;
  }
  return 0;
}

String orderTrackingHeadline(Json order) {
  final states = object(order['statuses']);
  final status = str(states['order'] ?? order['status']);
  final fulfillment = str(states['fulfillment']);
  final pickup = order['fulfillmentMethod'] == 'counter_pickup';
  if (status == 'cancelled') return 'Đơn hàng đã hủy';
  if (fulfillment == 'delivery_failed') return 'Giao hàng chưa thành công';
  if (fulfillment == 'returned_to_branch') return 'Đơn đang hoàn về cửa hàng';
  if (status == 'cancel_requested') return 'Đang xem xét yêu cầu hủy';
  if (status == 'completed' || fulfillment == 'delivered') {
    return pickup
        ? 'Đã nhận hàng tại quầy'
        : 'Đơn hàng đã giao thành công';
  }
  if (fulfillment == 'shipping' || fulfillment == 'out_for_delivery') {
    return pickup
        ? 'Đơn hàng đã sẵn sàng tại quầy'
        : 'Shipper đang giao đến bạn';
  }
  if (['picking', 'packed', 'awaiting_customer'].contains(fulfillment)) {
    return 'Đang chuẩn bị hàng cho bạn';
  }
  if (status == 'confirmed') return 'Cửa hàng đã xác nhận đơn';
  return 'Đang chờ cửa hàng xác nhận';
}

/// Finite 2-beat breathing halo dot for active order-tracking nodes.
/// Respects [TickerMode] & [MediaQuery.disableAnimationsOf] and settles cleanly
/// to a subtle static halo so battery drain and test settlements stay bounded.
class _KonniPulseDot extends StatefulWidget {
  const _KonniPulseDot({
    required this.color,
    required this.pulseKey,
    this.dotSize = 8,
    this.haloSize = 18,
    this.animate = true,
    this.drawCore = true,
  });

  final Color color;
  final Object pulseKey;
  final double dotSize;
  final double haloSize;
  final bool animate;
  final bool drawCore;

  @override
  State<_KonniPulseDot> createState() => _KonniPulseDotState();
}

class _KonniPulseDotState extends State<_KonniPulseDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  bool _didStartInitial = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 4800),
    );
  }

  bool _canAnimate() =>
      widget.animate &&
      !MediaQuery.disableAnimationsOf(context) &&
      TickerMode.of(context);

  void _trigger() {
    if (!mounted) return;
    if (_canAnimate()) {
      _ctrl.forward(from: 0.0);
    } else {
      _ctrl.stop();
      _ctrl.value = 1.0;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_didStartInitial) {
      _didStartInitial = true;
      _trigger();
      return;
    }
    if (!_canAnimate() && _ctrl.isAnimating) {
      _ctrl.stop();
      _ctrl.value = 1.0;
    }
  }

  @override
  void didUpdateWidget(covariant _KonniPulseDot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.pulseKey != oldWidget.pulseKey ||
        (widget.animate && !oldWidget.animate)) {
      _trigger();
    } else if (!widget.animate && _ctrl.isAnimating) {
      _ctrl.stop();
      _ctrl.value = 1.0;
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: SizedBox(
        width: widget.haloSize,
        height: widget.haloSize,
        child: AnimatedBuilder(
          animation: _ctrl,
          builder: (_, __) => CustomPaint(
            painter: _PulseDotPainter(
              color: widget.color,
              progress: _canAnimate() ? _ctrl.value : 1.0,
              dotSize: widget.dotSize,
              drawCore: widget.drawCore,
            ),
          ),
        ),
      ),
    );
  }
}

class _PulseDotPainter extends CustomPainter {
  const _PulseDotPainter({
    required this.color,
    required this.progress,
    required this.dotSize,
    required this.drawCore,
  });

  final Color color;
  final double progress;
  final double dotSize;
  final bool drawCore;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final maxR = math.min(size.width, size.height) / 2;
    final coreR = dotSize / 2;

    // Rest halo stays crisp and legible even after the 2-beat pulse settles.
    canvas.drawCircle(
      center,
      coreR + (maxR - coreR) * 0.58,
      Paint()..color = color.withValues(alpha: 0.18),
    );

    if (progress > 0.0 && progress < 1.0) {
      final cycle = (progress * 3.0) % 1.0;
      final eased = Curves.easeOutCubic.transform(cycle);
      final ringR = coreR + (maxR - coreR) * (0.35 + 0.65 * eased);
      final alpha = (1.0 - eased) * 0.42;
      canvas.drawCircle(
        center,
        ringR,
        Paint()..color = color.withValues(alpha: alpha),
      );
    }

    if (drawCore) {
      canvas.drawCircle(center, coreR, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(covariant _PulseDotPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.color != color ||
      oldDelegate.dotSize != dotSize ||
      oldDelegate.drawCore != drawCore;
}

class OrderTrackingHeroCard extends StatelessWidget {
  const OrderTrackingHeroCard({
    super.key,
    required this.orderId,
    required this.order,
    required this.onCopyOrderCode,
    this.deliveryMeta = '',
    this.statusNote,
    this.footer,
  });

  final String orderId;
  final Json order;
  final VoidCallback onCopyOrderCode;
  final String deliveryMeta;
  final String? statusNote;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    final states = object(order['statuses']);
    final status = str(states['order'] ?? order['status']);
    final fulfillment = str(states['fulfillment']);
    final cancelled = status == 'cancelled';
    final tone = orderTrackingTone(order);
    final stage = orderHorizontalStage(order);
    final headline = orderTrackingHeadline(order);
    final animDuration =
        reduce ? Duration.zero : const Duration(milliseconds: 650);

    return Material(
      color: KonniColors.canvas,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    orderId,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: KonniColors.inkMuted,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                InkWell(
                  key: const Key('detail-copy-order-code'),
                  onTap: onCopyOrderCode,
                  borderRadius: BorderRadius.circular(10),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minWidth: 44,
                      minHeight: 44,
                    ),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 10),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.copy_outlined,
                            size: 16,
                            color: KonniColors.inkMuted,
                          ),
                          SizedBox(width: 5),
                          Text(
                            'Sao chép',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: KonniColors.inkSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Align(
              alignment: Alignment.centerLeft,
              child: Semantics(
                liveRegion: true,
                child: AnimatedContainer(
                  key: const Key('tracking-status-badge'),
                  duration: animDuration,
                  curve: KonniMotion.curve,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: tone.softBg,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: tone.accent.withValues(alpha: 0.24),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _KonniPulseDot(
                        color: tone.accent,
                        pulseKey: '$status|$fulfillment|badge',
                        dotSize: 7,
                        haloSize: 14,
                        animate: !tone.isDone && !cancelled,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: AnimatedSwitcher(
                          duration: reduce
                              ? Duration.zero
                              : const Duration(milliseconds: 500),
                          switchInCurve: KonniMotion.curve,
                          switchOutCurve: Curves.easeInCubic,
                          child: Text(
                            tone.badgeLabel,
                            key: ValueKey<String>(tone.badgeLabel),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: tone.text,
                              height: 1.2,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            AnimatedSize(
              duration: animDuration,
              curve: KonniMotion.curve,
              alignment: Alignment.topLeft,
              child: AnimatedSwitcher(
                duration: animDuration,
                switchInCurve: KonniMotion.curve,
                switchOutCurve: Curves.easeInCubic,
                layoutBuilder: (currentChild, previousChildren) => Stack(
                  alignment: Alignment.centerLeft,
                  children: [
                    ...previousChildren,
                    if (currentChild != null) currentChild,
                  ],
                ),
                transitionBuilder: (child, anim) {
                  if (reduce) return child;
                  final slide = Tween<Offset>(
                    begin: const Offset(0, 0.24),
                    end: Offset.zero,
                  ).animate(anim);
                  return FadeTransition(
                    opacity: anim,
                    child: SlideTransition(position: slide, child: child),
                  );
                },
                child: Text(
                  headline,
                  key: ValueKey<String>(headline),
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                    color: KonniColors.ink,
                    height: 1.25,
                  ),
                ),
              ),
            ),
            if (deliveryMeta.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                deliveryMeta,
                style: const TextStyle(
                  fontSize: 13,
                  color: KonniColors.inkMuted,
                  height: 1.35,
                ),
              ),
            ],
            if (statusNote != null && statusNote!.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  statusNote!,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: tone.isError ? KonniColors.danger : KonniColors.brand,
                    height: 1.35,
                  ),
                ),
              ),
            if (!cancelled) ...[
              const SizedBox(height: 18),
              _OrderHorizontalStepper(
                order: order,
                stage: stage,
                tone: tone,
              ),
              const SizedBox(height: 16),
              const Divider(height: 1, color: KonniColors.border),
              const SizedBox(height: 14),
              OrderTrackingTimeline(
                order: order,
                accentColor: tone.accent,
              ),
            ],
            if (footer != null) ...[
              const SizedBox(height: 6),
              footer!,
            ],
          ],
        ),
      ),
    );
  }
}

class _OrderHorizontalStepper extends StatelessWidget {
  const _OrderHorizontalStepper({
    required this.order,
    required this.stage,
    required this.tone,
  });

  final Json order;
  final int stage;
  final OrderTrackingTone tone;

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    final states = object(order['statuses']);
    final fulfillment = str(states['fulfillment']);
    final pickup = order['fulfillmentMethod'] == 'counter_pickup';
    final isReturned = fulfillment == 'returned_to_branch';
    final isFailed = fulfillment == 'delivery_failed';

    final steps = <(String, IconData)>[
      ('Đã đặt', Icons.receipt_long_rounded),
      ('Đang chuẩn bị', Icons.inventory_2_rounded),
      (
        isReturned
            ? 'Hoàn hàng'
            : isFailed
                ? 'Giao lỗi'
                : pickup
                    ? 'Sẵn sàng'
                    : 'Đang giao',
        isReturned || isFailed
            ? Icons.error_outline_rounded
            : pickup
                ? Icons.storefront_rounded
                : Icons.local_shipping_rounded,
      ),
      ('Hoàn tất', Icons.check_rounded),
    ];

    final progress = (stage / 3.0).clamp(0.0, 1.0);
    final activeStepLabel = steps[stage.clamp(0, 3)].$1;

    return Semantics(
      container: true,
      label: 'Bước ${stage + 1} trên 4: $activeStepLabel',
      child: ExcludeSemantics(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final edgeInset = constraints.maxWidth / 8;
            return Stack(
              children: [
                Positioned(
                  top: 16.5,
                  left: edgeInset,
                  right: edgeInset,
                  child: Container(
                    height: 3,
                    decoration: BoxDecoration(
                      color: const Color(0xffe5e7eb),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    alignment: Alignment.centerLeft,
                    child: TweenAnimationBuilder<double>(
                      tween: Tween<double>(begin: 0.0, end: progress),
                      duration: reduce
                          ? Duration.zero
                          : const Duration(milliseconds: 1050),
                      curve: Curves.easeOutCubic,
                      builder: (_, value, __) => FractionallySizedBox(
                        widthFactor: value,
                        child: AnimatedContainer(
                          key: const Key('tracking-horizontal-progress-fill'),
                          duration: reduce
                              ? Duration.zero
                              : const Duration(milliseconds: 650),
                          curve: KonniMotion.curve,
                          height: 3,
                          decoration: BoxDecoration(
                            color: tone.accent,
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var i = 0; i < steps.length; i++)
                      Expanded(
                        child: _stepColumn(
                          index: i,
                          label: steps[i].$1,
                          icon: steps[i].$2,
                          reduce: reduce,
                        ),
                      ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _stepColumn({
    required int index,
    required String label,
    required IconData icon,
    required bool reduce,
  }) {
    final completed = index < stage || (index == 3 && stage == 3);
    final active = index == stage && !completed;
    final fillColor = completed
        ? tone.accent
        : active
            ? tone.softBg
            : KonniColors.surfaceMuted;
    final borderColor = completed || active
        ? tone.accent
        : KonniColors.border;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 36,
            height: 36,
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                if (active)
                  Positioned(
                    left: -5,
                    top: -5,
                    right: -5,
                    bottom: -5,
                    child: _KonniPulseDot(
                      color: tone.accent,
                      pulseKey: 'step-$index-$stage-${tone.accent}',
                      dotSize: 32,
                      haloSize: 46,
                      drawCore: false,
                      animate: !tone.isDone,
                    ),
                  ),
                AnimatedContainer(
                  duration: reduce
                      ? Duration.zero
                      : const Duration(milliseconds: 600),
                  curve: KonniMotion.curve,
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: fillColor,
                    border: Border.all(
                      color: borderColor,
                      width: active ? 1.8 : 1.2,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: completed
                      ? TweenAnimationBuilder<double>(
                          key: ValueKey<String>(
                            'step-check-$index-${tone.isDone}',
                          ),
                          tween: Tween<double>(begin: 0.55, end: 1.0),
                          duration: reduce
                              ? Duration.zero
                              : const Duration(milliseconds: 680),
                          curve: KonniMotion.spring,
                          builder: (_, scale, child) =>
                              Transform.scale(scale: scale, child: child),
                          child: const Icon(
                            Icons.check_rounded,
                            size: 17,
                            color: Colors.white,
                          ),
                        )
                      : Icon(
                          icon,
                          size: 16,
                          color: active
                              ? tone.accent
                              : KonniColors.inkSubtle,
                        ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              height: 1.2,
              fontWeight: active || completed
                  ? FontWeight.w700
                  : FontWeight.w500,
              color: active
                  ? tone.text
                  : completed
                      ? KonniColors.ink
                      : KonniColors.inkMuted,
            ),
          ),
        ],
      ),
    );
  }
}

class OrderTrackingTimeline extends StatelessWidget {
  const OrderTrackingTimeline({
    super.key,
    required this.order,
    this.accentColor,
  });

  final Json order;
  final Color? accentColor;

  @override
  Widget build(BuildContext context) {
    final states = object(order['statuses']);
    final events = rows(order['history']);
    final shipment = rows(order['shipments']).firstOrNull ??
        object(order['shipment']);
    final f = str(states['fulfillment']);
    final pickup = order['fulfillmentMethod'] == 'counter_pickup';
    final isReturned = f == 'returned_to_branch';
    final isDeliveryFailed = f == 'delivery_failed';
    final tone = orderTrackingTone(order);
    final resolvedAccent = accentColor ?? tone.accent;
    final stage = states['order'] == 'completed' || f == 'delivered'
        ? 4
        : [
            'shipping',
            'out_for_delivery',
            'delivery_failed',
            'returned_to_branch',
          ].contains(f)
            ? 3
            : ['picking', 'packed', 'awaiting_customer'].contains(f)
                ? 2
                : states['order'] == 'confirmed'
                    ? 1
                    : 0;
    final labels = [
      'Đã đặt hàng',
      'Đã xác nhận',
      'Đang chuẩn bị hàng',
      isReturned
          ? 'Đang hoàn về cửa hàng'
          : isDeliveryFailed
              ? 'Giao chưa thành công'
              : pickup
                  ? 'Sẵn sàng tại quầy'
                  : 'Đang vận chuyển',
      pickup ? 'Đã nhận tại quầy' : 'Đã giao hàng',
    ];
    final reduce = MediaQuery.disableAnimationsOf(context);
    return Column(children: [
      for (var i = 0; i < labels.length; i++)
        _step(
          index: i,
          stage: stage,
          label: labels[i],
          events: events,
          shipment: shipment,
          accent: resolvedAccent,
          tone: tone,
          isLast: i == labels.length - 1,
          reduce: reduce,
        ),
    ]);
  }

  Widget _step({
    required int index,
    required int stage,
    required String label,
    required List<Json> events,
    required Json shipment,
    required Color accent,
    required OrderTrackingTone tone,
    required bool isLast,
    required bool reduce,
  }) {
    final event = events
        .where((e) => switch (index) {
              0 => e['status'] == 'pending',
              1 => e['status'] == 'confirmed' &&
                  ['', 'unassigned'].contains(str(e['fulfillment'])),
              2 => ['picking', 'packed', 'awaiting_customer']
                  .contains(e['fulfillment']),
              3 => [
                  'shipping',
                  'out_for_delivery',
                  'delivery_failed',
                  'returned_to_branch',
                ].contains(e['fulfillment']),
              _ => e['fulfillment'] == 'delivered' || e['status'] == 'completed'
            })
        .firstOrNull;
    final fallbackAt = switch (index) {
      0 => order['createdAt'] ?? order['created_at'],
      3 => shipment['handedOverAt'] ?? shipment['handed_over_at'],
      4 => shipment['completedAt'] ?? shipment['completed_at'],
      _ => null,
    };
    final eventAt = str(event?['at']);
    final time = orderEventDate(eventAt.isNotEmpty ? eventAt : fallbackAt);
    final isDone = index < stage || (index == 4 && stage == 4);
    final isActive = index == stage && !isDone;
    final isReached = index <= stage;
    final activeLineColor =
        tone.isDone ? KonniColors.success : tone.isError ? KonniColors.danger : accent;
    final connectorColor = index < stage
        ? activeLineColor
        : const Color(0xffe5e7eb);

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 24,
            child: Column(
              children: [
                if (isDone)
                  Icon(
                    Icons.check_circle_rounded,
                    color: tone.isDone
                        ? KonniColors.success
                        : activeLineColor,
                    size: 18,
                  )
                else if (isActive)
                  _KonniPulseDot(
                    color: accent,
                    pulseKey: 'timeline-$index-$stage-$accent',
                    dotSize: 9,
                    haloSize: 18,
                    animate: !tone.isDone,
                  )
                else
                  const Icon(
                    Icons.radio_button_unchecked,
                    color: Color(0xffe5e7eb),
                    size: 18,
                  ),
                if (!isLast)
                  Expanded(
                    child: AnimatedContainer(
                      key: Key('timeline-connector-$index'),
                      duration: reduce
                          ? Duration.zero
                          : const Duration(milliseconds: 720),
                      curve: KonniMotion.curve,
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      decoration: BoxDecoration(
                        color: connectorColor,
                        borderRadius: BorderRadius.circular(1),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 4 : 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: isActive
                          ? FontWeight.w700
                          : isDone
                              ? FontWeight.w600
                              : FontWeight.w400,
                      color: isReached
                          ? (isActive && tone.isError
                              ? KonniColors.danger
                              : inkDark)
                          : inkMuted,
                    ),
                  ),
                  if (time.isNotEmpty && isReached)
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text(
                        time,
                        style: const TextStyle(fontSize: 11.5, color: inkMuted),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class OrderHistoryHeader extends StatelessWidget {
  const OrderHistoryHeader({super.key, required this.shop});
  final Shop shop;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: const Color(0xfffef3f2),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.assignment_outlined,
              color: KonniColors.brand,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Đơn hàng',
                  style: TextStyle(
                    fontSize: 20,
                    height: 1.15,
                    fontWeight: FontWeight.w800,
                    color: Color(0xff111827),
                  ),
                ),
                SizedBox(height: 3),
                Text(
                  'Theo dõi và quản lý đơn mua của bạn',
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.35,
                    color: Color(0xff6b7280),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
