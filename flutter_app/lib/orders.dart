// Material remains available through the Flutter SDK for older toolchains.
// ignore_for_file: deprecated_member_use
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'api.dart';
import 'catalog.dart' show ProductImage, ProductPage;
import 'member_screens.dart' show showPhoneAuthSheet;
import 'purchase_ui.dart';
import 'shop.dart';
import 'order_history_ui.dart';

String orderStatus(Json order) {
  final statuses = object(order['statuses']);
  final state = str(statuses['order'] ?? order['status']);
  final fulfillment = str(statuses['fulfillment']);
  return statusLabel(state == 'confirmed' &&
          fulfillment.isNotEmpty &&
          fulfillment != 'unassigned'
      ? fulfillment
      : state);
}

String orderPath(String id) => '/orders/${Uri.encodeComponent(id)}';

class PendingOrderCard extends StatelessWidget {
  const PendingOrderCard({super.key, required this.shop, this.onRecovered});

  final Shop shop;
  final ValueChanged<Json>? onRecovered;

  Future<void> _check(BuildContext context,
      {bool resend = false, bool dismiss = false}) async {
    try {
      final result = await shop.recover(resend: resend, dismiss: dismiss);
      if (orderId(result).isEmpty) return;
      final callback = onRecovered;
      if (callback != null) {
        callback(result);
      } else if (context.mounted) {
        await Navigator.of(context).push<void>(MaterialPageRoute(
            builder: (_) => OrderReceiptPage(shop: shop, order: result)));
      }
    } on ApiError {
      // The card renders the result from Shop.
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: shop,
        builder: (context, _) {
          if (shop.pending == null && shop.unavailablePending == null) {
            return const SizedBox.shrink();
          }
          final status = shop.recoveryError;
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: PurchasePanel(
                color: purchaseTint,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                        shop.cleanupWarning != null
                            ? 'Đơn đã được ghi nhận'
                            : 'Đang kiểm tra đơn đã gửi',
                        style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 6),
                    Semantics(
                        liveRegion: true,
                        child: Text(shop.ordering
                            ? 'Đang kết nối với cửa hàng…'
                            : shop.cleanupWarning ??
                                status?.message ??
                                shop.unavailablePending ??
                                'Giỏ hàng được giữ trong lúc xác minh kết quả.')),
                    if (shop.pending != null)
                      Wrap(spacing: 8, children: [
                        OutlinedButton(
                            onPressed:
                                shop.ordering ? null : () => _check(context),
                            child: const Text('Kiểm tra trạng thái')),
                        if (shop.cleanupWarning == null &&
                            status?.code == 'MISSING')
                          FilledButton(
                              onPressed: shop.ordering
                                  ? null
                                  : () => _check(context, resend: true),
                              child: const Text('Gửi lại cùng mã')),
                        if (shop.cleanupWarning == null &&
                            status?.code == 'REJECTED')
                          TextButton(
                              onPressed: shop.ordering
                                  ? null
                                  : () => _check(context, dismiss: true),
                              child: const Text('Quay lại giỏ')),
                      ]),
                  ],
                )),
          );
        },
      );
}

class OrderReceiptPage extends StatelessWidget {
  const OrderReceiptPage({super.key, required this.shop, required this.order});

  final Shop shop;
  final Json order;

  @override
  Widget build(BuildContext context) {
    final id = orderId(order);
    final recipient = object(order['recipient']);
    final pickup = order['fulfillmentMethod'] == 'counter_pickup';
    final agreed = object(object(order['amounts'])['agreed'])['payableVnd'];
    final amount = agreed is num ? agreed.toInt() : orderAmount(order);
    final lines = rows(order['lines'] ?? order['items']);
    final paymentMethod = str(order['paymentMethod']).toLowerCase();
    final isBankTransfer = paymentMethod == 'bank_transfer' ||
        paymentMethod == 'vietqr' ||
        paymentMethod == 'vietqr_sepay';
    final supportPhone = shop.catalog?.supportPhone ?? '0906 50 01 04';
    const bgBand = Color(0xfff4f2f3);
    const hairline = Color(0xffece7e9);
    const charcoal = Color(0xff231c1e);
    const subText = Color(0xff756b6e);

    return Scaffold(
      backgroundColor: bgBand,
      appBar: AppBar(
        title: const Text('Xác nhận đặt hàng',
            style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700)),
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: hairline),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            padding: const EdgeInsets.only(bottom: 28),
            children: [
              PendingOrderCard(shop: shop),
              Container(
                color: Colors.white,
                padding: const EdgeInsets.fromLTRB(16, 22, 16, 18),
                child: Column(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: const BoxDecoration(
                        color: Color(0xffe9f7f0),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.check_rounded,
                          size: 26, color: Color(0xff1f8a5b)),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Đã gửi đơn',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                        color: charcoal,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      orderStatus(order),
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 13.5, color: subText),
                    ),
                    const SizedBox(height: 14),
                    InkWell(
                      onTap: () => copyOrderCode(context, id),
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 7),
                        decoration: BoxDecoration(
                          color: const Color(0xfff7f5f6),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xffe4dde0)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Mã đơn $id',
                              style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: charcoal),
                            ),
                            const SizedBox(width: 8),
                            const Icon(Icons.copy_outlined,
                                size: 15, color: subText),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Container(
                color: Colors.white,
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      pickup ? 'Nhận tại quầy' : 'Thông tin giao hàng',
                      style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: subText),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      [recipient['name'], recipient['phone']]
                          .map(str)
                          .where((s) => s.isNotEmpty)
                          .join(' · '),
                      style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                          color: charcoal),
                    ),
                    if (str(recipient['address']).isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        str(recipient['address']),
                        style: const TextStyle(
                            fontSize: 13, height: 1.4, color: subText),
                      ),
                    ],
                    const SizedBox(height: 4),
                    Text(
                      orderWindow(order).isNotEmpty
                          ? orderWindow(order)
                          : (pickup
                              ? 'Theo dõi đơn để biết khi nào hàng sẵn sàng.'
                              : 'Cửa hàng sẽ xác nhận giờ giao sớm nhất.'),
                      style: const TextStyle(fontSize: 12.5, color: subText),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Container(
                color: Colors.white,
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (lines.isNotEmpty) ...[
                      Text(
                        'Sản phẩm đã đặt (${lines.length})',
                        style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: subText),
                      ),
                      const SizedBox(height: 10),
                      for (var i = 0; i < lines.length; i++) ...[
                        if (i > 0) const Divider(height: 18, color: hairline),
                        _confirmLine(lines[i]),
                      ],
                      const Divider(height: 20, color: hairline),
                    ],
                    _OrderAmount(
                      isBankTransfer
                          ? 'Chuyển khoản dự kiến'
                          : 'Thanh toán khi nhận hàng (COD)',
                      amount,
                      highlight: true,
                    ),
                  ],
                ),
              ),
              if (isBankTransfer && amount > 0) ...[
                const SizedBox(height: 8),
                _VietQrPaymentCard(
                  orderId: id,
                  amount: amount,
                  order: order,
                  shop: shop,
                ),
              ],
              if (paymentMethod == 'momo' && amount > 0) ...[
                const SizedBox(height: 8),
                _MoMoPaymentCard(
                  orderId: id,
                  amount: amount,
                  shop: shop,
                ),
              ],
              const SizedBox(height: 8),
              Material(
                color: Colors.white,
                child: Column(
                  children: [
                    ListTile(
                      dense: true,
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 2),
                      leading: const Icon(Icons.phone_outlined,
                          size: 20, color: charcoal),
                      title: Text('Cần đổi địa chỉ / giờ giao? $supportPhone',
                          style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w500,
                              color: charcoal)),
                      trailing: const Text('Sao chép',
                          style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: brand)),
                      onTap: () async {
                        await Clipboard.setData(
                            ClipboardData(text: supportPhone));
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                                content:
                                    Text('Đã sao chép Hotline $supportPhone')),
                          );
                        }
                      },
                    ),
                    if (!shop.isMemberSignedIn) ...[
                      const Divider(
                          height: 1, indent: 50, endIndent: 16, color: hairline),
                      ListTile(
                        dense: true,
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 2),
                        leading: const Icon(Icons.workspace_premium_outlined,
                            size: 20, color: brand),
                        title: const Text(
                          'Đăng nhập SĐT để lưu lịch sử đơn & tích điểm',
                          style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w500,
                              color: charcoal),
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded,
                            size: 19, color: subText),
                        onTap: () => showPhoneAuthSheet(context, shop),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: hairline)),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
            child: LayoutBuilder(builder: (context, constraints) {
              final stack = MediaQuery.textScalerOf(context).scale(14) > 21 ||
                  constraints.maxWidth < 310;
              final backBtn = OutlinedButton(
                onPressed: () => Navigator.of(context).pop(),
                style: OutlinedButton.styleFrom(
                  foregroundColor: charcoal,
                  side: const BorderSide(color: Color(0xffe0d9dc)),
                  minimumSize: const Size(0, 46),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
                child: const Text('Tiếp tục mua sắm',
                    textAlign: TextAlign.center,
                    style:
                        TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              );
              final trackBtn = FilledButton(
                onPressed: () =>
                    Navigator.of(context).push<void>(MaterialPageRoute(
                  builder: (_) =>
                      OrderDetailPage(shop: shop, id: id, initial: order),
                )),
                style: FilledButton.styleFrom(
                  elevation: 0,
                  backgroundColor: brand,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 46),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
                child: const Text('Theo dõi đơn',
                    textAlign: TextAlign.center,
                    style:
                        TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              );
              if (stack) {
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    trackBtn,
                    const SizedBox(height: 8),
                    backBtn,
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(child: backBtn),
                  const SizedBox(width: 10),
                  Expanded(child: trackBtn),
                ],
              );
            }),
          ),
        ),
      ),
    );
  }

  Widget _confirmLine(Json line) {
    final agreed = object(line['agreed']);
    final qty = line['quantity'] ?? agreed['qty'];
    final total = agreed['lineTotalVnd'] ?? line['lineTotalVnd'];
    final name = str(line['name'] ?? line['productName'] ?? 'Sản phẩm');
    final sub = [
      str(line['unit'] ?? line['saleMode']),
      if (qty != null) '× $qty',
    ].where((s) => s.isNotEmpty).join(' · ');
    return Row(
      children: [
        _OrderThumbnail(line),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: Color(0xff231c1e))),
              if (sub.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(sub,
                    style: const TextStyle(
                        fontSize: 12, color: Color(0xff756b6e))),
              ],
            ],
          ),
        ),
        if (total is num) ...[
          const SizedBox(width: 8),
          Text(vnd(total.toInt()),
              style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: Color(0xff231c1e))),
        ],
      ],
    );
  }
}

Future<void> copyOrderCode(BuildContext context, String id) async {
  await Clipboard.setData(ClipboardData(text: id));
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('Đã sao chép mã đơn')),
    );
  }
}

class _OrderAmount extends StatelessWidget {
  const _OrderAmount(this.label, this.amount, {this.highlight = false});
  final String label;
  final int amount;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(children: [
        Expanded(child: Text(label, style: theme.textTheme.bodyMedium)),
        const SizedBox(width: 12),
        Text(vnd(amount),
            textAlign: TextAlign.right,
            style: theme.textTheme.titleSmall?.copyWith(
              color: highlight ? brand : null,
              fontWeight: highlight ? FontWeight.w800 : FontWeight.w600,
            )),
      ]),
    );
  }
}

String orderWindow(Json order) {
  final delivery = object(order['delivery']);
  final start =
      DateTime.tryParse(str(delivery['startsAt'] ?? order['scheduledStartAt']));
  final end =
      DateTime.tryParse(str(delivery['endsAt'] ?? order['scheduledEndAt']));
  if (start == null || end == null) return '';
  final vnStart = start.toUtc().add(const Duration(hours: 7));
  final vnEnd = end.toUtc().add(const Duration(hours: 7));
  String hour(DateTime time) => time.toIso8601String().substring(11, 16);
  return '${vnStart.day}/${vnStart.month} · ${hour(vnStart)} – ${hour(vnEnd)}';
}

class OrdersPage extends StatefulWidget {
  const OrdersPage({super.key, required this.shop, this.browse});
  final Shop shop;
  final VoidCallback? browse;
  @override
  State<OrdersPage> createState() => _OrdersPageState();
}

class _OrdersPageState extends State<OrdersPage> {
  late Future<List<Json>> orders;
  Future<List<Json>>? _inflight;
  int _generation = 0, _visibleCount = 20;
  String? _owner, _opening;
  String latestOrder = '', query = '';
  final search = TextEditingController();
  Timer? _searchTimer;
  OrderGroup filter = OrderGroup.all;
  @override
  void initState() {
    super.initState();
    orders = _request();
    latestOrder = orderId(widget.shop.lastOrder ?? {});
    widget.shop.addListener(_onShopChange);
  }

  Future<List<Json>> _request() => _inflight ??= _fetch();
  Future<List<Json>> _fetch() async {
    final generation = ++_generation;
    try {
      await widget.shop.api.prepareSession();
      final owner = widget.shop.api.currentSessionFingerprint;
      _owner = owner;
      final result = await widget.shop.api.orders();
      if (generation != _generation ||
          owner != widget.shop.api.currentSessionFingerprint)
        throw const ApiError(
            'Phiên mua hàng đã thay đổi. Hãy tải lại đơn hàng.',
            code: 'SESSION_CHANGED');
      return result;
    } finally {
      if (generation == _generation) _inflight = null;
    }
  }

  void _onShopChange() {
    if (!mounted) return;
    if (_owner != null && _owner != widget.shop.api.currentSessionFingerprint) {
      _generation++;
      _inflight = null;
      setState(() {
        orders = _request();
      });
      return;
    }
    final latest = orderId(widget.shop.lastOrder ?? {});
    if (latest.isNotEmpty && latest != latestOrder) {
      latestOrder = latest;
      unawaited(_reload());
    }
  }

  Future<void> _reload() async {
    if (!mounted) return;
    final next = _request();
    setState(() {
      orders = next;
    });
    try {
      await next;
    } catch (_) {}
  }

  @override
  void dispose() {
    _generation++;
    widget.shop.removeListener(_onShopChange);
    search.dispose();
    _searchTimer?.cancel();
    super.dispose();
  }

  void _clear() {
    _searchTimer?.cancel();
    search.clear();
    setState(() {
      query = '';
      filter = OrderGroup.all;
      _visibleCount = 20;
    });
  }

  Future<void> _open(Json order, {String? action}) async {
    if (_opening != null) return;
    final id = orderId(order);
    if (id.isEmpty || id.startsWith('LOCAL-')) return;
    setState(() => _opening = id);
    try {
      await Navigator.of(context).push<void>(MaterialPageRoute(
          builder: (_) => OrderDetailPage(
              shop: widget.shop,
              id: id,
              initial: order,
              initialAction: action)));
    } finally {
      if (mounted) {
        setState(() => _opening = null);
        await _reload();
      }
    }
  }

  void _browse() {
    final callback = widget.browse;
    if (callback != null)
      callback();
    else
      Navigator.of(context).popUntil((r) => r.isFirst);
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
      color: const Color(0xfffffcfc),
      child: FutureBuilder<List<Json>>(
          future: orders,
          builder: (context, snapshot) {
            final sameOwner = _owner == null ||
                _owner == widget.shop.api.currentSessionFingerprint;
            final loading =
                snapshot.connectionState != ConnectionState.done || !sameOwner;
            final all =
                sameOwner ? (snapshot.data ?? const <Json>[]) : const <Json>[];
            final visible = all
                .where((o) =>
                    filter.matches(o) &&
                    orderId(o).toUpperCase().contains(query))
                .toList();
            final failed = snapshot.hasError && !loading;
            return Column(children: [
              OrderHistoryHeader(shop: widget.shop),
              SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: Row(children: [
                    for (final option in OrderGroup.values)
                      Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                              label: Text(option.label),
                              labelStyle: TextStyle(
                                  fontSize: 12,
                                  fontWeight: filter == option
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                  color: filter == option ? brand : inkMuted),
                              selected: filter == option,
                              showCheckmark: false,
                              selectedColor: blush,
                              backgroundColor: Colors.white,
                              side: BorderSide(
                                  color: filter == option
                                      ? Colors.transparent
                                      : const Color(0xfff3e7ea)),
                              shape: const StadiumBorder(),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 7),
                              onSelected: (_) => setState(() {
                                    filter = option;
                                    _visibleCount = 20;
                                  })))
                  ])),
              Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                  child: TextField(
                      controller: search,
                      onChanged: (v) {
                        _searchTimer?.cancel();
                        _searchTimer =
                            Timer(const Duration(milliseconds: 180), () {
                          if (mounted)
                            setState(() {
                              query = v.trim().toUpperCase();
                              _visibleCount = 20;
                            });
                        });
                      },
                      decoration: InputDecoration(
                          hintText: 'Tìm mã đơn hàng',
                          hintStyle:
                              const TextStyle(fontSize: 13, color: inkMuted),
                          prefixIconConstraints:
                              const BoxConstraints(minWidth: 36, minHeight: 34),
                          prefixIcon: const Icon(Icons.search_rounded,
                              size: 20, color: inkMuted),
                          suffixIcon: search.text.isEmpty
                              ? null
                              : IconButton(
                                  tooltip: 'Xóa tìm kiếm',
                                  onPressed: _clear,
                                  icon: const Icon(Icons.close, size: 18)),
                          filled: true,
                          fillColor: Colors.white,
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                              vertical: 12, horizontal: 12),
                          enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide:
                                  const BorderSide(color: sakuraBorder)),
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12))))),
              Expanded(
                  child: RefreshIndicator(
                      onRefresh: _reload,
                      child: ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                          children: [
                            PendingOrderCard(shop: widget.shop),
                            if (loading) ...[
                              const OrderHistorySkeleton(),
                              const OrderHistorySkeleton()
                            ] else if (failed)
                              PurchaseEmpty('Chưa tải được đơn hàng.',
                                  icon: Icons.cloud_off_outlined,
                                  message: snapshot.error is ApiError
                                      ? (snapshot.error as ApiError).message
                                      : 'Kết nối chưa ổn định. Vui lòng thử lại.',
                                  action: OutlinedButton(
                                      onPressed: _reload,
                                      child: const Text('Tải lại đơn hàng')))
                            else if (visible.isEmpty)
                              OrderHistoryEmpty(
                                  isFiltered: filter != OrderGroup.all,
                                  isSearch: query.isNotEmpty,
                                  onAction: filter != OrderGroup.all ||
                                          query.isNotEmpty
                                      ? _clear
                                      : _browse)
                            else ...[
                              for (final order in visible.take(_visibleCount))
                                OrderHistoryCard(
                                    key: ValueKey(orderId(order)),
                                    order: order,
                                    shop: widget.shop,
                                    busy: _opening != null,
                                    onDetail: () => _open(order),
                                    onCancel: orderGroup(order) ==
                                                OrderGroup.pending &&
                                            orderCanCancel(order)
                                        ? () => _open(order, action: 'cancel')
                                        : null,
                                    onTrack:
                                        orderGroup(order) == OrderGroup.shipping
                                            ? () => _open(order)
                                            : null,
                                    onRebuy: [
                                              OrderGroup.delivered,
                                              OrderGroup.cancelled
                                            ].contains(orderGroup(order)) &&
                                            !widget.shop.checkoutLocked
                                        ? () => _open(order, action: 'rebuy')
                                        : null,
                                    onReview: orderGroup(order) ==
                                            OrderGroup.delivered
                                        ? () => _open(order, action: 'review')
                                        : null),
                              if (visible.length > _visibleCount)
                                TextButton(
                                    onPressed: () =>
                                        setState(() => _visibleCount += 20),
                                    child: const Text('Xem thêm đơn')),
                            ],
                            OrderSupportFooter(shop: widget.shop),
                          ]))),
            ]);
          }));
}

class _OrderThumbnail extends StatelessWidget {
  const _OrderThumbnail(this.line);
  final Json line;
  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: SizedBox(
          width: 42,
          height: 42,
          child: ProductImage(src: str(line['image'] ?? line['imageUrl'])),
        ),
      );
}

String orderDate(Object? value) {
  final date =
      DateTime.tryParse(str(value))?.toUtc().add(const Duration(hours: 7));
  if (date == null) return '';
  return '${date.day}/${date.month} · ${date.toIso8601String().substring(11, 16)}';
}

class OrderDetailPage extends StatefulWidget {
  const OrderDetailPage(
      {super.key,
      required this.shop,
      required this.id,
      this.initial,
      this.initialAction});
  final Shop shop;
  final String id;
  final Json? initial;
  final String? initialAction;
  @override
  State<OrderDetailPage> createState() => _OrderDetailPageState();
}

class _OrderDetailPageState extends State<OrderDetailPage>
    with WidgetsBindingObserver {
  Json? order;
  Timer? _poll;
  bool _refreshing = false;
  Json? support;
  bool loading = true;
  bool busy = false;
  String? error;
  String? supportError;
  StoreApi get api => widget.shop.api;
  String get path => orderPath(widget.id);

  @override
  void initState() {
    super.initState();
    order = widget.initial;
    WidgetsBinding.instance.addObserver(this);
    unawaited(_initialize());
    _poll =
        Timer.periodic(const Duration(seconds: 20), (_) => _refreshVisible());
  }

  Future<void> _initialize() async {
    await _reload();
    if (!mounted || error != null || order == null) return;
    switch (widget.initialAction) {
      case 'cancel':
        await _cancelOrder();
      case 'rebuy':
        if (orderIsClosed(order!)) await _rebuy();
      case 'review':
        if (orderIsClosed(order!) &&
            object(order!['statuses'])['order'] != 'cancelled')
          await _startReview();
    }
  }

  Future<void> _cancelOrder() async {
    if (busy || order == null || !orderCanCancel(order!)) return;
    final fulfillment = str(object(order!['statuses'])['fulfillment']);
    final immediate = fulfillment.isEmpty || fulfillment == 'unassigned';
    final reason =
        await _ask(immediate ? 'Hủy đơn hàng' : 'Yêu cầu hủy đơn', 'Lý do hủy');
    if (reason != null && mounted) await _post('cancel', {'reason': reason});
  }

  Future<void> _startReview() async {
    final lines = rows(order?['lines'] ?? order?['items'])
        .where((l) => str(l['productId']).isNotEmpty)
        .toList();
    if (lines.isEmpty) return;
    final selected = lines.length == 1
        ? lines.single
        : await showModalBottomSheet<Json>(
            context: context,
            builder: (c) => SafeArea(
                    child: ListView(shrinkWrap: true, children: [
                  const Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('Chọn sản phẩm để đánh giá',
                          style: TextStyle(
                              fontSize: 18, fontWeight: FontWeight.w700))),
                  for (final line in lines)
                    ListTile(
                        title: Text(_lineName(line)),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.pop(c, line))
                ])));
    if (selected != null && mounted) await _review(selected);
  }

  void _refreshVisible() {
    if (!mounted ||
        busy ||
        ModalRoute.of(context)?.isCurrent != true ||
        orderIsClosed(order ?? {})) return;
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (lifecycle == null || lifecycle == AppLifecycleState.resumed) {
      unawaited(_reload(includeSupport: false));
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshVisible();
  }

  @override
  void dispose() {
    _poll?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _reload({bool includeSupport = true}) async {
    if (_refreshing) return;
    _refreshing = true;
    try {
      final result = object(await api.request(path, buyer: true));
      if (mounted)
        setState(() {
          order = object(result['order'] ?? result);
          support = order;
          loading = false;
          error = null;
        });
    } catch (cause) {
      if (mounted)
        setState(() {
          error = cause.toString();
          loading = false;
        });
    } finally {
      _refreshing = false;
    }
    if (!includeSupport || !mounted) return;
    try {
      final result = object(await api.request('$path/support', buyer: true));
      if (mounted)
        setState(() {
          support = result;
          supportError = null;
        });
    } catch (cause) {
      if (mounted) setState(() => supportError = cause.toString());
    }
  }

  Future<void> _act(Future<void> Function() action) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action();
    } catch (cause) {
      if (mounted) setState(() => error = cause.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<String?> _ask(String title, String label, {int minLength = 2}) async {
    var value = '';
    return showDialog<String>(
        context: context,
        builder: (context) => StatefulBuilder(
              builder: (context, update) => AlertDialog(
                title: Text(title),
                content: TextField(
                    maxLines: 3,
                    maxLength: 500,
                    decoration: InputDecoration(labelText: label),
                    onChanged: (text) => update(() => value = text.trim())),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Quay lại')),
                  FilledButton(
                      onPressed: value.length < minLength
                          ? null
                          : () => Navigator.pop(context, value),
                      child: const Text('Gửi yêu cầu')),
                ],
              ),
            ));
  }

  Future<void> _post(String endpoint, Json payload) => _act(() async {
        try {
          final result = object(await api.request('$path/$endpoint',
              body: payload, key: requestKey(), buyer: true));
          if (mounted && orderId(result) == widget.id) {
            setState(() => order = result);
          }
          await _reload();
        } on ApiError catch (cause) {
          if (cause.status == 409 ||
              cause.code == 'NETWORK_ERROR' ||
              cause.code == 'TIMEOUT') {
            await _reload();
          }
          rethrow;
        }
      });

  Future<void> _confirmReceipt() async {
    final accepted = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
              title: const Text('Xác nhận đã nhận hàng'),
              content:
                  const Text('Xác nhận sau khi bạn đã nhận và kiểm tra đơn.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Quay lại')),
                FilledButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('Xác nhận')),
              ],
            ));
    if (accepted == true && mounted) await _post('confirm-receipt', {});
  }

  Future<void> _rebuy() => _act(() async {
        final result = object(
            await api.request('$path/rebuy-preview', body: {}, buyer: true));
        final lines = rows(result['lines']);
        if (!mounted) return;
        final accepted = await showDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
                  title: const Text('Mua lại sản phẩm'),
                  content: SizedBox(
                      width: 360,
                      child: SingleChildScrollView(
                          child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (lines.isEmpty)
                            const Text('Không có sản phẩm để mua lại.'),
                          for (final line in lines)
                            ListTile(
                                contentPadding: EdgeInsets.zero,
                                title: Text(str(line['name'])),
                                subtitle: Text(
                                    'Cần ${line['requestedQty'] ?? line['quantity'] ?? 0} · Còn ${line['availableStock'] ?? 0}'),
                                trailing: Text(
                                    vnd(integer(line['currentPriceVnd'])))),
                        ],
                      ))),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Đóng')),
                    if (lines.isNotEmpty)
                      FilledButton(
                          onPressed: () => Navigator.pop(context, true),
                          child: const Text('Thêm món còn hàng')),
                  ],
                ));
        if (accepted != true) return;
        final count = await widget.shop.addRebuy(lines);
        if (mounted)
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text(
            count > 0
                ? 'Đã thêm $count phần vào giỏ.'
                : 'Không có món đủ tồn để thêm.',
          )));
      });

  String _lineName(Json line) {
    final name = str(line['name'] ?? line['productName']);
    if (name.isNotEmpty) return name;
    return widget.shop.product(str(line['productId']))?.name ??
        str(line['productId']);
  }

  Future<void> _return(Json line) async {
    final delivered = object(line['fulfilled']);
    final refunded = object(line['refund']);
    final remaining = integer(delivered['qty'] ?? line['quantity']) -
        integer(refunded['refundedQty']);
    if (remaining < 1) return;
    var reason = 'wrong_item';
    var quantity = 1;
    var method = 'refund_only';
    var note = '';
    final result = await showDialog<Json>(
      context: context,
      builder: (context) => StatefulBuilder(
          builder: (context, update) => AlertDialog(
                title: const Text('Đổi trả hoặc hoàn tiền'),
                content: SingleChildScrollView(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Align(
                      alignment: Alignment.centerLeft,
                      child: Text(_lineName(line))),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: reason,
                    decoration: const InputDecoration(labelText: 'Lý do'),
                    items: const [
                      DropdownMenuItem(
                          value: 'wrong_item', child: Text('Giao sai món')),
                      DropdownMenuItem(
                          value: 'damaged_spoiled',
                          child: Text('Hàng hư hoặc hỏng')),
                      DropdownMenuItem(
                          value: 'missing_item', child: Text('Thiếu sản phẩm')),
                      DropdownMenuItem(
                          value: 'weight_shortage',
                          child: Text('Thiếu trọng lượng')),
                    ],
                    onChanged: (value) =>
                        update(() => reason = value ?? reason),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: method,
                    decoration:
                        const InputDecoration(labelText: 'Phương án mong muốn'),
                    items: const [
                      DropdownMenuItem(
                          value: 'refund_only', child: Text('Hoàn tiền')),
                      DropdownMenuItem(
                          value: 'redelivery_replacement',
                          child: Text('Giao bù hoặc đổi món')),
                      DropdownMenuItem(
                          value: 'return_and_refund',
                          child: Text('Trả hàng và hoàn tiền')),
                    ],
                    onChanged: (value) =>
                        update(() => method = value ?? method),
                  ),
                  Row(children: [
                    const Expanded(child: Text('Số lượng')),
                    IconButton(
                        tooltip: 'Giảm số lượng',
                        icon: const Icon(Icons.remove),
                        onPressed: quantity > 1
                            ? () => update(() => quantity--)
                            : null),
                    Text('$quantity'),
                    IconButton(
                        tooltip: 'Tăng số lượng',
                        icon: const Icon(Icons.add),
                        onPressed: quantity < remaining
                            ? () => update(() => quantity++)
                            : null),
                  ]),
                  TextField(
                      maxLines: 2,
                      maxLength: 500,
                      decoration:
                          const InputDecoration(labelText: 'Mô tả thêm'),
                      onChanged: (value) => note = value.trim()),
                ])),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Quay lại')),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, {
                            'returnType': method,
                            'reasonCategory': reason,
                            'customerNote': note,
                            'items': [
                              {
                                'orderItemId':
                                    str(line['lineId'] ?? line['id']),
                                'claimedQty': quantity
                              }
                            ],
                          }),
                      child: const Text('Gửi yêu cầu')),
                ],
              )),
    );
    if (result != null && mounted) await _post('returns', result);
  }

  Future<void> _review(Json line) async {
    var rating = 5;
    var comment = '';
    final body = await showDialog<Json>(
        context: context,
        builder: (context) => StatefulBuilder(
              builder: (context, update) => AlertDialog(
                title: Text('Đánh giá ${_lineName(line)}'),
                content: Column(mainAxisSize: MainAxisSize.min, children: [
                  DropdownButton<int>(
                      value: rating,
                      onChanged: (value) => update(() => rating = value ?? 5),
                      items: [
                        for (var star = 1; star <= 5; star++)
                          DropdownMenuItem(
                              value: star, child: Text('$star sao'))
                      ]),
                  TextField(
                      maxLines: 3,
                      maxLength: 500,
                      decoration: const InputDecoration(labelText: 'Nhận xét'),
                      onChanged: (value) =>
                          update(() => comment = value.trim())),
                ]),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Đóng')),
                  FilledButton(
                      onPressed: comment.isEmpty
                          ? null
                          : () => Navigator.pop(context, {
                                'productId': line['productId'],
                                'rating': rating,
                                'comment': comment,
                              }),
                      child: const Text('Gửi đánh giá')),
                ],
              ),
            ));
    if (body == null || !mounted) return;
    await _post('reviews', body);
    if (mounted && error == null)
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Đã gửi đánh giá.')));
  }

  @override
  Widget build(BuildContext context) {
    final data = order;
    final statuses = object(data?['statuses']);
    final orderState = str(statuses['order'] ?? data?['status']);
    final fulfillment = str(statuses['fulfillment']);
    final done = orderState == 'completed' || fulfillment == 'delivered';
    final canConfirmReceipt =
        orderState == 'confirmed' && fulfillment == 'delivered';
    final canCancel = orderCanCancel(data ?? {});
    final immediateCancel = fulfillment == 'unassigned' || fulfillment.isEmpty;
    final lines = rows(data?['lines'] ?? data?['items']);
    final confirmedRecipient = object(data?['recipient'] ?? data?['customer']);
    final amounts = object(data?['amounts']);
    final agreed = object(amounts['agreed']);
    final fulfilled = object(amounts['fulfilled']);
    final settlement = object(amounts['settlement']);
    final showActual = fulfilled['payableVnd'] != null &&
        fulfillment != 'unassigned' &&
        orderState != 'cancelled';
    final pendingConfirmations = rows(data?['pendingConfirmations'] ??
            data?['confirmations'] ??
            data?['customerConfirmations'])
        .where((proposal) => ['pending', 'open', 'awaiting_customer']
            .contains(proposal['status']));
    final tickets = rows(support?['tickets']);
    final returns = rows(support?['returns']);
    const bgBand = Color(0xfff4f2f3);
    const hairline = Color(0xffece7e9);
    const charcoal = Color(0xff231c1e);
    const subText = Color(0xff756b6e);
    final supportPhone = widget.shop.catalog?.supportPhone ?? '0906 50 01 04';

    return Scaffold(
      backgroundColor: bgBand,
      appBar: AppBar(
        title: const Text('Chi tiết đơn hàng',
            style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700)),
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: hairline),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: RefreshIndicator(
            color: brand,
            onRefresh: _reload,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(bottom: 28),
              children: [
                if (loading)
                  const LinearProgressIndicator(
                      value: 0.5,
                      minHeight: 2,
                      color: brand,
                      backgroundColor: blush),
                if (error != null) ...[
                  Container(
                    color: Colors.white,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    child: Row(
                      children: [
                        Expanded(
                            child: Text(error!,
                                style: const TextStyle(
                                    fontSize: 13.5, color: brand))),
                        TextButton(
                            onPressed: _reload, child: const Text('Thử lại')),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                if (data != null) ...[
                  _tracking(data),
                  for (final proposal in pendingConfirmations) ...[
                    const SizedBox(height: 8),
                    _confirmation(proposal),
                  ],
                  if (confirmedRecipient.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Container(
                      color: Colors.white,
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text('Thông tin nhận hàng',
                              style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: subText)),
                          const SizedBox(height: 8),
                          Text(
                            [
                              confirmedRecipient['name'],
                              confirmedRecipient['phone']
                            ]
                                .map(str)
                                .where((text) => text.isNotEmpty)
                                .join(' · '),
                            style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w600,
                                color: charcoal),
                          ),
                          if (str(confirmedRecipient['address']).isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Text(
                              str(confirmedRecipient['address']),
                              style: const TextStyle(
                                  fontSize: 13, height: 1.4, color: subText),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                  if (lines.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Material(
                      color: Colors.white,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
                            child: Text(
                              'Món trong đơn (${lines.length})',
                              style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: subText),
                            ),
                          ),
                          for (var i = 0; i < lines.length; i++) ...[
                            if (i > 0)
                              const Divider(
                                  height: 1,
                                  indent: 16,
                                  endIndent: 16,
                                  color: hairline),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 16, vertical: 12),
                              child: _orderLine(lines[i],
                                  done: done, showActual: showActual),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Container(
                    color: Colors.white,
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('Thanh toán',
                                style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: subText)),
                            if (statuses['payment'] != null)
                              Text(
                                statusLabel(statuses['payment']),
                                style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: subText),
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        if (agreed['payableVnd'] != null)
                          _OrderAmount(
                              'Tổng lúc đặt', integer(agreed['payableVnd'])),
                        if (showActual)
                          _OrderAmount(
                            done ||
                                    ['packed', 'out_for_delivery']
                                        .contains(fulfillment)
                                ? 'Tổng theo hàng thực giao'
                                : 'Tổng sau điều chỉnh',
                            integer(fulfilled['payableVnd']),
                          ),
                        if (settlement.isNotEmpty) ...[
                          _OrderAmount('Đã thu', integer(settlement['paidVnd'])),
                          if (integer(settlement['refundedVnd']) > 0)
                            _OrderAmount(
                                'Đã hoàn', integer(settlement['refundedVnd'])),
                        ],
                        if (settlement['collectMoreDueVnd'] != null &&
                            !done &&
                            orderState != 'cancelled') ...[
                          const Divider(height: 18, color: hairline),
                          _OrderAmount('COD còn phải trả',
                              integer(settlement['collectMoreDueVnd']),
                              highlight: true),
                        ],
                        if (integer(settlement['refundDueVnd']) > 0) ...[
                          const Divider(height: 18, color: hairline),
                          _OrderAmount('Số tiền chờ hoàn',
                              integer(settlement['refundDueVnd']),
                              highlight: true),
                        ],
                        if (agreed.isEmpty)
                          _OrderAmount('Tổng tiền', orderAmount(data),
                              highlight: true),
                      ],
                    ),
                  ),
                  if (supportError != null ||
                      tickets.isNotEmpty ||
                      returns.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Material(
                      color: Colors.white,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Text('Hỗ trợ và đổi trả',
                                style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: subText)),
                            if (supportError != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(supportError!,
                                    style: const TextStyle(fontSize: 13)),
                              ),
                            for (final ticket in tickets)
                              ListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                title: Text(
                                    str(ticket['subject'] ?? ticket['id']),
                                    style: const TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w500)),
                                subtitle: Text(statusLabel(ticket['status']),
                                    style: const TextStyle(
                                        fontSize: 12, color: subText)),
                              ),
                            for (final returned in returns)
                              ListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                title: Text('Đổi trả ${str(returned['id'])}',
                                    style: const TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w500)),
                                subtitle: Text(
                                  switch (returned['status']) {
                                    'approved' => 'Đã duyệt hoàn',
                                    'completed' || 'refunded' => 'Đã hoàn tiền',
                                    _ => statusLabel(returned['status']),
                                  },
                                  style: const TextStyle(
                                      fontSize: 12, color: subText),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Material(
                    color: Colors.white,
                    child: ListTile(
                      dense: true,
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 2),
                      leading: const Icon(Icons.phone_outlined,
                          size: 20, color: charcoal),
                      title: Text('Hotline cửa hàng · $supportPhone',
                          style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w500,
                              color: charcoal)),
                      trailing: const Text('Sao chép',
                          style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: brand)),
                      onTap: () async {
                        await Clipboard.setData(
                            ClipboardData(text: supportPhone));
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                                content:
                                    Text('Đã sao chép Hotline $supportPhone')),
                          );
                        }
                      },
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: data == null
          ? null
          : Container(
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: hairline)),
              ),
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                  child: Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton(
                        onPressed: busy
                            ? null
                            : () async {
                                final message = await _ask(
                                    'Liên hệ hỗ trợ', 'Nội dung cần hỗ trợ',
                                    minLength: 5);
                                if (message != null && mounted) {
                                  await _post('tickets', {
                                    'category': 'other',
                                    'subject': 'Hỗ trợ đơn ${widget.id}',
                                    'description': message,
                                  });
                                }
                              },
                        style: OutlinedButton.styleFrom(
                          foregroundColor: charcoal,
                          side: const BorderSide(color: Color(0xffe0d9dc)),
                          minimumSize: const Size(0, 42),
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                        child: const Text('Cần hỗ trợ',
                            style: TextStyle(
                                fontSize: 13, fontWeight: FontWeight.w600)),
                      ),
                      if (canCancel)
                        OutlinedButton(
                          onPressed: busy ? null : _cancelOrder,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: charcoal,
                            side: const BorderSide(color: Color(0xffe0d9dc)),
                            minimumSize: const Size(0, 42),
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                          child: Text(
                            immediateCancel ? 'Hủy đơn' : 'Yêu cầu hủy',
                            style: const TextStyle(
                                fontSize: 13, fontWeight: FontWeight.w600),
                          ),
                        ),
                      if (canConfirmReceipt)
                        FilledButton(
                          onPressed: busy ? null : _confirmReceipt,
                          style: FilledButton.styleFrom(
                            elevation: 0,
                            backgroundColor: brand,
                            foregroundColor: Colors.white,
                            minimumSize: const Size(0, 42),
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                          child: const Text('Đã nhận hàng',
                              style: TextStyle(
                                  fontSize: 13, fontWeight: FontWeight.w600)),
                        ),
                      FilledButton(
                        onPressed: busy ? null : _rebuy,
                        style: FilledButton.styleFrom(
                          elevation: 0,
                          backgroundColor: (done || orderState == 'cancelled')
                              ? brand
                              : const Color(0xfffff2f5),
                          foregroundColor: (done || orderState == 'cancelled')
                              ? Colors.white
                              : brand,
                          side: (done || orderState == 'cancelled')
                              ? BorderSide.none
                              : const BorderSide(color: Color(0xfff0ccd5)),
                          minimumSize: const Size(0, 42),
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                        child: const Text('Mua lại',
                            style: TextStyle(
                                fontSize: 13, fontWeight: FontWeight.w600)),
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }

  Widget _orderLine(Json line, {required bool done, required bool showActual}) {
    final details = object(line['fulfilled']);
    final agreed = object(line['agreed']);
    final qty = (showActual ? details['qty'] : null) ??
        line['quantity'] ??
        agreed['qty'];
    final total =
        (showActual ? details['lineTotalVnd'] : null) ?? agreed['lineTotalVnd'];
    final subtitle = [
      str(line['unit'] ?? line['saleMode']),
      if (qty != null) '× $qty',
      if (integer(details['actualGrams']) > 0)
        'Thực cân ${integer(details['actualGrams'])} g',
      if (details['resolution'] == 'removed') 'Đã bỏ phần thiếu',
    ].where((text) => text.isNotEmpty).join(' · ');
    final productId = str(line['productId']);
    final matchedProduct =
        productId.isEmpty ? null : widget.shop.product(productId);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      InkWell(
        onTap: matchedProduct == null
            ? null
            : () => Navigator.push<void>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ProductPage(
                      shop: widget.shop,
                      product: matchedProduct,
                    ),
                  ),
                ),
        child: Row(children: [
          _OrderThumbnail(line),
          const SizedBox(width: 12),
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                _lineName(line),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Color(0xff231c1e)),
              ),
              if (subtitle.isNotEmpty) ...[
                const SizedBox(height: 3),
                Text(subtitle,
                    style: const TextStyle(
                        fontSize: 12.5, color: Color(0xff756b6e))),
              ],
            ]),
          ),
          if (total is num) ...[
            const SizedBox(width: 10),
            Text(
              vnd(total.toInt()),
              style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: Color(0xff231c1e)),
            ),
          ],
        ]),
      ),
      if (done)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Wrap(spacing: 8, children: [
            if (str(line['lineId'] ?? line['id']).isNotEmpty &&
                integer(details['qty'] ?? line['quantity']) >
                    integer(object(line['refund'])['refundedQty']))
              TextButton(
                  onPressed: busy ? null : () => _return(line),
                  child: const Text('Đổi trả / hoàn tiền')),
            if (productId.isNotEmpty)
              TextButton(
                  onPressed: busy ? null : () => _review(line),
                  child: const Text('Đánh giá')),
          ]),
        ),
    ]);
  }

  Widget _tracking(Json data) {
    final states = object(data['statuses']);
    final status = str(states['order'] ?? data['status']);
    final fulfillment = str(states['fulfillment']);
    final paymentStatus = str(states['payment']).toLowerCase();
    final paymentMethod = str(data['paymentMethod']).toLowerCase();
    final isBankTransfer = paymentMethod == 'bank_transfer' ||
        paymentMethod == 'vietqr' ||
        paymentMethod == 'vietqr_sepay';
    final payableAmount = orderAmount(data);
    final pickup = data['fulfillmentMethod'] == 'counter_pickup';
    final events = rows(data['history']);
    final shipment = rows(data['shipments']).firstOrNull;
    final supportPhone = widget.shop.catalog?.supportPhone ?? '0906 50 01 04';
    const stepLabels = [
      'Đã xác nhận',
      'Đang soạn hàng tại 35 Đường 22/8',
      'Shipper đang giao',
      'Hoàn tất',
    ];
    final activeStep = switch (status) {
      'completed' => 3,
      'confirmed' => switch (fulfillment) {
          'delivered' => 3,
          'out_for_delivery' || 'delivery_failed' => 2,
          'picking' || 'packed' => 1,
          _ => 0,
        },
      _ => 0,
    };

    return Material(
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: Text(
                widget.id,
                style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xff756b6e)),
              ),
            ),
            InkWell(
              onTap: () => copyOrderCode(context, widget.id),
              borderRadius: BorderRadius.circular(6),
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.copy_outlined,
                        size: 14, color: Color(0xff756b6e)),
                    SizedBox(width: 4),
                    Text('Sao chép',
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Color(0xff756b6e))),
                  ],
                ),
              ),
            ),
          ]),
          const SizedBox(height: 6),
          Text(
            orderStatus(data),
            style: const TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.2,
              color: Color(0xff231c1e),
            ),
          ),
          const SizedBox(height: 3),
          Text(
            [
              pickup ? 'Nhận tại quầy' : 'Giao tận nơi',
              if (orderWindow(data).isNotEmpty) orderWindow(data),
            ].join(' · '),
            style: const TextStyle(fontSize: 13, color: Color(0xff756b6e)),
          ),
          if (status == 'cancel_requested')
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text('Cửa hàng đang xem xét yêu cầu hủy của bạn.',
                  style: TextStyle(fontSize: 13, color: brand)),
            ),
          if (fulfillment == 'delivery_failed')
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text(
                  'Liên hệ hỗ trợ để cập nhật địa chỉ hoặc hẹn giao lại.',
                  style: TextStyle(fontSize: 13, color: brand)),
            ),
          if (status != 'cancelled') ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
              decoration: BoxDecoration(
                color: const Color(0xfffaf8f9),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xffece7e9)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < stepLabels.length; i++)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Column(
                          children: [
                            Container(
                              width: 18,
                              height: 18,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: i <= activeStep
                                    ? (i == 3 && activeStep == 3
                                        ? const Color(0xff16794f)
                                        : brand)
                                    : const Color(0xffe5dfe1),
                              ),
                              child: Icon(
                                i < activeStep || (i == 3 && activeStep == 3)
                                    ? Icons.check_rounded
                                    : Icons.circle,
                                size: i < activeStep || (i == 3 && activeStep == 3)
                                    ? 12
                                    : 7,
                                color: i <= activeStep
                                    ? Colors.white
                                    : const Color(0xffb5abae),
                              ),
                            ),
                            if (i < stepLabels.length - 1)
                              Container(
                                width: 2,
                                height: 18,
                                color: i < activeStep
                                    ? brand
                                    : const Color(0xffe5dfe1),
                              ),
                          ],
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(top: 1, bottom: 8),
                            child: Text(
                              stepLabels[i],
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: i == activeStep
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: i <= activeStep
                                    ? const Color(0xff231c1e)
                                    : const Color(0xff8e8386),
                              ),
                            ),
                          ),
                        ),
                        if (i == activeStep)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xfffff0f3),
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: Text(
                              'Bước ${i + 1}/4',
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: brand,
                              ),
                            ),
                          ),
                      ],
                    ),
                  const Divider(height: 14, color: Color(0xffece7e9)),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () {
                            Clipboard.setData(
                                ClipboardData(text: supportPhone));
                            showAppToast(
                              context,
                              message: 'Đã sao chép Hotline $supportPhone',
                              icon: Icons.phone_outlined,
                            );
                          },
                          icon: const Icon(Icons.phone_outlined, size: 15),
                          label: const Text('Gọi cửa hàng',
                              style: TextStyle(fontSize: 12)),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xff231c1e),
                            side: const BorderSide(color: Color(0xffe4dde0)),
                            minimumSize: const Size(0, 34),
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () {
                            final msg =
                                'Chào Konni Mart Cam Ranh, mình cần hỗ trợ đơn ${widget.id}';
                            Clipboard.setData(ClipboardData(text: msg));
                            showAppToast(
                              context,
                              message:
                                  'Đã sao chép tin nhắn Zalo ($supportPhone)',
                              icon: Icons.chat_bubble_outline_rounded,
                            );
                          },
                          icon: const Icon(Icons.chat_bubble_outline_rounded,
                              size: 15),
                          label: const Text('Nhắn Zalo',
                              style: TextStyle(fontSize: 12)),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: brand,
                            side: const BorderSide(color: Color(0xfff1c5cf)),
                            minimumSize: const Size(0, 34),
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8)),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
          if (isBankTransfer &&
              paymentStatus != 'paid' &&
              status != 'cancelled' &&
              payableAmount > 0) ...[
            const SizedBox(height: 12),
            _VietQrPaymentCard(
              orderId: widget.id,
              amount: payableAmount,
              order: data,
              shop: widget.shop,
              onCheckPaid: _reload,
            ),
          ],
          if (paymentMethod == 'momo' &&
              paymentStatus != 'paid' &&
              status != 'cancelled' &&
              payableAmount > 0) ...[
            const SizedBox(height: 12),
            _MoMoPaymentCard(
              orderId: widget.id,
              amount: payableAmount,
              shop: widget.shop,
              onCheckPaid: _reload,
            ),
          ],
          if (shipment != null &&
              (str(shipment['carrier']).isNotEmpty ||
                  str(shipment['trackingCode']).isNotEmpty)) ...[
            const Divider(height: 20, color: Color(0xffece7e9)),
            if (str(shipment['carrier']).isNotEmpty)
              Text(str(shipment['carrier']),
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w600)),
            if (str(shipment['trackingCode']).isNotEmpty)
              Row(children: [
                Expanded(
                    child: Text('Mã vận đơn · ${shipment['trackingCode']}',
                        style: const TextStyle(
                            fontSize: 13, color: Color(0xff756b6e)))),
                IconButton(
                    tooltip: 'Sao chép mã vận đơn',
                    icon: const Icon(Icons.copy_outlined, size: 18),
                    onPressed: () async {
                      await Clipboard.setData(
                          ClipboardData(text: str(shipment['trackingCode'])));
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Đã sao chép mã vận đơn')),
                        );
                      }
                    }),
              ]),
          ],
          const Divider(height: 18, color: Color(0xffece7e9)),
          ExpansionTile(
            shape: const Border(),
            title: const Text('Lịch sử xử lý',
                style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xff231c1e))),
            tilePadding: EdgeInsets.zero,
            childrenPadding: const EdgeInsets.only(bottom: 10),
            children: [
              if (status != 'cancelled') OrderTrackingTimeline(order: data),
              if (events.isNotEmpty) ...[
                const Divider(height: 16, color: Color(0xffece7e9)),
                for (final event in events.reversed)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      statusLabel(event['status'] == 'confirmed' &&
                              !['', 'unassigned']
                                  .contains(str(event['fulfillment']))
                          ? event['fulfillment']
                          : event['status']),
                      style: const TextStyle(
                          fontSize: 13, fontWeight: FontWeight.w500),
                    ),
                    subtitle: Text(
                      [
                        if (orderDate(event['at']).isNotEmpty)
                          orderDate(event['at']),
                        if (str(event['reason']).isNotEmpty)
                          str(event['reason']),
                      ].join(' · '),
                      style: const TextStyle(
                          fontSize: 12, color: Color(0xff756b6e)),
                    ),
                  ),
              ],
            ],
          ),
        ]),
      ),
    );
  }

  Widget _confirmation(Json proposal) {
    final id = str(proposal['id'] ?? proposal['confirmationId']);
    final type = str(proposal['kind'] ??
        proposal['type'] ??
        proposal['proposalType'] ??
        proposal['confirmationType']);
    final weight = type == 'weight_variance';
    final supported = weight || type == 'substitution';
    final payload = object(proposal['proposalPayload']);
    final oldPayable = proposal['previousPayableVnd'];
    final newPayable = proposal['proposedPayableVnd'];
    final canConfirm = supported &&
        oldPayable is num &&
        newPayable is num &&
        (weight
            ? integer(payload['actualGrams']) > 0
            : str(payload['proposedProductName']).isNotEmpty);
    final line = rows(order?['lines'])
        .where((row) => row['lineId'] == proposal['orderItemId'])
        .firstOrNull;
    final mustHave = line?['isMustHave'] == true;
    final expired = DateTime.tryParse(str(proposal['expiresAt']))
            ?.isBefore(DateTime.now()) ==
        true;
    return PurchasePanel(
      color: purchaseTint,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(weight ? 'Xác nhận thực cân' : 'Xác nhận món thay thế',
            style: Theme.of(context).textTheme.titleMedium),
        if (str(proposal['message']).isNotEmpty) Text(str(proposal['message'])),
        if (str(payload['originalProductName']).isNotEmpty)
          Text(str(payload['originalProductName'])),
        if (weight && integer(payload['actualGrams']) > 0)
          Text(
              'Đã đặt ${payload['orderedGrams']} g · Thực cân ${payload['actualGrams']} g'),
        if (!weight && str(payload['proposedProductName']).isNotEmpty)
          Text('Thay bằng ${payload['proposedProductName']}'),
        if (oldPayable is num && newPayable is num)
          Text(
              'Tổng tiền: ${vnd(integer(oldPayable))} → ${vnd(integer(newPayable))}'),
        if (!canConfirm)
          const Text(
              'Chưa đủ thông tin để xác nhận. Liên hệ cửa hàng để được hỗ trợ.'),
        if (expired)
          const Text('Đã hết thời hạn phản hồi.')
        else if (id.isNotEmpty && canConfirm)
          Wrap(spacing: 8, children: [
            FilledButton(
                onPressed: busy
                    ? null
                    : () => _post(
                            'confirmations/${Uri.encodeComponent(id)}/respond',
                            {
                              'decision': weight
                                  ? 'accept_weight'
                                  : 'accept_substitution',
                            }),
                child: const Text('Đồng ý')),
            OutlinedButton(
                onPressed: busy
                    ? null
                    : () => _post(
                            'confirmations/${Uri.encodeComponent(id)}/respond',
                            {
                              'decision': mustHave ? 'reject' : 'remove_item',
                            }),
                child: Text(
                    mustHave ? 'Từ chối, nhờ cửa hàng liên hệ' : 'Bỏ món')),
          ]),
      ]),
    );
  }
}

/// Dynamic 1-tap VietQR payment card (auto-filled amount & transfer note).
class _VietQrPaymentCard extends StatelessWidget {
  const _VietQrPaymentCard({
    required this.orderId,
    required this.amount,
    required this.order,
    required this.shop,
    this.onCheckPaid,
  });

  final String orderId;
  final int amount;
  final Json order;
  final Shop shop;
  final Future<void> Function()? onCheckPaid;

  @override
  Widget build(BuildContext context) {
    final qrCfg = object(order['vietqr'] ?? order['bankTransfer']);
    final catalogQr = shop.catalog?.vietqr ?? const <String, dynamic>{};
    final cmsQr = object(shop.catalog?.cms['vietqr']);
    final bankBin =
        str(qrCfg['bankBin'] ?? catalogQr['bankBin'] ?? cmsQr['bankBin'])
                .isNotEmpty
            ? str(qrCfg['bankBin'] ?? catalogQr['bankBin'] ?? cmsQr['bankBin'])
            : '970436'; // Vietcombank default BIN
    final accountNo =
        str(qrCfg['accountNo'] ?? catalogQr['accountNo'] ?? cmsQr['accountNo'])
                .isNotEmpty
            ? str(qrCfg['accountNo'] ??
                catalogQr['accountNo'] ??
                cmsQr['accountNo'])
            : '0906500104';
    final accountName = str(qrCfg['accountName'] ??
                catalogQr['accountName'] ??
                cmsQr['accountName'])
            .isNotEmpty
        ? str(qrCfg['accountName'] ??
            catalogQr['accountName'] ??
            cmsQr['accountName'])
        : 'KONNI MART CAM RANH';
    final prefix = str(catalogQr['transferPrefix']).isNotEmpty
        ? str(catalogQr['transferPrefix'])
        : 'KONNI';
    final addInfo = str(qrCfg['transferContent']).isNotEmpty
        ? str(qrCfg['transferContent'])
        : '$prefix${orderId.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').toUpperCase()}';
    final qrUrl = str(qrCfg['qrUrl']).isNotEmpty
        ? str(qrCfg['qrUrl'])
        : 'https://qr.sepay.vn/img'
            '?acc=${Uri.encodeQueryComponent(accountNo)}'
            '&bank=${Uri.encodeQueryComponent(bankBin)}'
            '&amount=$amount'
            '&des=${Uri.encodeQueryComponent(addInfo)}'
            '&template=compact';

    return Material(
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xfffaf8f9),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xffece7e9)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Row(
                children: [
                  Icon(Icons.qr_code_2_rounded, size: 18, color: brand),
                  SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Thanh toán VietQR 1 chạm',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xff231c1e),
                      ),
                    ),
                  ),
                  Text(
                    'Tự điền số tiền',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Color(0xff16794f),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Center(
                child: Container(
                  width: 192,
                  height: 192,
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xffe6dfe1)),
                  ),
                  child: ProductImage(src: qrUrl, fit: BoxFit.contain),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Số tiền: ${vnd(amount)} · Nội dung: $addInfo',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: Color(0xff231c1e),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'Chủ TK: $accountName · STK: $accountNo',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 11.5, color: Color(0xff756b6e)),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: qrUrl));
                        showDialog<void>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: const Text('Mã VietQR thanh toán'),
                            content: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                SizedBox(
                                  width: 240,
                                  height: 240,
                                  child: ProductImage(
                                      src: qrUrl, fit: BoxFit.contain),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'Chụp màn hình hoặc lưu ảnh QR này để quét bằng app ngân hàng.\nSố tiền: ${vnd(amount)}\nNội dung: $addInfo',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(fontSize: 12.5),
                                ),
                              ],
                            ),
                            actions: [
                              FilledButton(
                                onPressed: () => Navigator.pop(ctx),
                                style: FilledButton.styleFrom(
                                    backgroundColor: brand),
                                child: const Text('Đóng'),
                              ),
                            ],
                          ),
                        );
                      },
                      icon: const Icon(Icons.download_outlined, size: 15),
                      label: const Text('Lưu mã QR',
                          style: TextStyle(fontSize: 12)),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xff231c1e),
                        side: const BorderSide(color: Color(0xffe4dde0)),
                        minimumSize: const Size(0, 36),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: addInfo));
                        showAppToast(
                          context,
                          message:
                              'Đã sao chép nội dung "$addInfo" — mở app ngân hàng để quét QR',
                          icon: Icons.account_balance_outlined,
                        );
                      },
                      icon: const Icon(Icons.account_balance_outlined, size: 15),
                      label: const Text('Mở app ngân hàng',
                          style: TextStyle(fontSize: 12)),
                      style: FilledButton.styleFrom(
                        backgroundColor: brand,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        minimumSize: const Size(0, 36),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                  ),
                ],
              ),
              if (onCheckPaid != null) ...[
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: () async {
                    await onCheckPaid!();
                    if (context.mounted) {
                      showAppToast(
                        context,
                        message: 'Đã kiểm tra trạng thái thanh toán đơn $orderId',
                        icon: Icons.refresh_rounded,
                      );
                    }
                  },
                  icon: const Icon(Icons.refresh_rounded, size: 16),
                  label: const Text('Tôi đã chuyển khoản — Kiểm tra ngay'),
                  style: TextButton.styleFrom(
                    foregroundColor: const Color(0xff16794f),
                    textStyle: const TextStyle(
                        fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// MoMo Payment Card (calls POST /orders/:id/momo-create for real Gateway v2 or quick-transfer).
class _MoMoPaymentCard extends StatefulWidget {
  const _MoMoPaymentCard({
    required this.orderId,
    required this.amount,
    required this.shop,
    this.onCheckPaid,
  });

  final String orderId;
  final int amount;
  final Shop shop;
  final Future<void> Function()? onCheckPaid;

  @override
  State<_MoMoPaymentCard> createState() => _MoMoPaymentCardState();
}

class _MoMoPaymentCardState extends State<_MoMoPaymentCard> {
  static const _momoPink = Color(0xffa50064);
  Json? _session;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_createSession());
  }

  Future<void> _createSession() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = object(await widget.shop.api.request(
        '/orders/${Uri.encodeComponent(widget.orderId)}/momo-create',
        buyer: true,
        body: const {},
      ));
      if (mounted) {
        setState(() {
          _session = res;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Đang dùng thông tin chuyển nhanh MoMo.';
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = _session ?? const <String, dynamic>{};
    final mode = str(s['mode']);
    final payUrl = str(s['payUrl']).isNotEmpty ? str(s['payUrl']) : str(s['deeplink']);
    final momoPhone = str(s['momoPhone']).isNotEmpty ? str(s['momoPhone']) : '0906500104';
    final transferContent = str(s['transferContent']).isNotEmpty
        ? str(s['transferContent'])
        : 'KONNI${widget.orderId.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').toUpperCase()}';

    return Material(
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xfffdf5f9),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xfff1cde0)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      color: _momoPink,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    alignment: Alignment.center,
                    child: const Text(
                      'M',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w800),
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Thanh toán qua Ví MoMo',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xff231c1e),
                      ),
                    ),
                  ),
                  Text(
                    mode == 'momo_api' ? 'Cổng MoMo' : 'Chuyển nhanh',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: _momoPink,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (_loading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: LinearProgressIndicator(
                      minHeight: 2, color: _momoPink),
                )
              else ...[
                Text(
                  'Số tiền: ${vnd(widget.amount)} · Nội dung: $transferContent',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xff231c1e),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  mode == 'momo_api'
                      ? 'Bấm nút bên dưới để sao chép liên kết thanh toán MoMo (tự xác nhận IPN).'
                      : 'SĐT Ví MoMo: $momoPhone · KONNI MART CAM RANH',
                  style: const TextStyle(fontSize: 12, color: Color(0xff756b6e)),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 4),
                  Text(_error!,
                      style: const TextStyle(
                          fontSize: 11.5, color: Color(0xff756b6e))),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Clipboard.setData(
                              ClipboardData(text: transferContent));
                          showAppToast(
                            context,
                            message: 'Đã sao chép nội dung $transferContent',
                            icon: Icons.copy_rounded,
                          );
                        },
                        icon: const Icon(Icons.copy_rounded, size: 15),
                        label: const Text('Copy nội dung',
                            style: TextStyle(fontSize: 12)),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: _momoPink,
                          side: const BorderSide(color: Color(0xffe9b5d1)),
                          minimumSize: const Size(0, 36),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () {
                          final target =
                              payUrl.isNotEmpty ? payUrl : momoPhone;
                          Clipboard.setData(ClipboardData(text: target));
                          showAppToast(
                            context,
                            message: mode == 'momo_api'
                                ? 'Đã sao chép link thanh toán MoMo — mở trình duyệt/app MoMo'
                                : 'Đã sao chép SĐT MoMo $momoPhone — mở app MoMo để chuyển',
                            icon: Icons.account_balance_wallet_outlined,
                            iconColor: _momoPink,
                          );
                        },
                        icon: const Icon(
                            Icons.account_balance_wallet_outlined,
                            size: 15),
                        label: const Text('Mở Ví MoMo',
                            style: TextStyle(fontSize: 12)),
                        style: FilledButton.styleFrom(
                          backgroundColor: _momoPink,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          minimumSize: const Size(0, 36),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8)),
                        ),
                      ),
                    ),
                  ],
                ),
                if (widget.onCheckPaid != null) ...[
                  const SizedBox(height: 6),
                  TextButton.icon(
                    onPressed: () async {
                      await widget.onCheckPaid!();
                      if (context.mounted) {
                        showAppToast(
                          context,
                          message:
                              'Đã kiểm tra trạng thái thanh toán MoMo đơn ${widget.orderId}',
                          icon: Icons.refresh_rounded,
                        );
                      }
                    },
                    icon: const Icon(Icons.refresh_rounded, size: 16),
                    label: const Text('Tôi đã thanh toán MoMo — Kiểm tra ngay'),
                    style: TextButton.styleFrom(
                      foregroundColor: _momoPink,
                      textStyle: const TextStyle(
                          fontSize: 12.5, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Shopee-style dedicated full-screen payment page for SePay VietQR & MoMo.
/// Auto-polls order payment status every 4 seconds and transitions to OrderReceiptPage on paid.
class OrderPaymentPage extends StatefulWidget {
  const OrderPaymentPage({
    super.key,
    required this.shop,
    required this.order,
  });

  final Shop shop;
  final Json order;

  @override
  State<OrderPaymentPage> createState() => _OrderPaymentPageState();
}

class _OrderPaymentPageState extends State<OrderPaymentPage> {
  Timer? _pollTimer;
  Timer? _countdownTimer;
  late Duration _remaining = const Duration(minutes: 15);
  bool _checking = false;
  late Json _order = widget.order;

  String get _id => orderId(_order);
  String get _method => str(_order['paymentMethod']).toLowerCase();
  bool get _isMoMo => _method == 'momo';
  int get _amount {
    final agreed = object(object(_order['amounts'])['agreed'])['payableVnd'];
    return agreed is num ? agreed.toInt() : orderAmount(_order);
  }

  @override
  void initState() {
    super.initState();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (_remaining.inSeconds > 0) {
        setState(() => _remaining -= const Duration(seconds: 1));
      }
    });
    _pollTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      unawaited(_checkStatus(silent: true));
    });
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _countdownTimer?.cancel();
    super.dispose();
  }

  Future<void> _checkStatus({bool silent = false}) async {
    if (_checking || !mounted) return;
    if (!silent) setState(() => _checking = true);
    try {
      final result = object(
        await widget.shop.api.request(orderPath(_id), buyer: true),
      );
      if (!mounted) return;
      final latest = object(result['order'] ?? result);
      final payStatus = str(object(latest['statuses'])['payment']).toLowerCase();
      if (payStatus == 'paid') {
        _pollTimer?.cancel();
        _countdownTimer?.cancel();
        showAppToast(
          context,
          message: 'Đã nhận thanh toán thành công cho đơn $_id!',
          icon: Icons.check_circle_rounded,
        );
        Navigator.of(context).pushReplacement<void, void>(
          MaterialPageRoute(
            builder: (_) => OrderReceiptPage(shop: widget.shop, order: latest),
          ),
        );
        return;
      }
      setState(() => _order = latest);
      if (!silent) {
        showAppToast(
          context,
          message: 'Chưa ghi nhận giao dịch mới — hệ thống sẽ tự kiểm tra tiếp.',
          icon: Icons.schedule_rounded,
          iconColor: brand,
        );
      }
    } catch (_) {
      if (!silent && mounted) {
        showAppToast(
          context,
          message: 'Chưa kiểm tra được trạng thái. Vui lòng thử lại.',
          icon: Icons.error_outline_rounded,
          iconColor: brand,
        );
      }
    } finally {
      if (!silent && mounted) setState(() => _checking = false);
    }
  }

  String get _countdownText {
    final m = _remaining.inMinutes.toString().padLeft(2, '0');
    final s = (_remaining.inSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final catalogQr = widget.shop.catalog?.vietqr ?? const <String, dynamic>{};
    final bankBin = str(catalogQr['bankBin']).isNotEmpty
        ? str(catalogQr['bankBin'])
        : '970422';
    final bankName = str(catalogQr['bankName']).isNotEmpty
        ? str(catalogQr['bankName'])
        : 'MBBank (Quân Đội)';
    final accountNo = str(catalogQr['accountNo']).isNotEmpty
        ? str(catalogQr['accountNo'])
        : '0099999999678';
    final accountName = str(catalogQr['accountName']).isNotEmpty
        ? str(catalogQr['accountName'])
        : 'KONNI MART CAM RANH';
    final prefix = str(catalogQr['transferPrefix']).isNotEmpty
        ? str(catalogQr['transferPrefix'])
        : 'KONNI';
    final transferContent = str(_order['paymentCode']).isNotEmpty
        ? str(_order['paymentCode'])
        : '$prefix${_id.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').toUpperCase()}';
    final qrUrl = 'https://qr.sepay.vn/img'
        '?acc=${Uri.encodeQueryComponent(accountNo)}'
        '&bank=${Uri.encodeQueryComponent(bankBin)}'
        '&amount=$_amount'
        '&des=${Uri.encodeQueryComponent(transferContent)}'
        '&template=compact';

    return Scaffold(
      backgroundColor: const Color(0xfff4f2f3),
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        title: Text(
          _isMoMo ? 'Thanh toán Ví MoMo' : 'Thanh toán chuyển khoản',
          style: const TextStyle(
              fontSize: 16.5,
              fontWeight: FontWeight.w700,
              color: Color(0xff231c1e)),
        ),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: Color(0xffece7e9)),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            padding: const EdgeInsets.only(bottom: 28),
            children: [
              // Top countdown bar like Shopee
              Container(
                color: const Color(0xfffff6f8),
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Row(
                  children: [
                    const Icon(Icons.timer_outlined, size: 18, color: brand),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Vui lòng thanh toán trong $_countdownText để giữ hàng',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: Color(0xff231c1e),
                        ),
                      ),
                    ),
                    Text(
                      _countdownText,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: brand,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              if (_isMoMo)
                _MoMoPaymentCard(
                  orderId: _id,
                  amount: _amount,
                  shop: widget.shop,
                  onCheckPaid: () => _checkStatus(silent: false),
                )
              else
                Material(
                  color: Colors.white,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          'Quét mã QR bằng ứng dụng ngân hàng',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: Color(0xff231c1e),
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Tự động điền số tiền & nội dung · Tự xác nhận sau 5–15 giây',
                          textAlign: TextAlign.center,
                          style:
                              TextStyle(fontSize: 12, color: Color(0xff756b6e)),
                        ),
                        const SizedBox(height: 14),
                        Center(
                          child: Container(
                            width: 236,
                            height: 236,
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(14),
                              border:
                                  Border.all(color: const Color(0xffe4dde0)),
                            ),
                            child:
                                ProductImage(src: qrUrl, fit: BoxFit.contain),
                          ),
                        ),
                        const SizedBox(height: 16),
                        _copyRow('Số tiền cần thanh toán', vnd(_amount),
                            '$_amount',
                            highlight: true),
                        const Divider(height: 16, color: Color(0xffece7e9)),
                        _copyRow('Ngân hàng', bankName, bankName),
                        const Divider(height: 16, color: Color(0xffece7e9)),
                        _copyRow('Số tài khoản', accountNo, accountNo),
                        const Divider(height: 16, color: Color(0xffece7e9)),
                        _copyRow('Chủ tài khoản', accountName, accountName),
                        const Divider(height: 16, color: Color(0xffece7e9)),
                        _copyRow('Nội dung chuyển khoản', transferContent,
                            transferContent,
                            highlight: true),
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: const Color(0xfffff8eb),
                            borderRadius: BorderRadius.circular(8),
                            border:
                                Border.all(color: const Color(0xfffde68a)),
                          ),
                          child: const Text(
                            'Lưu ý: Giữ nguyên nội dung chuyển khoản để SePay tự động xác nhận đơn hàng ngay lập tức.',
                            style: TextStyle(
                                fontSize: 12, color: Color(0xff92400e)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    FilledButton(
                      onPressed:
                          _checking ? null : () => _checkStatus(silent: false),
                      style: FilledButton.styleFrom(
                        backgroundColor: brand,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(double.infinity, 48),
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                      child: Text(
                        _checking
                            ? 'Đang kiểm tra giao dịch...'
                            : 'Tôi đã thanh toán — Kiểm tra ngay',
                        style: const TextStyle(
                            fontSize: 14.5, fontWeight: FontWeight.w700),
                      ),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton(
                      onPressed: () {
                        Navigator.of(context).pushReplacement<void, void>(
                          MaterialPageRoute(
                            builder: (_) => OrderDetailPage(
                              shop: widget.shop,
                              id: _id,
                              initial: _order,
                            ),
                          ),
                        );
                      },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xff231c1e),
                        side: const BorderSide(color: Color(0xffe4dde0)),
                        minimumSize: const Size(double.infinity, 44),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                      child: const Text('Thanh toán sau (Xem đơn hàng)'),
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

  Widget _copyRow(String label, String value, String copyValue,
      {bool highlight = false}) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: const TextStyle(
                      fontSize: 12, color: Color(0xff756b6e))),
              const SizedBox(height: 2),
              Text(
                value,
                style: TextStyle(
                  fontSize: highlight ? 15.5 : 14,
                  fontWeight: highlight ? FontWeight.w800 : FontWeight.w600,
                  color: highlight ? brand : const Color(0xff231c1e),
                ),
              ),
            ],
          ),
        ),
        TextButton(
          onPressed: () {
            Clipboard.setData(ClipboardData(text: copyValue));
            showAppToast(
              context,
              message: 'Đã sao chép $label: $copyValue',
              icon: Icons.copy_rounded,
            );
          },
          style: TextButton.styleFrom(
            foregroundColor: brand,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            minimumSize: const Size(0, 32),
          ),
          child: const Text('Sao chép',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
        ),
      ],
    );
  }
}
