import 'dart:async';
import 'dart:convert';

// Material remains available through the Flutter SDK for older toolchains.
// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import 'api.dart';
import 'catalog.dart' show ProductImage;
import 'growth_widgets.dart';
import 'orders.dart';
import 'purchase_ui.dart';
import 'shop.dart';
import 'vietnam_address.dart';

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
  bool _usePoints = false;
  bool _manualArea = false;
  bool _nationalMode = true;
  Json? _administrative;
  final _recipientFormKey = GlobalKey<FormState>();
  bool busy = false;
  bool submitting = false;
  bool _initializing = true;
  bool _chooseArea = false;
  bool _prepareAgain = false;
  int _revision = 0;
  Timer? _prepareTimer;
  Timer? _expiryTimer;
  late String _lastContext;
  String? _quotedContext;
  String get _context => jsonEncode([
        branch,
        quantities,
        shop.catalog?.acceptingOrders,
        shop.catalog?.delivery,
        shop.catalog?.deliveryZones,
        for (final id in quantities.keys)
          [
            id,
            shop.product(id)?.price,
            shop.product(id)?.displayUnit,
            shop.product(id)?.metadataVersion,
            shop.product(id)?.stock,
            shop.product(id)?.purchasable
          ],
        widget.buyNow == null &&
            shop.requiresCartReview(quantities.keys.toSet())
      ]);
  bool get _needsReview =>
      widget.buyNow == null && shop.requiresCartReview(quantities.keys.toSet());
  void _onShopChanged() {
    final latest = _context;
    if (latest == _lastContext || !mounted || submitting || pending) return;
    final changedBranch = branch != str(jsonDecode(_lastContext)[0]);
    _lastContext = latest;
    setState(() {
      _revision++;
      _clearQuote(rememberTotal: true);
      if (changedBranch) {
        area = null;
        _clearDelivery();
      }
      error = _needsReview
          ? const ApiError('Hãy kiểm tra lại giỏ và xác nhận thông tin mới.',
              code: 'CART_REVIEW_REQUIRED')
          : null;
    });
    if (changedBranch && scheduled) {
      unawaited(_run(_loadAreas));
    }
    _queuePreparation(immediate: true);
  }

  void _armExpiry() {
    _expiryTimer?.cancel();
    if (!mounted || pending || submitting) return;
    final deadlines = <(DateTime, String)>[];
    void add(Object? value, String kind) {
      final date = DateTime.tryParse(str(value));
      if (date != null) deadlines.add((date, kind));
    }

    add(quote?['expiresAt'], 'quote');
    add(addressCheck?['expiresAt'], 'address');
    for (final row in slots) {
      if (row['id'] == slot) add(row['cutoffAt'], 'slot');
    }
    if (deadlines.isEmpty) return;
    deadlines.sort((a, b) => a.$1.compareTo(b.$1));
    final first = deadlines.first;
    final revision = _revision;
    var delay = first.$1.difference(DateTime.now());
    if (delay.isNegative) delay = Duration.zero;
    _expiryTimer = Timer(delay, () {
      if (!_current(revision) || pending || submitting) return;
      setState(() {
        _revision++;
        _clearQuote(rememberTotal: true);
        if (first.$2 == 'slot') {
          final previous = slot;
          slot = null;
          slots = slots.where((r) => r['id'] != previous).toList();
          error = const ApiError(
              'Khung giờ vừa ngừng nhận đơn. Hãy chọn lại giờ giao.',
              code: 'SLOT_UNAVAILABLE');
        } else if (first.$2 == 'address') _clearDelivery();
      });
      _queuePreparation(immediate: true);
    });
  }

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
    final raw = address.text.trim();
    if (_nationalMode)
      return composeAdministrativeAddress(raw, _administrative);
    if (!_manualArea || area == null || raw.isEmpty || zone.isEmpty) return raw;
    final known = _areaOptions.any((option) =>
        shop.catalog?.matchesDeliveryArea(raw, option.$2, requireHint: true) ==
        true);
    if (known ||
        normalizeAddressWords(raw).contains(normalizeAddressWords(zone)))
      return raw;
    return '$raw, $zone';
  }

  bool get validAddress =>
      (!_nationalMode ||
          (_administrative?['wardCode'] is int &&
              _administrative?['provinceCode'] is int)) &&
      address.text.trim().length >= (_manualArea || _nationalMode ? 5 : 10) &&
      _enteredAddress.length >= 10 &&
      _enteredAddress.length <= 300;

  bool _autoAppliedPromo = false;
  String _paymentMethod = 'cod';
  String _addressLabel = 'Nhà riêng';

  @override
  void initState() {
    super.initState();
    _lastContext = _context;
    shop.addListener(_onShopChanged);
    if (widget.buyNow == null) {
      final bestSaved =
          shop.bestVoucherFor(estimatedSubtotal, savedOnly: true);
      final bestCode = str(bestSaved?['code']).trim().toUpperCase();
      if (bestCode.isNotEmpty) {
        promo.text = bestCode;
        _autoAppliedPromo = true;
      } else {
        promo.text = shop.coupon;
      }
    } else if (shop.savedVoucherCodes.isNotEmpty) {
      final bestSaved =
          shop.bestVoucherFor(estimatedSubtotal, savedOnly: true);
      final bestCode = str(bestSaved?['code']).trim().toUpperCase();
      if (bestCode.isNotEmpty) {
        promo.text = bestCode;
        _autoAppliedPromo = true;
      }
    }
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
    _nationalMode = recipient['administrativeAddress'] is Map;
    _administrative =
        _nationalMode ? object(recipient['administrativeAddress']) : null;
    address.text = str(_nationalMode
        ? recipient['streetDetail'] ?? recipient['address']
        : recipient['address']);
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
    if (_nationalMode && _administrative != null) {
      try {
        final directory = await VietnamAddressDirectory.load();
        if (!mounted) return;
        setState(() => _administrative = directory.resolve(_administrative));
      } catch (_) {/* Manual full-address entry stays available. */}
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
        if (!forOrder) ...{
          'area': area,
          'branch': branch,
          if (_nationalMode) ...{
            'administrativeAddress': _administrative,
            'streetDetail': address.text.trim()
          }
        },
      };

  @override
  void dispose() {
    _prepareTimer?.cancel();
    _expiryTimer?.cancel();
    shop.removeListener(_onShopChanged);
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
          if ([
            'INVALID_RECIPIENT',
            'ADDRESS_OUT_OF_ZONE',
            'DELIVERY_ZONE_AMBIGUOUS'
          ].contains(cause.code)) editing = true;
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
        _armExpiry();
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
      'branchId': branch,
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
        if (!_manualArea) area = null;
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
      if (_needsReview)
        throw const ApiError('Hãy kiểm tra lại giỏ và xác nhận thông tin mới.',
            code: 'CART_REVIEW_REQUIRED');
      if (shop.loading || shop.error != null)
        throw const ApiError('Chưa xác nhận được giá và tồn mới. Hãy tải lại.',
            code: 'CATALOG_STALE');
      if (!validAddress) return;
      final options = _areaOptions;
      final nationwideOption = options
          .where((opt) {
            final norm = normalizeAddressWords(opt.$2);
            return norm.contains('toan quoc') ||
                norm.contains('chuyen phat nhanh');
          })
          .firstOrNull;
      var usingNationwide = false;
      if (_nationalMode && _administrative != null) {
        final province =
            normalizeAddressWords(str(_administrative!['provinceName']))
                .replaceFirst(RegExp(r'^(tinh|thanh pho) '), '');
        final configured = [
          shop.catalog?.storeAddress ?? '',
          ...shop.catalog?.deliveryZones.map((z) => str(z['name'])) ??
              <String>[]
        ].any((text) => (' ' + normalizeAddressWords(text) + ' ')
            .contains(' ' + province + ' '));
        if (!configured) {
          if (nationwideOption != null) {
            usingNationwide = true;
            if (area != nationwideOption.$1) {
              setState(() => area = nationwideOption.$1);
            }
          } else {
            throw const ApiError(
                'Cửa hàng chưa xác nhận giao đến tỉnh/thành này. Bạn có thể lưu địa chỉ hoặc liên hệ cửa hàng.',
                code: 'ADDRESS_OUT_OF_ZONE');
          }
        }
      }
      final deliveryVersion = shop.catalog?.delivery['contractVersion'];
      if (deliveryVersion != null && !scheduled) {
        throw const ApiError('Hãy cập nhật ứng dụng để đặt giao hàng.');
      }
      if (scheduled && options.isEmpty) return;
      if (options.isNotEmpty && area == null) {
        final matching = _matchingAreas;
        if (matching.length != 1) {
          if (matching.isEmpty && nationwideOption != null) {
            usingNationwide = true;
            setState(() => area = nationwideOption.$1);
          } else if (matching.isEmpty &&
              shop.catalog?.deliveryZones.isNotEmpty == true) {
            throw const ApiError(
              'Chưa tìm được khu vực giao cho địa chỉ này. Kiểm tra tên phường hoặc chọn khu vực giao.',
              code: 'ADDRESS_OUT_OF_ZONE',
            );
          } else {
            return;
          }
        } else {
          setState(() => area = matching.single.$1);
        }
      }
      final selectedIsNationwide = usingNationwide ||
          (nationwideOption != null && area == nationwideOption.$1);
      if (!scheduled &&
          !selectedIsNationwide &&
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
    _quotedContext = null;
    payload = null;
  }

  Future<void> _requestQuote(int revision) async {
    final contextAtRequest = _context;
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
    final availablePoints = shop.isMemberSignedIn &&
            shop.memberLoyalty?['pointsBalance'] is int
        ? shop.memberLoyalty!['pointsBalance'] as int
        : 0;
    final body = {
      'branchId': branch,
      'items':
          shop.checkoutItems(selected: widget.selected, buyNow: widget.buyNow),
      'promoCode': promo.text.trim().toUpperCase(),
      if (_usePoints && availablePoints > 0) 'redeemPoints': availablePoints,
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
    if (contextAtRequest != _context) return;
    final fingerprint =
        str(result['fingerprint'] ?? result['quoteFingerprint']);
    final shipping = object(result['delivery']);
    if (fingerprint.isEmpty ||
        !['total', 'subtotal', 'shipping'].every((key) =>
            result[key] is int &&
            result[key] >= 0 &&
            result[key] <= 9007199254740991) ||
        (result['discount'] != null &&
            (result['discount'] is! int ||
                result['discount'] < 0 ||
                result['discount'] > integer(result['subtotal']))) ||
        result['total'] !=
            integer(result['subtotal']) -
                integer(result['discount']) +
                integer(result['shipping']) ||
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
      _quotedContext = contextAtRequest;
      payload = {
        ...body,
        'expectedFingerprint': fingerprint,
        'paymentMethod': _paymentMethod,
      };
    });
  }

  Future<void> _submit() async {
    var refreshQuote = false;
    await _run(() async {
      final checkedPayload = payload;
      if (checkedPayload == null) return;
      if (_quotedContext != _context ||
          _needsReview ||
          shop.loading ||
          shop.error != null) {
        setState(() => _clearQuote(rememberTotal: true));
        throw const ApiError(
            'Dữ liệu vừa thay đổi. Hãy kiểm tra lại giỏ và báo giá.',
            code: 'CART_REVIEW_REQUIRED');
      }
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
    final method = str(order['paymentMethod']).isNotEmpty
        ? str(order['paymentMethod']).toLowerCase()
        : _paymentMethod;
    final payStatus = str(object(order['statuses'])['payment']).toLowerCase();
    final needsOnlinePayment =
        (method == 'vietqr_sepay' ||
            method == 'vietqr' ||
            method == 'bank_transfer' ||
            method == 'momo') &&
        payStatus != 'paid';
    Navigator.of(context).pushReplacement<void, void>(MaterialPageRoute(
        builder: (_) => needsOnlinePayment
            ? OrderPaymentPage(shop: shop, order: order)
            : OrderReceiptPage(shop: shop, order: order)));
  }

  Future<void> _pickSavedAddress() async {
    if (shop.memberAddresses.isEmpty) {
      await shop.refreshMemberAddresses();
    }
    if (!mounted) return;
    final list = shop.memberAddresses;
    if (list.isEmpty) {
      showAppToast(context, message: 'Chưa có địa chỉ nào trong sổ địa chỉ.');
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
          children: [
            const Padding(
              padding: EdgeInsets.only(bottom: 10),
              child: Text(
                'Chọn địa chỉ đã lưu',
                style: TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xff231c1e)),
              ),
            ),
            for (final addr in list)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                title: Text(
                  '${str(addr['recipientName'])} · ${str(addr['recipientPhone'])}',
                  style: const TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  [
                    str(addr['streetLine']),
                    str(addr['wardName']),
                    str(addr['districtName']),
                    str(addr['provinceName']),
                  ].where((s) => s.isNotEmpty).join(', '),
                  style: const TextStyle(fontSize: 12.5),
                ),
                trailing: addr['isDefault'] == true
                    ? const Text('Mặc định',
                        style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: brand))
                    : null,
                onTap: () {
                  Navigator.pop(ctx);
                  final full = [
                    str(addr['streetLine']),
                    str(addr['wardName']),
                    str(addr['districtName']),
                    str(addr['provinceName']),
                  ].where((s) => s.isNotEmpty).join(', ');
                  final zoneId = str(addr['deliveryZoneId']);
                  final ward = str(addr['wardName']);
                  _inputsChanged(
                    addressChanged: true,
                    change: () {
                      name.text = str(addr['recipientName']);
                      phone.text = str(addr['recipientPhone']);
                      address.text = full;
                      if (str(addr['deliveryNote']).isNotEmpty) {
                        note.text = str(addr['deliveryNote']);
                      }
                      _nationalMode = false;
                      _administrative = null;
                      _manualArea = false;
                      if (zoneId.isNotEmpty &&
                          _areaOptions.any((e) => e.$1 == zoneId)) {
                        area = zoneId;
                        _manualArea = true;
                      } else if (ward.isNotEmpty &&
                          _areaOptions.any((e) => e.$2 == ward)) {
                        area = _areaOptions
                            .firstWhere((e) => e.$2 == ward)
                            .$1;
                        _manualArea = true;
                      }
                      editing = false;
                    },
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: shop,
        builder: (context, _) => Scaffold(
          backgroundColor: const Color(0xfff4f2f3),
          appBar: AppBar(
            title: const Text('Đặt hàng',
                style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700)),
            centerTitle: false,
            backgroundColor: Colors.white,
            surfaceTintColor: Colors.transparent,
            bottom: const PreferredSize(
              preferredSize: Size.fromHeight(1),
              child: Divider(height: 1, color: Color(0xffece7e9)),
            ),
          ),
          bottomNavigationBar:
              pending || quantities.isEmpty ? null : _checkoutBar(),
          body: SafeArea(
              top: false,
              child: Center(
                  child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: ListView(
                  padding: const EdgeInsets.only(bottom: 24),
                  children: [
                    if (busy || shop.ordering)
                      const LinearProgressIndicator(
                          minHeight: 2, color: brand, backgroundColor: blush),
                    if (pending)
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child:
                            PendingOrderCard(shop: shop, onRecovered: _receipt),
                      )
                    else ...[
                      if (error case final ApiError issue)
                        if (!_isDeliveryIssue(issue) && !_isPromoIssue(issue))
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                            child: _problem(issue),
                          ),
                      _section(
                        'Nhận hàng',
                        _delivery(),
                        trailing: shop.isMemberSignedIn && _editable
                            ? TextButton(
                                onPressed: _pickSavedAddress,
                                style: TextButton.styleFrom(
                                  foregroundColor: brand,
                                  padding:
                                      const EdgeInsets.symmetric(horizontal: 6),
                                  minimumSize: Size.zero,
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                                child: const Text('Sổ địa chỉ',
                                    style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600)),
                              )
                            : null,
                      ),
                      _section('Món trong đơn', _summary(),
                          trailing: Text('${quantities.length} món',
                              style: const TextStyle(
                                  fontSize: 12.5, color: Color(0xff756b6e)))),
                      _section('Phương thức thanh toán', _paymentMethods()),
                    ],
                  ],
                ),
              ))),
        ),
      );

  Widget _checkoutBar() {
    final currentQuote = quote;
    final theme = Theme.of(context);
    final ready = currentQuote != null &&
        !busy &&
        _editable &&
        !_needsReview &&
        !shop.loading &&
        shop.error == null &&
        _quotedContext == _context;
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
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Color(0xffece7e9))),
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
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
                style: FilledButton.styleFrom(
                  elevation: 0,
                  backgroundColor: brand,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 48),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: ready ? _submit : null,
                child: Text(
                  submitting
                      ? 'Đang gửi đơn…'
                      : currentQuote == null
                          ? 'Đặt hàng'
                          : 'Đặt hàng · ${vnd(integer(currentQuote['total']))}',
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _section(String title, Widget child, {Widget? trailing}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Colors.white,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: Color(0xff231c1e)),
                  ),
                ),
                if (trailing != null) trailing,
              ]),
              const SizedBox(height: 12),
              child,
            ],
          ),
        ),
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
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
      decoration: BoxDecoration(
        color: const Color(0xfff7f5f6),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xffe4dde0)),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
            child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${name.text.trim()} · $number',
                style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Color(0xff231c1e))),
            const SizedBox(height: 2),
            Text(deliveryAddress,
                style:
                    const TextStyle(fontSize: 13, color: Color(0xff756b6e))),
          ]),
        )),
        TextButton(
          onPressed: _editable ? () => setState(() => editing = true) : null,
          child: const Text('Sửa'),
        ),
      ]),
    );
  }

  InputDecoration _recipientDecoration(
          String label, String hint, IconData icon) =>
      InputDecoration(
        labelText: label,
        hintText: hint,
        filled: true,
        fillColor: const Color(0xfff7f5f6),
        isDense: true,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        labelStyle: const TextStyle(fontSize: 13, color: Color(0xff756b6e)),
        hintStyle: const TextStyle(fontSize: 13, color: Color(0xff9e9497)),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: Color(0xffe4dde0))),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: Color(0xff231c1e), width: 1.2)),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
        errorMaxLines: 2,
      );
  Future<void> _finishRecipient() async {
    if (_recipientFormKey.currentState?.validate() != true) return;
    FocusManager.instance.primaryFocus?.unfocus();
    if (remember) {
      try {
        await shop.api.storage.write(
            key: _recipientKey, value: jsonEncode(_recipient(forOrder: false)));
      } catch (_) {
        if (mounted)
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text(
                  'Chưa lưu được địa chỉ trên thiết bị. Thông tin đang nhập vẫn được giữ.')));
      }
    }
    if (!mounted) return;
    setState(() => editing = false);
    if (quote == null) _queuePreparation(immediate: true);
  }

  Widget _form() => AutofillGroup(
      child: Form(
          key: _recipientFormKey,
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('Thông tin người nhận',
                style: TextStyle(
                    fontSize: 13, fontWeight: FontWeight.w700, color: inkDark)),
            const SizedBox(height: 10),
            TextFormField(
                controller: name,
                enabled: _editable,
                autovalidateMode: AutovalidateMode.onUserInteraction,
                onChanged: (_) => _inputsChanged(),
                autofillHints: const [AutofillHints.name],
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                decoration: _recipientDecoration(
                    'Họ và tên', 'Tên người nhận hàng', Icons.person_outline),
                validator: (_) => validName
                    ? null
                    : 'Nhập tên người nhận từ 2 đến 100 ký tự.'),
            const SizedBox(height: 12),
            TextFormField(
                controller: phone,
                enabled: _editable,
                autovalidateMode: AutovalidateMode.onUserInteraction,
                onChanged: (_) => _inputsChanged(),
                autofillHints: const [AutofillHints.telephoneNumber],
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.next,
                decoration: _recipientDecoration('Số điện thoại',
                    'Số điện thoại liên hệ khi giao', Icons.phone_outlined),
                validator: (_) =>
                    validPhone ? null : 'Kiểm tra lại số điện thoại Việt Nam.'),
            const SizedBox(height: 18),
            const Text('Địa chỉ giao hàng',
                style: TextStyle(
                    fontSize: 13.5, fontWeight: FontWeight.w700, color: inkDark)),
            const SizedBox(height: 4),
            const Text('Chọn Tỉnh/Thành phố, Phường/Xã toàn quốc hoặc khu vực giao nhanh Cam Ranh.',
                style: TextStyle(fontSize: 12, height: 1.4, color: inkMuted)),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: ChoiceChip(
                    label: const SizedBox(
                      width: double.infinity,
                      child: Text('Toàn quốc (Tỉnh/Xã)',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 12)),
                    ),
                    selected: _nationalMode,
                    selectedColor: const Color(0xfffff0f3),
                    onSelected: !_editable
                        ? null
                        : (_) => _inputsChanged(
                              addressChanged: true,
                              change: () {
                                _nationalMode = true;
                                _manualArea = false;
                              },
                            ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ChoiceChip(
                    label: const SizedBox(
                      width: double.infinity,
                      child: Text('Giao nhanh Cam Ranh',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 12)),
                    ),
                    selected: !_nationalMode,
                    selectedColor: const Color(0xfffff0f3),
                    onSelected: !_editable
                        ? null
                        : (_) {
                            final full = _enteredAddress;
                            _inputsChanged(
                              addressChanged: true,
                              change: () {
                                _nationalMode = false;
                                _administrative = null;
                                _manualArea = false;
                                if (address.text.trim().isEmpty &&
                                    full.isNotEmpty) {
                                  address.text = full;
                                }
                              },
                            );
                          },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (_nationalMode) ...[
              VietnamAddressFields(
                  value: _administrative,
                  enabled: _editable,
                  onChanged: (value) {
                    _manualArea = false;
                    _inputsChanged(
                        addressChanged: true,
                        change: () => _administrative = value);
                  }),
              const SizedBox(height: 10),
            ] else ...[
              if (_areaOptions.isNotEmpty) ...[
                DropdownButtonFormField<String>(
                    key:
                        ValueKey('recipient-area-$area-${_areaOptions.length}'),
                    initialValue:
                        _areaOptions.any((e) => e.$1 == area) ? area : null,
                    isExpanded: true,
                    decoration: _recipientDecoration(
                        'Khu vực nhận hàng',
                        'Chọn phường / khu vực giao',
                        Icons.location_on_outlined),
                    items: [
                      for (final option in _areaOptions)
                        DropdownMenuItem(
                            value: option.$1,
                            child: Text(option.$2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 13)))
                    ],
                    onChanged: !_editable
                        ? null
                        : (value) {
                            if (value == null) return;
                            _inputsChanged(change: () {
                              area = value;
                              _manualArea = true;
                              _chooseArea = false;
                              _clearDelivery();
                            });
                          }),
                const SizedBox(height: 12),
              ],
            ],
            Wrap(
              spacing: 8,
              children: [
                for (final tag in const ['Nhà riêng', 'Văn phòng'])
                  ChoiceChip(
                    label: Text(tag, style: const TextStyle(fontSize: 12)),
                    selected: _addressLabel == tag,
                    selectedColor: const Color(0xfffff0f3),
                    onSelected: !_editable
                        ? null
                        : (_) => setState(() => _addressLabel = tag),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            TextFormField(
                controller: address,
                enabled: _editable,
                autovalidateMode: AutovalidateMode.onUserInteraction,
                minLines: 2,
                maxLines: 3,
                autofillHints: const [AutofillHints.streetAddressLine1],
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.done,
                decoration: _recipientDecoration(
                    'Địa chỉ nhận hàng',
                    _nationalMode
                        ? 'Số nhà, tên đường, tòa nhà / tầng'
                        : _manualArea
                            ? 'Ví dụ: 35 đường 22/8, tầng 2'
                            : 'Số nhà, tên đường, phường / xã',
                    Icons.home_outlined),
                validator: (_) => validAddress
                    ? null
                    : (_manualArea
                        ? 'Nhập số nhà, tên đường hoặc mô tả nơi nhận rõ hơn.'
                        : 'Nhập số nhà, đường và chọn khu vực nhận hàng.'),
                onChanged: (_) => _inputsChanged(addressChanged: true)),
            if ((_manualArea || _nationalMode) &&
                address.text.trim().isNotEmpty)
              Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text('Địa chỉ đầy đủ: $_enteredAddress',
                      style: const TextStyle(
                          fontSize: 12, height: 1.4, color: inkMuted))),
            CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: const Text('Lưu cho lần sau',
                    style: TextStyle(fontSize: 13)),
                subtitle: const Text('Dùng lại thông tin trên thiết bị này',
                    style: TextStyle(fontSize: 11, color: inkMuted)),
                value: remember,
                onChanged: !_editable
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
                      }),
            SizedBox(
                width: double.infinity,
                child: FilledButton(
                    onPressed: !_editable ? null : _finishRecipient,
                    style: FilledButton.styleFrom(
                        backgroundColor: brand,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                        minimumSize: const Size(0, 44)),
                    child: const Text('Xong'))),
          ])));

  Widget _deliveryOptions() {
    final options = _areaOptions;
    final matches = validAddress ? _matchingAreas : const <(String, String)>[];
    final visibleOptions =
        !_chooseArea && matches.length > 1 ? matches : options;
    final showPicker = !editing &&
        validAddress &&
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
      if (scheduled && addressCheck != null)
        const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text('Khung giờ chỉ được giữ khi đơn được ghi nhận.',
                style: TextStyle(fontSize: 12, color: inkMuted))),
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

  String? _codDisabledReason() {
    final payCfg = shop.catalog?.paymentConfig ?? const <String, dynamic>{};
    if (payCfg.isEmpty) return null;
    if (payCfg['codEnabled'] == false) {
      return 'Cửa hàng đang tạm tắt thanh toán khi nhận hàng (COD)';
    }
    final isNationwide = _nationalMode ||
        area == 'toan-quoc' ||
        str(quote?['zoneId']) == 'toan-quoc';
    if (payCfg['codDisableNationwide'] == true && isNationwide) {
      return 'Đơn giao Toàn quốc không áp dụng COD';
    }
    final maxCod = integer(payCfg['codMaxOrderVnd']);
    final payableNow = integer(quote?['total'] ?? estimatedSubtotal);
    if (maxCod > 0 && payableNow > maxCod) {
      return 'COD áp dụng tối đa ${vnd(maxCod)}';
    }
    return null;
  }

  Widget _paymentMethods() {
    final payCfg = shop.catalog?.paymentConfig ?? const <String, dynamic>{};
    final hasConfig = payCfg.isNotEmpty;
    final codReason = _codDisabledReason();
    final showVietQr = !hasConfig || payCfg['vietqrEnabled'] != false;
    final showMomo = !hasConfig ||
        !payCfg.containsKey('momoEnabled') ||
        payCfg['momoEnabled'] == true;
    final showZaloPay = !hasConfig ||
        !payCfg.containsKey('zalopayEnabled') ||
        payCfg['zalopayEnabled'] == true;

    final options = <(String, String, String, IconData, bool, String?)>[
      (
        'cod',
        'Thanh toán khi nhận hàng (COD)',
        codReason ?? 'Kiểm tra hàng trước khi trả tiền mặt',
        Icons.payments_outlined,
        codReason == null,
        codReason,
      ),
      if (showVietQr || (!showMomo && !showZaloPay && codReason != null))
        (
          'vietqr_sepay',
          'Chuyển khoản VietQR 1 chạm',
          'Tự điền số tiền & mã đơn, xác nhận nhanh',
          Icons.qr_code_2_rounded,
          true,
          null,
        ),
      if (showMomo)
        (
          'momo',
          'Ví điện tử MoMo',
          'Thanh toán nhanh qua ứng dụng MoMo',
          Icons.account_balance_wallet_outlined,
          true,
          null,
        ),
      if (showZaloPay)
        (
          'zalopay',
          'Ví ZaloPay / Thẻ ngân hàng',
          'Thanh toán qua ZaloPay hoặc thẻ nội địa',
          Icons.credit_card_outlined,
          true,
          null,
        ),
    ];

    final currentValid = options.any((o) => o.$1 == _paymentMethod && o.$5);
    if (!currentValid) {
      final fallback = options.where((o) => o.$5).map((o) => o.$1).firstOrNull;
      if (fallback != null && fallback != _paymentMethod) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          setState(() {
            _paymentMethod = fallback;
            if (payload != null) {
              payload = {
                ...payload!,
                'paymentMethod': _paymentMethod,
              };
            }
          });
        });
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < options.length; i++) ...[
          if (i > 0) const Divider(height: 1, color: Color(0xffece7e9)),
          InkWell(
            onTap: !_editable || !options[i].$5
                ? null
                : () {
                    setState(() {
                      _paymentMethod = options[i].$1;
                      if (payload != null) {
                        payload = {
                          ...payload!,
                          'paymentMethod': _paymentMethod,
                        };
                      }
                    });
                  },
            child: Opacity(
              opacity: options[i].$5 ? 1.0 : 0.55,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  children: [
                    Icon(
                      options[i].$4,
                      size: 20,
                      color: _paymentMethod == options[i].$1
                          ? brand
                          : const Color(0xff524649),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            options[i].$2,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: _paymentMethod == options[i].$1
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: const Color(0xff231c1e),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            options[i].$3,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: options[i].$6 != null
                                  ? brand
                                  : const Color(0xff756b6e),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      _paymentMethod == options[i].$1
                          ? Icons.radio_button_checked_rounded
                          : Icons.radio_button_off_rounded,
                      size: 20,
                      color: _paymentMethod == options[i].$1
                          ? brand
                          : const Color(0xffbdb3b6),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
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
                if (product.displayUnit.isNotEmpty) product.displayUnit,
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
        subtitle: promo.text.trim().isEmpty
            ? (shop.catalog?.promotions.isNotEmpty == true
                ? const Text(
                    'Chạm để chọn từ kho voucher',
                    style: TextStyle(fontSize: 12, color: brand),
                  )
                : null)
            : Text(
                _autoAppliedPromo
                    ? 'Tự động áp mã lợi nhất: ${promo.text.trim()}'
                    : promo.text.trim(),
                style: TextStyle(
                  fontSize: 12.5,
                  color: _autoAppliedPromo
                      ? const Color(0xff16794f)
                      : const Color(0xff231c1e),
                  fontWeight:
                      _autoAppliedPromo ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
        trailing: shop.catalog?.promotions.isNotEmpty == true
            ? TextButton(
                onPressed: !_editable
                    ? null
                    : () => showVoucherPickerSheet(
                          context,
                          shop,
                          subtotal: estimatedSubtotal,
                          activeCode: promo.text,
                          onSelectCode: (code) {
                            promo.text = code;
                            _autoAppliedPromo = false;
                            _inputsChanged();
                          },
                        ),
                style: TextButton.styleFrom(
                  foregroundColor: brand,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(0, 32),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text(
                  'Chọn mã',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
              )
            : null,
        children: [
          TextField(
            controller: promo,
            enabled: _editable,
            textCapitalization: TextCapitalization.characters,
            onChanged: (_) {
              _autoAppliedPromo = false;
              _inputsChanged();
            },
            decoration: const InputDecoration(
                labelText: 'Nhập mã ưu đãi', hintText: 'Nhập mã nếu có'),
          ),
        ],
      ),
      if (shop.isMemberSignedIn &&
          (shop.memberLoyalty?['pointsBalance'] is int) &&
          (shop.memberLoyalty!['pointsBalance'] as int) > 0) ...[
        const Divider(height: 1, color: Color(0xffece7e9)),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          activeColor: brand,
          value: _usePoints,
          onChanged: !_editable
              ? null
              : (v) => _inputsChanged(change: () => _usePoints = v),
          title: Text(
            'Dùng ${shop.memberLoyalty!['pointsBalance']} điểm thành viên',
            style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w500,
                color: Color(0xff231c1e)),
          ),
          subtitle: Text(
            'Giảm tối đa ${vnd((shop.memberLoyalty!['pointsBalance'] as int) * (shop.memberLoyalty?['pointValueVnd'] is int ? shop.memberLoyalty!['pointValueVnd'] as int : 1000))}',
            style: const TextStyle(fontSize: 12, color: Color(0xff756b6e)),
          ),
        ),
      ],
      if (error case final ApiError issue)
        if (_isPromoIssue(issue)) _problem(issue),
      if (currentQuote != null) ...[
        const SizedBox(height: 10),
        DecoratedBox(
          decoration: BoxDecoration(
            color: const Color(0xfffaf8f9),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xffece7e9)),
          ),
          child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(children: [
                _amount('Tiền hàng', integer(currentQuote['subtotal'])),
                if (integer(currentQuote['discount']) > 0)
                  _amount('Giảm giá', -integer(currentQuote['discount'])),
                _amount('Phí giao hàng', integer(currentQuote['shipping'])),
                const Divider(height: 14, color: Color(0xffece7e9)),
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
        'DELIVERY_ZONE_AMBIGUOUS',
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
          'MIN_ORDER_NOT_MET',
          'CART_REVIEW_REQUIRED'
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
