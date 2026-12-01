// Material remains available through the Flutter SDK for older toolchains.
// ignore_for_file: deprecated_member_use
import 'dart:async';

import 'package:flutter/material.dart';

import 'api.dart';
import 'shop.dart';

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
          return Card(
            child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Đang kiểm tra đơn đã gửi',
                        style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 6),
                    Semantics(
                        liveRegion: true,
                        child: Text(shop.ordering
                            ? 'Đang kết nối với cửa hàng…'
                            : status?.message ??
                                shop.unavailablePending ??
                                'Giỏ hàng được giữ trong lúc xác minh kết quả.')),
                    if (shop.pending != null)
                      Wrap(spacing: 8, children: [
                        OutlinedButton(
                            onPressed:
                                shop.ordering ? null : () => _check(context),
                            child: const Text('Kiểm tra trạng thái')),
                        if (status?.code == 'MISSING')
                          FilledButton(
                              onPressed: shop.ordering
                                  ? null
                                  : () => _check(context, resend: true),
                              child: const Text('Gửi lại cùng mã')),
                        if (status?.code == 'REJECTED')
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
    return Scaffold(
      appBar: AppBar(title: const Text('Xác nhận đặt hàng')),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(16), children: [
          Card(
            child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.check_circle_outline,
                        color: Theme.of(context).colorScheme.primary, size: 38),
                    const SizedBox(height: 12),
                    Text('Đã gửi đơn',
                        style: Theme.of(context).textTheme.headlineSmall),
                    Text(orderStatus(order)),
                    const SizedBox(height: 12),
                    SelectableText(id,
                        style: Theme.of(context).textTheme.titleMedium),
                    const Divider(),
                    ListTile(
                        title: const Text('COD dự kiến'),
                        trailing: Text(vnd(amount)),
                        contentPadding: EdgeInsets.zero),
                    ListTile(
                      title: Text(pickup ? 'Nhận tại quầy' : 'Giao tận nơi'),
                      subtitle: Text([
                        if (str(recipient['name']).isNotEmpty)
                          str(recipient['name']),
                        if (str(recipient['address']).isNotEmpty)
                          str(recipient['address']),
                        if (orderWindow(order).isNotEmpty)
                          orderWindow(order)
                        else if (pickup)
                          'Theo dõi đơn để biết khi nào hàng sẵn sàng.'
                        else
                          'Cửa hàng sẽ xác nhận giờ giao.',
                      ].join('\n')),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ],
                )),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () => Navigator.of(context).push<void>(MaterialPageRoute(
                builder: (_) =>
                    OrderDetailPage(shop: shop, id: id, initial: order))),
            child: const Text('Theo dõi đơn'),
          ),
          TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Quay lại')),
        ]),
      ),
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
  const OrdersPage({super.key, required this.shop});
  final Shop shop;
  @override
  State<OrdersPage> createState() => _OrdersPageState();
}

class _OrdersPageState extends State<OrdersPage> {
  late Future<List<Json>> orders;
  String latestOrder = '';

  @override
  void initState() {
    super.initState();
    orders = widget.shop.api.orders();
    latestOrder = orderId(widget.shop.lastOrder ?? {});
    widget.shop.addListener(_onShopChange);
  }

  void _onShopChange() {
    final current = orderId(widget.shop.lastOrder ?? {});
    if (current.isEmpty || current == latestOrder) return;
    latestOrder = current;
    unawaited(_reload());
  }

  @override
  void dispose() {
    widget.shop.removeListener(_onShopChange);
    super.dispose();
  }

  Future<void> _reload() async {
    final result = widget.shop.api.orders();
    setState(() => orders = result);
    try {
      await result;
    } catch (_) {/* Displayed by FutureBuilder. */}
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: orders,
        builder: (context, snapshot) => RefreshIndicator(
          onRefresh: _reload,
          child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              children: [
                PendingOrderCard(shop: widget.shop),
                if (snapshot.connectionState == ConnectionState.waiting)
                  const LinearProgressIndicator(),
                if (snapshot.hasError) ...[
                  Text(snapshot.error.toString()),
                  OutlinedButton(
                      onPressed: _reload,
                      child: const Text('Tải lại đơn hàng')),
                ] else if (snapshot.hasData) ...[
                  if (snapshot.data!.isEmpty)
                    const Padding(
                        padding: EdgeInsets.symmetric(vertical: 24),
                        child: Text('Bạn chưa có đơn hàng trong phiên này.',
                            textAlign: TextAlign.center)),
                  for (final order in snapshot.data!)
                    Card(
                        child: ListTile(
                      title: Text(orderId(order)),
                      subtitle: Text(orderStatus(order)),
                      trailing: Text(vnd(orderAmount(order))),
                      onTap: () async {
                        await Navigator.push<void>(
                            context,
                            MaterialPageRoute(
                                builder: (_) => OrderDetailPage(
                                    shop: widget.shop, id: orderId(order))));
                        if (mounted) await _reload();
                      },
                    )),
                ],
              ]),
        ),
      );
}

class OrderDetailPage extends StatefulWidget {
  const OrderDetailPage(
      {super.key, required this.shop, required this.id, this.initial});
  final Shop shop;
  final String id;
  final Json? initial;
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
    _reload();
    _poll =
        Timer.periodic(const Duration(seconds: 20), (_) => _refreshVisible());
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
    final text = await _ask('Yêu cầu đổi trả', 'Lý do (ví dụ: sai sản phẩm)',
        minLength: 5);
    if (text == null || !mounted) return;
    await _post('returns', {
      'returnType': 'return_and_refund',
      'reasonCategory': 'wrong_item',
      'customerNote': text,
      'items': [
        {'orderItemId': str(line['lineId'] ?? line['id']), 'claimedQty': 1}
      ],
    });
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
    final canCancel = ['pending', 'confirmed'].contains(orderState) &&
        !done &&
        fulfillment != 'out_for_delivery' &&
        fulfillment != 'shipping';
    final immediateCancel = fulfillment == 'unassigned' || fulfillment.isEmpty;
    final lines = rows(data?['lines'] ?? data?['items']);
    final confirmedRecipient = object(data?['recipient'] ?? data?['customer']);
    final amounts = object(data?['amounts']);
    final agreed = object(amounts['agreed']);
    final fulfilled = object(amounts['fulfilled']);
    final settlement = object(amounts['settlement']);
    return Scaffold(
      appBar: AppBar(title: Text(widget.id)),
      body: SafeArea(
          child: RefreshIndicator(
        onRefresh: _reload,
        child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            children: [
              if (loading || busy) const LinearProgressIndicator(),
              if (error != null)
                ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(error!),
                    trailing: TextButton(
                        onPressed: _reload, child: const Text('Thử lại'))),
              if (data != null) ...[
                Text(orderStatus(data),
                    style: Theme.of(context).textTheme.headlineSmall),
                if (orderWindow(data).isNotEmpty) Text(orderWindow(data)),
                if (orderState == 'cancel_requested')
                  const Text('Cửa hàng đang xem xét yêu cầu hủy của bạn.'),
                if (fulfillment == 'delivery_failed')
                  const Text(
                      'Cần hỗ trợ để cập nhật địa chỉ hoặc hẹn giao lại.'),
                if (agreed['payableVnd'] != null)
                  Text('Tổng lúc đặt · ${vnd(integer(agreed['payableVnd']))}'),
                if (fulfilled['payableVnd'] != null &&
                    fulfillment != 'unassigned' &&
                    orderState != 'cancelled')
                  Text('${done || [
                        'packed',
                        'out_for_delivery'
                      ].contains(fulfillment) ? 'Tổng theo hàng thực giao' : 'Tổng sau điều chỉnh'} · ${vnd(integer(fulfilled['payableVnd']))}'),
                if (settlement['collectMoreDueVnd'] != null &&
                    !done &&
                    orderState != 'cancelled')
                  Text(
                      'COD còn phải trả · ${vnd(integer(settlement['collectMoreDueVnd']))}'),
                if (integer(settlement['refundDueVnd']) > 0)
                  Text(
                      'Số tiền chờ hoàn · ${vnd(integer(settlement['refundDueVnd']))}'),
                if (agreed.isEmpty)
                  Text('Tổng tiền · ${vnd(orderAmount(data))}'),
                if (statuses['payment'] != null)
                  Text('Thanh toán: ${statusLabel(statuses['payment'])}'),
                if (settlement.isNotEmpty)
                  Text(
                      'Đã thu ${vnd(integer(settlement['paidVnd']))} · Đã hoàn ${vnd(integer(settlement['refundedVnd']))}'),
                if (confirmedRecipient.isNotEmpty)
                  ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.location_on_outlined),
                      title: Text(str(confirmedRecipient['name'])),
                      subtitle: Text(str(confirmedRecipient['address']))),
                const Divider(),
                for (final proposal in rows(data['pendingConfirmations'] ??
                    data['confirmations'] ??
                    data['customerConfirmations']))
                  if (['pending', 'open', 'awaiting_customer']
                      .contains(proposal['status']))
                    _confirmation(proposal),
                for (final line in lines)
                  Card(
                      child: Column(children: [
                    ListTile(
                        title: Text(_lineName(line)),
                        subtitle: Text([
                          str(line['unit'] ?? line['saleMode']),
                          if (integer(
                                  object(line['fulfilled'])['actualGrams']) >
                              0)
                            'Thực cân ${integer(object(line['fulfilled'])['actualGrams'])} g',
                          if (object(line['fulfilled'])['resolution'] ==
                              'removed')
                            'Đã bỏ phần thiếu',
                        ].where((text) => text.isNotEmpty).join(' · ')),
                        trailing: Text(
                            '× ${object(line['fulfilled'])['qty'] ?? line['quantity'] ?? object(line['agreed'])['qty'] ?? '—'}')),
                    if (done)
                      Wrap(children: [
                        if (str(line['lineId'] ?? line['id']).isNotEmpty)
                          TextButton(
                              onPressed: busy ? null : () => _return(line),
                              child: const Text('Báo sai sản phẩm')),
                        if (str(line['productId']).isNotEmpty)
                          TextButton(
                              onPressed: busy ? null : () => _review(line),
                              child: const Text('Đánh giá')),
                      ]),
                  ])),
                const SizedBox(height: 12),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  if (canCancel)
                    OutlinedButton(
                        onPressed: busy
                            ? null
                            : () async {
                                final reason = await _ask(
                                    immediateCancel
                                        ? 'Hủy đơn hàng'
                                        : 'Yêu cầu hủy đơn',
                                    'Lý do hủy');
                                if (reason != null && mounted)
                                  await _post('cancel', {'reason': reason});
                              },
                        child:
                            Text(immediateCancel ? 'Hủy đơn' : 'Yêu cầu hủy')),
                  FilledButton(
                      onPressed: busy ? null : _rebuy,
                      child: const Text('Mua lại')),
                  OutlinedButton(
                      onPressed: busy
                          ? null
                          : () async {
                              final message = await _ask(
                                  'Liên hệ hỗ trợ', 'Nội dung cần hỗ trợ',
                                  minLength: 5);
                              if (message != null && mounted)
                                await _post('tickets', {
                                  'category': 'other',
                                  'subject': 'Hỗ trợ đơn ${widget.id}',
                                  'description': message,
                                });
                            },
                      child: const Text('Cần hỗ trợ')),
                ]),
                if (rows(data['history']).isNotEmpty)
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: const Text('Lịch sử xử lý'),
                    children: [
                      for (final event in rows(data['history']))
                        ListTile(
                            title: Text(statusLabel(event['status'])),
                            subtitle: Text(str(event['reason']))),
                    ],
                  ),
                if (supportError != null)
                  Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(supportError!)),
                for (final ticket in rows(support?['tickets']))
                  ListTile(
                      title: Text(str(ticket['subject'] ?? ticket['id'])),
                      subtitle: Text(statusLabel(ticket['status']))),
                for (final returned in rows(support?['returns']))
                  ListTile(
                      title: Text('Đổi trả ${str(returned['id'])}'),
                      subtitle: Text(switch (returned['status']) {
                        'approved' => 'Đã duyệt hoàn',
                        'completed' || 'refunded' => 'Đã hoàn tiền',
                        _ => statusLabel(returned['status']),
                      })),
              ],
            ]),
      )),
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
    return Card(
        child: Padding(
      padding: const EdgeInsets.all(14),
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
    ));
  }
}
