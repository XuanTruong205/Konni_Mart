import 'dart:async';
import 'dart:convert';

// Material remains available through the Flutter SDK for older toolchains.
// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import 'api.dart';
import 'catalog.dart' show ProductImage;
import 'growth_widgets.dart';
import 'member_screens.dart' show AddressEditorPage;
import 'motion_ui.dart';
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
  bool _itemOutOfStock(String id, int qty) {
    final p = shop.product(id);
    return p == null || !p.purchasable || p.stock <= 0 || qty > p.stock;
  }

  bool get _hasOutOfStockItem =>
      quantities.entries.any((e) => _itemOutOfStock(e.key, e.value));

  bool _selectedAddressIsDefault = false;

  String _resolvedZoneEta() {
    final zones = shop.catalog?.deliveryZones ?? const <Json>[];
    for (final z in zones) {
      if (z['id'] == area || z['name'] == area) {
        return str(z['eta_text']).trim();
      }
    }
    return '';
  }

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
    if (restore &&
        shop.isMemberSignedIn &&
        [name, phone, address].every((field) => field.text.isEmpty)) {
      if (shop.memberAddresses.isEmpty) {
        try {
          await shop.refreshMemberAddresses();
        } catch (_) {}
      }
      if (mounted && shop.memberAddresses.isNotEmpty) {
        final def = shop.memberAddresses
                .where((a) => a['isDefault'] == true)
                .firstOrNull ??
            shop.memberAddresses.first;
        _applyMemberAddress(def, triggerQuote: false);
      }
    }
    setState(() => _initializing = false);
    _queuePreparation(immediate: true);
  }

  void _applyMemberAddress(Json addr, {bool triggerQuote = true}) {
    final full = [
      str(addr['streetLine']),
      str(addr['wardName']),
      str(addr['districtName']),
      str(addr['provinceName']),
    ].where((s) => s.isNotEmpty).join(', ');
    final zoneId = str(addr['deliveryZoneId']);
    final ward = str(addr['wardName']);

    void apply() {
      name.text = str(addr['recipientName']);
      phone.text = str(addr['recipientPhone']);
      address.text = full;
      if (str(addr['deliveryNote']).isNotEmpty) {
        note.text = str(addr['deliveryNote']);
      }
      _nationalMode = false;
      _administrative = null;
      _manualArea = false;
      _selectedAddressIsDefault = addr['isDefault'] == true;
      if (zoneId.isNotEmpty && _areaOptions.any((e) => e.$1 == zoneId)) {
        area = zoneId;
        _manualArea = true;
      } else {
        final resolved = resolveDeliveryZoneForAddress(
          shop.catalog?.deliveryZones ?? const [],
          provinceName: str(addr['provinceName']),
          wardName: ward,
          storeAddress: shop.catalog?.storeAddress ?? '',
        );
        final resolvedId = str(resolved?['id']);
        if (resolvedId.isNotEmpty &&
            _areaOptions.any((e) => e.$1 == resolvedId)) {
          area = resolvedId;
          _manualArea = true;
        } else if (ward.isNotEmpty && _areaOptions.any((e) => e.$2 == ward)) {
          area = _areaOptions.firstWhere((e) => e.$2 == ward).$1;
          _manualArea = true;
        }
      }
      editing = false;
    }

    if (triggerQuote) {
      _inputsChanged(addressChanged: true, change: apply);
    } else {
      setState(apply);
    }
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
      'defaultOosAction': str(shop.memberCustomer?['defaultOosAction']).isNotEmpty
          ? str(shop.memberCustomer?['defaultOosAction'])
          : 'remove_item',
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
    final pointsDiscount = result['pointsDiscount'];
    final expectedTotal = (integer(result['subtotal']) -
            integer(result['discount']) -
            integer(pointsDiscount) +
            integer(result['shipping']))
        .clamp(0, 9007199254740991);
    if (fingerprint.isEmpty ||
        !['total', 'subtotal', 'shipping'].every((key) =>
            result[key] is int &&
            result[key] >= 0 &&
            result[key] <= 9007199254740991) ||
        (result['discount'] != null &&
            (result['discount'] is! int ||
                result['discount'] < 0 ||
                result['discount'] > integer(result['subtotal']))) ||
        (pointsDiscount != null &&
            (pointsDiscount is! int ||
                pointsDiscount < 0 ||
                pointsDiscount >
                    (integer(result['subtotal']) -
                        integer(result['discount']) +
                        integer(result['shipping'])))) ||
        result['total'] != expectedTotal ||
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
      if (_hasOutOfStockItem) {
        setState(() => _clearQuote(rememberTotal: true));
        throw const ApiError(
            'Có sản phẩm hết hàng hoặc vượt tồn kho. Vui lòng điều chỉnh giỏ hàng.',
            code: 'INSUFFICIENT_STOCK');
      }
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
            method == 'credit_card' ||
            method == 'momo' ||
            method == 'zalopay') &&
        payStatus != 'paid';
    Navigator.of(context).pushReplacement<void, void>(MaterialPageRoute(
        builder: (_) => needsOnlinePayment
            ? OrderPaymentPage(shop: shop, order: order)
            : OrderReceiptPage(shop: shop, order: order)));
  }

  Future<void> _openAddressEditor([Json? existing]) async {
    final beforeIds = shop.memberAddresses.map((a) => str(a['id'])).toSet();
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => AddressEditorPage(shop: shop, existing: existing),
      ),
    );
    if (!mounted || saved != true) return;
    await shop.refreshMemberAddresses();
    if (!mounted || shop.memberAddresses.isEmpty) return;
    Json? picked;
    if (existing != null) {
      final eid = str(existing['id']);
      picked = shop.memberAddresses.where((a) => str(a['id']) == eid).firstOrNull;
    } else {
      picked = shop.memberAddresses
          .where((a) => !beforeIds.contains(str(a['id'])))
          .firstOrNull;
    }
    picked ??= shop.memberAddresses
            .where((a) => a['isDefault'] == true)
            .firstOrNull ??
        shop.memberAddresses.first;
    _applyMemberAddress(picked);
  }

  Future<void> _pickSavedAddress() async {
    if (shop.memberAddresses.isEmpty) {
      try {
        await shop.refreshMemberAddresses();
      } catch (_) {}
    }
    if (!mounted) return;
    final list = shop.memberAddresses;
    if (list.isEmpty) {
      await _openAddressEditor();
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Chọn địa chỉ nhận hàng',
                      style: TextStyle(
                          fontSize: 16.5,
                          fontWeight: FontWeight.w700,
                          color: Color(0xff111827)),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Đóng',
                    onPressed: () => Navigator.pop(ctx),
                    icon: const Icon(Icons.close, size: 20),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: list.length,
                  separatorBuilder: (_, __) =>
                      const Divider(height: 1, color: Color(0xffe5e7eb)),
                  itemBuilder: (_, i) {
                    final addr = list[i];
                    final full = [
                      str(addr['streetLine']),
                      str(addr['wardName']),
                      str(addr['districtName']),
                      str(addr['provinceName']),
                    ].where((s) => s.isNotEmpty).join(', ');
                    final selected = deliveryAddress == full &&
                        name.text.trim() == str(addr['recipientName']);
                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(vertical: 4),
                      leading: Icon(
                        selected
                            ? Icons.radio_button_checked_rounded
                            : Icons.radio_button_off_rounded,
                        size: 20,
                        color: selected ? brand : const Color(0xff9ca3af),
                      ),
                      title: Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 6,
                        children: [
                          Text(
                            '${str(addr['recipientName'])} · ${str(addr['recipientPhone'])}',
                            style: const TextStyle(
                                fontSize: 14, fontWeight: FontWeight.w600),
                          ),
                          if (addr['isDefault'] == true)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: const Color(0xfffef3f2),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: const Text(
                                'Mặc định',
                                style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: brand),
                              ),
                            ),
                        ],
                      ),
                      subtitle: Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Text(full,
                            style: const TextStyle(
                                fontSize: 12.5, color: Color(0xff6b7280))),
                      ),
                      trailing: IconButton(
                        tooltip: 'Sửa địa chỉ',
                        onPressed: () {
                          Navigator.pop(ctx);
                          unawaited(_openAddressEditor(addr));
                        },
                        icon: const Icon(Icons.edit_outlined,
                            size: 18, color: Color(0xff6b7280)),
                      ),
                      onTap: () {
                        Navigator.pop(ctx);
                        _applyMemberAddress(addr);
                      },
                    );
                  },
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () {
                  Navigator.pop(ctx);
                  unawaited(_openAddressEditor());
                },
                icon: const Icon(Icons.add_location_alt_outlined, size: 18),
                label: const Text('Thêm địa chỉ mới'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: brand,
                  side: const BorderSide(color: brand),
                  minimumSize: const Size(0, 44),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    final animDuration = reduce ? Duration.zero : KonniMotion.normal;
    return ListenableBuilder(
      listenable: shop,
      builder: (context, _) => Stack(
        children: [
          Scaffold(
            backgroundColor: KonniColors.canvas,
            appBar: AppBar(
              toolbarHeight: 56,
              title: const Text(
                'Đặt hàng',
                style: TextStyle(
                  fontSize: 17.5,
                  fontWeight: FontWeight.w700,
                  color: KonniColors.ink,
                ),
              ),
              centerTitle: false,
              elevation: 0,
              scrolledUnderElevation: 0,
              backgroundColor: KonniColors.canvas,
              surfaceTintColor: Colors.transparent,
              foregroundColor: KonniColors.ink,
            ),
            bottomNavigationBar:
                pending || quantities.isEmpty ? null : _checkoutBar(),
            body: SafeArea(
              top: false,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 600),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(14, 8, 14, 24),
                    children: [
                      if ((busy || shop.ordering) && !submitting)
                        const Padding(
                          padding: EdgeInsets.only(bottom: 10),
                          child: LinearProgressIndicator(
                            minHeight: 2,
                            color: brand,
                            backgroundColor: sakuraBorder,
                          ),
                        ),
                      if (pending)
                        PendingOrderCard(shop: shop, onRecovered: _receipt)
                      else ...[
                        if (error case final ApiError issue)
                          if (!_isDeliveryIssue(issue) && !_isPromoIssue(issue))
                            Padding(
                              padding: const EdgeInsets.only(bottom: 10),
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
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                    ),
                                    minimumSize: const Size(44, 36),
                                    visualDensity: VisualDensity.standard,
                                    tapTargetSize:
                                        MaterialTapTargetSize.padded,
                                  ),
                                  child: const Text(
                                    'Sổ địa chỉ',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                )
                              : null,
                        ),
                        const SizedBox(height: 10),
                        _section(
                          'Món trong đơn',
                          _summary(),
                          trailing: Text(
                            '${quantities.length} món',
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: KonniColors.inkMuted,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        _section('Ưu đãi & Điểm thành viên', _offersSection()),
                        const SizedBox(height: 10),
                        _section(
                          'Phương thức thanh toán',
                          _paymentAccordion(),
                        ),
                        AnimatedSize(
                          duration: animDuration,
                          curve: KonniMotion.curve,
                          alignment: Alignment.topCenter,
                          child: quote == null
                              ? const SizedBox.shrink()
                              : Padding(
                                  padding: const EdgeInsets.only(top: 10),
                                  child: _section(
                                    'Chi tiết thanh toán',
                                    _paymentBreakdownSection(),
                                  ),
                                ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: KonniOrderBlurOverlay(
              visible: submitting,
              title: 'Đang xử lý…',
              subtitle: 'Đang gửi đơn hàng của bạn',
            ),
          ),
        ],
      ),
    );
  }

  Widget _checkoutBar() {
    final currentQuote = quote;
    final hasOos = _hasOutOfStockItem;
    final ready = !hasOos &&
        currentQuote != null &&
        !busy &&
        _editable &&
        !_needsReview &&
        !shop.loading &&
        shop.error == null &&
        _quotedContext == _context;
    final savings = currentQuote == null
        ? 0
        : integer(currentQuote['discount']) +
            integer(currentQuote['pointsDiscount']);
    final displayedTotal = currentQuote != null
        ? integer(currentQuote['total'])
        : estimatedSubtotal;
    final hint = hasOos
        ? 'Có sản phẩm hết hàng, vui lòng điều chỉnh giỏ hàng.'
        : busy || _initializing
            ? 'Đang tính phí vận chuyển…'
            : error != null
                ? 'Kiểm tra thông tin trước khi đặt hàng.'
                : !validAddress || !validName || !validPhone
                    ? 'Điền địa chỉ nhận hàng để tính phí.'
                    : scheduled && slot == null && area != null
                        ? 'Chọn khung giờ giao để tính phí.'
                        : area == null && _areaOptions.isNotEmpty
                            ? 'Chọn khu vực giao để tính phí.'
                            : '';

    final summaryBlock = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          currentQuote == null ? 'Tạm tính' : 'Tổng thanh toán',
          style: const TextStyle(
            fontSize: 12,
            color: Color(0xff6b7280),
          ),
        ),
        const SizedBox(height: 1),
        DuoPriceCounter(
          text: vnd(displayedTotal),
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: brand,
          ),
        ),
        if (savings > 0 && !hasOos)
          Text(
            'Tiết kiệm ${vnd(savings)}',
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: Color(0xff16794f),
            ),
          )
        else if (!ready && hint.isNotEmpty)
          Semantics(
            liveRegion: true,
            child: Text(
              hint,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                color: hasOos ? brand : const Color(0xff6b7280),
              ),
            ),
          ),
      ],
    );
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: sakuraBorder)),
        boxShadow: [
          BoxShadow(
            color: Color(0x0d000000),
            blurRadius: 10,
            offset: Offset(0, -3),
          ),
        ],
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final scaled15 = MediaQuery.textScalerOf(context).scale(15);
              final stackBar =
                  scaled15 >= 24 || (constraints.maxWidth < 340 && scaled15 >= 20);
              final actionButton = DuoPressButton(
                minWidth: stackBar ? double.infinity : 124,
                height: 46,
                borderRadius: 10,
                padding: EdgeInsets.symmetric(horizontal: stackBar ? 12 : 20),
                onPressed: ready ? _submit : null,
                child: Text(
                  submitting ? 'Đang gửi…' : 'Đặt hàng',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w700),
                ),
              );
              return stackBar
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        summaryBlock,
                        const SizedBox(height: 8),
                        actionButton,
                      ],
                    )
                  : Row(
                      children: [
                        Expanded(child: summaryBlock),
                        const SizedBox(width: 12),
                        actionButton,
                      ],
                    );
            },
          ),
        ),
      ),
    );
  }

  Widget _section(String title, Widget child, {Widget? trailing}) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: sakuraBorder),
        boxShadow: konniCardShadow,
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.all(14),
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
                        color: Color(0xff111827)),
                  ),
                ),
                if (trailing != null) trailing,
              ]),
              const SizedBox(height: 10),
              child,
            ],
          ),
        ),
      ),
    );
  }

  Widget _delivery() {
    final eta = _resolvedZoneEta();
    final reduce = MediaQuery.disableAnimationsOf(context);
    final animDuration = reduce ? Duration.zero : KonniMotion.normal;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (error case final ApiError issue)
        if (_isDeliveryIssue(issue)) _problem(issue),
      AnimatedSize(
        duration: animDuration,
        curve: KonniMotion.curve,
        alignment: Alignment.topCenter,
        child: editing ? _form() : _recipientSummary(eta: eta),
      ),
      AnimatedSize(
        duration: animDuration,
        curve: KonniMotion.curve,
        alignment: Alignment.topCenter,
        child: _deliveryOptions(),
      ),
      if (!scheduled && eta.isEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text('Cửa hàng sẽ liên hệ để xác nhận giờ giao.',
              style: Theme.of(context).textTheme.bodySmall),
        ),
    ]);
  }

  Widget _recipientSummary({String eta = ''}) {
    final isMember = shop.isMemberSignedIn;
    return Material(
      color: const Color(0xfff4f5f7),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: isMember && _editable ? _pickSavedAddress : null,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xffe5e7eb)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 2),
                child: Icon(Icons.location_on_rounded, size: 20, color: brand),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          '${name.text.trim()} · $number',
                          style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: Color(0xff111827)),
                        ),
                        if (isMember && _selectedAddressIsDefault)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xfffef3f2),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: const Text(
                              'Mặc định',
                              style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: brand),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      deliveryAddress,
                      style: const TextStyle(
                          fontSize: 13, height: 1.4, color: Color(0xff4b5563)),
                    ),
                    if (eta.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: const Color(0xffeef9f3),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.local_shipping_outlined,
                                size: 13, color: Color(0xff16794f)),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                'Dự kiến nhận: $eta',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xff16794f),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (isMember)
                const Padding(
                  padding: EdgeInsets.only(left: 4, top: 2),
                  child: Icon(Icons.chevron_right_rounded,
                      size: 20, color: Color(0xff6b7280)),
                )
              else
                TextButton(
                  onPressed:
                      _editable ? () => setState(() => editing = true) : null,
                  style: TextButton.styleFrom(
                    foregroundColor: brand,
                    minimumSize: const Size(44, 44),
                    visualDensity: VisualDensity.standard,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    tapTargetSize: MaterialTapTargetSize.padded,
                  ),
                  child: const Text('Sửa',
                      style: TextStyle(
                          fontSize: 13, fontWeight: FontWeight.w600)),
                ),
            ],
          ),
        ),
      ),
    );
  }

  InputDecoration _recipientDecoration(
          String label, String hint, IconData icon) =>
      InputDecoration(
        labelText: label,
        hintText: hint,
        filled: true,
        fillColor: KonniColors.surfaceSubtle,
        isDense: true,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        labelStyle:
            const TextStyle(fontSize: 13, color: KonniColors.inkMuted),
        floatingLabelStyle: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: KonniColors.ink,
        ),
        hintStyle:
            const TextStyle(fontSize: 13, color: KonniColors.inkSubtle),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: KonniColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: KonniColors.ink, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: KonniColors.danger),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: KonniColors.danger, width: 1.5),
        ),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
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
            const Text('Chọn Tỉnh/Thành phố, Phường/Xã toàn quốc hoặc khu vực giao nhanh nội khu.',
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
                    selectedColor: const Color(0xfffef3f2),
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
                      child: Text('Giao nhanh nội khu',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 12)),
                    ),
                    selected: !_nationalMode,
                    selectedColor: const Color(0xfffef3f2),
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
                    selectedColor: const Color(0xfffef3f2),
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
      if (visibleOptions.isNotEmpty && showPicker) const SizedBox(height: 8),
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

  List<(String, String, String, IconData, bool, String?)> _paymentOptions() {
    final payCfg = shop.catalog?.paymentConfig ?? const <String, dynamic>{};
    final hasConfig = payCfg.isNotEmpty;
    final codReason = _codDisabledReason();
    final showVietQr = !hasConfig || payCfg['vietqrEnabled'] != false;
    final showCreditCard = !hasConfig ||
        !payCfg.containsKey('creditCardEnabled') ||
        payCfg['creditCardEnabled'] == true;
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
      if (showVietQr ||
          (!showCreditCard && !showMomo && !showZaloPay && codReason != null))
        (
          'vietqr_sepay',
          'Chuyển khoản VietQR 1 chạm',
          'Tự điền số tiền & mã đơn, xác nhận nhanh',
          Icons.qr_code_2_rounded,
          true,
          null,
        ),
      if (showCreditCard)
        (
          'credit_card',
          'Thẻ tín dụng / Ghi nợ (Visa, Mastercard, JCB)',
          'Thanh toán thẻ quốc tế qua cổng bảo mật hoặc quẹt thẻ POS',
          Icons.credit_card_rounded,
          true,
          null,
        ),
      if (showZaloPay)
        (
          'zalopay',
          'Ví điện tử ZaloPay',
          'Thanh toán nhanh qua ZaloPay hoặc thẻ nội địa',
          Icons.account_balance_wallet_rounded,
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
    return options;
  }

  String _paymentExpandedHint(String id) => switch (id) {
        'vietqr_sepay' =>
          'Mã QR tự điền số tiền & nội dung sẽ hiển thị ngay sau khi đặt hàng.',
        'credit_card' =>
          'Hướng dẫn thanh toán Thẻ tín dụng (Visa, Mastercard, JCB) sẽ hiển thị ngay sau khi đặt hàng.',
        'momo' =>
          'Hướng dẫn thanh toán Ví MoMo sẽ hiển thị ngay sau khi đặt hàng.',
        'zalopay' =>
          'Hướng dẫn thanh toán ZaloPay sẽ hiển thị ngay sau khi đặt hàng.',
        _ => '',
      };

  Widget _paymentAccordion() {
    final options = _paymentOptions();
    final reduce = MediaQuery.disableAnimationsOf(context);
    final animDuration = reduce ? Duration.zero : KonniMotion.fast;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < options.length; i++) ...[
          if (i > 0) const SizedBox(height: 8),
          _paymentOptionCard(
            option: options[i],
            selected: _paymentMethod == options[i].$1,
            reduce: reduce,
            animDuration: animDuration,
          ),
        ],
      ],
    );
  }

  Widget _paymentOptionCard({
    required (String, String, String, IconData, bool, String?) option,
    required bool selected,
    required bool reduce,
    required Duration animDuration,
  }) {
    final id = option.$1;
    final title = option.$2;
    final subtitle = option.$3;
    final icon = option.$4;
    final enabled = option.$5;
    final disabledReason = option.$6;
    final canTap = enabled && _editable;
    final extraHint = selected && enabled ? _paymentExpandedHint(id) : '';
    final showDetails = selected || disabledReason != null;

    final borderColor = selected
        ? KonniColors.brand
        : enabled
            ? KonniColors.border
            : const Color(0xffe5e7eb);
    final bgColor = selected
        ? KonniColors.brandSoft
        : enabled
            ? KonniColors.canvas
            : KonniColors.surfaceSubtle;

    return Semantics(
      button: true,
      selected: selected,
      enabled: enabled,
      inMutuallyExclusiveGroup: true,
      child: AnimatedContainer(
        duration: animDuration,
        curve: KonniMotion.curve,
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: borderColor,
            width: selected ? 1.4 : 1.0,
          ),
        ),
        child: Material(
          type: MaterialType.transparency,
          borderRadius: BorderRadius.circular(12),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: Key('payment-option-$id'),
            onTap: !canTap
                ? null
                : () {
                    setState(() {
                      _paymentMethod = id;
                      if (payload != null) {
                        payload = {
                          ...payload!,
                          'paymentMethod': _paymentMethod,
                        };
                      }
                    });
                  },
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 52),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 11,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 20,
                          height: 20,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: selected
                                  ? KonniColors.brand
                                  : enabled
                                      ? KonniColors.borderStrong
                                      : const Color(0xffd1d5db),
                              width: selected ? 1.8 : 1.5,
                            ),
                            color: Colors.white,
                          ),
                          alignment: Alignment.center,
                          child: AnimatedScale(
                            duration: animDuration,
                            curve: KonniMotion.spring,
                            scale: selected ? 1.0 : 0.0,
                            child: Container(
                              width: 10,
                              height: 10,
                              decoration: const BoxDecoration(
                                shape: BoxShape.circle,
                                color: KonniColors.brand,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Icon(
                          icon,
                          size: 20,
                          color: selected
                              ? KonniColors.brand
                              : enabled
                                  ? KonniColors.inkSecondary
                                  : KonniColors.inkSubtle,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                title,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: selected
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: enabled
                                      ? KonniColors.ink
                                      : KonniColors.inkMuted,
                                ),
                              ),
                              if (id == 'vietqr_sepay')
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xffeef9f3),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: const Text(
                                    'Nhanh nhất',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xff15803d),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    AnimatedSize(
                      duration: animDuration,
                      curve: KonniMotion.curve,
                      alignment: Alignment.topCenter,
                      child: !showDetails
                          ? const SizedBox.shrink()
                          : Padding(
                              padding: const EdgeInsets.fromLTRB(30, 8, 0, 0),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    subtitle,
                                    style: TextStyle(
                                      fontSize: 12,
                                      height: 1.38,
                                      color: disabledReason != null
                                          ? KonniColors.danger
                                          : KonniColors.inkSecondary,
                                    ),
                                  ),
                                  if (extraHint.isNotEmpty) ...[
                                    const SizedBox(height: 3),
                                    Text(
                                      extraHint,
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        height: 1.35,
                                        color: KonniColors.inkMuted,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  String? _lineOosLabel(String productId, int qty) {
    final p = shop.product(productId);
    if (p == null || !p.purchasable || p.stock <= 0) return 'Hết hàng';
    if (qty > p.stock) return 'Chỉ còn ${p.stock} sản phẩm';
    return null;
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
              oosLabel: _lineOosLabel(line.key, line.value),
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
            oosLabel: _lineOosLabel(
                str(line['productId']), integer(line['quantity'])),
          ),
      ],
      const SizedBox(height: 10),
      const Divider(height: 1, color: Color(0xffe5e7eb)),
      const SizedBox(height: 10),
      Row(
        children: [
          const Icon(Icons.edit_note_outlined,
              size: 19, color: Color(0xff6b7280)),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: note,
              enabled: _editable,
              maxLength: 300,
              maxLines: 1,
              onChanged: (_) => setState(() {}),
              style: const TextStyle(fontSize: 13),
              decoration: InputDecoration(
                counterText: '',
                hintText: 'Lời nhắn cho Konni Mart (không bắt buộc)...',
                hintStyle:
                    const TextStyle(fontSize: 12.5, color: Color(0xff9ca3af)),
                filled: true,
                fillColor: KonniColors.surfaceSubtle,
                isDense: true,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: KonniColors.border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: KonniColors.border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide:
                      const BorderSide(color: KonniColors.ink, width: 1.4),
                ),
              ),
            ),
          ),
        ],
      ),
    ]);
  }

  Widget _offersSection() {
    final activePromo = promo.text.trim().toUpperCase();
    final hasPoints = shop.isMemberSignedIn &&
        (shop.memberLoyalty?['pointsBalance'] is int) &&
        (shop.memberLoyalty!['pointsBalance'] as int) > 0;
    final ptsBalance =
        hasPoints ? (shop.memberLoyalty!['pointsBalance'] as int) : 0;
    final policy = shop.memberLoyaltyPolicy;
    final ptsValue = (quote?['pointValueVnd'] is int &&
            (quote!['pointValueVnd'] as int) > 0)
        ? quote!['pointValueVnd'] as int
        : shop.memberPointValueVnd;
    final activePtsDiscount = integer(quote?['pointsDiscount']);
    final activePtsRedeemed = integer(quote?['pointsRedeemed']);

    // Compute local / server-reported cap & blocked reason
    String? blockedReason;
    var maxRedeemPts = ptsBalance;
    var maxRedeemVnd = ptsBalance * ptsValue;
    var maxPctCap = 100;

    if (quote?['redeemBlockedReason'] is String &&
        (quote!['redeemBlockedReason'] as String).trim().isNotEmpty) {
      blockedReason = (quote!['redeemBlockedReason'] as String).trim();
      maxRedeemPts = 0;
      maxRedeemVnd = 0;
    } else if (quote?['maxRedeemablePoints'] is int) {
      maxRedeemPts = (quote!['maxRedeemablePoints'] as int).clamp(0, ptsBalance);
      maxRedeemVnd = quote?['maxRedeemableVnd'] is int
          ? quote!['maxRedeemableVnd'] as int
          : maxRedeemPts * ptsValue;
      maxPctCap = policy['maxRedeemPctOfSubtotal'] is int
          ? policy['maxRedeemPctOfSubtotal'] as int
          : 50;
    } else if (policy.isNotEmpty) {
      final redeemEnabled = policy['redeemEnabled'] != false;
      final minPts = policy['minRedeemPoints'] is int
          ? policy['minRedeemPoints'] as int
          : 1;
      maxPctCap = policy['maxRedeemPctOfSubtotal'] is int
          ? policy['maxRedeemPctOfSubtotal'] as int
          : 50;
      final minOrder = policy['minOrderVndToRedeem'] is int
          ? policy['minOrderVndToRedeem'] as int
          : 0;
      final maxOrderVnd = policy['maxRedeemVndPerOrder'] is int
          ? policy['maxRedeemVndPerOrder'] as int
          : 0;
      final netSub =
          (estimatedSubtotal - integer(quote?['discount'])).clamp(0, 999999999);
      final pctCapVnd = (netSub * maxPctCap) ~/ 100;
      final allowedVnd = maxOrderVnd > 0 && maxOrderVnd < pctCapVnd
          ? maxOrderVnd
          : pctCapVnd;
      final maxByCap = ptsValue > 0 ? allowedVnd ~/ ptsValue : 0;
      if (!redeemEnabled) {
        blockedReason = 'Cửa hàng đang tạm tắt đổi điểm trực tiếp.';
        maxRedeemPts = 0;
        maxRedeemVnd = 0;
      } else if (minOrder > 0 && estimatedSubtotal < minOrder) {
        blockedReason = 'Đơn tối thiểu ${vnd(minOrder)} mới được dùng điểm.';
        maxRedeemPts = 0;
        maxRedeemVnd = 0;
      } else {
        maxRedeemPts = maxByCap < ptsBalance ? maxByCap : ptsBalance;
        if (ptsBalance < minPts) {
          blockedReason = 'Cần tối thiểu $minPts điểm để đổi.';
          maxRedeemPts = 0;
        } else if (maxRedeemPts < minPts) {
          blockedReason =
              'Đơn chưa đủ giá trị để đổi tối thiểu $minPts điểm.';
          maxRedeemPts = 0;
        }
        maxRedeemVnd = maxRedeemPts * ptsValue;
      }
    }

    final displayPts = _usePoints && activePtsRedeemed > 0
        ? activePtsRedeemed
        : (maxRedeemPts > 0 ? maxRedeemPts : ptsBalance);
    final canTogglePoints = _editable && blockedReason == null && maxRedeemPts > 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          onTap: !_editable
              ? null
              : () => showVoucherPickerSheet(
                    context,
                    shop,
                    subtotal: estimatedSubtotal,
                    quantities: quantities,
                    usingPoints: _usePoints,
                    activeCode: promo.text,
                    onSelectCode: (code) {
                      promo.text = code;
                      _autoAppliedPromo = false;
                      _inputsChanged();
                    },
                  ),
          borderRadius: BorderRadius.circular(8),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  const Icon(Icons.confirmation_number_outlined,
                      size: 19, color: brand),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Mã ưu đãi',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: Color(0xff111827),
                      ),
                    ),
                  ),
                  if (activePromo.isNotEmpty)
                    Container(
                      padding:
                          const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: _autoAppliedPromo
                            ? const Color(0xffeef9f3)
                            : const Color(0xfffef3f2),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        activePromo,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: _autoAppliedPromo
                              ? const Color(0xff16794f)
                              : brand,
                        ),
                      ),
                    )
                  else
                    const Flexible(
                      child: Text(
                        'Chọn hoặc nhập mã',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: Color(0xff6b7280),
                        ),
                      ),
                    ),
                  const SizedBox(width: 4),
                  const Icon(Icons.chevron_right_rounded,
                      size: 18, color: Color(0xff9ca3af)),
                ],
              ),
            ),
          ),
        ),
        if (hasPoints) ...[
          const Divider(height: 12, color: Color(0xffe5e7eb)),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            activeColor: brand,
            value: blockedReason == null && _usePoints,
            onChanged: !canTogglePoints
                ? null
                : (v) => _inputsChanged(change: () => _usePoints = v),
            title: Text(
              'Dùng $displayPts điểm thành viên',
              style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: Color(0xff111827)),
            ),
            subtitle: Text(
              blockedReason ??
                  (_usePoints && activePtsDiscount > 0
                      ? 'Đang giảm ${vnd(activePtsDiscount)} (1 điểm = ${vnd(ptsValue)})'
                      : maxPctCap < 100
                          ? 'Giảm tối đa ${vnd(maxRedeemVnd)} (tối đa $maxPctCap% tiền hàng)'
                          : 'Giảm tối đa ${vnd(maxRedeemVnd)}'),
              style: TextStyle(
                fontSize: 12,
                color: blockedReason != null
                    ? const Color(0xffb45309)
                    : (_usePoints && activePtsDiscount > 0
                        ? const Color(0xff16794f)
                        : const Color(0xff6b7280)),
                fontWeight: _usePoints && activePtsDiscount > 0
                    ? FontWeight.w600
                    : FontWeight.normal,
              ),
            ),
          ),
        ],
        AnimatedSize(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : KonniMotion.fast,
          curve: KonniMotion.curve,
          alignment: Alignment.topCenter,
          child: switch (error) {
            final ApiError issue when _isPromoIssue(issue) => _problem(issue),
            _ => const SizedBox.shrink(),
          },
        ),
      ],
    );
  }

  Widget _paymentBreakdownSection() {
    final currentQuote = quote!;
    final shipping = integer(currentQuote['shipping']);
    final discount = integer(currentQuote['discount']);
    final pointsDiscount = integer(currentQuote['pointsDiscount']);
    final pointsRedeemed = integer(currentQuote['pointsRedeemed']);
    final estimatedEarnPoints = integer(currentQuote['estimatedEarnPoints']);
    final total = integer(currentQuote['total']);
    final finalLabel = _paymentMethod == 'cod'
        ? 'Dự kiến trả khi nhận'
        : 'Tổng thanh toán';
    final reduce = MediaQuery.disableAnimationsOf(context);

    return AnimatedSize(
      duration: reduce ? Duration.zero : KonniMotion.fast,
      curve: KonniMotion.curve,
      alignment: Alignment.topCenter,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
        _amount('Tổng tiền hàng', integer(currentQuote['subtotal'])),
        _amount(
          'Phí vận chuyển',
          shipping,
          valueText: shipping == 0 ? 'Miễn phí' : null,
          valueColor: shipping == 0 ? const Color(0xff16794f) : null,
        ),
        if (integer(currentQuote['crossSellDiscount']) > 0)
          _amount(
            'Ưu đãi mua kèm',
            -integer(currentQuote['crossSellDiscount']),
            valueColor: const Color(0xff16794f),
          ),
        if (discount - integer(currentQuote['crossSellDiscount']) > 0)
          _amount(
            'Giảm giá Voucher',
            -(discount - integer(currentQuote['crossSellDiscount'])),
            valueColor: const Color(0xff16794f),
          ),
        if (pointsDiscount > 0)
          _amount(
            pointsRedeemed > 0
                ? 'Đổi $pointsRedeemed điểm thành viên'
                : 'Đổi điểm thành viên',
            -pointsDiscount,
            valueColor: const Color(0xff16794f),
          ),
        const Divider(height: 14, color: Color(0xffe5e7eb)),
        _amount(finalLabel, total, highlight: true),
        if (estimatedEarnPoints > 0)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: const Color(0xffeef9f3),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  const Icon(Icons.stars_rounded,
                      size: 16, color: Color(0xff16794f)),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Hoàn tất đơn nhận +$estimatedEarnPoints điểm thành viên',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Color(0xff16794f),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (previousTotal != null && previousTotal != total)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              'Tổng tiền đã cập nhật từ ${vnd(previousTotal!)} thành ${vnd(total)}.',
              style: const TextStyle(fontSize: 12, color: Color(0xff6b7280)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _orderLine({
    required String name,
    required String image,
    required String detail,
    required int total,
    String? oosLabel,
  }) {
    final isOos = oosLabel != null && oosLabel.isNotEmpty;
    final largeText = MediaQuery.textScalerOf(context).scale(13.5) >= 19;
    final priceText = Text(
      vnd(total),
      style: TextStyle(
        fontSize: 13.5,
        fontWeight: FontWeight.w700,
        color: isOos ? const Color(0xff9ca3af) : const Color(0xff111827),
      ),
    );
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: isOos ? const EdgeInsets.all(8) : EdgeInsets.zero,
      decoration: isOos
          ? BoxDecoration(
              color: const Color(0xfffef3f2),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xffe5e7eb)),
            )
          : null,
      child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: SizedBox(width: 54, height: 54, child: ProductImage(src: image)),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: Color(0xff111827),
                ),
              ),
              if (detail.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  detail,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xff6b7280),
                  ),
                ),
              ],
              if (largeText) ...[
                const SizedBox(height: 4),
                priceText,
              ],
              if (isOos) ...[
                const SizedBox(height: 4),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: brand,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    oosLabel,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        if (!largeText) ...[
          const SizedBox(width: 8),
          priceText,
        ],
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

  Widget _amount(
    String label,
    int value, {
    bool highlight = false,
    String? valueText,
    Color? valueColor,
  }) {
    final theme = Theme.of(context);
    final largeText = MediaQuery.textScalerOf(context).scale(14) >= 19;
    final labelWidget = Text(
      label,
      style: highlight
          ? const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: Color(0xff111827))
          : const TextStyle(fontSize: 13, color: Color(0xff4b5563)),
    );
    final valueWidget = Text(
      valueText ?? vnd(value),
      style: highlight
          ? theme.textTheme.titleMedium
              ?.copyWith(color: brand, fontWeight: FontWeight.w800)
          : TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: valueColor ?? const Color(0xff111827),
            ),
    );
    return Padding(
      padding: EdgeInsets.symmetric(vertical: highlight ? 4 : 3),
      child: largeText
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                labelWidget,
                const SizedBox(height: 2),
                valueWidget,
              ],
            )
          : Row(children: [
              Expanded(child: labelWidget),
              const SizedBox(width: 8),
              valueWidget,
            ]),
    );
  }
}
