import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';

class CartAddition {
  const CartAddition({required this.quantity, required this.persisted});
  final int quantity;
  final bool persisted;
}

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

  Json? memberCustomer;
  Json? memberLoyalty;
  Json? memberGamification;
  Json? memberOrdersSummary;
  int memberAddressesCount = 0;
  List<Json> memberAddresses = [];
  bool memberLoading = false;
  String? memberError;

  bool get isMemberSignedIn => memberCustomer != null;

  Future<void> refreshMember({bool includeAddresses = false}) async {
    if (memberLoading || restoring) return;
    memberLoading = true;
    memberError = null;
    notifyListeners();
    try {
      await api.sessionFingerprint(create: false);
      final me = await api.memberMe();
      if (me['authenticated'] == true) {
        memberCustomer = object(me['customer']);
        memberLoyalty = object(me['loyalty']);
        memberGamification =
            me['gamification'] is Map ? object(me['gamification']) : null;
        memberOrdersSummary = object(me['ordersSummary']);
        memberAddressesCount = me['addressesCount'] is int
            ? me['addressesCount'] as int
            : memberAddresses.length;
        if (includeAddresses) {
          memberAddresses = await api.memberAddresses();
          memberAddressesCount = memberAddresses.length;
        }
      } else {
        memberCustomer = null;
        memberLoyalty = null;
        memberGamification = null;
        memberOrdersSummary = null;
        memberAddresses = [];
        memberAddressesCount = 0;
      }
      memberError = null;
    } on ApiError catch (err) {
      if (err.code == 'ORDER_SESSION_UNAVAILABLE' ||
          err.code == 'SESSION_REQUIRED' ||
          err.code == 'SESSION_EXPIRED') {
        memberCustomer = null;
        memberLoyalty = null;
        memberGamification = null;
        memberOrdersSummary = null;
        memberAddresses = [];
        memberAddressesCount = 0;
        memberError = null;
      } else {
        memberError = err.message;
      }
    } catch (_) {
      memberError = 'Chưa tải được thông tin thành viên.';
    } finally {
      memberLoading = false;
      notifyListeners();
    }
  }

  Future<void> applyMemberAuth(Json authData) async {
    memberCustomer = object(authData['customer']);
    memberLoyalty = object(authData['loyalty']);
    memberError = null;
    notifyListeners();
    await Future.wait([
      refreshHomeContext(),
      refreshMember(includeAddresses: true),
    ]);
  }

  Future<void> refreshMemberAddresses() async {
    if (!isMemberSignedIn) {
      memberAddresses = [];
      memberAddressesCount = 0;
      notifyListeners();
      return;
    }
    memberAddresses = await api.memberAddresses();
    memberAddressesCount = memberAddresses.length;
    notifyListeners();
  }

  Future<Json> saveMemberAddress(Json payload, {String? id}) async {
    final saved = id == null
        ? await api.createMemberAddress(payload)
        : await api.updateMemberAddress(id, payload);
    await refreshMemberAddresses();
    return saved;
  }

  Future<void> deleteMemberAddress(String id) async {
    await api.deleteMemberAddress(id);
    await refreshMemberAddresses();
  }

  Future<void> updateMemberProfile({
    String? fullName,
    String? defaultOosAction,
  }) async {
    final res = await api.updateMemberProfile(
      fullName: fullName,
      defaultOosAction: defaultOosAction,
    );
    memberCustomer = object(res['customer']);
    notifyListeners();
  }

  Future<Json> claimDailyCheckin() async {
    final res = object(
        await api.request('/member/checkin', buyer: true, body: const {}));
    if (res['loyalty'] is Map) memberLoyalty = object(res['loyalty']);
    if (res['gamification'] is Map) {
      memberGamification = object(res['gamification']);
    }
    notifyListeners();
    return res;
  }

  Future<Json> applyReferralCode(String code) async {
    final res = object(await api.request('/member/referral/apply',
        buyer: true, body: {'code': code.trim().toUpperCase()}));
    if (res['loyalty'] is Map) memberLoyalty = object(res['loyalty']);
    if (res['gamification'] is Map) {
      memberGamification = object(res['gamification']);
    }
    notifyListeners();
    return res;
  }

  Future<void> logoutMember() async {
    await api.logoutMember();
    memberCustomer = null;
    memberLoyalty = null;
    memberGamification = null;
    memberOrdersSummary = null;
    memberAddresses = [];
    memberAddressesCount = 0;
    memberError = null;
    notifyListeners();
    await refreshHomeContext();
  }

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
  final Map<String, Json> cartBaselines = {};
  String? cartWarning;
  String get _cartBaselineKey =>
      'konni.cart-context.' + Uri.parse(api.base).authority;
  Json _cartBaseline(Product item) => {
        'branch': catalog?.branchId,
        'price': item.price,
        'unit': item.displayUnit,
        'metadataVersion': item.metadataVersion
      };
  bool cartNeedsReview(String id) {
    final item = product(id);
    if (item == null || !cart.containsKey(id)) return false;
    final saved = cartBaselines[id];
    if (saved == null) return true;
    final latest = _cartBaseline(item);
    return latest.keys.any((key) => saved[key] != latest[key]);
  }

  bool requiresCartReview(Set<String> ids) => ids.any(cartNeedsReview);
  Future<bool> acceptCartReview(Set<String> ids) async {
    if (checkoutLocked || loading || error != null) return false;
    for (final id in ids) {
      final item = product(id);
      if (item == null ||
          !item.purchasable ||
          (cart[id] ?? 0) < 1 ||
          (cart[id] ?? 0) > item.stock) return false;
    }
    for (final id in ids) cartBaselines[id] = _cartBaseline(product(id)!);
    final saved = await persistCart();
    notifyListeners();
    return saved;
  }

  final Set<String> favorites = {};
  final Set<String> outOfStockFavoriteIds = {};
  final Set<String> backInStockFavoriteIds = {};
  final Set<String> uncheckedCartItems = {};
  final Set<String> readNotificationIds = {};
  final Set<String> savedVoucherCodes = {};
  List<Json> notificationTickets = [];
  List<Json> notificationReturns = [];
  String coupon = '';

  List<Json> get reviewableCompletedOrders {
    final out = <Json>[];
    for (final order in recentOrders) {
      if (out.length >= 3) break;
      final st = str(object(order['statuses'])['order'] ?? order['status']);
      final ful = str(object(order['statuses'])['fulfillment']);
      if (st == 'completed' || ful == 'delivered') {
        out.add(order);
      }
    }
    return out;
  }

  List<Product> get backInStockFavorites => backInStockFavoriteIds
      .map(product)
      .whereType<Product>()
      .where((p) => p.stock > 0 && favorites.contains(p.id))
      .toList();

  Future<void> refreshSupportNotifications() async {
    if (restoring) return;
    try {
      await api.sessionFingerprint(create: false);
      final data = await api.memberNotifications();
      notificationTickets = rows(data['tickets']);
      notificationReturns = rows(data['returns']);
      notifyListeners();
    } catch (_) {
      // Optional enrichment: keep UI resilient if offline or session absent.
    }
  }

  void _syncBackInStockFavorites() {
    var changed = false;
    for (final id in favorites) {
      final item = product(id);
      if (item == null) continue;
      if (item.stock <= 0) {
        if (outOfStockFavoriteIds.add(id)) changed = true;
      } else if (outOfStockFavoriteIds.remove(id)) {
        backInStockFavoriteIds.add(id);
        changed = true;
      }
    }
    if (changed) {
      _preferences?.setStringList(
          'konni.oos-favorites', outOfStockFavoriteIds.toList());
      _preferences?.setStringList(
          'konni.back-in-stock-favorites', backInStockFavoriteIds.toList());
    }
  }

  Future<void> dismissBackInStock(String productId) async {
    if (backInStockFavoriteIds.remove(productId)) {
      await _preferences?.setStringList(
          'konni.back-in-stock-favorites', backInStockFavoriteIds.toList());
    }
    await markNotificationRead('restock:$productId');
  }

  List<String> currentNotificationIds() {
    final ids = <String>[];
    final current = catalog;
    if (current != null && !current.acceptingOrders) {
      ids.add('pause:${current.pauseReason}');
    }
    final announcement = str(current?.cms['announcement']).trim();
    if (announcement.isNotEmpty) {
      ids.add('announcement:${announcement.hashCode}');
    }
    for (final order in recentOrders) {
      final st = str(object(order['statuses'])['order'] ?? order['status']);
      final ful = str(object(order['statuses'])['fulfillment']);
      if (st == 'completed' || st == 'cancelled' || ful == 'delivered') {
        continue;
      }
      final id = orderId(order);
      if (id.isNotEmpty) ids.add('order:$id:$st:$ful');
    }
    for (final order in reviewableCompletedOrders) {
      final id = orderId(order);
      if (id.isNotEmpty) ids.add('review:$id');
    }
    for (final item in backInStockFavorites) {
      ids.add('restock:${item.id}');
    }
    for (final ticket in notificationTickets) {
      final tid = str(ticket['id']);
      if (tid.isNotEmpty) {
        ids.add('ticket:$tid:${str(ticket['status'])}:${str(ticket['updatedAt'])}');
      }
    }
    for (final ret in notificationReturns) {
      final rid = str(ret['id']);
      if (rid.isNotEmpty) {
        ids.add('return:$rid:${str(ret['status'])}:${str(ret['updatedAt'])}');
      }
    }
    final ledger = rows(memberLoyalty?['ledger']).take(3);
    for (final entry in ledger) {
      final lid = str(entry['id']);
      if (lid.isNotEmpty) ids.add('loyalty:$lid');
    }
    for (final n in current?.broadcastNotifications ?? const <Json>[]) {
      final nid = str(n['id']);
      if (nid.isNotEmpty) ids.add('broadcast:$nid');
    }
    for (final promo in current?.promotions ?? const <Json>[]) {
      final code = str(promo['code']);
      if (code.isNotEmpty) ids.add('promo:$code');
    }
    return ids;
  }

  final Set<String> _dismissedSessionPopups = {};

  String _todayKey() {
    final now = DateTime.now();
    return '${now.year}-${now.month}-${now.day}';
  }

  bool shouldShowPopup(Json? popup) {
    final id = str(popup?['id']).trim();
    if (id.isEmpty) return false;
    if (_dismissedSessionPopups.contains(id)) return false;
    final freq = str(popup?['frequency']);
    if (freq == 'once_forever') {
      return _preferences?.getBool('konni.popup.seen.$id') != true;
    }
    if (freq == 'once_per_day' || freq.isEmpty) {
      return _preferences?.getString('konni.popup.day.$id') != _todayKey();
    }
    return true;
  }

  Future<void> markPopupDismissed(Json? popup) async {
    final id = str(popup?['id']).trim();
    if (id.isEmpty) return;
    _dismissedSessionPopups.add(id);
    final freq = str(popup?['frequency']);
    if (freq == 'once_forever') {
      await _preferences?.setBool('konni.popup.seen.$id', true);
    } else if (freq == 'once_per_day' || freq.isEmpty) {
      await _preferences?.setString('konni.popup.day.$id', _todayKey());
    }
  }

  int get unreadNotificationCount => currentNotificationIds()
      .where((id) => !readNotificationIds.contains(id))
      .length;

  Future<void> markNotificationRead(String id) async {
    if (id.isEmpty || readNotificationIds.contains(id)) return;
    readNotificationIds.add(id);
    await _preferences?.setStringList(
        'konni.read-notifications', readNotificationIds.toList());
    notifyListeners();
  }

  Future<void> markAllNotificationsRead() async {
    final all = currentNotificationIds();
    if (all.isEmpty) return;
    readNotificationIds.addAll(all);
    await _preferences?.setStringList(
        'konni.read-notifications', readNotificationIds.toList());
    notifyListeners();
  }
  SharedPreferences? _preferences;
  Json? pending;
  Json? checkoutDraft;
  Json? lastOrder;
  ApiError? recoveryError;
  String? cleanupWarning;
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
      final baselines =
          object(jsonDecode(_preferences?.getString(_cartBaselineKey) ?? '{}'));
      for (final entry in baselines.entries) {
        if (cart.containsKey(entry.key) && entry.value is Map)
          cartBaselines[entry.key] = object(entry.value);
      }
      favorites.addAll(_preferences?.getStringList('konni.favorites') ?? []);
      outOfStockFavoriteIds.addAll(
          _preferences?.getStringList('konni.oos-favorites') ?? []);
      backInStockFavoriteIds.addAll(
          _preferences?.getStringList('konni.back-in-stock-favorites') ?? []);
      readNotificationIds.addAll(
          _preferences?.getStringList('konni.read-notifications') ?? []);
      savedVoucherCodes.addAll(
          (_preferences?.getStringList('konni.saved-vouchers') ?? [])
              .map((c) => c.trim().toUpperCase())
              .where((c) => c.isNotEmpty));
      uncheckedCartItems.addAll(
          (_preferences?.getStringList('konni.cart-unchecked') ?? [])
              .where(cart.containsKey));
      coupon = _preferences?.getString('konni.coupon') ?? '';
      if (coupon.isNotEmpty) savedVoucherCodes.add(coupon);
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

  Future<void>? _catalogRefresh;
  Future<void> refresh() => _catalogRefresh ??=
      _refreshCatalog().whenComplete(() => _catalogRefresh = null);

  Future<void> _refreshCatalog() async {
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
      _syncBackInStockFavorites();
    } catch (cause) {
      error = cause.toString();
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void>? _cartSaveTail;
  bool _addingToCart = false;

  // Start the queue lazily in the caller's async context. Each completed
  // snapshot releases the tail only if no newer write has been queued.
  Future<bool> persistCart() {
    final snapshot = jsonEncode(cart);
    cartBaselines.removeWhere((id, _) => !cart.containsKey(id));
    final contexts = jsonEncode(cartBaselines);
    final unchecked = uncheckedCartItems.toList();
    Future<bool> write() async {
      try {
        final preferences = _preferences;
        if (preferences == null) return false;
        final saved = await preferences.setString('konni.cart', snapshot);
        final selection =
            await preferences.setStringList('konni.cart-unchecked', unchecked);
        final contextSaved =
            await preferences.setString(_cartBaselineKey, contexts);
        cartWarning = saved && selection && contextSaved
            ? null
            : 'Chưa lưu được thay đổi giỏ trên thiết bị. Hãy thử lưu lại.';
        return saved && selection && contextSaved;
      } catch (_) {
        return false;
      }
    }

    final previous = _cartSaveTail;
    final result = previous == null ? write() : previous.then((_) => write());
    late final Future<void> completion;
    completion = result.then<void>((_) {}).whenComplete(() {
      if (identical(_cartSaveTail, completion)) _cartSaveTail = null;
    });
    _cartSaveTail = completion;
    return result;
  }

  Future<void> retryCartSave() async {
    await persistCart();
    notifyListeners();
  }

  Future<void> _saveCart() async {
    await persistCart();
  }

  Future<CartAddition> addToCart(
    String id,
    int increment, {
    required String expectedBranch,
    required int expectedPrice,
    required String expectedUnit,
  }) async {
    if (_addingToCart)
      throw const ApiError('Đang lưu giỏ hàng. Vui lòng chờ.',
          code: 'CART_BUSY');
    if (checkoutLocked)
      throw const ApiError('Hãy kiểm tra đơn đang gửi trước khi mua tiếp.',
          code: 'CHECKOUT_LOCKED');
    if (catalog?.branchId != expectedBranch)
      throw const ApiError('Chi nhánh vừa thay đổi. Hãy kiểm tra lại sản phẩm.',
          code: 'BRANCH_CHANGED');
    if (catalog?.acceptingOrders != true)
      throw const ApiError('Cửa hàng đang tạm ngưng nhận đơn.',
          code: 'BRANCH_PAUSED');
    if (loading || error != null)
      throw const ApiError('Chưa xác nhận được thông tin mới. Hãy tải lại.',
          code: 'CATALOG_STALE');
    final item = product(id);
    if (item == null)
      throw const ApiError('Sản phẩm hiện ngừng bán.',
          code: 'PRODUCT_UNAVAILABLE');
    if (!item.purchasable)
      throw const ApiError(
          'Thông tin quy cách chưa đầy đủ. Vui lòng liên hệ cửa hàng.',
          code: 'PRODUCT_PROFILE_INCOMPLETE');
    if (item.price != expectedPrice || item.unit != expectedUnit)
      throw const ApiError('Giá hoặc quy cách vừa thay đổi. Hãy kiểm tra lại.',
          code: 'PRODUCT_CHANGED');
    if ((cart[id] ?? 0) > 0 && cartNeedsReview(id))
      throw const ApiError(
          'Kiểm tra thông tin mới của món trong giỏ trước khi thêm.',
          code: 'CART_REVIEW_REQUIRED');
    final next = (cart[id] ?? 0) + increment;
    if (increment < 1 || next > item.stock)
      throw const ApiError('Số lượng vượt quá hàng còn lại.',
          code: 'INSUFFICIENT_STOCK');
    _addingToCart = true;
    try {
      if (!cart.containsKey(id)) cartBaselines[id] = _cartBaseline(item);
      cart[id] = next;
      uncheckedCartItems.remove(id);
      notifyListeners();
      final saved = await persistCart();
      return CartAddition(quantity: increment, persisted: saved);
    } finally {
      _addingToCart = false;
    }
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
    if (quantity > (cart[id] ?? 0) && product(id)?.purchasable != true) return;
    final limit = product(id)?.stock ?? 0;
    if (quantity <= 0) {
      cart.remove(id);
      uncheckedCartItems.remove(id);
    } else if (quantity <= limit || quantity < (cart[id] ?? 0)) {
      if (!cart.containsKey(id) && product(id) != null)
        cartBaselines[id] = _cartBaseline(product(id)!);
      cart[id] = quantity;
    }
    notifyListeners();
    await _saveCart();
  }

  Future<bool> toggleFavorite(String id) async {
    final added = favorites.add(id);
    if (!added) {
      favorites.remove(id);
      outOfStockFavoriteIds.remove(id);
      backInStockFavoriteIds.remove(id);
    } else if ((product(id)?.stock ?? 1) <= 0) {
      outOfStockFavoriteIds.add(id);
    }
    notifyListeners();
    try {
      await _preferences?.setStringList(
          'konni.oos-favorites', outOfStockFavoriteIds.toList());
      await _preferences?.setStringList(
          'konni.back-in-stock-favorites', backInStockFavoriteIds.toList());
      return await _preferences?.setStringList(
              'konni.favorites', favorites.toList()) ??
          false;
    } catch (_) {
      return false;
    }
  }

  bool isVoucherSaved(String code) {
    final normalized = code.trim().toUpperCase();
    return normalized.isNotEmpty &&
        (savedVoucherCodes.contains(normalized) || coupon == normalized);
  }

  Future<void> saveVoucher(String code) async {
    if (pending != null || ordering) return;
    final normalized = code.trim().toUpperCase();
    if (normalized.isEmpty) return;
    savedVoucherCodes.add(normalized);
    coupon = normalized;
    notifyListeners();
    await _preferences?.setStringList(
        'konni.saved-vouchers', savedVoucherCodes.toList());
    await _preferences?.setString('konni.coupon', coupon);
  }

  Future<void> setCoupon(String value) async {
    if (pending != null || ordering) return;
    coupon = value.trim().toUpperCase();
    if (coupon.isNotEmpty) {
      savedVoucherCodes.add(coupon);
      await _preferences?.setStringList(
          'konni.saved-vouchers', savedVoucherCodes.toList());
    }
    notifyListeners();
    await _preferences?.setString('konni.coupon', coupon);
  }

  int estimateVoucherDiscount(Json promo, int orderSubtotal,
      {int shippingFee = 20000}) {
    if (orderSubtotal <= 0) return 0;
    final minOrder =
        integer(promo['minimum'] ?? promo['min_subtotal_vnd'] ?? promo['minOrder']);
    if (minOrder > 0 && orderSubtotal < minOrder) return 0;
    final type = str(promo['type'] ?? promo['promo_type']).toLowerCase();
    final value = integer(promo['value'] ??
        promo['discount_value'] ??
        promo['amount'] ??
        promo['discount']);
    final maxCap = integer(promo['maximum'] ?? promo['max_discount_vnd']);
    if (type == 'freeship' || type == 'free_shipping') {
      return shippingFee > 0 ? shippingFee : 15000;
    }
    if (type == 'percent' || type == 'percentage') {
      final raw = (orderSubtotal * value / 100).round();
      return maxCap > 0 && raw > maxCap ? maxCap : raw;
    }
    if (value > 0) {
      return value > orderSubtotal ? orderSubtotal : value;
    }
    // Fallback parse from title if backend didn't emit numeric value
    final title = str(promo['title']).toLowerCase();
    if (title.contains('freeship') || title.contains('miễn phí')) {
      return shippingFee > 0 ? shippingFee : 15000;
    }
    return 0;
  }

  Json? bestVoucherFor(int orderSubtotal,
      {int shippingFee = 20000, bool savedOnly = false}) {
    final promos = catalog?.promotions ?? const <Json>[];
    if (promos.isEmpty || orderSubtotal <= 0) return null;
    Json? best;
    var bestDiscount = -1;
    var bestIsSaved = false;
    for (final promo in promos) {
      final code = str(promo['code']).trim().toUpperCase();
      if (code.isEmpty) continue;
      final saved = isVoucherSaved(code);
      if (savedOnly && !saved) continue;
      final discount = estimateVoucherDiscount(promo, orderSubtotal,
          shippingFee: shippingFee);
      if (discount <= 0) continue;
      if (discount > bestDiscount ||
          (discount == bestDiscount && saved && !bestIsSaved)) {
        best = promo;
        bestDiscount = discount;
        bestIsSaved = saved;
      }
    }
    return best;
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
      final available = min(
          product(id)?.purchasable == true ? product(id)!.stock : 0,
          integer(line['availableStock'] ?? product(id)?.stock));
      final increment = min(max(0, available - current),
          integer(line['requestedQty'] ?? line['quantity']));
      if (increment > 0 && line['active'] != false) {
        if (current == 0 && product(id) != null)
          cartBaselines[id] = _cartBaseline(product(id)!);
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
    if (buyNow == null && requiresCartReview(selected ?? selectedCartIds))
      throw const ApiError('Hãy kiểm tra lại giỏ và xác nhận thông tin mới.',
          code: 'CART_REVIEW_REQUIRED');
    final current = checkoutItems(selected: selected, buyNow: buyNow);
    if (current.isEmpty ||
        jsonEncode(rows(body['items'])) != jsonEncode(current)) {
      throw const ApiError('Giỏ hàng đã thay đổi. Hãy kiểm tra lại báo giá.');
    }
    final snapshot = object(jsonDecode(jsonEncode(body)));
    final branch = str(snapshot['branchId']).isEmpty
        ? catalog?.branchId ?? ''
        : str(snapshot['branchId']);
    if (catalog?.orderRequestContractVersion == 1 && branch.isEmpty) {
      throw const ApiError('Hãy tải lại thông tin cửa hàng trước khi gửi đơn.');
    }
    final requestContractVersion = catalog?.orderRequestContractVersion ?? 0;
    if (branch.isNotEmpty) snapshot['branchId'] = branch;
    if (catalog != null && branch != catalog!.branchId) {
      throw const ApiError('Chi nhánh đã thay đổi. Hãy kiểm tra lại báo giá.');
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
        'requestContractVersion': requestContractVersion,
        'branchId': branch,
        'body': snapshot
      };
      try {
        await api.storage.write(key: _pendingKey, value: jsonEncode(intent));
      } catch (_) {
        throw const ApiError(
            'Chưa lưu được yêu cầu trên máy. Đơn chưa được gửi; hãy thử lại.',
            code: 'INTENT_STORAGE_UNAVAILABLE');
      }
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
        'PRODUCT_PROFILE_INCOMPLETE',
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
        'DELIVERY_CONFIG_UNAVAILABLE',
        'ADDRESS_OUT_OF_ZONE',
        'DELIVERY_ZONE_AMBIGUOUS',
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
    if (!_confirmedOrder(order, intent)) {
      throw const ApiError(
          'Chưa nhận được mã đơn. Hãy kiểm tra trạng thái yêu cầu.');
    }
    await _finish(order);
    return order;
  }

  bool _confirmedOrder(Json order, Json intent) {
    if (!RegExp(r'^KM\d{6}-\d+$').hasMatch(orderId(order))) return false;
    final branch = str(intent['branchId']).isNotEmpty
        ? str(intent['branchId'])
        : str(object(intent['body'])['branchId']);
    if (branch.isNotEmpty &&
        order['branchId'] != null &&
        order['branchId'] != branch) return false;
    final context = object(order['requestContext']);
    final strict = integer(intent['requestContractVersion']) == 1;
    if (strict || order.containsKey('requestContext')) {
      if (context['version'] != 1 ||
          context['idempotencyKey'] != intent['key'] ||
          str(context['branchId']).isEmpty ||
          context['branchId'] != branch ||
          order['branchId'] != branch) return false;
    }
    if (strict) {
      final payable = object(object(order['amounts'])['agreed'])['payableVnd'];
      if (order['version'] is! int ||
          (order['version'] as int) < 1 ||
          object(order['statuses'])['order'] is! String ||
          str(object(order['statuses'])['order']).isEmpty ||
          payable is! int ||
          payable < 0) return false;
    }
    return true;
  }

  Future<void> _finish(Json order) async {
    lastOrder = order;
    checkoutDraft = null;
    recoveryError = null;
    try {
      if (pending?['fromCart'] != false) {
        for (final line in rows(object(pending?['body'])['items'])) {
          final id = str(line['productId']);
          if (cart[id] == integer(line['qty'] ?? line['quantity'])) {
            cart.remove(id);
            uncheckedCartItems.remove(id);
          }
        }
        if (!await persistCart()) throw const ApiError('Giỏ chưa lưu được.');
      }
      await api.storage.delete(key: _pendingKey);
      pending = null;
      cleanupWarning = null;
    } catch (_) {
      // A committed server order remains successful. Keep its intent locked
      // until lookup/cleanup succeeds, so retry cannot create a new purchase.
      cleanupWarning =
          'Đơn đã được ghi nhận. Chưa cập nhật xong dữ liệu trên máy; kiểm tra lại để tiếp tục mua.';
    }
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
      if (response['status'] == 'completed' && _confirmedOrder(order, intent)) {
        await _finish(order);
        return order;
      }
      if (response['status'] == 'completed') {
        throw const ApiError(
            'Kết quả đơn chưa khớp yêu cầu đã gửi. Hãy kiểm tra lại.',
            code: 'INVALID_ORDER_RESULT');
      }
      final missing = ['missing', 'not_found'].contains(response['status']);
      final rejected = ['failed', 'rejected'].contains(response['status']);
      if (resend && missing && cleanupWarning == null)
        return await _send(intent);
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
    memberCustomer = null;
    memberLoyalty = null;
    memberOrdersSummary = null;
    memberAddresses = [];
    memberAddressesCount = 0;
    memberError = null;
    _deliveryPreference = null;
    lastSearchQuery = '';
    await _preferences?.remove(_deliveryPreferenceKey);
    await api.storage.delete(key: 'konni.saved-recipient');
    checkoutDraft = null;
    lastOrder = null;
    cart.clear();
    favorites.clear();
    outOfStockFavoriteIds.clear();
    backInStockFavoriteIds.clear();
    readNotificationIds.clear();
    savedVoucherCodes.clear();
    notificationTickets = [];
    notificationReturns = [];
    uncheckedCartItems.clear();
    coupon = '';
    await _saveCart();
    await _preferences?.remove('konni.must-have');
    await _preferences?.remove('konni.favorites');
    await _preferences?.remove('konni.oos-favorites');
    await _preferences?.remove('konni.back-in-stock-favorites');
    await _preferences?.remove('konni.read-notifications');
    await _preferences?.remove('konni.saved-vouchers');
    await _preferences?.remove('konni.coupon');
    notifyListeners();
  }
}
