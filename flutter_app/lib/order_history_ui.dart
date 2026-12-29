// ignore_for_file: deprecated_member_use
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

class OrderTrackingTimeline extends StatelessWidget {
  const OrderTrackingTimeline({super.key, required this.order});
  final Json order;
  @override
  Widget build(BuildContext context) {
    final states = object(order['statuses']), events = rows(order['history']);
    final f = str(states['fulfillment']);
    final stage = states['order'] == 'completed' || f == 'delivered'
        ? 4
        : [
            'shipping',
            'out_for_delivery',
            'delivery_failed',
            'returned_to_branch'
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
      order['fulfillmentMethod'] == 'counter_pickup'
          ? 'Sẵn sàng tại quầy'
          : 'Đang vận chuyển',
      'Đã giao hàng'
    ];
    return Column(children: [
      for (var i = 0; i < labels.length; i++) _step(i, stage, labels[i], events)
    ]);
  }

  Widget _step(int index, int stage, String label, List<Json> events) {
    final event = events
        .where((e) => switch (index) {
              0 => e['status'] == 'pending',
              1 => e['status'] == 'confirmed' &&
                  ['', 'unassigned'].contains(str(e['fulfillment'])),
              2 => ['picking', 'packed', 'awaiting_customer']
                  .contains(e['fulfillment']),
              3 => ['shipping', 'out_for_delivery'].contains(e['fulfillment']),
              _ => e['fulfillment'] == 'delivered' || e['status'] == 'completed'
            })
        .firstOrNull;
    final time = orderEventDate(
        event?['at'] ?? (index == 0 ? order['createdAt'] : null));
    return IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(
          width: 24,
          child: Column(children: [
            Icon(
                index < stage
                    ? Icons.check_circle
                    : index == stage
                        ? Icons.radio_button_checked
                        : Icons.radio_button_unchecked,
                color: index <= stage ? brand : const Color(0xffe5e7eb),
                size: 18),
            if (index < 4)
              Expanded(
                  child: Container(
                      width: 1.5,
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      color: index < stage
                          ? const Color(0xffe5e7eb)
                          : sakuraBorder))
          ])),
      const SizedBox(width: 10),
      Expanded(
          child: Padding(
              padding: const EdgeInsets.only(bottom: 18),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label,
                        style: TextStyle(
                            fontSize: 13,
                            fontWeight: index == stage
                                ? FontWeight.w700
                                : FontWeight.w400,
                            color: index <= stage ? inkDark : inkMuted)),
                    if (time.isNotEmpty && index <= stage)
                      Padding(
                          padding: const EdgeInsets.only(top: 3),
                          child: Text(time,
                              style: const TextStyle(
                                  fontSize: 11, color: inkMuted)))
                  ])))
    ]));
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
