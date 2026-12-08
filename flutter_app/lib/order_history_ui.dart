// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'api.dart';
import 'catalog.dart' show ProductImage;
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
      _ => (const Color(0xfff3eff0), const Color(0xff817378)),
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
            border: Border.all(color: const Color(0xfff9edf0)),
            boxShadow: const [
              BoxShadow(
                  color: Color(0x087c2338),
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
                        backgroundColor: const Color(0xffffedf2),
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
              color: const Color(0xffffedf2),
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
  Widget build(BuildContext context) => Semantics(
      label: 'Đang tải đơn hàng',
      child: Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
              color: Colors.white, borderRadius: BorderRadius.circular(18)),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _bar(120, 14),
            const SizedBox(height: 16),
            Row(children: [
              _bar(76, 76),
              const SizedBox(width: 12),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    _bar(160, 12),
                    const SizedBox(height: 9),
                    _bar(100, 12)
                  ]))
            ]),
            const SizedBox(height: 16),
            _bar(160, 18)
          ])));
  Widget _bar(double width, double height) => Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
          color: const Color(0xfff6edef),
          borderRadius: BorderRadius.circular(7)));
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
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 34),
      child: Column(children: [
        SizedBox(
            width: 120,
            height: 110,
            child: CustomPaint(painter: _ParcelPainter())),
        const SizedBox(height: 18),
        Text(
            isSearch
                ? 'Không tìm thấy mã đơn hàng'
                : isFiltered
                    ? 'Chưa có đơn ở trạng thái này'
                    : 'Bạn chưa có đơn hàng nào',
            textAlign: TextAlign.center,
            style: const TextStyle(
                fontSize: 18, fontWeight: FontWeight.w700, color: inkDark)),
        const SizedBox(height: 9),
        Text(
            isSearch
                ? 'Kiểm tra lại mã đơn hoặc xóa bộ lọc để xem các đơn khác.'
                : isFiltered
                    ? 'Bạn có thể chuyển sang Tất cả để xem các đơn đã đặt.'
                    : 'Khám phá những sản phẩm Nhật Bản dành cho mẹ, bé và gia đình',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, height: 1.5, color: inkMuted)),
        const SizedBox(height: 20),
        FilledButton(
            onPressed: onAction,
            style: FilledButton.styleFrom(
                backgroundColor: brand,
                foregroundColor: Colors.white,
                padding:
                    const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12))),
            child: Text(
                isFiltered || isSearch ? 'Xóa bộ lọc' : 'Khám phá sản phẩm')),
      ]));
}

class _ParcelPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawCircle(Offset(size.width * .5, size.height * .49),
        size.width * .43, Paint()..color = const Color(0xffffedf2));
    final fill = Paint()..color = const Color(0xfff5ced8);
    final stroke = Paint()
      ..color = const Color(0xffc9909f)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    final box = RRect.fromRectAndRadius(
        Rect.fromLTWH(26, 35, 72, 56), const Radius.circular(5));
    canvas.drawRRect(box, fill);
    canvas.drawRRect(box, stroke);
    canvas.drawPath(
        Path()
          ..moveTo(26, 47)
          ..lineTo(98, 47),
        stroke);
    canvas.drawRect(const Rect.fromLTWH(56, 35, 13, 56),
        Paint()..color = const Color(0xfffff7f9));
    canvas.drawCircle(const Offset(62, 67), 10, Paint()..color = brand);
    canvas.drawPath(
        Path()
          ..moveTo(57, 67)
          ..lineTo(61, 71)
          ..lineTo(67, 63),
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round);
    canvas.drawLine(
        const Offset(20, 96),
        const Offset(105, 96),
        Paint()
          ..color = const Color(0xffefdae1)
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round);
  }

  @override
  bool shouldRepaint(covariant _ParcelPainter old) => false;
}

Future<void> showOrderSupport(BuildContext context, Shop shop) async {
  final config = object(shop.catalog?.cms['storeInfo']);
  final phone = str(config['phone']).trim().isNotEmpty
      ? str(config['phone'])
      : shop.catalog?.supportPhone ?? '';
  await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (c) => SafeArea(
          child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Liên hệ KONNI MART',
                        style: TextStyle(
                            fontSize: 19, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 12),
                    const Text(
                        'Mở chi tiết đơn hàng và chọn Cần hỗ trợ để gửi yêu cầu gắn với đơn của bạn.'),
                    const SizedBox(height: 14),
                    if (phone.isNotEmpty) ...[
                      SelectableText(phone,
                          style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                              color: brand)),
                      TextButton.icon(
                          onPressed: () async {
                            await Clipboard.setData(ClipboardData(text: phone));
                            if (c.mounted)
                              ScaffoldMessenger.of(c).showSnackBar(
                                  const SnackBar(
                                      content:
                                          Text('Đã sao chép số điện thoại')));
                          },
                          icon: const Icon(Icons.copy_outlined, size: 18),
                          label: const Text('Sao chép số điện thoại'))
                    ] else
                      const Text(
                          'Cửa hàng chưa công bố số liên hệ. Bạn vẫn có thể gửi hỗ trợ từ chi tiết đơn.'),
                    Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                            onPressed: () => Navigator.pop(c),
                            child: const Text('Đóng')))
                  ]))));
}

class OrderSupportFooter extends StatelessWidget {
  const OrderSupportFooter({super.key, required this.shop});
  final Shop shop;
  @override
  Widget build(BuildContext context) {
    final large = MediaQuery.textScalerOf(context).scale(14) > 20;
    final information =
        Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
      const Icon(Icons.headset_mic_outlined, color: brand, size: 28),
      const SizedBox(width: 10),
      const Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Cần hỗ trợ đơn hàng?',
            style: TextStyle(
                fontSize: 12.5, fontWeight: FontWeight.w700, color: inkDark)),
        SizedBox(height: 4),
        Text('Liên hệ KONNI MART để được hỗ trợ nhanh chóng.',
            style: TextStyle(fontSize: 10.5, height: 1.3, color: inkMuted))
      ]))
    ]);
    final contact = OutlinedButton(
        onPressed: () => showOrderSupport(context, shop),
        style: OutlinedButton.styleFrom(
            side: const BorderSide(color: brand),
            foregroundColor: brand,
            backgroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
            minimumSize: const Size(0, 30),
            shape: const StadiumBorder()),
        child: const Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('Liên hệ KONNI MART',
                  style:
                      TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700)),
              Icon(Icons.chevron_right, size: 16)
            ]));
    return Container(
        margin: const EdgeInsets.only(top: 8, bottom: 6),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
            color: const Color(0xffffedf3),
            borderRadius: BorderRadius.circular(16)),
        child: large
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [information, const SizedBox(height: 10), contact])
            : Row(children: [
                Expanded(child: information),
                const SizedBox(width: 7),
                contact
              ]));
  }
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
                color: index <= stage ? brand : const Color(0xffd8cdd0),
                size: 18),
            if (index < 4)
              Expanded(
                  child: Container(
                      width: 1.5,
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      color: index < stage
                          ? const Color(0xffeebbc7)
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
    final large = MediaQuery.textScalerOf(context).scale(14) > 20;
    return Container(
        width: double.infinity,
        decoration: const BoxDecoration(
            gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xfffff1f5), Color(0xfffffafb)])),
        child: Stack(children: [
          if (!large)
            const Positioned(
                right: 20,
                top: 0,
                width: 155,
                height: 116,
                child:
                    IgnorePointer(child: CustomPaint(painter: _OrderBagArt()))),
          Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                        padding: const EdgeInsets.only(right: 48),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          const SizedBox(
                              width: 12,
                              height: 14,
                              child: CustomPaint(
                                  painter: _OrderBagArt(flowerOnly: true))),
                          const SizedBox(width: 3),
                          const Flexible(
                              child: Text.rich(
                                  TextSpan(children: [
                                    TextSpan(
                                        text: 'KONNI',
                                        style: TextStyle(
                                            fontWeight: FontWeight.w800)),
                                    TextSpan(
                                        text: ' MART',
                                        style: TextStyle(
                                            fontWeight: FontWeight.w300))
                                  ]),
                                  style:
                                      TextStyle(fontSize: 16, color: brand))),
                          Container(
                              width: 1,
                              height: 15,
                              margin: const EdgeInsets.only(left: 8),
                              color: sakuraBorder)
                        ])),
                    const SizedBox(height: 7),
                    const Text('Đơn hàng',
                        style: TextStyle(
                            fontSize: 24,
                            height: 1.15,
                            fontWeight: FontWeight.w800,
                            color: inkDark)),
                    const SizedBox(height: 5),
                    const Text('Theo dõi và quản lý đơn mua của bạn',
                        style: TextStyle(
                            fontSize: 12.5, height: 1.35, color: inkDark)),
                  ])),
          Positioned(
              right: 12,
              top: 10,
              child: Container(
                  decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: .9),
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(color: const Color(0xffffd7e2))),
                  child: IconButton(
                      tooltip: 'Hỗ trợ đơn hàng',
                      constraints:
                          const BoxConstraints.tightFor(width: 36, height: 36),
                      padding: EdgeInsets.zero,
                      onPressed: () => showOrderSupport(context, shop),
                      icon: const Icon(Icons.headset_mic_outlined,
                          size: 23, color: brand)))),
        ]));
  }
}

class _OrderBagArt extends CustomPainter {
  const _OrderBagArt({this.flowerOnly = false});
  final bool flowerOnly;
  void flower(Canvas canvas, Offset at, double radius, double opacity) {
    canvas.save();
    canvas.translate(at.dx, at.dy);
    final p = Paint()..color = Color.fromRGBO(244, 129, 154, opacity);
    for (var i = 0; i < 5; i++) {
      canvas.save();
      canvas.rotate(i * 1.256637);
      canvas.drawOval(
          Rect.fromCenter(
              center: Offset(0, -radius * .57),
              width: radius * .72,
              height: radius),
          p);
      canvas.restore();
    }
    canvas.drawCircle(
        Offset.zero, radius * .19, Paint()..color = const Color(0xfffff5ec));
    canvas.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (flowerOnly) {
      flower(canvas, Offset(size.width * .5, size.height * .5),
          size.width * .55, 1);
      return;
    }
    canvas.save();
    canvas.scale(size.width / 155, size.height / 116);
    canvas.drawPath(
        Path()
          ..moveTo(0, 87)
          ..lineTo(44, 34)
          ..lineTo(83, 91)
          ..close(),
        Paint()..color = const Color(0xfffde3eb));
    canvas.drawPath(
        Path()
          ..moveTo(29, 53)
          ..lineTo(44, 34)
          ..lineTo(60, 57)
          ..lineTo(51, 53)
          ..lineTo(46, 57)
          ..lineTo(41, 51)
          ..lineTo(37, 56)
          ..close(),
        Paint()..color = Colors.white.withValues(alpha: .9));
    final front = Path()
      ..moveTo(74, 42)
      ..lineTo(118, 42)
      ..lineTo(125, 103)
      ..quadraticBezierTo(107, 111, 67, 102)
      ..close();
    canvas.drawShadow(front, const Color(0x337d2640), 5, false);
    canvas.drawPath(
        front,
        Paint()
          ..shader = const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xffff9ab2), Color(0xfff34d78)])
              .createShader(const Rect.fromLTWH(65, 40, 60, 66)));
    canvas.drawPath(
        Path()
          ..moveTo(118, 42)
          ..lineTo(128, 47)
          ..lineTo(136, 101)
          ..lineTo(125, 103)
          ..close(),
        Paint()..color = const Color(0xffe94470));
    final handle = Paint()
      ..color = const Color(0xffed6387)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(
        Path()
          ..moveTo(80, 47)
          ..cubicTo(77, 15, 107, 13, 109, 44),
        handle);
    canvas.drawPath(
        Path()
          ..moveTo(87, 44)
          ..cubicTo(86, 15, 116, 18, 119, 45),
        handle..color = const Color(0xfffa89a6));
    for (final y in [66.0, 81.0])
      canvas.drawPath(
          Path()
            ..moveTo(87, y)
            ..lineTo(92, y + 5)
            ..lineTo(101, y - 5),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3.5
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..color = Colors.white.withValues(alpha: .9));
    flower(canvas, const Offset(56, 43), 11, .7);
    flower(canvas, const Offset(67, 25), 6, .65);
    flower(canvas, const Offset(30, 91), 13, .6);
    flower(canvas, const Offset(47, 104), 10, .85);
    flower(canvas, const Offset(62, 96), 8, .7);
    flower(canvas, const Offset(136, 87), 8, .5);
    flower(canvas, const Offset(142, 68), 7, .4);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _OrderBagArt old) =>
      old.flowerOnly != flowerOnly;
}
