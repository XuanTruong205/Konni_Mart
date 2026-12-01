import 'dart:convert';

// Material remains available through the Flutter SDK for older toolchains.
// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import 'api.dart';
import 'shop.dart';

Future<void> showOrderReceived(BuildContext context, Json order) =>
    showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
              icon: const Icon(Icons.check_circle_outline),
              title: const Text('Cửa hàng đã nhận đơn'),
              content: Text(
                  'Mã đơn: ${orderId(order)}\nTổng tiền: ${vnd(orderAmount(order))}'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Xong'))
              ],
            ));

class PendingOrderCard extends StatefulWidget {
  const PendingOrderCard({super.key, required this.shop, this.onRecovered});
  final VoidCallback? onRecovered;
  final Shop shop;
  @override
  State<PendingOrderCard> createState() => _PendingOrderCardState();
}

class _PendingOrderCardState extends State<PendingOrderCard> {
  String? message;
  String? resolution;

  Future<void> _check({bool resend = false, bool dismiss = false}) async {
    try {
      final result =
          await widget.shop.recover(resend: resend, dismiss: dismiss);
      if (!mounted) return;
      setState(() {
        message = null;
        resolution = null;
      });
      if (orderId(result).isNotEmpty) {
        final recovered = widget.onRecovered;
        await showOrderReceived(context, result);
        recovered?.call();
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        message = error.toString();
        resolution = error is ApiError ? error.code : null;
      });
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: widget.shop,
        builder: (context, _) {
          final shop = widget.shop;
          if (shop.pending == null && shop.unavailablePending == null)
            return const SizedBox.shrink();
          return Card(
              child: Padding(
            padding: const EdgeInsets.all(16),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Kiểm tra đơn đang chờ',
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 6),
              if (shop.pending != null)
                SelectableText(str(shop.pending!['key'])),
              Text(message ??
                  shop.unavailablePending ??
                  'Kiểm tra trạng thái trước khi gửi lại.'),
              if (shop.pending != null)
                Wrap(spacing: 8, children: [
                  OutlinedButton(
                      onPressed: shop.ordering ? null : _check,
                      child: const Text('Kiểm tra trạng thái')),
                  if (resolution == 'MISSING')
                    FilledButton(
                        onPressed:
                            shop.ordering ? null : () => _check(resend: true),
                        child: const Text('Gửi lại cùng mã')),
                  if (resolution == 'REJECTED')
                    TextButton(
                        onPressed:
                            shop.ordering ? null : () => _check(dismiss: true),
                        child: const Text('Quay lại giỏ')),
                ]),
            ]),
          ));
        },
      );
}

class CheckoutPage extends StatefulWidget {
  const CheckoutPage({super.key, required this.shop});
  final Shop shop;
  @override
  State<CheckoutPage> createState() => _CheckoutPageState();
}

class _CheckoutPageState extends State<CheckoutPage> {
  final form = GlobalKey<FormState>();
  final name = TextEditingController();
  final phone = TextEditingController();
  final address = TextEditingController();
  final note = TextEditingController();
  bool pickup = false;
  bool rememberRecipient = false;
  bool busy = false;
  String action = 'remove_item';
  String? area;
  String? slot;
  Json? verified;
  Json? quote;
  Json? quotedPayload;
  List<Json> areas = [];
  List<Json> slots = [];
  List<Json> candidates = [];
  String? error;
  Shop get shop => widget.shop;
  bool get scheduled => integer(shop.catalog?.delivery['contractVersion']) == 1;

  @override
  void initState() {
    super.initState();
    _restoreRecipient();
    if (scheduled) _loadAreas();
  }

  Future<void> _restoreRecipient() async {
    try {
      final saved = await shop.api.storage.read(key: 'konni.saved-recipient');
      if (!mounted ||
          saved == null ||
          name.text.isNotEmpty ||
          phone.text.isNotEmpty ||
          address.text.isNotEmpty) return;
      final value = object(jsonDecode(saved));
      setState(() {
        name.text = str(value['name']);
        phone.text = str(value['phone']);
        address.text = str(value['address']);
        rememberRecipient = true;
      });
    } catch (_) {
      // The recipient form still works if secure storage is unavailable.
    }
  }

  @override
  void dispose() {
    for (final controller in [name, phone, address, note]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _run(Future<void> Function() work) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await work();
    } catch (cause) {
      if (mounted) setState(() => error = cause.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _loadAreas() => _run(() async {
        final result = object(await shop.api.request('/delivery/areas'));
        if (mounted)
          setState(() => areas = rows(result['areas'])
              .where((row) => row['active'] == true)
              .toList());
      });

  Future<void> _verify([String? candidate]) => _run(() async {
        if (area == null || address.text.trim().length < 10) {
          throw const ApiError('Chọn khu vực và nhập địa chỉ đầy đủ.');
        }
        final result = object(await shop.api
            .request('/delivery/verify-address', buyer: true, body: {
          'areaId': area,
          'address': address.text.trim(),
          if (candidate != null) 'candidateId': candidate
        }));
        if (!mounted) return;
        if (result['status'] == 'ambiguous') {
          setState(() => candidates = rows(result['candidates']));
          return;
        }
        if (result['status'] != 'verified' ||
            result['areaId'] != area ||
            str(result['verificationId']).isEmpty ||
            !_validUntil(result['expiresAt'])) {
          throw ApiError(str(result['message']).isEmpty
              ? 'Địa chỉ chưa được xác minh.'
              : str(result['message']));
        }
        final date = DateTime.now()
            .toUtc()
            .add(const Duration(hours: 7))
            .toIso8601String()
            .substring(0, 10);
        final availability = object(await shop.api.request('/delivery/slots',
            query: {'areaId': area!, 'date': date}));
        if (!mounted) return;
        setState(() {
          verified = result;
          candidates = [];
          slots = rows(availability['slots'])
              .where((item) =>
                  item['available'] == true && _validUntil(item['cutoffAt']))
              .toList();
          slot = null;
        });
      });

  bool _validUntil(Object? expiresAt) =>
      DateTime.tryParse(str(expiresAt))?.isAfter(DateTime.now()) == true;

  void _invalidateAddress() {
    setState(() {
      verified = null;
      slot = null;
      slots = [];
      candidates = [];
    });
  }

  String _hour(Object? value) {
    final date =
        DateTime.tryParse(str(value))?.toUtc().add(const Duration(hours: 7));
    return date?.toIso8601String().substring(11, 16) ?? '';
  }

  Future<void> _getQuote() => _run(() async {
        if (form.currentState?.validate() != true) return;
        if (shop.items.isEmpty) throw const ApiError('Giỏ hàng đang trống.');
        if (shop.catalog?.acceptingOrders == false)
          throw const ApiError('Cửa hàng đang tạm ngưng nhận đơn.');
        final deliveryVersion = shop.catalog?.delivery['contractVersion'];
        if (!pickup && deliveryVersion != null && !scheduled) {
          throw const ApiError(
              'Ứng dụng chưa hỗ trợ phiên bản giao hàng của cửa hàng.');
        }
        if (!pickup &&
            scheduled &&
            (verified == null ||
                slot == null ||
                !_validUntil(verified!['expiresAt']))) {
          throw const ApiError(
              'Xác minh địa chỉ và chọn khung giờ còn hiệu lực.');
        }
        if (!pickup &&
            !scheduled &&
            (shop.catalog?.areas.isNotEmpty ?? false) &&
            area == null) {
          throw const ApiError('Chọn khu vực giao hàng.');
        }
        final delivery = !pickup && scheduled
            ? {
                'areaId': area,
                'slotId': slot,
                'verificationId': verified!['verificationId'],
                'expiresAt': verified!['expiresAt'],
              }
            : null;
        final options = {
          'branchId': shop.catalog?.branchId,
          'items': shop.items,
          'coupon': shop.coupon,
          'promoCode': shop.coupon,
          'fulfillmentMethod': pickup ? 'counter_pickup' : 'delivery',
          'deliveryArea': area ?? '',
          'defaultOosAction': action,
          'allowUnderweightPct': 5,
          'allowOverweightPct': 0,
          'lineOverageCapVnd': 0,
          'orderOverageCapVnd': 0,
          if (delivery != null) 'delivery': delivery,
        };
        final result = object(await shop.api
            .request('/checkout/quote', body: options, buyer: true));
        final fingerprint = str(result['fingerprint']);
        final returnedDelivery = object(result['delivery']);
        if (fingerprint.isEmpty ||
            result['total'] is! num ||
            (result['expiresAt'] != null &&
                !_validUntil(result['expiresAt'])) ||
            (delivery != null &&
                (result['expiresAt'] == null ||
                    !_validUntil(returnedDelivery['expiresAt']) ||
                    [
                      'areaId',
                      'slotId',
                      'verificationId'
                    ].any((key) => delivery[key] != returnedDelivery[key])))) {
          throw const ApiError('Báo giá không hợp lệ hoặc đã hết hạn.');
        }
        final recipient = {
          'name': name.text.trim(),
          'phone': phone.text.trim(),
          'address':
              pickup ? '' : str(verified?['address'] ?? address.text.trim()),
          'note': note.text.trim(),
        };
        if (!mounted) return;
        setState(() {
          quote = result;
          quotedPayload = {
            ...options,
            'recipient': recipient,
            'customer': recipient,
            'expectedFingerprint': fingerprint,
            'quoteFingerprint': fingerprint,
            'paymentMethod': 'cod',
          };
        });
      });

  Future<void> _place() => _run(() async {
        if (quote?['expiresAt'] != null && !_validUntil(quote!['expiresAt'])) {
          setState(() {
            quote = null;
            quotedPayload = null;
          });
          throw const ApiError('Báo giá đã hết hạn. Vui lòng kiểm tra lại.');
        }
        if (rememberRecipient) {
          try {
            final recipient = object(quotedPayload!['recipient']);
            await shop.api.storage.write(
                key: 'konni.saved-recipient',
                value: jsonEncode({
                  'name': recipient['name'],
                  'phone': recipient['phone'],
                  if (!pickup) 'address': recipient['address'],
                }));
          } catch (_) {
            if (mounted)
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                  content: Text('Chưa lưu được thông tin người nhận.')));
          }
        }
        final order = await shop.place(quotedPayload!);
        if (!mounted) return;
        await showOrderReceived(context, order);
        if (mounted) Navigator.pop(context, true);
      });

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Thông tin nhận hàng')),
        body: SafeArea(
            child: ListenableBuilder(
          listenable: shop,
          builder: (context, _) =>
              ListView(padding: const EdgeInsets.all(16), children: [
            if (shop.pending != null || shop.unavailablePending != null)
              PendingOrderCard(
                  shop: shop,
                  onRecovered: () {
                    if (mounted) Navigator.pop(context, true);
                  })
            else if (quote != null) ...[
              Text('Kiểm tra đơn trước khi đặt',
                  style: Theme.of(context).textTheme.titleLarge),
              for (final item in rows(quote!['items']))
                ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(str(item['name'])),
                    subtitle: Text(
                        '${item['quantity']} × ${vnd(integer(item['price']))}'),
                    trailing: Text(vnd(integer(item['total'])))),
              const Divider(),
              _amount('Tạm tính', integer(quote!['subtotal'])),
              _amount('Giảm giá', -integer(quote!['discount'])),
              _amount('Phí giao hàng', integer(quote!['shipping'])),
              _amount('Tổng thanh toán', integer(quote!['total'])),
              const ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.payments_outlined),
                  title: Text('Thanh toán khi nhận hàng')),
              FilledButton(
                  onPressed: busy ? null : _place,
                  child: const Text('Xác nhận đặt hàng')),
              OutlinedButton(
                  onPressed: busy
                      ? null
                      : () => setState(() {
                            quote = null;
                            quotedPayload = null;
                          }),
                  child: const Text('Sửa thông tin')),
            ] else ...[
              Form(
                  key: form,
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SegmentedButton<bool>(
                          segments: const [
                            ButtonSegment(
                                value: false, label: Text('Giao tận nơi')),
                            ButtonSegment(
                                value: true, label: Text('Nhận tại quầy')),
                          ],
                          selected: {pickup},
                          onSelectionChanged: busy
                              ? null
                              : (selected) => setState(() {
                                    pickup = selected.first;
                                    area = null;
                                    verified = null;
                                    slot = null;
                                    slots = [];
                                    candidates = [];
                                  }),
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                            controller: name,
                            enabled: !busy,
                            decoration:
                                const InputDecoration(labelText: 'Họ và tên'),
                            textCapitalization: TextCapitalization.words,
                            validator: (value) =>
                                (value?.trim().length ?? 0) < 2
                                    ? 'Nhập họ và tên.'
                                    : null),
                        TextFormField(
                            controller: phone,
                            enabled: !busy,
                            decoration: const InputDecoration(
                                labelText: 'Số điện thoại'),
                            keyboardType: TextInputType.phone,
                            validator: (value) => !RegExp(r'^(?:0|\+84)\d{9}$')
                                    .hasMatch(value?.trim() ?? '')
                                ? 'Nhập số điện thoại hợp lệ.'
                                : null),
                        if (!pickup) ...[
                          if (scheduled ||
                              (shop.catalog?.areas.isNotEmpty ?? false))
                            DropdownButtonFormField<String>(
                                initialValue: area,
                                isExpanded: true,
                                decoration: const InputDecoration(
                                    labelText: 'Khu vực giao'),
                                items: (scheduled
                                        ? areas.map((item) => (
                                              str(item['id']),
                                              str(item['name'])
                                            ))
                                        : (shop.catalog?.areas ?? [])
                                            .map((item) => (item, item)))
                                    .map((item) => DropdownMenuItem(
                                        value: item.$1,
                                        child: Text(item.$2,
                                            overflow: TextOverflow.ellipsis)))
                                    .toList(),
                                onChanged: busy
                                    ? null
                                    : (value) {
                                        area = value;
                                        _invalidateAddress();
                                      }),
                          if (scheduled && areas.isEmpty)
                            TextButton(
                                onPressed: busy ? null : _loadAreas,
                                child: const Text('Tải lại khu vực giao')),
                          TextFormField(
                              controller: address,
                              enabled: !busy,
                              decoration: const InputDecoration(
                                  labelText: 'Địa chỉ nhận hàng'),
                              onChanged: (_) {
                                if (verified != null || candidates.isNotEmpty)
                                  _invalidateAddress();
                              },
                              validator: (value) =>
                                  (value?.trim().length ?? 0) < 10
                                      ? 'Nhập địa chỉ đầy đủ.'
                                      : null),
                          if (scheduled) ...[
                            OutlinedButton(
                                onPressed: busy ? null : _verify,
                                child: Text(verified == null
                                    ? 'Xác minh địa chỉ'
                                    : 'Xác minh lại địa chỉ')),
                            for (final candidate in candidates)
                              TextButton(
                                  onPressed: busy
                                      ? null
                                      : () => _verify(str(candidate['id'])),
                                  child: Text(str(candidate['label']))),
                            if (verified != null && slots.isEmpty)
                              const Text('Chưa còn khung giao hôm nay.'),
                            if (slots.isNotEmpty)
                              DropdownButtonFormField<String>(
                                  key: ValueKey(
                                      str(verified?['verificationId'])),
                                  initialValue: slot,
                                  isExpanded: true,
                                  decoration: const InputDecoration(
                                      labelText: 'Khung giờ giao hôm nay'),
                                  items: slots
                                      .map((item) => DropdownMenuItem(
                                          value: str(item['id']),
                                          child: Text(
                                              '${_hour(item['startsAt'])} – ${_hour(item['endsAt'])}')))
                                      .toList(),
                                  onChanged: busy
                                      ? null
                                      : (value) =>
                                          setState(() => slot = value)),
                          ],
                        ],
                        TextFormField(
                            controller: note,
                            enabled: !busy,
                            maxLength: 300,
                            decoration: const InputDecoration(
                                labelText: 'Ghi chú (không bắt buộc)')),
                        DropdownButtonFormField<String>(
                            initialValue: action,
                            isExpanded: true,
                            decoration: const InputDecoration(
                                labelText: 'Khi cửa hàng thiếu món'),
                            items: const [
                              DropdownMenuItem(
                                  value: 'remove_item',
                                  child: Text('Bỏ món nếu thiếu')),
                              DropdownMenuItem(
                                  value: 'ask_me',
                                  child: Text('Hỏi tôi trước khi thay món')),
                            ],
                            onChanged: busy
                                ? null
                                : (value) =>
                                    setState(() => action = value ?? action)),
                        const SizedBox(height: 16),
                        CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Lưu người nhận trên thiết bị này'),
                          value: rememberRecipient,
                          onChanged: busy
                              ? null
                              : (value) async {
                                  setState(
                                      () => rememberRecipient = value ?? false);
                                  if (!rememberRecipient) {
                                    try {
                                      await shop.api.storage
                                          .delete(key: 'konni.saved-recipient');
                                    } catch (_) {
                                      if (mounted)
                                        setState(() => error =
                                            'Chưa xóa được thông tin đã lưu.');
                                    }
                                  }
                                },
                        ),
                        FilledButton(
                            onPressed: busy ? null : _getQuote,
                            child: const Text('Kiểm tra phí và tổng tiền')),
                      ])),
            ],
            if (busy)
              const Padding(
                  padding: EdgeInsets.all(16),
                  child: LinearProgressIndicator()),
            if (error != null)
              Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(error!,
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.error))),
          ]),
        )),
      );

  Widget _amount(String label, int value) => ListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        title: Text(label),
        trailing: Text(vnd(value)),
      );
}
