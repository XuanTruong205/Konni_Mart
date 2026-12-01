import 'dart:async';
import 'dart:convert';

// Material remains available through the Flutter SDK for older toolchains.
// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import 'api.dart';
import 'catalog.dart' show ProductImage, brand, blush, cream;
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
  final recipientSection = GlobalKey();
  final problemSection = GlobalKey();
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
  int get estimatedSubtotal => quantities.entries.fold(
      0,
      (total, line) =>
          total + (shop.product(line.key)?.price ?? 0) * line.value);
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

  void _showSection(GlobalKey key) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = key.currentContext;
      if (mounted && target != null) {
        unawaited(Scrollable.ensureVisible(target, alignment: 0.15));
      }
    });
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
      if (mounted) {
        setState(() => busy = false);
        if (error case final ApiError issue) {
          _showSection(
              _isDeliveryIssue(issue) ? recipientSection : problemSection);
        }
      }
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
        if (editing && form.currentState?.validate() != true) {
          _showSection(recipientSection);
          return;
        }
        FocusManager.instance.primaryFocus?.unfocus();
        if (!validName || !validPhone || (!pickup && !validAddress)) {
          setState(() => editing = true);
          throw const ApiError('Kiểm tra lại thông tin người nhận.',
              code: 'INVALID_RECIPIENT');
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
          throw const ApiError('Chọn khu vực giao hàng.',
              code: 'DELIVERY_AREA_REQUIRED');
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
          throw const ApiError('Chọn một khung giờ giao còn chỗ.',
              code: 'DELIVERY_SLOT_REQUIRED');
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
          backgroundColor: cream,
          appBar: AppBar(
            title: const Text('Đặt hàng'),
            centerTitle: false,
            titleTextStyle: Theme.of(context)
                .textTheme
                .titleLarge
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          bottomNavigationBar:
              pending || quantities.isEmpty ? null : _checkoutBar(),
          body: SafeArea(
              top: false,
              child: Center(
                  child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 600),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 20),
                  children: [
                    if (busy || shop.ordering)
                      const LinearProgressIndicator(minHeight: 2),
                    if (pending)
                      PendingOrderCard(shop: shop, onRecovered: _receipt)
                    else ...[
                      _section('Nhận hàng', _delivery(), key: recipientSection),
                      _section('Món trong đơn', _summary(),
                          trailing: Text('${quantities.length} món',
                              style: Theme.of(context).textTheme.bodySmall)),
                      _section('Thanh toán', _payment()),
                      if (error case final ApiError issue)
                        if (!_isDeliveryIssue(issue) && !_isPromoIssue(issue))
                          _problem(issue),
                    ],
                  ],
                ),
              ))),
        ),
      );

  Widget _checkoutBar() {
    final currentQuote = quote;
    final theme = Theme.of(context);
    return Material(
      color: Colors.white,
      child: DecoratedBox(
        decoration: BoxDecoration(
            border: Border(
          top: BorderSide(color: theme.colorScheme.outlineVariant),
        )),
        child: SafeArea(
            top: false,
            child: Center(
              heightFactor: 1,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 600),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (currentQuote == null) ...[
                        _amount('Tiền hàng tạm tính', estimatedSubtotal,
                            highlight: true),
                        const SizedBox(height: 8),
                      ],
                      FilledButton(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 50),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: busy || shop.ordering
                            ? null
                            : currentQuote == null
                                ? _review
                                : _submit,
                        child: Text(submitting
                            ? 'Đang gửi đơn…'
                            : busy
                                ? 'Đang kiểm tra…'
                                : currentQuote == null
                                    ? 'Kiểm tra phí và tổng tiền'
                                    : 'Đặt hàng · ${vnd(integer(currentQuote['total']))}'),
                      ),
                    ],
                  ),
                ),
              ),
            )),
      ),
    );
  }

  Widget _section(String title, Widget child, {Key? key, Widget? trailing}) {
    final theme = Theme.of(context);
    return Padding(
      key: key,
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: theme.colorScheme.outlineVariant),
        ),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(
                  child: Text(title,
                      style: theme.textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w800))),
              if (trailing != null) trailing,
            ]),
            const SizedBox(height: 12),
            child,
          ]),
        ),
      ),
    );
  }

  Widget _payment() {
    final theme = Theme.of(context);
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      DecoratedBox(
        decoration:
            BoxDecoration(color: blush, borderRadius: BorderRadius.circular(9)),
        child: const Padding(
          padding: EdgeInsets.symmetric(horizontal: 9, vertical: 6),
          child: Text('COD',
              style: TextStyle(color: brand, fontWeight: FontWeight.w700)),
        ),
      ),
      const SizedBox(width: 12),
      Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Thanh toán khi nhận hàng', style: theme.textTheme.titleSmall),
        Text(
            pickup
                ? 'Trả tiền khi nhận đơn tại cửa hàng.'
                : 'Trả tiền khi đơn được giao đến bạn.',
            style: theme.textTheme.bodySmall),
      ])),
    ]);
  }

  Widget _delivery() {
    final theme = Theme.of(context);
    final reviewing = quote != null;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (!reviewing)
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: false, label: Text('Giao tận nơi')),
            ButtonSegment(value: true, label: Text('Nhận tại quầy')),
          ],
          showSelectedIcon: false,
          selected: {pickup},
          style: ButtonStyle(
            shape: WidgetStatePropertyAll(
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
            ),
            minimumSize: const WidgetStatePropertyAll(Size(0, 46)),
            side: WidgetStatePropertyAll(
                BorderSide(color: theme.colorScheme.outlineVariant)),
            backgroundColor: WidgetStateProperty.resolveWith((states) =>
                states.contains(WidgetState.selected) ? blush : Colors.white),
            foregroundColor: WidgetStateProperty.resolveWith((states) =>
                states.contains(WidgetState.selected)
                    ? brand
                    : theme.colorScheme.onSurface),
          ),
          onSelectionChanged: busy
              ? null
              : (value) => setState(() {
                    pickup = value.first;
                    editing =
                        !(validName && validPhone && (pickup || validAddress));
                    error = null;
                    _clearDelivery();
                  }),
        )
      else
        Text(pickup ? 'Nhận tại quầy' : 'Giao tận nơi',
            style: theme.textTheme.labelLarge?.copyWith(color: brand)),
      if (error case final ApiError issue)
        if (_isDeliveryIssue(issue)) _problem(issue),
      const SizedBox(height: 12),
      if (editing && !reviewing) _form() else _recipientSummary(),
      if (!pickup && !reviewing) _deliveryOptions(),
      if (!pickup && !scheduled)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Text('Cửa hàng sẽ liên hệ để xác nhận giờ giao.',
              style: theme.textTheme.bodySmall),
        ),
      if (!reviewing) ...[
        const Divider(height: 20),
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          visualDensity: VisualDensity.compact,
          title: Text('Ghi chú nhận hàng', style: theme.textTheme.titleSmall),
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
                labelText: 'Ghi chú (không bắt buộc)',
                hintText: 'Ví dụ: Gọi trước khi giao',
              ),
            ),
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
      ] else if (note.text.trim().isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Text('Ghi chú · ${note.text.trim()}',
              style: theme.textTheme.bodySmall),
        ),
    ]);
  }

  Widget _recipientSummary() {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
      decoration: BoxDecoration(
        color: blush.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
            child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${name.text.trim()} · $number',
                style: theme.textTheme.titleSmall),
            if (pickup)
              Text('Nhận tại cửa hàng KONNI MART',
                  style: theme.textTheme.bodyMedium)
            else ...[
              Text(deliveryAddress, style: theme.textTheme.bodyMedium),
              if (zone.isNotEmpty &&
                  !deliveryAddress.toLowerCase().contains(zone.toLowerCase()))
                Text(zone, style: theme.textTheme.bodySmall),
              for (final row in slots)
                if (row['id'] == slot)
                  Padding(
                      padding: const EdgeInsets.only(top: 5),
                      child: Text('${_dayLabel(day)} · ${_slotLabel(row)}',
                          style: theme.textTheme.labelLarge
                              ?.copyWith(color: brand))),
            ],
          ]),
        )),
        TextButton(
          onPressed: busy
              ? null
              : () => setState(() {
                    _clearQuote();
                    editing = true;
                    error = null;
                  }),
          child: const Text('Sửa'),
        ),
      ]),
    );
  }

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
                decoration: const InputDecoration(
                    labelText: 'Địa chỉ nhận hàng',
                    hintText: 'Số nhà, đường, phường/xã'),
                validator: (_) =>
                    validAddress ? null : 'Nhập địa chỉ từ 10 đến 300 ký tự.',
                onChanged: (_) {
                  if (addressCheck != null ||
                      candidates.isNotEmpty ||
                      (error != null && _isDeliveryIssue(error!))) {
                    setState(() {
                      _clearDelivery();
                      if (error != null && _isDeliveryIssue(error!))
                        error = null;
                    });
                  }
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
                    if (error != null && _isDeliveryIssue(error!)) error = null;
                    _clearDelivery();
                  }),
        )
      else if (scheduled)
        TextButton(
          onPressed: busy ? null : () => _run(_loadAreas),
          child: const Text('Tải lại khu vực giao'),
        ),
      if (scheduled && addressCheck == null && candidates.isEmpty)
        Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: busy
                  ? null
                  : () => _run(() async {
                        if (area == null) {
                          throw const ApiError('Chọn khu vực giao hàng.',
                              code: 'DELIVERY_AREA_REQUIRED');
                        }
                        if (!validAddress) {
                          throw const ApiError('Nhập địa chỉ nhận hàng đầy đủ.',
                              code: 'INVALID_RECIPIENT');
                        }
                        await _verify();
                      }),
              child: const Text('Kiểm tra địa chỉ'),
            )),
      for (final row in candidates)
        OutlinedButton(
          onPressed: busy ? null : () => _run(() => _verify(str(row['id']))),
          child: Text(str(row['label'])),
        ),
      if (addressCheck != null) ...[
        const SizedBox(height: 10),
        Text('Chọn ngày và giờ giao',
            style: Theme.of(context).textTheme.titleSmall),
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
            onChanged: busy
                ? null
                : (value) => setState(() {
                      slot = value;
                      if (error != null && _isDeliveryIssue(error!))
                        error = null;
                    }),
          ),
      ],
    ]);
  }

  Widget _summary() {
    final currentQuote = quote;
    final theme = Theme.of(context);
    final quotedItems = rows(currentQuote?['items']);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (quotedItems.isEmpty) ...[
        for (final line in quantities.entries)
          if (shop.product(line.key) case final Product product)
            _orderLine(
              name: product.name,
              image: product.image,
              detail: [
                if (product.unit.isNotEmpty) product.unit,
                'SL ${line.value}',
                if (product.byWeight && product.estimatedGrams > 0)
                  'Dự kiến ${product.estimatedGrams * line.value} g',
              ].join(' · '),
              total: product.price * line.value,
            ),
      ] else ...[
        for (final line in quotedItems)
          _orderLine(
            name: str(line['name']),
            image: shop.product(str(line['productId']))?.image ??
                imageUrl(line['image'], Uri.tryParse(shop.api.base)),
            detail: [
              if (str(line['unit']).isNotEmpty) str(line['unit']),
              'SL ${line['quantity']}',
              if (line['saleMode'] == 'weight')
                'Dự kiến ${integer(line['estimatedGrams'])} g',
              if (line['isMustHave'] == true) 'Món bắt buộc',
            ].join(' · '),
            total: integer(line['total']),
          ),
      ],
      if (currentQuote == null) ...[
        const Divider(height: 18),
        TextField(
          controller: promo,
          enabled: !busy,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(
            labelText: 'Mã ưu đãi',
            hintText: 'Nhập mã nếu có',
          ),
        ),
        if (error case final ApiError issue)
          if (_isPromoIssue(issue)) _problem(issue),
        const SizedBox(height: 12),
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
        const SizedBox(height: 10),
        DecoratedBox(
          decoration: BoxDecoration(
            color: blush.withValues(alpha: 0.50),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(children: [
                _amount('Tiền hàng', integer(currentQuote['subtotal'])),
                if (integer(currentQuote['discount']) > 0)
                  _amount('Giảm giá', -integer(currentQuote['discount'])),
                _amount('Phí giao hàng', integer(currentQuote['shipping'])),
                const Divider(height: 14),
                _amount('Tổng COD dự kiến', integer(currentQuote['total']),
                    highlight: true),
              ])),
        ),
        if (previousTotal != null &&
            previousTotal != integer(currentQuote['total']))
          Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                  'Tổng tiền đã cập nhật từ ${vnd(previousTotal!)} thành ${vnd(integer(currentQuote['total']))}.')),
        const SizedBox(height: 10),
        Text(
            shortage == 'ask_me'
                ? 'Khi thiếu món · Hỏi tôi trước'
                : 'Khi thiếu món · Bỏ phần thiếu và giảm tiền',
            style: theme.textTheme.bodySmall),
        if (byWeight)
          Text('Mọi khoản tăng do thực cân cần bạn xác nhận.',
              style: theme.textTheme.bodySmall),
        Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
                onPressed: busy ? null : () => setState(_clearQuote),
                child: const Text('Sửa lựa chọn đơn hàng'))),
      ],
    ]);
  }

  Widget _orderLine({
    required String name,
    required String image,
    required String detail,
    required int total,
  }) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child:
              SizedBox(width: 46, height: 46, child: ProductImage(src: image)),
        ),
        const SizedBox(width: 10),
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(name, style: theme.textTheme.titleSmall),
          if (detail.isNotEmpty) Text(detail, style: theme.textTheme.bodySmall),
        ])),
        const SizedBox(width: 8),
        Text(vnd(total), style: theme.textTheme.titleSmall),
      ]),
    );
  }

  bool _isPromoIssue(ApiError issue) => [
        'INVALID_PROMO',
        'PROMO_EXHAUSTED',
        'PROMO_MIN_NOT_MET'
      ].contains(issue.code);

  bool _isDeliveryIssue(ApiError issue) => [
        'INVALID_RECIPIENT',
        'ADDRESS_OUT_OF_ZONE',
        'DELIVERY_ZONE_UNAVAILABLE',
        'DELIVERY_AREA_REQUIRED',
        'DELIVERY_SLOT_REQUIRED',
        'DELIVERY_SLOT_UNAVAILABLE',
        'SLOT_UNAVAILABLE',
        'ADDRESS_VERIFICATION_EXPIRED',
      ].contains(issue.code);

  Widget _problem(ApiError issue) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      key: problemSection,
      padding: const EdgeInsets.all(12),
      margin: const EdgeInsets.only(top: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        color: colors.errorContainer.withValues(alpha: 0.24),
        border: Border.all(color: colors.error.withValues(alpha: 0.26)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Semantics(
            liveRegion: true,
            child: Text(issue.message, style: TextStyle(color: colors.error))),
        if (_isPromoIssue(issue))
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
              child: Text(widget.buyNow != null
                  ? 'Quay lại sản phẩm'
                  : 'Sửa giỏ hàng')),
      ]),
    );
  }

  Widget _amount(String label, int value, {bool highlight = false}) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.symmetric(vertical: highlight ? 4 : 2),
      child: Row(children: [
        Expanded(
            child: Text(label,
                style: highlight
                    ? theme.textTheme.titleSmall
                    : theme.textTheme.bodyMedium)),
        const SizedBox(width: 8),
        Text(vnd(value),
            style: highlight
                ? theme.textTheme.titleMedium
                    ?.copyWith(color: brand, fontWeight: FontWeight.w800)
                : theme.textTheme.bodyMedium),
      ]),
    );
  }
}
