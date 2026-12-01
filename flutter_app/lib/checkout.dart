import 'dart:async';
import 'dart:convert';

// Material remains available through the Flutter SDK for older toolchains.
// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import 'api.dart';
import 'orders.dart';
import 'shop.dart';

const _recipientKey = 'konni.saved-recipient';

class CheckoutPage extends StatefulWidget {
  const CheckoutPage(
      {super.key, required this.shop, this.selected, this.buyNow})
      : assert(selected == null || buyNow == null);
  final Shop shop;
  final Set<String>? selected;
  final (String, int)? buyNow;

  @override
  State<CheckoutPage> createState() => _CheckoutPageState();
}

class _CheckoutPageState extends State<CheckoutPage> {
  final form = GlobalKey<FormState>();
  final name = TextEditingController();
  final phone = TextEditingController();
  final address = TextEditingController();
  final note = TextEditingController();
  final promo = TextEditingController();
  bool completed = false;

  bool pickup = false;
  bool remember = false;
  bool editing = true;
  bool busy = false;
  bool submitting = false;
  bool allowUnderweight = true;
  String shortage = 'remove_item';
  String? area;
  String? slot;
  int day = 0;
  Json? addressCheck;
  Json? quote;
  int? previousTotal;
  Json? payload;
  List<Json> areas = [];
  List<Json> slots = [];
  List<Json> candidates = [];
  ApiError? error;

  Shop get shop => widget.shop;
  bool get scheduled => integer(shop.catalog?.delivery['contractVersion']) == 1;
  bool get pending => shop.pending != null || shop.unavailablePending != null;
  Map<String, int> get quantities =>
      shop.checkoutQuantities(selected: widget.selected, buyNow: widget.buyNow);
  bool get byWeight =>
      quantities.keys.any((id) => shop.product(id)?.byWeight == true);
  String get branch => shop.catalog?.branchId ?? '';
  String get zone =>
      areas
          .where((row) => row['id'] == area)
          .map((row) => str(row['name']))
          .firstOrNull ??
      area ??
      '';
  String get number {
    final cleaned = phone.text.replaceAll(RegExp(r'[\s().-]'), '');
    return cleaned.startsWith('+84') ? '0${cleaned.substring(3)}' : cleaned;
  }

  bool get validName =>
      name.text.trim().length >= 2 && name.text.trim().length <= 100;
  bool get validPhone => RegExp(r'^0[35789]\d{8}$').hasMatch(number);
  bool get validAddress =>
      address.text.trim().length >= 10 && address.text.trim().length <= 300;

  @override
  void initState() {
    super.initState();
    if (widget.buyNow == null) promo.text = shop.coupon;
    final draft = shop.checkoutDraft;
    if (draft != null) {
      pickup = draft['pickup'] == true;
      remember = draft['remember'] == true;
      allowUnderweight = draft['underweight'] != false;
      shortage = draft['shortage'] == 'ask_me' ? 'ask_me' : 'remove_item';
      note.text = str(draft['note']);
      _fill(draft);
    }
    unawaited(_initialize(draft == null));
  }

  void _fill(Json recipient) {
    name.text = str(recipient['name']);
    phone.text = str(recipient['phone']);
    address.text = str(recipient['address']);
    final savedArea = str(recipient['area']);
    if (recipient['branch'] == branch &&
        savedArea.isNotEmpty &&
        (scheduled || shop.catalog?.areas.contains(savedArea) == true)) {
      area = savedArea;
    }
    editing = !(validName && validPhone && (pickup || validAddress));
  }

  Future<void> _initialize(bool restore) async {
    if (restore) {
      try {
        final saved = await shop.api.storage.read(key: _recipientKey);
        if (mounted &&
            saved != null &&
            [name, phone, address].every((field) => field.text.isEmpty)) {
          setState(() {
            _fill(object(jsonDecode(saved)));
            remember = true;
          });
        }
      } catch (_) {
        // Manual entry is still available.
      }
    }
    if (mounted && scheduled) await _run(_loadAreas);
  }

  String get deliveryAddress =>
      str(addressCheck?['address'] ?? address.text.trim());

  Json _recipient({required bool forOrder}) => {
        'name': name.text.trim(),
        'phone': number,
        'address': forOrder && pickup ? '' : deliveryAddress,
        if (forOrder) 'note': note.text.trim(),
        if (!forOrder) ...{'area': area, 'branch': branch},
      };

  @override
  void dispose() {
    if (!completed && quantities.isNotEmpty) {
      shop.checkoutDraft = {
        ..._recipient(forOrder: false),
        'pickup': pickup,
        'remember': remember,
        'underweight': allowUnderweight,
        'shortage': shortage,
        'note': note.text,
      };
    }
    for (final field in [name, phone, address, note, promo]) {
      field.dispose();
    }
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    if (busy || pending) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action();
    } on ApiError catch (cause) {
      if (mounted) {
        setState(() {
          error = cause;
          if (['INVALID_RECIPIENT', 'ADDRESS_OUT_OF_ZONE']
              .contains(cause.code)) {
            editing = true;
          }
          if (cause.code == 'DELIVERY_ZONE_UNAVAILABLE') area = null;
        });
        if ([
          'PRODUCT_UNAVAILABLE',
          'INSUFFICIENT_STOCK',
          'SKU_NOT_IN_BRANCH',
          'BRANCH_PAUSED',
          'DELIVERY_ZONE_UNAVAILABLE'
        ].contains(cause.code)) {
          unawaited(shop.refresh());
        }
      }
    } catch (_) {
      if (mounted)
        setState(() => error = const ApiError(
            'Chưa xử lý được yêu cầu. Thông tin đã nhập vẫn được giữ.'));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _loadAreas() async {
    final data = object(await shop.api.request('/delivery/areas',
        query: {if (branch.isNotEmpty) 'branchId': branch}));
    if (!mounted) return;
    setState(() {
      areas =
          rows(data['areas']).where((row) => row['active'] != false).toList();
      if (!areas.any((row) => row['id'] == area)) {
        area = areas.length == 1 ? str(areas.single['id']) : null;
      }
    });
  }

  bool _unexpired(Object? value) =>
      DateTime.tryParse(str(value))?.isAfter(DateTime.now()) == true;

  DateTime _vnTime(DateTime value) =>
      value.toUtc().add(const Duration(hours: 7));
  String _date(int offset) => _vnTime(DateTime.now())
      .add(Duration(days: offset))
      .toIso8601String()
      .substring(0, 10);
  String _dayLabel(int offset) => switch (offset) {
        0 => 'Hôm nay',
        1 => 'Ngày mai',
        _ => _date(offset).substring(5).split('-').reversed.join('/'),
      };
  String _hour(Object? value) {
    final time = DateTime.tryParse(str(value));
    return time == null
        ? ''
        : _vnTime(time).toIso8601String().substring(11, 16);
  }

  String _slotLabel(Json row) =>
      '${_hour(row['startsAt'])} – ${_hour(row['endsAt'])}';

  Future<void> _loadSlots(int offset) async {
    final data = object(await shop.api.request('/delivery/slots',
        query: {'areaId': area!, 'date': _date(offset)}));
    if (!mounted) return;
    setState(() {
      day = offset;
      slots = rows(data['slots'])
          .where(
              (row) => row['available'] == true && _unexpired(row['cutoffAt']))
          .toList();
      slot = null;
    });
  }

  Future<void> _verify([String? candidate]) async {
    final result = object(
        await shop.api.request('/delivery/verify-address', buyer: true, body: {
      'areaId': area,
      'address': address.text.trim(),
      if (candidate != null) 'candidateId': candidate,
    }));
    if (!mounted) return;
    setState(_clearDelivery);
    if (result['status'] == 'ambiguous') {
      setState(() => candidates = rows(result['candidates']));
      return;
    }
    if (result['status'] != 'verified' ||
        result['areaId'] != area ||
        str(result['verificationId']).isEmpty ||
        !_unexpired(result['expiresAt'])) {
      final message = str(result['message']);
      throw ApiError(
          message.isEmpty ? 'Chưa xác minh được địa chỉ giao.' : message,
          code: result['status'] == 'out_of_zone' ? 'ADDRESS_OUT_OF_ZONE' : '');
    }
    setState(() => addressCheck = result);
    for (var offset = 0; offset < 3; offset++) {
      await _loadSlots(offset);
      if (!mounted || slots.isNotEmpty) break;
    }
  }

  void _clearDelivery() {
    addressCheck = null;
    slot = null;
    day = 0;
    slots = [];
    candidates = [];
  }

  void _clearQuote() {
    quote = null;
    payload = null;
  }

  Future<void> _review() => _run(() async {
        if (editing && form.currentState?.validate() != true) return;
        if (!validName || !validPhone || (!pickup && !validAddress)) {
          setState(() => editing = true);
          throw const ApiError('Kiểm tra lại thông tin người nhận.');
        }
        if (shop.catalog?.acceptingOrders == false) {
          throw const ApiError('Cửa hàng đang tạm ngưng nhận đơn.');
        }
        final deliveryVersion = shop.catalog?.delivery['contractVersion'];
        if (!pickup && deliveryVersion != null && !scheduled) {
          throw const ApiError('Hãy cập nhật ứng dụng để đặt giao hàng.');
        }
        if (!pickup &&
            area == null &&
            (scheduled || shop.catalog?.areas.isNotEmpty == true)) {
          throw const ApiError('Chọn khu vực giao hàng.');
        }
        if (!pickup &&
            scheduled &&
            (addressCheck == null || !_unexpired(addressCheck!['expiresAt']))) {
          await _verify();
          if (!mounted || candidates.isNotEmpty) return;
        }
        if (!pickup &&
            !scheduled &&
            shop.catalog?.matchesDeliveryArea(deliveryAddress, zone) == false) {
          throw const ApiError(
            'Địa chỉ chưa khớp khu vực giao đã chọn. Sửa địa chỉ, đổi khu vực hoặc chọn Nhận tại quầy.',
            code: 'ADDRESS_OUT_OF_ZONE',
          );
        }
        if (!pickup && scheduled && slot == null) {
          throw const ApiError('Chọn một khung giờ giao còn chỗ.');
        }
        final delivery = !pickup && scheduled
            ? {
                'areaId': area,
                'slotId': slot,
                'verificationId': addressCheck!['verificationId'],
                'expiresAt': addressCheck!['expiresAt'],
              }
            : null;
        if (quantities.isEmpty ||
            quantities.entries.any((line) =>
                line.value < 1 ||
                line.value > (shop.product(line.key)?.stock ?? 0))) {
          throw const ApiError(
              'Một số món vừa hết hàng hoặc không đủ số lượng. Hãy kiểm tra lại.',
              code: 'INSUFFICIENT_STOCK');
        }
        final body = {
          'branchId': branch,
          'items': shop.checkoutItems(
              selected: widget.selected, buyNow: widget.buyNow),
          'promoCode': promo.text.trim().toUpperCase(),
          'fulfillmentMethod': pickup ? 'counter_pickup' : 'delivery',
          'deliveryArea': pickup ? '' : zone,
          if (!pickup && !scheduled) 'deliveryAddress': deliveryAddress,
          'defaultOosAction': shortage,
          'allowUnderweightPct': allowUnderweight ? 5 : 0,
          'allowOverweightPct': 0,
          'lineOverageCapVnd': 0,
          'orderOverageCapVnd': 0,
          if (delivery != null) 'delivery': delivery,
        };
        final result = object(
            await shop.api.request('/checkout/quote', body: body, buyer: true));
        final fingerprint =
            str(result['fingerprint'] ?? result['quoteFingerprint']);
        final shipping = object(result['delivery']);
        if (fingerprint.isEmpty ||
            result['total'] is! num ||
            (result['expiresAt'] != null && !_unexpired(result['expiresAt'])) ||
            (delivery != null &&
                (!_unexpired(result['expiresAt']) ||
                    !_unexpired(shipping['expiresAt']) ||
                    ['areaId', 'slotId', 'verificationId']
                        .any((key) => delivery[key] != shipping[key])))) {
          throw const ApiError('Báo giá không hợp lệ hoặc đã hết hạn.');
        }
        if (!mounted) return;
        setState(() {
          editing = false;
          quote = result;
          payload = {
            ...body,
            'recipient': _recipient(forOrder: true),
            'expectedFingerprint': fingerprint,
            'paymentMethod': 'cod',
          };
        });
      });

  Future<void> _submit() => _run(() async {
        final body = payload;
        if (body == null) return;
        if (quote?['expiresAt'] != null && !_unexpired(quote!['expiresAt'])) {
          setState(() {
            previousTotal = integer(quote!['total']);
            _clearQuote();
          });
          throw const ApiError(
              'Báo giá đã hết hạn. Kiểm tra tổng tiền mới để đặt.');
        }
        setState(() => submitting = true);
        final previousOrder = orderId(shop.lastOrder ?? {});
        try {
          if (remember) {
            try {
              await shop.api.storage.write(
                  key: _recipientKey,
                  value: jsonEncode(_recipient(forOrder: false)));
            } catch (_) {
              // Saving the recipient is optional.
            }
          }
          final order = await shop.place(body,
              selected: widget.selected, buyNow: widget.buyNow);
          if (mounted) _receipt(order);
        } on ApiError catch (cause) {
          if (!mounted) return;
          if (pending) {
            await shop.checkPending();
            if (mounted &&
                !pending &&
                shop.lastOrder != null &&
                orderId(shop.lastOrder!) != previousOrder) {
              _receipt(shop.lastOrder!);
            }
            return;
          }
          setState(() {
            if (['QUOTE_CHANGED', 'QUOTE_EXPIRED'].contains(cause.code)) {
              previousTotal = integer(quote?['total']);
            }
            _clearQuote();
            if ([
              'ADDRESS_VERIFICATION_EXPIRED',
              'DELIVERY_ZONE_UNAVAILABLE',
              'SLOT_UNAVAILABLE',
              'DELIVERY_SLOT_UNAVAILABLE'
            ].contains(cause.code)) {
              _clearDelivery();
            }
          });
          rethrow;
        } finally {
          if (mounted) setState(() => submitting = false);
        }
      });

  void _receipt(Json order) {
    if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
    completed = true;
    Navigator.of(context).pushReplacement<void, void>(MaterialPageRoute(
        builder: (_) => OrderReceiptPage(shop: shop, order: order)));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: shop,
        builder: (context, _) => Scaffold(
          appBar: AppBar(title: const Text('Đặt hàng')),
          bottomNavigationBar: pending || quantities.isEmpty
              ? null
              : SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                    child: FilledButton(
                      onPressed: busy || shop.ordering
                          ? null
                          : quote == null
                              ? _review
                              : _submit,
                      child: Text(submitting
                          ? 'Đang gửi đơn…'
                          : busy
                              ? 'Đang kiểm tra…'
                              : quote == null
                                  ? 'Kiểm tra phí và tổng tiền'
                                  : 'Đặt hàng · ${vnd(integer(quote!['total']))}'),
                    ),
                  ),
                ),
          body: SafeArea(
            top: false,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (busy || shop.ordering) const LinearProgressIndicator(),
                if (pending)
                  PendingOrderCard(shop: shop, onRecovered: _receipt)
                else ...[
                  _section('Nhận hàng', _delivery()),
                  if (error case final ApiError issue) _problem(issue),
                  _section('Kiểm tra đơn', _summary()),
                  _section('Thanh toán',
                      const Text('Thanh toán khi nhận hàng (COD)')),
                ],
              ],
            ),
          ),
        ),
      );

  Widget _section(String title, Widget child) => Card(
        margin: const EdgeInsets.only(bottom: 10),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 10),
            child,
          ]),
        ),
      );

  Widget _delivery() =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (quote == null)
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('Giao tận nơi')),
              ButtonSegment(value: true, label: Text('Nhận tại quầy')),
            ],
            showSelectedIcon: false,
            selected: {pickup},
            onSelectionChanged: busy
                ? null
                : (value) => setState(() {
                      pickup = value.first;
                      editing = !(validName &&
                          validPhone &&
                          (pickup || validAddress));
                      error = null;
                      _clearDelivery();
                    }),
          ),
        const SizedBox(height: 10),
        if (editing && quote == null)
          _form()
        else
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: Text('${name.text.trim()} · $number'),
            subtitle: Text(pickup
                ? 'Nhận tại cửa hàng'
                : [
                    deliveryAddress,
                    if (zone.isNotEmpty &&
                        !deliveryAddress
                            .toLowerCase()
                            .contains(zone.toLowerCase()))
                      zone,
                    for (final row in slots)
                      if (row['id'] == slot)
                        '${_dayLabel(day)} · ${_slotLabel(row)}',
                  ].join('\n')),
            trailing: TextButton(
              onPressed: busy
                  ? null
                  : () => setState(() {
                        _clearQuote();
                        editing = true;
                        error = null;
                      }),
              child: const Text('Sửa'),
            ),
          ),
        if (!pickup && quote == null) _deliveryOptions(),
        if (quote == null) ...[
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: const Text('Ghi chú nhận hàng'),
            subtitle: note.text.isEmpty
                ? null
                : Text(note.text, maxLines: 1, overflow: TextOverflow.ellipsis),
            children: [
              TextField(
                  controller: note,
                  enabled: !busy,
                  maxLength: 300,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                      labelText: 'Ghi chú (không bắt buộc)')),
            ],
          ),
          CheckboxListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: const Text('Lưu người nhận cho lần sau'),
            value: remember,
            onChanged: busy
                ? null
                : (value) {
                    if (value == true) {
                      setState(() => remember = true);
                    } else {
                      unawaited(_run(() async {
                        await shop.api.storage.delete(key: _recipientKey);
                        if (mounted) setState(() => remember = false);
                      }));
                    }
                  },
          ),
        ],
        if (!pickup && !scheduled)
          const Text('Cửa hàng sẽ liên hệ để xác nhận giờ giao.'),
      ]);

  Widget _form() => Form(
        key: form,
        child: Column(children: [
          TextFormField(
              controller: name,
              enabled: !busy,
              autofillHints: const [AutofillHints.name],
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Họ và tên'),
              validator: (_) =>
                  validName ? null : 'Nhập họ và tên từ 2 đến 100 ký tự.'),
          const SizedBox(height: 8),
          TextFormField(
              controller: phone,
              enabled: !busy,
              autofillHints: const [AutofillHints.telephoneNumber],
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Số điện thoại'),
              validator: (_) =>
                  validPhone ? null : 'Nhập số điện thoại Việt Nam hợp lệ.'),
          if (!pickup) ...[
            const SizedBox(height: 8),
            TextFormField(
                controller: address,
                enabled: !busy,
                autofillHints: const [AutofillHints.fullStreetAddress],
                decoration:
                    const InputDecoration(labelText: 'Địa chỉ nhận hàng'),
                validator: (_) =>
                    validAddress ? null : 'Nhập địa chỉ từ 10 đến 300 ký tự.',
                onChanged: (_) {
                  if (addressCheck != null || candidates.isNotEmpty)
                    setState(_clearDelivery);
                }),
          ],
        ]),
      );

  Widget _deliveryOptions() {
    final options = scheduled
        ? areas.map((row) => (str(row['id']), str(row['name']))).toList()
        : (shop.catalog?.areas ?? []).map((value) => (value, value)).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 8),
      if (options.isNotEmpty)
        DropdownButtonFormField<String>(
          key: ValueKey('area-$area'),
          initialValue: options.any((entry) => entry.$1 == area) ? area : null,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Khu vực giao'),
          items: options
              .map((entry) => DropdownMenuItem(
                  value: entry.$1,
                  child: Text(entry.$2, overflow: TextOverflow.ellipsis)))
              .toList(),
          onChanged: busy
              ? null
              : (value) => setState(() {
                    area = value;
                    _clearDelivery();
                  }),
        )
      else if (scheduled)
        TextButton(
          onPressed: busy ? null : () => _run(_loadAreas),
          child: const Text('Tải lại khu vực giao'),
        ),
      for (final row in candidates)
        OutlinedButton(
          onPressed: busy ? null : () => _run(() => _verify(str(row['id']))),
          child: Text(str(row['label'])),
        ),
      if (addressCheck != null) ...[
        Wrap(
            spacing: 6,
            children: List.generate(
                3,
                (offset) => ChoiceChip(
                      label: Text(_dayLabel(offset)),
                      selected: day == offset,
                      onSelected:
                          busy ? null : (_) => _run(() => _loadSlots(offset)),
                    ))),
        if (slots.isEmpty)
          const Text('Đã hết giờ giao ngày này. Hãy chọn ngày khác.')
        else
          DropdownButtonFormField<String>(
            key: ValueKey(
                'slots-$day-${addressCheck!['verificationId']}-${slots.first['id']}'),
            initialValue: slot,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Khung giờ giao'),
            items: slots
                .map((row) => DropdownMenuItem(
                    value: str(row['id']), child: Text(_slotLabel(row))))
                .toList(),
            onChanged: busy ? null : (value) => setState(() => slot = value),
          ),
      ],
    ]);
  }

  Widget _summary() =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (quote == null) ...[
          for (final line in quantities.entries)
            if (shop.product(line.key) case final Product product)
              _amount('${product.name} × ${line.value}',
                  product.price * line.value),
          _amount(
              'Tiền hàng tạm tính',
              quantities.entries.fold(
                  0,
                  (total, line) =>
                      total +
                      (shop.product(line.key)?.price ?? 0) * line.value)),
          TextField(
              controller: promo,
              enabled: !busy,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                  labelText: 'Mã ưu đãi', hintText: 'Nhập mã nếu có')),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            initialValue: shortage,
            isExpanded: true,
            decoration:
                const InputDecoration(labelText: 'Khi cửa hàng thiếu món'),
            items: const [
              DropdownMenuItem(
                  value: 'remove_item',
                  child: Text('Bỏ phần thiếu và giảm tiền')),
              DropdownMenuItem(value: 'ask_me', child: Text('Hỏi tôi trước')),
            ],
            onChanged: busy
                ? null
                : (value) => setState(() => shortage = value ?? shortage),
          ),
          if (byWeight)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Đồng ý nhận cân nhẹ hơn tối đa 5%'),
              subtitle: const Text(
                  'Tính tiền theo lượng thực cân. Mọi khoản tăng cần bạn xác nhận.'),
              value: allowUnderweight,
              onChanged: busy
                  ? null
                  : (value) => setState(() => allowUnderweight = value == true),
            ),
        ] else ...[
          for (final row in rows(quote!['items']))
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text('${row['name']} × ${row['quantity']}'),
              subtitle: Text([
                if (row['saleMode'] == 'weight')
                  'Dự kiến ${integer(row['estimatedGrams'])} g',
                if (row['isMustHave'] == true) 'Món bắt buộc',
              ].join(' · ')),
              trailing: Text(vnd(integer(row['total']))),
            ),
          const Divider(),
          _amount('Tạm tính', integer(quote!['subtotal'])),
          if (integer(quote!['discount']) > 0)
            _amount('Giảm giá', -integer(quote!['discount'])),
          _amount('Phí giao hàng', integer(quote!['shipping'])),
          _amount('Tổng COD dự kiến', integer(quote!['total'])),
          if (previousTotal != null &&
              previousTotal != integer(quote!['total']))
            Text(
                'Tổng tiền đã cập nhật từ ${vnd(previousTotal!)} thành ${vnd(integer(quote!['total']))}.'),
          Text(shortage == 'ask_me'
              ? 'Khi thiếu món · Hỏi tôi trước'
              : 'Khi thiếu món · Bỏ phần thiếu và giảm tiền'),
          if (byWeight)
            const Text('Mọi khoản tăng do thực cân cần bạn xác nhận.'),
          TextButton(
              onPressed: busy ? null : () => setState(_clearQuote),
              child: const Text('Sửa lựa chọn đơn hàng')),
        ],
      ]);

  Widget _problem(ApiError issue) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Semantics(
              liveRegion: true,
              child: Text(issue.message,
                  style:
                      TextStyle(color: Theme.of(context).colorScheme.error))),
          if (['INVALID_PROMO', 'PROMO_EXHAUSTED', 'PROMO_MIN_NOT_MET']
              .contains(issue.code))
            TextButton(
                onPressed: busy
                    ? null
                    : () async {
                        promo.clear();
                        if (widget.buyNow == null) await shop.setCoupon('');
                        if (mounted) await _review();
                      },
                child: const Text('Bỏ mã và tính lại')),
          if ([
            'PRODUCT_UNAVAILABLE',
            'INSUFFICIENT_STOCK',
            'SKU_NOT_IN_BRANCH',
            'MIN_ORDER_NOT_MET'
          ].contains(issue.code))
            TextButton(
                onPressed: busy ? null : () => Navigator.of(context).pop(),
                child: const Text('Sửa giỏ hàng')),
        ]),
      );

  Widget _amount(String label, int cents) => ListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        title: Text(label),
        trailing: Text(vnd(cents)),
      );
}
