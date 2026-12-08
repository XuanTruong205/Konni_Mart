// Material remains available through the Flutter SDK for older toolchains.
// ignore_for_file: deprecated_member_use
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'api.dart';
import 'catalog.dart' show ProductImage;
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
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Xác nhận đặt hàng')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
              children: [
                PendingOrderCard(shop: shop),
                PurchasePanel(
                  color: purchaseTint,
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const CircleAvatar(
                          radius: 24,
                          backgroundColor: blush,
                          foregroundColor: brand,
                          child: Icon(Icons.check, size: 26),
                        ),
                        const SizedBox(height: 12),
                        Text('Đã gửi đơn',
                            style: theme.textTheme.headlineSmall
                                ?.copyWith(fontWeight: FontWeight.w800)),
                        const SizedBox(height: 4),
                        Text(orderStatus(order),
                            style: theme.textTheme.bodyMedium),
                      ]),
                ),
                const SizedBox(height: 12),
                PurchasePanel(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(children: [
                          Expanded(
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                Text('Mã đơn hàng',
                                    style: theme.textTheme.bodySmall),
                                Text(id, style: theme.textTheme.titleMedium),
                              ])),
                          IconButton(
                            tooltip: 'Sao chép mã đơn',
                            onPressed: () => copyOrderCode(context, id),
                            icon: const Icon(Icons.copy_outlined, size: 20),
                          ),
                        ]),
                        const Divider(height: 24),
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(pickup
                              ? Icons.storefront_outlined
                              : Icons.local_shipping_outlined),
                          title:
                              Text(pickup ? 'Nhận tại quầy' : 'Giao tận nơi'),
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
                        ),
                        const Divider(height: 24),
                        _OrderAmount('COD dự kiến', amount, highlight: true),
                      ]),
                ),
              ]),
        ),
      ),
      bottomNavigationBar: PurchaseBar(
        child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FilledButton(
                onPressed: () =>
                    Navigator.of(context).push<void>(MaterialPageRoute(
                  builder: (_) =>
                      OrderDetailPage(shop: shop, id: id, initial: order),
                )),
                child: const Text('Theo dõi đơn'),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Quay lại'),
              ),
            ]),
      ),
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
    final theme = Theme.of(context);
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
    return Scaffold(
      appBar: AppBar(title: const Text('Chi tiết đơn hàng')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: RefreshIndicator(
            onRefresh: _reload,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                if (loading)
                  const LinearProgressIndicator(value: 0.5, minHeight: 2),
                if (error != null) ...[
                  PurchasePanel(
                      child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(error!),
                    trailing: TextButton(
                        onPressed: _reload, child: const Text('Thử lại')),
                  )),
                  const SizedBox(height: 12),
                ],
                if (data != null) ...[
                  _tracking(data),
                  const SizedBox(height: 12),
                  for (final proposal in pendingConfirmations) ...[
                    _confirmation(proposal),
                    const SizedBox(height: 12),
                  ],
                  PurchasePanel(
                      child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('Thanh toán', style: theme.textTheme.titleMedium),
                      const SizedBox(height: 8),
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
                      if (settlement['collectMoreDueVnd'] != null &&
                          !done &&
                          orderState != 'cancelled')
                        _OrderAmount('COD còn phải trả',
                            integer(settlement['collectMoreDueVnd']),
                            highlight: true),
                      if (integer(settlement['refundDueVnd']) > 0)
                        _OrderAmount('Số tiền chờ hoàn',
                            integer(settlement['refundDueVnd']),
                            highlight: true),
                      if (agreed.isEmpty)
                        _OrderAmount('Tổng tiền', orderAmount(data),
                            highlight: true),
                      if (statuses['payment'] != null)
                        Text(statusLabel(statuses['payment']),
                            style: theme.textTheme.bodySmall),
                      if (settlement.isNotEmpty) ...[
                        const Divider(height: 16),
                        _OrderAmount('Đã thu', integer(settlement['paidVnd'])),
                        if (integer(settlement['refundedVnd']) > 0)
                          _OrderAmount(
                              'Đã hoàn', integer(settlement['refundedVnd'])),
                      ],
                    ],
                  )),
                  if (confirmedRecipient.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    PurchasePanel(
                        child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text('Thông tin nhận hàng',
                            style: theme.textTheme.titleMedium),
                        const SizedBox(height: 8),
                        Text([
                          confirmedRecipient['name'],
                          confirmedRecipient['phone']
                        ]
                            .map(str)
                            .where((text) => text.isNotEmpty)
                            .join(' · ')),
                        if (str(confirmedRecipient['address']).isNotEmpty)
                          Text(str(confirmedRecipient['address'])),
                      ],
                    )),
                  ],
                  if (lines.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    PurchasePanel(
                        child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text('Món trong đơn',
                            style: theme.textTheme.titleMedium),
                        for (final line in lines) ...[
                          const Divider(height: 20),
                          _orderLine(line, done: done, showActual: showActual),
                        ],
                      ],
                    )),
                  ],
                  if (supportError != null ||
                      tickets.isNotEmpty ||
                      returns.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    PurchasePanel(
                        child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text('Hỗ trợ và đổi trả',
                            style: theme.textTheme.titleMedium),
                        if (supportError != null) Text(supportError!),
                        for (final ticket in tickets)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(str(ticket['subject'] ?? ticket['id'])),
                            subtitle: Text(statusLabel(ticket['status'])),
                          ),
                        for (final returned in returns)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text('Đổi trả ${str(returned['id'])}'),
                            subtitle: Text(switch (returned['status']) {
                              'approved' => 'Đã duyệt hoàn',
                              'completed' || 'refunded' => 'Đã hoàn tiền',
                              _ => statusLabel(returned['status']),
                            }),
                          ),
                      ],
                    )),
                  ],
                ],
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: data == null
          ? null
          : PurchaseBar(
              child: Wrap(spacing: 8, runSpacing: 4, children: [
                if (canConfirmReceipt)
                  FilledButton(
                    onPressed: busy ? null : _confirmReceipt,
                    child: const Text('Đã nhận hàng'),
                  ),
                if (canCancel)
                  OutlinedButton(
                    onPressed: busy ? null : _cancelOrder,
                    child: Text(immediateCancel ? 'Hủy đơn' : 'Yêu cầu hủy'),
                  ),
                if (done || orderState == 'cancelled')
                  FilledButton.tonal(
                      onPressed: busy ? null : _rebuy,
                      child: const Text('Mua lại'))
                else
                  TextButton(
                      onPressed: busy ? null : _rebuy,
                      child: const Text('Mua lại')),
                TextButton(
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
                  child: const Text('Cần hỗ trợ'),
                ),
              ]),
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
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        _OrderThumbnail(line),
        const SizedBox(width: 10),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_lineName(line),
                style: Theme.of(context).textTheme.titleSmall),
            if (subtitle.isNotEmpty)
              Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
          ]),
        ),
        if (total is num) ...[
          const SizedBox(width: 8),
          Text(vnd(total.toInt()),
              style: Theme.of(context).textTheme.titleSmall),
        ],
      ]),
      if (done)
        Wrap(spacing: 8, children: [
          if (str(line['lineId'] ?? line['id']).isNotEmpty &&
              integer(details['qty'] ?? line['quantity']) >
                  integer(object(line['refund'])['refundedQty']))
            TextButton(
                onPressed: busy ? null : () => _return(line),
                child: const Text('Đổi trả / hoàn tiền')),
          if (str(line['productId']).isNotEmpty)
            TextButton(
                onPressed: busy ? null : () => _review(line),
                child: const Text('Đánh giá')),
        ]),
    ]);
  }

  Widget _tracking(Json data) {
    final states = object(data['statuses']);
    final status = str(states['order'] ?? data['status']);
    final fulfillment = str(states['fulfillment']);
    final pickup = data['fulfillmentMethod'] == 'counter_pickup';
    final events = rows(data['history']);
    final shipment = rows(data['shipments']).firstOrNull;
    return PurchasePanel(
      color: purchaseTint,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child:
                Text(widget.id, style: Theme.of(context).textTheme.labelLarge),
          ),
          IconButton(
            tooltip: 'Sao chép mã đơn',
            onPressed: () => copyOrderCode(context, widget.id),
            icon: const Icon(Icons.copy_outlined, size: 18),
          ),
        ]),
        Text(orderStatus(data),
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                )),
        const SizedBox(height: 4),
        Text([
          pickup ? 'Nhận tại quầy' : 'Giao tận nơi',
          if (orderWindow(data).isNotEmpty) orderWindow(data),
        ].join(' · ')),
        if (status == 'cancel_requested')
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text('Cửa hàng đang xem xét yêu cầu hủy của bạn.'),
          ),
        if (fulfillment == 'delivery_failed')
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child:
                Text('Liên hệ hỗ trợ để cập nhật địa chỉ hoặc hẹn giao lại.'),
          ),
        if (status != 'cancelled') ...[
          const Divider(height: 26),
          OrderTrackingTimeline(order: data)
        ],
        if (shipment != null &&
            (str(shipment['carrier']).isNotEmpty ||
                str(shipment['trackingCode']).isNotEmpty)) ...[
          const Divider(height: 24),
          if (str(shipment['carrier']).isNotEmpty)
            Text(str(shipment['carrier'])),
          if (str(shipment['trackingCode']).isNotEmpty)
            Row(children: [
              Expanded(child: Text('Mã vận đơn · ${shipment['trackingCode']}')),
              IconButton(
                  tooltip: 'Sao chép mã vận đơn',
                  icon: const Icon(Icons.copy_outlined),
                  onPressed: () async {
                    await Clipboard.setData(
                        ClipboardData(text: str(shipment['trackingCode'])));
                    if (mounted)
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Đã sao chép mã vận đơn')),
                      );
                  }),
            ]),
        ],
        if (events.isNotEmpty)
          ExpansionTile(
            title: const Text('Lịch sử xử lý'),
            tilePadding: EdgeInsets.zero,
            children: [
              for (final event in events.reversed)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(statusLabel(event['status'] == 'confirmed' &&
                          !['', 'unassigned']
                              .contains(str(event['fulfillment']))
                      ? event['fulfillment']
                      : event['status'])),
                  subtitle: Text([
                    if (orderDate(event['at']).isNotEmpty)
                      orderDate(event['at']),
                    if (str(event['reason']).isNotEmpty) str(event['reason']),
                  ].join(' · ')),
                ),
            ],
          ),
      ]),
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
