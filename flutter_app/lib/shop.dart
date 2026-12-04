import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';

class Shop extends ChangeNotifier {
  Shop(this.api);
  final StoreApi api;

  Catalog? catalog;
  String lastSearchQuery = '';

  void rememberSearchQuery(String value) {
    lastSearchQuery = value;
    notifyListeners();
  }

  Json? _deliveryPreference;
  List<Json> recentOrders = [];
  String? homeHistoryError;
  int _homeRevision = 0;
  bool _homeLoading = false;

  Json? get deliveryPreference {
    final preference = _deliveryPreference;
    final current = catalog;
    if (preference == null ||
        current == null ||
        preference['branch'] != current.branchId) return null;
    return current.deliveryZones
        .where((zone) =>
            zone['active'] != false &&
            (str(zone['id']).isNotEmpty
                ? zone['id'] == preference['id']
                : zone['name'] == preference['name']))
        .firstOrNull;
  }

  String get _deliveryPreferenceKey =>
      'konni.delivery-area.${Uri.parse(api.base).authority}';

  Future<void> selectDeliveryArea(Json zone) async {
    final current = catalog;
    if (current == null ||
        !current.deliveryZones.any((item) =>
            item['active'] != false &&
            item['id'] == zone['id'] &&
            item['name'] == zone['name'])) {
      throw const ApiError('Khu vực này vừa thay đổi. Hãy tải lại danh mục.');
    }
    final preference = <String, dynamic>{
      'id': zone['id'],
      'name': zone['name'],
      'branch': current.branchId
    };
    final saved = await _preferences?.setString(
        _deliveryPreferenceKey, jsonEncode(preference));
    if (saved != true)
      throw const ApiError('Chưa lưu được khu vực. Hãy thử lại.');
    _deliveryPreference = preference;
    notifyListeners();
  }

  Future<void> refreshHomeContext() async {
    if (_homeLoading || restoring) return;
    _homeLoading = true;
    final revision = _homeRevision;
    try {
      final owner = await api.sessionFingerprint(create: false);
      final result = await api.orders();
      final currentOwner = await api.sessionFingerprint(create: false);
      if (revision != _homeRevision || owner != currentOwner) return;
      recentOrders = result;
      homeHistoryError = null;
    } on ApiError catch (error) {
      if (revision != _homeRevision) return;
      if (error.code == 'ORDER_SESSION_UNAVAILABLE') {
        recentOrders = [];
        homeHistoryError = null;
      } else {
        homeHistoryError = 'Chưa cập nhật được đơn hàng. Chạm để thử lại.';
      }
    } catch (_) {
      if (revision == _homeRevision)
        homeHistoryError = 'Chưa cập nhật được đơn hàng. Chạm để thử lại.';
    } finally {
      _homeLoading = false;
      notifyListeners();
    }
  }

  bool loading = false;
  String? error;
  final Map<String, int> cart = {};
  final Set<String> favorites = {};
  final Set<String> uncheckedCartItems = {};
  String coupon = '';
  SharedPreferences? _preferences;
  Json? pending;
  Json? checkoutDraft;
  Json? lastOrder;
  ApiError? recoveryError;
  bool restoring = true;
  bool ordering = false;
  String? unavailablePending;
  final Map<String, Product> _products = {};

  List<Product> get products => catalog?.products ?? [];
  Product? product(String id) => _products[id];
  int get count => cart.values.fold(0, (sum, quantity) => sum + quantity);
  int get subtotal => cart.entries.fold(
      0, (sum, line) => sum + (product(line.key)?.price ?? 0) * line.value);

  Set<String> get selectedCartIds =>
      cart.keys.where((id) => !uncheckedCartItems.contains(id)).toSet();

  bool get checkoutLocked =>
      pending != null || ordering || restoring || unavailablePending != null;

  Map<String, int> checkoutQuantities(
      {Set<String>? selected, (String, int)? buyNow}) {
    if (buyNow != null) return {buyNow.$1: buyNow.$2};
    return {
      for (final line in cart.entries)
        if (selected == null || selected.contains(line.key))
          line.key: line.value
    };
  }

  List<Json> get items => checkoutItems();

  List<Json> checkoutItems({Set<String>? selected, (String, int)? buyNow}) => [
        for (final line
            in checkoutQuantities(selected: selected, buyNow: buyNow).entries)
          {
            'productId': line.key,
            'qty': line.value,
            'quantity': line.value,
            'isMustHave': false,
          },
      ];

  Future<void> initialize() async {
    loading = true;
    notifyListeners();
    try {
      _preferences = await SharedPreferences.getInstance();
      final saved =
          object(jsonDecode(_preferences?.getString('konni.cart') ?? '{}'));
      cart.addEntries(saved.entries
          .where((line) => integer(line.value) > 0)
          .map((line) => MapEntry(line.key, integer(line.value))));
      favorites.addAll(_preferences?.getStringList('konni.favorites') ?? []);
      uncheckedCartItems.addAll(
          (_preferences?.getStringList('konni.cart-unchecked') ?? [])
              .where(cart.containsKey));
      coupon = _preferences?.getString('konni.coupon') ?? '';
      final savedArea = _preferences?.getString(_deliveryPreferenceKey);
      if (savedArea != null)
        _deliveryPreference = object(jsonDecode(savedArea));
    } catch (_) {
      // A corrupted local preference must not prevent public catalog access.
    }
    try {
      final stored = await api.storage.read(key: _pendingKey);
      if (stored != null) {
        final value = object(jsonDecode(stored));
        final key = str(value['key']);
        if (key.startsWith('LOCAL-') ||
            value['trial'] == true ||
            object(value['body'])['trial'] == true) {
          await api.storage.delete(key: _pendingKey);
        } else {
          if (key.isEmpty ||
              integer(value['version']) != 1 ||
              value['body'] is! Map) {
            throw const FormatException('Unsupported pending order');
          }
          final owner = await api.sessionFingerprint(create: false);
          if (value['owner'] != null && value['owner'] != owner) {
            throw const ApiError(
                'Phiên mua hàng hiện tại khác phiên đã gửi đơn.');
          }
          pending = value;
        }
      }
    } catch (_) {
      unavailablePending =
          'Không đọc được yêu cầu đặt hàng đang lưu trên thiết bị.';
    }
    restoring = false;
    await Future.wait([refresh(), checkPending()]);
    if (_deliveryPreference == null) {
      try {
        final saved = await api.storage.read(key: 'konni.saved-recipient');
        if (saved != null) {
          final recipient = object(jsonDecode(saved));
          final zone = catalog?.deliveryZones
              .where((item) =>
                  item['id'] == recipient['area'] ||
                  item['name'] == recipient['area'])
              .firstOrNull;
          if (zone != null && recipient['branch'] == catalog?.branchId) {
            _deliveryPreference = {...zone, 'branch': recipient['branch']};
            notifyListeners();
          }
        }
      } catch (_) {
        // Public browsing remains available when optional saved information cannot be read.
      }
    }
  }

  Future<void> checkPending() async {
    if (pending == null || ordering) return;
    try {
      await recover();
    } on ApiError {
      // PendingOrderCard displays the latest result and available action.
    }
  }

  String get _pendingKey =>
      'konni.pending-order.${Uri.parse(api.base).authority}';

  Future<void> refresh() async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      final latest = await api.catalog();
      catalog = latest;
      _products
        ..clear()
        ..addEntries(
            latest.products.map((product) => MapEntry(product.id, product)));
    } catch (cause) {
      error = cause.toString();
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> _saveCart() async {
    await _preferences?.setString('konni.cart', jsonEncode(cart));
    await _preferences?.setStringList(
        'konni.cart-unchecked', uncheckedCartItems.toList());
  }

  Future<void> selectCartItems(Iterable<String> ids, bool selected) async {
    if (checkoutLocked) return;
    for (final id in ids.where(cart.containsKey)) {
      if (selected) {
        uncheckedCartItems.remove(id);
      } else {
        uncheckedCartItems.add(id);
      }
    }
    notifyListeners();
    await _saveCart();
  }

  Future<void> setQuantity(String id, int quantity) async {
    if (checkoutLocked) return;
    if (quantity > (cart[id] ?? 0) && catalog?.acceptingOrders != true) return;
    final limit = product(id)?.stock ?? 0;
    if (quantity <= 0) {
      cart.remove(id);
      uncheckedCartItems.remove(id);
    } else if (quantity <= limit || quantity < (cart[id] ?? 0)) {
      cart[id] = quantity;
    }
    notifyListeners();
    await _saveCart();
  }

  Future<void> toggleFavorite(String id) async {
    if (!favorites.add(id)) favorites.remove(id);
    notifyListeners();
    await _preferences?.setStringList('konni.favorites', favorites.toList());
  }

  Future<void> setCoupon(String value) async {
    if (pending != null || ordering) return;
    coupon = value.trim().toUpperCase();
    notifyListeners();
    await _preferences?.setString('konni.coupon', coupon);
  }

  Future<int> addRebuy(List<Json> lines) async {
    if (checkoutLocked) {
      throw const ApiError('Hãy kiểm tra đơn đang gửi trước khi mua lại.');
    }
    await refresh();
    if (error != null) throw ApiError(error!);
    if (catalog?.acceptingOrders != true) {
      throw const ApiError('Cửa hàng đang tạm ngưng nhận đơn mới.',
          code: 'BRANCH_PAUSED');
    }
    var added = 0;
    for (final line in lines) {
      final id = str(line['productId'] ?? line['product_id']);
      final current = cart[id] ?? 0;
      final available = min(product(id)?.stock ?? 0,
          integer(line['availableStock'] ?? product(id)?.stock));
      final increment = min(max(0, available - current),
          integer(line['requestedQty'] ?? line['quantity']));
      if (increment > 0 && line['active'] != false) {
        cart[id] = current + increment;
        added += increment;
      }
    }
    notifyListeners();
    await _saveCart();
    return added;
  }

  Future<Json> place(Json body,
      {Set<String>? selected, (String, int)? buyNow}) async {
    if (pending != null ||
        ordering ||
        restoring ||
        unavailablePending != null) {
      throw const ApiError('Hãy kiểm tra yêu cầu đặt hàng đang chờ trước.');
    }
    final current = checkoutItems(selected: selected, buyNow: buyNow);
    if (current.isEmpty ||
        jsonEncode(rows(body['items'])) != jsonEncode(current)) {
      throw const ApiError('Giỏ hàng đã thay đổi. Hãy kiểm tra lại báo giá.');
    }
    ordering = true;
    recoveryError = null;
    notifyListeners();
    try {
      final owner = await api.sessionFingerprint();
      final intent = {
        'version': 1,
        'key': requestKey(),
        'owner': owner,
        'fromCart': buyNow == null,
        'body': body
      };
      await api.storage.write(key: _pendingKey, value: jsonEncode(intent));
      pending = intent;
      return await _send(intent);
    } finally {
      ordering = false;
      notifyListeners();
    }
  }

  Future<Json> _send(Json intent) async {
    final Json order;
    try {
      order = await api.submitOrder(object(intent['body']), str(intent['key']));
    } on ApiError catch (error) {
      const definitiveRejections = {
        'INVALID_RECIPIENT',
        'EMPTY_CART',
        'INVALID_CART_ITEM',
        'PRODUCT_UNAVAILABLE',
        'BRANCH_PAUSED',
        'INVALID_PROMO',
        'PROMO_EXHAUSTED',
        'QUOTE_CHANGED',
        'QUOTE_EXPIRED',
        'QUOTE_REQUIRED',
        'INSUFFICIENT_STOCK',
        'INVALID_ITEM_QTY',
        'SKU_NOT_IN_BRANCH',
        'BRANCH_NOT_FOUND',
        'PROMO_MIN_NOT_MET',
        'DELIVERY_ZONE_UNAVAILABLE',
        'ADDRESS_OUT_OF_ZONE',
        'MIN_ORDER_NOT_MET',
        'DELIVERY_SLOT_UNAVAILABLE',
        'SLOT_UNAVAILABLE',
        'ADDRESS_VERIFICATION_EXPIRED',
      };
      if (definitiveRejections.contains(error.code) &&
          error.status >= 400 &&
          error.status < 500) {
        await api.storage.delete(key: _pendingKey);
        pending = null;
      }
      rethrow;
    }
    if (!_confirmedOrder(order)) {
      throw const ApiError(
          'Chưa nhận được mã đơn. Hãy kiểm tra trạng thái yêu cầu.');
    }
    await _finish(order);
    return order;
  }

  bool _confirmedOrder(Json order) => orderId(order).startsWith('KM');

  Future<void> _finish(Json order) async {
    lastOrder = order;
    checkoutDraft = null;
    if (pending?['fromCart'] != false) {
      for (final line in rows(object(pending?['body'])['items'])) {
        final id = str(line['productId']);
        if (cart[id] == integer(line['qty'] ?? line['quantity'])) {
          cart.remove(id);
          uncheckedCartItems.remove(id);
        }
      }
      await _saveCart();
    }
    await api.storage.delete(key: _pendingKey);
    pending = null;
    recoveryError = null;
  }

  Future<Json> recover({bool resend = false, bool dismiss = false}) async {
    final intent = pending;
    if (intent == null || ordering) return {};
    ordering = true;
    notifyListeners();
    try {
      final owner = await api.sessionFingerprint(create: false);
      if (intent['owner'] != null && intent['owner'] != owner) {
        throw const ApiError('Cần phiên mua hàng ban đầu để tra đơn đã gửi.',
            code: 'ORDER_SESSION_UNAVAILABLE');
      }
      final response = await api.orderRequest(str(intent['key']));
      final order = object(response['order']);
      if (_confirmedOrder(order)) {
        await _finish(order);
        return order;
      }
      final missing = ['missing', 'not_found'].contains(response['status']);
      final rejected = ['failed', 'rejected'].contains(response['status']);
      if (resend && missing) return await _send(intent);
      if (dismiss && rejected) {
        await api.storage.delete(key: _pendingKey);
        pending = null;
        recoveryError = null;
        return {};
      }
      throw ApiError(
        missing
            ? 'Cửa hàng chưa tìm thấy yêu cầu. Bạn có thể gửi lại cùng mã.'
            : rejected
                ? 'Cửa hàng đã từ chối yêu cầu. Bạn có thể quay lại kiểm tra giỏ.'
                : 'Cửa hàng đang kiểm tra yêu cầu. Vui lòng thử lại sau.',
        code: missing
            ? 'MISSING'
            : rejected
                ? 'REJECTED'
                : 'PENDING',
      );
    } on ApiError catch (error) {
      recoveryError = error;
      rethrow;
    } catch (_) {
      const error = ApiError('Chưa đọc được trạng thái đơn. Hãy thử lại.');
      recoveryError = error;
      throw error;
    } finally {
      ordering = false;
      notifyListeners();
    }
  }

  Future<void> clearDevice() async {
    if (pending != null || ordering || unavailablePending != null) {
      throw const ApiError(
          'Cần xử lý yêu cầu đặt hàng đang chờ trước khi xóa dữ liệu.');
    }
    _homeRevision++;
    await api.resetSession();
    recentOrders = [];
    homeHistoryError = null;
    _deliveryPreference = null;
    lastSearchQuery = '';
    await _preferences?.remove(_deliveryPreferenceKey);
    await api.storage.delete(key: 'konni.saved-recipient');
    checkoutDraft = null;
    lastOrder = null;
    cart.clear();
    favorites.clear();
    uncheckedCartItems.clear();
    coupon = '';
    await _saveCart();
    await _preferences?.remove('konni.must-have');
    await _preferences?.remove('konni.favorites');
    await _preferences?.remove('konni.coupon');
    notifyListeners();
  }
}
