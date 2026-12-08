import 'dart:async';
import 'dart:convert';

// Material remains available through the Flutter SDK for older toolchains.
// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import 'api.dart';
import 'catalog.dart' show ProductImage;
import 'orders.dart';
import 'purchase_ui.dart';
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
  final name = TextEditingController();
  final phone = TextEditingController();
  final address = TextEditingController();
  final note = TextEditingController();
  final promo = TextEditingController();
  bool completed = false;

  bool remember = false;
  bool editing = true;
  bool _manualArea = false;
  final _recipientFormKey = GlobalKey<FormState>();
  bool busy = false;
  bool submitting = false;
  bool _initializing = true;
  bool _chooseArea = false;
  bool _prepareAgain = false;
  int _revision = 0;
  Timer? _prepareTimer;

  bool get _editable => !submitting && !shop.ordering && !pending;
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
  String get _enteredAddress {
    final raw=address.text.trim();
    if(!_manualArea || area==null || raw.isEmpty || zone.isEmpty)return raw;
    final known=_areaOptions.any((option)=>shop.catalog?.matchesDeliveryArea(raw,option.$2,requireHint:true)==true);
    if(known || normalizeAddressWords(raw).contains(normalizeAddressWords(zone)))return raw;
    return '$raw, $zone';
  }
  bool get validAddress => address.text.trim().length >= (_manualArea?5:10) && _enteredAddress.length>=10 && _enteredAddress.length<=300;

  @override
  void initState() {
    super.initState();
    if (widget.buyNow == null) promo.text = shop.coupon;
    final draft = shop.checkoutDraft;
    if (draft != null) {
      remember = draft['remember'] == true;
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
    editing = !(validName && validPhone && validAddress);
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
    if (!mounted) return;
    final preferred = shop.deliveryPreference;
    if (area == null && preferred != null) {
      final candidate =
          scheduled ? str(preferred['id']) : str(preferred['name']);
      final matchesAddress = !validAddress ||
          shop.catalog?.matchesDeliveryArea(
                  address.text, str(preferred['name']),
                  requireHint: true) ==
              true;
      if (matchesAddress &&
          _areaOptions.any((option) => option.$1 == candidate))
        area = candidate;
    }
    setState(() => _initializing = false);
    _queuePreparation(immediate: true);
  }

  String get deliveryAddress =>
      str(addressCheck?['address'] ?? _enteredAddress);

  Json _recipient({required bool forOrder}) => {
        'name': name.text.trim(),
        'phone': number,
        'address': deliveryAddress,
        if (forOrder) 'note': note.text.trim(),
        if (!forOrder) ...{'area': area, 'branch': branch},
      };

  @override
  void dispose() {
    _prepareTimer?.cancel();
    if (!completed && quantities.isNotEmpty) {
      shop.checkoutDraft = {
        ..._recipient(forOrder: false),
        'remember': remember,
        'note': note.text,
      };
    }
    for (final field in [name, phone, address, note, promo]) {
      field.dispose();
    }
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action, {int? revision}) async {
    if (busy || pending) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action();
    } on ApiError catch (cause) {
      if (mounted && (revision == null || _current(revision))) {
        setState(() {
          error = cause;
          if (['INVALID_RECIPIENT', 'ADDRESS_OUT_OF_ZONE'].contains(cause.code))
            editing = true;
          if (cause.code == 'DELIVERY_ZONE_UNAVAILABLE') {
            area = null;
            if (scheduled) areas = [];
            _clearDelivery();
          }
          if (['DELIVERY_SLOT_UNAVAILABLE', 'SLOT_UNAVAILABLE']
              .contains(cause.code)) {
            slots = slots.where((row) => row['id'] != slot).toList();
            slot = null;
          }
          if (cause.code == 'ADDRESS_VERIFICATION_EXPIRED') _clearDelivery();
        });
        if ([
          'PRODUCT_UNAVAILABLE',
          'PRODUCT_PROFILE_INCOMPLETE',
          'INSUFFICIENT_STOCK',
          'SKU_NOT_IN_BRANCH',
          'BRANCH_PAUSED'
        ].contains(cause.code)) {
          unawaited(shop.refresh());
        }
      }
    } catch (_) {
      if (mounted && (revision == null || _current(revision))) {
        setState(() => error = const ApiError(
            'Chưa xử lý được yêu cầu. Thông tin đã nhập vẫn được giữ.'));
      }
    } finally {
      if (mounted) {
        setState(() => busy = false);
        if (_prepareAgain) {
          _prepareAgain = false;
          _queuePreparation(immediate: true);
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
        area = null;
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

  Future<void> _loadSlots(int offset, int revision) async {
    final data = object(await shop.api.request('/delivery/slots',
        query: {'areaId': area!, 'date': _date(offset)}));
    if (!_current(revision)) return;
    setState(() {
      day = offset;
      slots = rows(data['slots'])
          .where(
              (row) => row['available'] == true && _unexpired(row['cutoffAt']))
          .toList();
      slot = null;
    });
  }

  Future<void> _verify(int revision, [String? candidate]) async {
    final result = object(
        await shop.api.request('/delivery/verify-address', buyer: true, body: {
      'areaId': area,
      'address': _enteredAddress,
      if (candidate != null) 'candidateId': candidate,
    }));
    if (!_current(revision)) return;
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
      await _loadSlots(offset, revision);
      if (!_current(revision) || slots.isNotEmpty) break;
    }
  }

  void _clearDelivery() {
    addressCheck = null;
    slot = null;
    day = 0;
    slots = [];
    candidates = [];
  }

  List<(String, String)> get _areaOptions => scheduled
      ? areas.map((row) => (str(row['id']), str(row['name']))).toList()
      : (shop.catalog?.areas ?? []).map((name) => (name, name)).toList();

  List<(String, String)> get _matchingAreas {
    final options = _areaOptions;
    final fullAddress = ' ${normalizeAddressWords(_enteredAddress)} ';
    final exact = options.where((option) {
      final fullName = normalizeAddressWords(option.$2);
      return fullName.isNotEmpty && fullAddress.contains(' $fullName ');
    }).toList();
    if (exact.isNotEmpty) return exact;
    return options
        .where((option) =>
            shop.catalog?.matchesDeliveryArea(_enteredAddress, option.$2,
                requireHint: true) ==
            true)
        .toList();
  }

  void _queuePreparation({bool immediate = false}) {
    _prepareTimer?.cancel();
    if (!mounted || _initializing || pending || !validAddress) return;
    _prepareTimer = Timer(
        immediate ? Duration.zero : const Duration(milliseconds: 500), () {
      if (busy) {
        _prepareAgain = true;
      } else {
        unawaited(_prepare());
      }
    });
  }

  void _inputsChanged({bool addressChanged = false, VoidCallback? change}) {
    setState(() {
      _revision++;
      _clearQuote(rememberTotal: true);
      error = null;
      if (addressChanged) {
        if(!_manualArea) area = null;
        _chooseArea = false;
        _clearDelivery();
      }
      change?.call();
    });
    _queuePreparation();
  }

  bool _current(int revision) => mounted && revision == _revision;

  Future<void> _prepare() {
    final revision = _revision;
    return _run(() async {
      if (!validAddress) return;
      final deliveryVersion = shop.catalog?.delivery['contractVersion'];
      if (deliveryVersion != null && !scheduled) {
        throw const ApiError('Hãy cập nhật ứng dụng để đặt giao hàng.');
      }
      final options = _areaOptions;
      if (scheduled && options.isEmpty) return;
      if (options.isNotEmpty && area == null) {
        final matching = _matchingAreas;
        if (matching.length != 1) {
          if (matching.isEmpty &&
              shop.catalog?.deliveryZones.isNotEmpty == true) {
            throw const ApiError(
              'Chưa tìm được khu vực giao cho địa chỉ này. Kiểm tra tên phường hoặc chọn khu vực giao.',
              code: 'ADDRESS_OUT_OF_ZONE',
            );
          }
          return;
        }
        setState(() => area = matching.single.$1);
      }
      if (!scheduled &&
          shop.catalog?.matchesDeliveryArea(deliveryAddress, zone) == false) {
        throw const ApiError(
          'Địa chỉ chưa khớp khu vực giao đã chọn. Sửa địa chỉ hoặc chọn lại khu vực giao.',
          code: 'ADDRESS_OUT_OF_ZONE',
        );
      }
      if (scheduled &&
          (addressCheck == null || !_unexpired(addressCheck!['expiresAt']))) {
        if (candidates.isNotEmpty) return;
        await _verify(revision);
        if (!_current(revision)) return;
      }
      if (!validName ||
          !validPhone ||
          (scheduled && (slot == null || addressCheck == null))) return;
      await _requestQuote(revision);
    }, revision: revision);
  }

  void _clearQuote({bool rememberTotal = false}) {
    if (rememberTotal && quote != null)
      previousTotal = integer(quote!['total']);
    quote = null;
    payload = null;
  }

  Future<void> _requestQuote(int revision) async {
    final delivery = scheduled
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
            shop.product(line.key)?.purchasable != true ||
            line.value > (shop.product(line.key)?.stock ?? 0))) {
      throw const ApiError(
          'Một số món vừa hết hàng hoặc không đủ số lượng. Hãy kiểm tra lại.',
          code: 'INSUFFICIENT_STOCK');
    }
    final body = {
      'branchId': branch,
      'items':
          shop.checkoutItems(selected: widget.selected, buyNow: widget.buyNow),
      'promoCode': promo.text.trim().toUpperCase(),
      'fulfillmentMethod': 'delivery',
      'deliveryArea': zone,
      if (!scheduled) 'deliveryAddress': deliveryAddress,
      'defaultOosAction': 'remove_item',
      'allowUnderweightPct': 0,
      'allowOverweightPct': 0,
      'lineOverageCapVnd': 0,
      'orderOverageCapVnd': 0,
      if (delivery != null) 'delivery': delivery,
    };
    final result = object(
        await shop.api.request('/checkout/quote', body: body, buyer: true));
    if (!_current(revision)) return;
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
    setState(() {
      quote = result;
      payload = {
        ...body,
        'expectedFingerprint': fingerprint,
        'paymentMethod': 'cod',
      };
    });
  }

  Future<void> _submit() async {
    var refreshQuote = false;
    await _run(() async {
      final checkedPayload = payload;
      if (checkedPayload == null) return;
      final body = {...checkedPayload, 'recipient': _recipient(forOrder: true)};
      if (quote?['expiresAt'] != null && !_unexpired(quote!['expiresAt'])) {
        setState(() => _clearQuote(rememberTotal: true));
        refreshQuote = true;
        return;
      }
      setState(() => submitting = true);
      FocusManager.instance.primaryFocus?.unfocus();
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
        final priceChanged =
            ['QUOTE_CHANGED', 'QUOTE_EXPIRED'].contains(cause.code);
        setState(() => _clearQuote(rememberTotal: true));
        refreshQuote =
            priceChanged || cause.code == 'ADDRESS_VERIFICATION_EXPIRED';
        rethrow;
      } finally {
        if (mounted) setState(() => submitting = false);
      }
    });
    if (refreshQuote && mounted) _queuePreparation(immediate: true);
  }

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
                      _section('Nhận hàng', _delivery()),
                      _section('Món trong đơn', _summary(),
                          trailing: Text('${quantities.length} món',
                              style: Theme.of(context).textTheme.bodySmall)),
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
    final ready = currentQuote != null && !busy && _editable;
    final hint = busy || _initializing
        ? 'Đang kiểm tra phí và tổng tiền…'
        : error != null
            ? 'Kiểm tra thông tin trước khi đặt hàng.'
            : !validAddress || !validName || !validPhone
                ? 'Điền thông tin nhận hàng để tính phí.'
                : scheduled && slot == null && area != null
                    ? 'Chọn khung giờ giao để tính phí.'
                    : area == null && _areaOptions.isNotEmpty
                        ? 'Chọn khu vực giao để tính phí.'
                        : 'Tổng tiền sẽ tự cập nhật.';
    return PurchaseBar(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (currentQuote == null) ...[
            _amount('Tiền hàng tạm tính', estimatedSubtotal),
            Semantics(
                liveRegion: true,
                child: Text(hint, style: theme.textTheme.bodySmall)),
            const SizedBox(height: 8),
          ],
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 50)),
            onPressed: ready ? _submit : null,
            child: Text(submitting
                ? 'Đang gửi đơn…'
                : currentQuote == null
                    ? 'Đặt hàng'
                    : 'Đặt hàng · ${vnd(integer(currentQuote['total']))}'),
          ),
        ],
      ),
    );
  }

  Widget _section(String title, Widget child, {Widget? trailing}) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: PurchasePanel(
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(
              child: Text(title,
                  style: theme.textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w800)),
            ),
            if (trailing != null) trailing,
          ]),
          const SizedBox(height: 12),
          child,
        ]),
      ),
    );
  }

  Widget _delivery() {
    final theme = Theme.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (error case final ApiError issue)
        if (_isDeliveryIssue(issue)) _problem(issue),
      if (editing) _form() else _recipientSummary(),
      _deliveryOptions(),
      if (!scheduled)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Text('Cửa hàng sẽ liên hệ để xác nhận giờ giao.',
              style: theme.textTheme.bodySmall),
        ),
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
            enabled: _editable,
            maxLength: 300,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: 'Ghi chú (không bắt buộc)',
              hintText: 'Ví dụ: Gọi trước khi giao',
            ),
          ),
        ],
      ),
    ]);
  }

  Widget _recipientSummary() {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
      decoration: BoxDecoration(
        color: blush.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
            child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${name.text.trim()} · $number',
                style: theme.textTheme.titleSmall),
            Text(deliveryAddress, style: theme.textTheme.bodyMedium),
          ]),
        )),
        TextButton(
          onPressed: _editable ? () => setState(() => editing = true) : null,
          child: const Text('Sửa'),
        ),
      ]),
    );
  }

  InputDecoration _recipientDecoration(String label,String hint,IconData icon) => InputDecoration(
    labelText:label,hintText:hint,prefixIcon:Icon(icon,size:19,color:inkMuted),filled:true,fillColor:const Color(0xfffffbfc),
    contentPadding:const EdgeInsets.symmetric(horizontal:13,vertical:14),
    labelStyle:const TextStyle(fontSize:13,color:inkMuted),hintStyle:const TextStyle(fontSize:12,color:Color(0xffa99da1)),
    enabledBorder:OutlineInputBorder(borderRadius:BorderRadius.circular(12),borderSide:const BorderSide(color:sakuraBorder)),
    border:OutlineInputBorder(borderRadius:BorderRadius.circular(12)),errorMaxLines:2,
  );
  Widget _form() => AutofillGroup(child:Form(key:_recipientFormKey,
    child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      const Text('Thông tin người nhận',style:TextStyle(fontSize:13,fontWeight:FontWeight.w700,color:inkDark)),const SizedBox(height:10),
      TextFormField(controller:name,enabled:_editable,autovalidateMode:AutovalidateMode.onUserInteraction,onChanged:(_)=>_inputsChanged(),autofillHints:const[AutofillHints.name],textCapitalization:TextCapitalization.words,textInputAction:TextInputAction.next,decoration:_recipientDecoration('Họ và tên','Tên người nhận hàng',Icons.person_outline),validator:(_)=>validName?null:'Nhập tên người nhận từ 2 đến 100 ký tự.'),
      const SizedBox(height:12),
      TextFormField(controller:phone,enabled:_editable,autovalidateMode:AutovalidateMode.onUserInteraction,onChanged:(_)=>_inputsChanged(),autofillHints:const[AutofillHints.telephoneNumber],keyboardType:TextInputType.phone,textInputAction:TextInputAction.next,decoration:_recipientDecoration('Số điện thoại','Số điện thoại liên hệ khi giao',Icons.phone_outlined),validator:(_)=>validPhone?null:'Kiểm tra lại số điện thoại Việt Nam.'),
      const SizedBox(height:18),const Text('Địa chỉ giao hàng',style:TextStyle(fontSize:13,fontWeight:FontWeight.w700,color:inkDark)),const SizedBox(height:5),
      const Text('Chọn khu vực, sau đó nhập số nhà và tên đường.',style:TextStyle(fontSize:12,height:1.4,color:inkMuted)),const SizedBox(height:10),
      if(_areaOptions.isNotEmpty) ...[
        DropdownButtonFormField<String>(key:ValueKey('recipient-area-$area-${_areaOptions.length}'),initialValue:_areaOptions.any((e)=>e.$1==area)?area:null,isExpanded:true,
          decoration:_recipientDecoration('Khu vực nhận hàng','Chọn phường / khu vực giao',Icons.location_on_outlined),
          items:[for(final option in _areaOptions)DropdownMenuItem(value:option.$1,child:Text(option.$2,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:13)))],
          onChanged:!_editable?null:(value){if(value==null)return;_inputsChanged(change:(){area=value;_manualArea=true;_chooseArea=false;_clearDelivery();});}),const SizedBox(height:12),
      ],
      TextFormField(controller:address,enabled:_editable,autovalidateMode:AutovalidateMode.onUserInteraction,minLines:2,maxLines:3,autofillHints:const[AutofillHints.streetAddressLine1],textCapitalization:TextCapitalization.words,textInputAction:TextInputAction.done,
        decoration:_recipientDecoration('Địa chỉ nhận hàng',_manualArea?'Ví dụ: 35 đường 22/8, tầng 2':'Số nhà, tên đường, phường / xã',Icons.home_outlined),
        validator:(_)=>validAddress?null:(_manualArea?'Nhập số nhà, tên đường hoặc mô tả nơi nhận rõ hơn.':'Nhập số nhà, đường và chọn khu vực nhận hàng.'),onChanged:(_)=>_inputsChanged(addressChanged:true)),
      if(_manualArea&&address.text.trim().isNotEmpty)Padding(padding:const EdgeInsets.only(top:8),child:Text('Địa chỉ đầy đủ: $_enteredAddress',style:const TextStyle(fontSize:12,height:1.4,color:inkMuted))),
      CheckboxListTile(dense:true,contentPadding:EdgeInsets.zero,controlAffinity:ListTileControlAffinity.leading,title:const Text('Lưu cho lần sau',style:TextStyle(fontSize:13)),subtitle:const Text('Dùng lại thông tin trên thiết bị này',style:TextStyle(fontSize:11,color:inkMuted)),value:remember,onChanged:!_editable?null:(value){if(value==true){setState(()=>remember=true);}else{unawaited(_run(()async{await shop.api.storage.delete(key:_recipientKey);if(mounted)setState(()=>remember=false);}));}}),
      SizedBox(width:double.infinity,child:FilledButton(onPressed:!_editable?null:(){if(_recipientFormKey.currentState?.validate()!=true)return;FocusManager.instance.primaryFocus?.unfocus();setState(()=>editing=false);_queuePreparation(immediate:true);},style:FilledButton.styleFrom(backgroundColor:brand,foregroundColor:Colors.white,shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(12)),minimumSize:const Size(0,44)),child:const Text('Xong'))),
    ])));

  Widget _deliveryOptions() {
    final options = _areaOptions;
    final matches = validAddress ? _matchingAreas : const <(String, String)>[];
    final visibleOptions =
        !_chooseArea && matches.length > 1 ? matches : options;
    final showPicker = !editing && validAddress &&
        ((area == null && matches.length != 1) ||
            _chooseArea ||
            (error != null && _isDeliveryIssue(error!)));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (validAddress && options.isNotEmpty) const SizedBox(height: 8),
      if (visibleOptions.isNotEmpty && showPicker)
        DropdownButtonFormField<String>(
          key: ValueKey(
              'area-$area-${visibleOptions.map((option) => option.$1).join(",")}'),
          initialValue:
              visibleOptions.any((entry) => entry.$1 == area) ? area : null,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: matches.length > 1 && !_chooseArea
                ? 'Chọn khu vực khớp địa chỉ'
                : 'Khu vực giao',
          ),
          items: visibleOptions
              .map((entry) => DropdownMenuItem(
                    value: entry.$1,
                    child: Text(entry.$2, overflow: TextOverflow.ellipsis),
                  ))
              .toList(),
          onChanged: !_editable
              ? null
              : (value) {
                  if (value == null) return;
                  if (value == area) {
                    setState(() => _chooseArea = false);
                    return;
                  }
                  _inputsChanged(change: () {
                    area = value;
                    _chooseArea = false;
                    _clearDelivery();
                  });
                },
        )
      else if (!editing && validAddress && area != null && options.isNotEmpty)
        Row(children: [
          Expanded(
              child: Text('Khu vực giao · $zone',
                  style: Theme.of(context).textTheme.bodySmall)),
          TextButton(
            onPressed:
                _editable ? () => setState(() => _chooseArea = true) : null,
            child: const Text('Đổi khu vực'),
          ),
        ])
      else if (scheduled && options.isEmpty && !_initializing)
        TextButton(
          onPressed: busy
              ? null
              : () async {
                  await _run(_loadAreas, revision: _revision);
                  _queuePreparation(immediate: true);
                },
          child: const Text('Tải lại khu vực giao'),
        ),
      if (candidates.isNotEmpty)
        const Text('Chọn địa chỉ đúng với nơi nhận hàng.'),
      for (final row in candidates)
        OutlinedButton(
          onPressed: busy
              ? null
              : () {
                  final revision = _revision;
                  unawaited(_run(() => _verify(revision, str(row['id'])),
                      revision: revision));
                },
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
                      onSelected: busy || offset == day
                          ? null
                          : (_) => _changeDay(offset),
                    ))),
        if (slots.isEmpty)
          const Text('Không có khung giờ còn chỗ. Hãy chọn ngày khác.')
        else
          DropdownButtonFormField<String>(
            key: ValueKey(
                'slots-$day-${addressCheck!['verificationId']}-${slots.first['id']}-$slot'),
            initialValue: slot,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Khung giờ giao'),
            items: slots
                .map((row) => DropdownMenuItem(
                    value: str(row['id']), child: Text(_slotLabel(row))))
                .toList(),
            onChanged: !_editable
                ? null
                : (value) {
                    if (value != slot)
                      _inputsChanged(change: () => slot = value);
                  },
          ),
      ],
    ]);
  }

  void _changeDay(int offset) {
    _prepareTimer?.cancel();
    setState(() {
      _revision++;
      _clearQuote(rememberTotal: true);
      slot = null;
      error = null;
    });
    final revision = _revision;
    unawaited(_run(() => _loadSlots(offset, revision), revision: revision));
  }

  Widget _summary() {
    final currentQuote = quote;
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
            ].join(' · '),
            total: integer(line['total']),
          ),
      ],
      const Divider(height: 18),
      ExpansionTile(
        tilePadding: EdgeInsets.zero,
        visualDensity: VisualDensity.compact,
        title: const Text('Mã ưu đãi'),
        subtitle: promo.text.trim().isEmpty ? null : Text(promo.text.trim()),
        children: [
          TextField(
            controller: promo,
            enabled: _editable,
            textCapitalization: TextCapitalization.characters,
            onChanged: (_) => _inputsChanged(),
            decoration: const InputDecoration(
                labelText: 'Nhập mã ưu đãi', hintText: 'Nhập mã nếu có'),
          ),
        ],
      ),
      if (error case final ApiError issue)
        if (_isPromoIssue(issue)) _problem(issue),
      if (currentQuote != null) ...[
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
                _amount('Dự kiến trả khi nhận', integer(currentQuote['total']),
                    highlight: true),
              ])),
        ),
        if (previousTotal != null &&
            previousTotal != integer(currentQuote['total']))
          Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                  'Tổng tiền đã cập nhật từ ${vnd(previousTotal!)} thành ${vnd(integer(currentQuote['total']))}.')),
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
                      if (mounted) _inputsChanged();
                    },
              child: const Text('Bỏ mã và tính lại')),
        if (['DELIVERY_SLOT_UNAVAILABLE', 'SLOT_UNAVAILABLE']
            .contains(issue.code))
          TextButton(
            onPressed: busy ? null : () => _changeDay(day),
            child: const Text('Tải lại khung giờ'),
          ),
        if (['TIMEOUT', 'NETWORK_ERROR', 'ADDRESS_VERIFICATION_EXPIRED', '']
            .contains(issue.code))
          TextButton(
            onPressed: busy ? null : () => _queuePreparation(immediate: true),
            child: const Text('Thử tính phí lại'),
          ),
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
