import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

typedef Json = Map<String, dynamic>;

Json object(Object? value) =>
    value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};

List<Json> rows(Object? value) =>
    value is List ? value.whereType<Map>().map(object).toList() : [];

String str(Object? value) => value?.toString() ?? '';
int integer(Object? value) =>
    value is num ? value.toInt() : int.tryParse(str(value)) ?? 0;

String vnd(int amount) =>
    '${amount.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.')} ₫';

String foldVietnamese(String input) {
  const accents = [
    ('a', 'àáảãạăằắẳẵặâầấẩẫậ'),
    ('e', 'èéẻẽẹêềếểễệ'),
    ('i', 'ìíỉĩị'),
    ('o', 'òóỏõọôồốổỗộơờớởỡợ'),
    ('u', 'ùúủũụưừứửữự'),
    ('y', 'ỳýỷỹỵ'),
    ('d', 'đ'),
  ];
  var value = input.toLowerCase();
  for (final pair in accents) {
    value = value.replaceAll(RegExp('[${pair.$2}]'), pair.$1);
  }
  return value;
}

String requestKey() {
  final random = Random.secure();
  return List.generate(
      24, (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
}

class ApiError implements Exception {
  const ApiError(this.message, {this.status = 0, this.code = ''});
  final String message;
  final int status;
  final String code;
  @override
  String toString() => message;
}

class StoreApi {
  StoreApi({
    required this.base,
    http.Client? client,
    FlutterSecureStorage? storage,
  })  : client = client ?? http.Client(),
        storage = storage ?? const FlutterSecureStorage();

  final String base;
  final http.Client client;
  final FlutterSecureStorage storage;
  String get _sessionKey => 'konni.buyer.session.${Uri.parse(base).authority}';
  String? _token;
  String? get currentSessionFingerprint =>
      _token == null ? null : sha256.convert(utf8.encode(_token!)).toString();
  Future<void>? _bootstrap;

  Future<dynamic> request(
    String path, {
    String? method,
    Json? body,
    Map<String, String>? query,
    String? key,
    bool buyer = false,
  }) async {
    if (buyer) await prepareSession();
    final url =
        Uri.parse('${base.replaceFirst(RegExp(r'/+$'), '')}/api/v1$path')
            .replace(queryParameters: query);
    final verb = (method ?? (body == null ? 'GET' : 'POST')).toUpperCase();
    final headers = {
      'Accept': 'application/json',
      'X-Contract-Version': '1',
      if (_token != null) 'Authorization': 'Bearer $_token',
      if (key != null) 'Idempotency-Key': key,
      if (body != null) 'Content-Type': 'application/json',
    };
    final http.Response response;
    try {
      final Future<http.Response> call = switch (verb) {
        'POST' => client.post(url,
            headers: headers, body: body == null ? null : jsonEncode(body)),
        'PATCH' => client.patch(url,
            headers: headers, body: body == null ? null : jsonEncode(body)),
        'DELETE' => client.delete(url,
            headers: headers, body: body == null ? null : jsonEncode(body)),
        _ => client.get(url, headers: headers),
      };
      response = await call.timeout(const Duration(seconds: 18));
    } on TimeoutException {
      throw const ApiError('Máy chủ phản hồi chậm. Vui lòng thử lại.',
          code: 'TIMEOUT');
    } on http.ClientException {
      throw const ApiError('Không kết nối được với cửa hàng.',
          code: 'NETWORK_ERROR');
    }
    dynamic value;
    try {
      if (response.bodyBytes.isNotEmpty) {
        value = jsonDecode(utf8.decode(response.bodyBytes));
      }
    } on FormatException {
      if (response.statusCode >= 200 && response.statusCode < 300) {
        throw const ApiError('Máy chủ trả dữ liệu không hợp lệ.', status: 502);
      }
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final data = object(value);
      final error = object(data['error']);
      final message = str(error['message'] ?? data['message']);
      throw ApiError(
        message.isNotEmpty ? message : 'Cửa hàng chưa xử lý được yêu cầu.',
        status: response.statusCode,
        code: str(error['code'] ?? data['code']),
      );
    }
    return value;
  }

  Future<void> prepareSession() async {
    if (_token != null) return;
    await (_bootstrap ??= _restoreOrCreate());
  }

  Future<String> sessionFingerprint({bool create = true}) async {
    if (create) {
      await prepareSession();
    } else {
      _token ??= await _sessionStorage(() => storage.read(key: _sessionKey));
    }
    final token = _token;
    if (token == null || token.isEmpty) {
      throw const ApiError('Cần phiên mua hàng ban đầu để tra đơn đã gửi.',
          code: 'ORDER_SESSION_UNAVAILABLE');
    }
    return sha256.convert(utf8.encode(token)).toString();
  }

  Future<void> _restoreOrCreate() async {
    try {
      final saved = await _sessionStorage(() => storage.read(key: _sessionKey));
      if (saved != null && saved.isNotEmpty) {
        _token = saved;
        return;
      }
      final result = object(await request('/sessions/bootstrap',
          body: {'channel': 'web_mobile'}));
      final token = str(result['sessionToken'] ?? result['token']);
      if (token.isEmpty)
        throw const ApiError('Cửa hàng chưa cấp được phiên mua hàng.');
      await _sessionStorage(
          () => storage.write(key: _sessionKey, value: token));
      _token = token;
    } finally {
      _bootstrap = null;
    }
  }

  Future<T> _sessionStorage<T>(Future<T> Function() operation) async {
    try {
      return await operation();
    } catch (_) {
      throw const ApiError(
          kIsWeb
              ? 'Không lưu được phiên mua hàng. Hãy mở lại app qua HTTPS và cho phép lưu trữ.'
              : 'Không lưu được phiên mua hàng. Mở lại app rồi thử lại.',
          code: 'BUYER_STORAGE_UNAVAILABLE');
    }
  }

  Future<void> resetSession() async {
    await storage.delete(key: _sessionKey);
    _token = null;
    _bootstrap = null;
  }

  Future<Catalog> catalog() async =>
      Catalog.fromJson(object(await request('/catalog')), Uri.parse(base));

  Future<List<Product>> suggest(String text, String branchId) async =>
      (await searchProducts(text, branchId, suggestions: true)).items;

  Future<ProductSearchPage> searchProducts(String text, String branchId,
      {bool suggestions = false, int offset = 0}) async {
    final result = object(await request(
        suggestions ? '/products/suggest' : '/products/search',
        query: {
          'q': text,
          if (branchId.isNotEmpty) 'branch_id': branchId,
          if (!suggestions) 'offset': '$offset',
          if (!suggestions) 'limit': '20',
        }));
    if (result['items'] is! List ||
        (result['items'] as List).any((p) => p is! Map || str(p['id']).isEmpty))
      throw const ApiError('Kết quả tìm kiếm không hợp lệ.',
          code: 'INVALID_RESPONSE');
    final items = rows(result['items'])
        .map((p) => Product.fromJson(p, Uri.parse(base), true))
        .where((p) => p.id.isNotEmpty)
        .toList();
    final next = result['nextOffset'];
    if (result['hasMore'] == true && (next is! int || next <= offset))
      throw const ApiError('Phân trang không hợp lệ.',
          code: 'INVALID_RESPONSE');
    if (branchId.isNotEmpty &&
        result['branchId'] != null &&
        result['branchId'] != branchId)
      throw const ApiError('Chi nhánh tìm kiếm đã thay đổi.',
          code: 'BRANCH_CHANGED');
    return ProductSearchPage(
        items, result['hasMore'] == true ? next as int : null);
  }

  Future<CatalogBrowsePage> browseProducts({
    required String branchId,
    String categoryId = '',
    String brand = '',
    String origin = '',
    bool inStock = false,
    bool sale = false,
    int? minPrice,
    int? maxPrice,
    String sort = 'store',
    int offset = 0,
    int limit = 24,
  }) async {
    final result = object(await request('/products/browse', query: {
      if (branchId.isNotEmpty) 'branch_id': branchId,
      if (categoryId.isNotEmpty) 'category_id': categoryId,
      if (brand.isNotEmpty) 'brand': brand,
      if (origin.isNotEmpty) 'origin': origin,
      if (inStock) 'in_stock': '1',
      if (sale) 'sale': '1',
      if (minPrice != null) 'min_price': '$minPrice',
      if (maxPrice != null) 'max_price': '$maxPrice',
      if (sort.isNotEmpty) 'sort': sort,
      'offset': '$offset',
      'limit': '$limit',
    }));
    if (result['items'] is! List) {
      throw const ApiError('Không đọc được danh sách sản phẩm.',
          code: 'INVALID_RESPONSE');
    }
    final items = rows(result['items'])
        .map((p) => Product.fromJson(p, Uri.parse(base)))
        .where((p) => p.id.isNotEmpty)
        .toList();
    final hasMore = result['hasMore'] == true;
    final next = result['nextOffset'];
    final total =
        result['total'] is int ? result['total'] as int : items.length;
    return CatalogBrowsePage(
      items: items,
      total: total,
      hasMore: hasMore,
      nextOffset: hasMore && next is int ? next : null,
    );
  }

  Future<List<Json>> orders() async {
    final result = await request('/orders', buyer: true);
    return rows(result is List ? result : object(result)['orders'])
        .where((order) =>
            orderId(order).isNotEmpty && !orderId(order).startsWith('LOCAL-'))
        .toList();
  }

  Future<Json> orderRequest(String key) async =>
      object(await request('/order-requests/${Uri.encodeComponent(key)}',
          buyer: true));

  Future<Json> submitOrder(Json payload, String key) async {
    if (key.isEmpty || key.startsWith('LOCAL-')) {
      throw const ApiError('Mã yêu cầu đặt hàng không hợp lệ.');
    }
    final result =
        object(await request('/orders', body: payload, key: key, buyer: true));
    return object(result['order'] ?? result);
  }

  Future<Json> requestPhoneOtp(String phone) async => object(await request(
        '/auth/phone/request-otp',
        method: 'POST',
        body: {'phone': phone},
        buyer: true,
      ));

  Future<Json> verifyPhoneOtp({
    required String phone,
    required String otp,
    String? fullName,
    bool claimGuestOrders = true,
  }) async =>
      object(await request(
        '/auth/phone/verify-otp',
        method: 'POST',
        body: {
          'phone': phone,
          'otp': otp,
          if (fullName != null && fullName.trim().isNotEmpty)
            'fullName': fullName.trim(),
          'claimGuestOrders': claimGuestOrders,
        },
        buyer: true,
      ));

  Future<void> logoutMember() async {
    await request('/auth/logout', method: 'POST', body: const {}, buyer: true);
  }

  Future<Json> memberMe() async =>
      object(await request('/member/me', buyer: true));

  Future<Json> updateMemberProfile({
    String? fullName,
    String? defaultOosAction,
  }) async =>
      object(await request(
        '/member/profile',
        method: 'PATCH',
        body: {
          if (fullName != null) 'fullName': fullName,
          if (defaultOosAction != null) 'defaultOosAction': defaultOosAction,
        },
        buyer: true,
      ));

  Future<List<Json>> memberAddresses() async {
    final result = object(await request('/member/addresses', buyer: true));
    return rows(result['addresses']);
  }

  Future<Json> createMemberAddress(Json payload) async {
    final result = object(await request(
      '/member/addresses',
      method: 'POST',
      body: payload,
      buyer: true,
    ));
    return object(result['address']);
  }

  Future<Json> updateMemberAddress(String id, Json payload) async {
    final result = object(await request(
      '/member/addresses/${Uri.encodeComponent(id)}',
      method: 'PATCH',
      body: payload,
      buyer: true,
    ));
    return object(result['address']);
  }

  Future<void> deleteMemberAddress(String id) async {
    await request(
      '/member/addresses/${Uri.encodeComponent(id)}',
      method: 'DELETE',
      buyer: true,
    );
  }

  Future<Json> memberNotifications() async =>
      object(await request('/member/notifications', buyer: true));

  Future<Json> verifyZaloAuth({
    required String zaloUserId,
    required String displayName,
    String avatar = '',
    String zaloAccessToken = '',
    String phoneAccessToken = '',
    bool claimGuestOrders = true,
  }) async =>
      object(await request(
        '/auth/zalo-verify',
        method: 'POST',
        body: {
          if (zaloUserId.trim().isNotEmpty) 'zaloUserId': zaloUserId.trim(),
          if (displayName.trim().isNotEmpty) 'displayName': displayName.trim(),
          if (avatar.trim().isNotEmpty) 'avatar': avatar.trim(),
          if (zaloAccessToken.trim().isNotEmpty)
            'zaloAccessToken': zaloAccessToken.trim(),
          if (phoneAccessToken.trim().isNotEmpty)
            'phoneAccessToken': phoneAccessToken.trim(),
          'claimGuestOrders': claimGuestOrders,
        },
        buyer: true,
      ));

  Future<Json> markZaloOaFollowed() async => object(await request(
        '/member/zalo-follow',
        method: 'POST',
        body: const {},
        buyer: true,
      ));

  Future<Json> createZaloPaySession(String orderId) async => object(await request(
        '/orders/${Uri.encodeComponent(orderId)}/zalopay-create',
        method: 'POST',
        body: const {},
        buyer: true,
      ));

  Future<Json> createCreditCardSession(String orderId) async =>
      object(await request(
        '/orders/${Uri.encodeComponent(orderId)}/credit-card-create',
        method: 'POST',
        body: const {},
        buyer: true,
      ));
}

class ProductSearchPage {
  const ProductSearchPage(this.items, this.nextOffset);
  final List<Product> items;
  final int? nextOffset;
}

class CatalogBrowsePage {
  const CatalogBrowsePage({
    required this.items,
    required this.total,
    required this.hasMore,
    required this.nextOffset,
  });
  final List<Product> items;
  final int total;
  final bool hasMore;
  final int? nextOffset;
}

class Product {
  const Product({
    required this.id,
    required this.name,
    required this.categoryId,
    required this.price,
    required this.originalPrice,
    required this.unit,
    required this.image,
    required this.stock,
    required this.description,
    required this.origin,
    required this.byWeight,
    required this.pricePerKg,
    required this.estimatedGrams,
    this.brand = '',
    this.skuCode = '',
    this.storageMode = '',
    this.groupId = '',
    this.variantLabel = '',
    this.variantAttributes = const {},
    this.targetMarket = '',
    this.importChannel = '',
    this.barcode = '',
    this.metadataVersion = '',
    this.ageGroup = '',
    this.nearestExpiryAt = '',
    this.soldCount = 0,
    this.gallery = const [],
    this.tags = const [],
    this.ratingAvg = 0,
    this.ratingCount = 0,
    this.purchasable = true,
  });
  factory Product.fromJson(Json json, [Uri? base, bool strict = false]) {
    final group = str(json['product_group_id']);
    final label = str(json['variant_label']).trim();
    final rawPrice = json['price_vnd'] ?? json['price'];
    final eligibility = object(json['purchaseEligibility']);
    final rawRating = json['rating_avg'] ?? json['ratingAvg'];
    return Product(
      id: str(json['id']),
      skuCode: str(json['sku_code'] ?? json['skuCode']),
      name: str(json['name']),
      categoryId: str(json['category_id'] ?? json['categoryId']),
      price: integer(rawPrice),
      originalPrice:
          integer(json['compare_at_price_vnd'] ?? json['originalPrice']),
      unit: str(json['unit_label'] ?? json['unit']),
      image: productImageUrl(json['image_url'] ?? json['image'], base),
      stock: integer(json['stock'] ?? json['online_available_qty']),
      description: str(json['description']),
      origin: str(json['origin']),
      brand: str(json['brand']),
      storageMode: str(json['storage_mode']),
      byWeight: (json['sale_mode'] ?? json['saleMode']) == 'weight',
      pricePerKg: integer(json['price_per_kg_vnd'] ?? json['pricePerKgVnd']),
      estimatedGrams: integer(
          json['estimated_weight_grams'] ?? json['estimatedWeightGrams']),
      groupId: group,
      variantLabel: label,
      variantAttributes: {
        for (final entry in object(json['variant_attributes']).entries)
          if (entry.value is String) entry.key: entry.value as String
      },
      targetMarket: str(json['target_market']),
      importChannel: str(json['import_channel']),
      barcode: str(json['barcode']),
      metadataVersion: str(json['metadataVersion'] ?? json['price_version']),
      ageGroup: str(json['age_group'] ?? json['ageGroup']),
      nearestExpiryAt: str(json['nearest_expiry_at'] ??
          json['nearestExpiryAt'] ??
          json['expiry_date'] ??
          json['expiryDate']),
      soldCount: integer(json['sold_count'] ?? json['soldCount']),
      gallery: json['gallery_urls'] is List
          ? (json['gallery_urls'] as List)
              .map((v) => productImageUrl(v, base))
              .where((v) => v.isNotEmpty)
              .take(9)
              .toList()
          : [],
      tags: json['tags'] is List
          ? (json['tags'] as List)
              .map(str)
              .where((t) => t.trim().isNotEmpty)
              .toList()
          : const [],
      ratingAvg: rawRating is num
          ? rawRating.toDouble()
          : double.tryParse(str(rawRating)) ?? 0,
      ratingCount: integer(json['rating_count'] ?? json['ratingCount']),
      purchasable: (json['purchaseEligibility'] == null ||
              eligibility['allowed'] == true) &&
          (group.isEmpty || label.isNotEmpty) &&
          (!strict ||
              (str(json['sku_code']).trim().isNotEmpty &&
                  str(json['name']).trim().isNotEmpty &&
                  str(json['unit_label'] ?? json['unit']).trim().isNotEmpty &&
                  rawPrice is int &&
                  rawPrice >= 0)),
    );
  }
  final String id, name, categoryId, unit, image, description, origin;
  final int price,
      originalPrice,
      stock,
      pricePerKg,
      estimatedGrams,
      ratingCount,
      soldCount;
  final double ratingAvg;
  final bool byWeight, purchasable;
  final String brand,
      skuCode,
      storageMode,
      groupId,
      variantLabel,
      targetMarket,
      importChannel,
      barcode,
      metadataVersion,
      ageGroup,
      nearestExpiryAt;
  final Map<String, String> variantAttributes;
  final List<String> gallery, tags;
  String get displayUnit {
    if (variantLabel.isEmpty) return unit;
    if (unit.isEmpty ||
        variantLabel == unit ||
        variantLabel.endsWith(' · ' + unit)) return variantLabel;
    return variantLabel + ' · ' + unit;
  }

  List<String> get images => {if (image.isNotEmpty) image, ...gallery}.toList();
}

String productImageUrl(Object? raw, Uri? base) {
  final value = str(raw).trim();
  if (value.isEmpty) return '';
  final uri = Uri.tryParse(value);
  if (uri == null) return '';
  if (uri.scheme == 'http' || uri.scheme == 'https') return value;
  if (value.startsWith('/') && !value.startsWith('//'))
    return imageUrl(value, base);
  if (RegExp(r'^data:image/(png|jpe?g|webp|gif);base64,[A-Za-z0-9+/=]+$')
      .hasMatch(value)) return value;
  return '';
}

String imageUrl(Object? raw, Uri? base) {
  final text = str(raw);
  if (text.isEmpty || base == null) return text;
  return base.resolve(text).toString();
}

List<String> deliveryAreas(Json json) {
  final legacy = object(json['delivery'])['areas'];
  if (legacy is List)
    return legacy.whereType<String>().where((name) => name.isNotEmpty).toList();
  return rows(json['deliveryZones'])
      .map((zone) => str(zone['name']))
      .where((name) => name.isNotEmpty)
      .toList();
}

String normalizeAddressWords(String text) => foldVietnamese(text)
    .replaceAll(RegExp(r'[\u0300-\u036f]'), '')
    .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
    .trim();

class Catalog {
  Catalog.fromJson(Json json, [Uri? base])
      : products = rows(json['products'])
            .where((p) => p['active'] != false)
            .map((item) => Product.fromJson(
                item, base, integer(json['catalogSchemaVersion']) >= 2))
            .where((p) => p.id.isNotEmpty)
            .toList(),
        categories = rows(json['categories'])
            .map((item) => <String, dynamic>{
                  ...item,
                  'image': imageUrl(item['image_url'] ?? item['image'], base),
                })
            .toList(),
        promotions = rows(json['promotions']),
        crossSellRules = rows(json['crossSellRules']),
        crossSellFallbackEnabled = json['crossSellFallbackEnabled'] != null
            ? json['crossSellFallbackEnabled'] != false
            : object(json['thresholds'])['cross_sell_fallback_enabled'] != false,
        shortVideos = rows(json['shortVideos'])
            .map((item) => <String, dynamic>{
                  ...item,
                  'coverImageUrl': productImageUrl(
                    item['coverImageUrl'] ?? item['cover_image_url'],
                    base,
                  ),
                  'videoUrl': str(item['videoUrl'] ?? item['video_url']).trim(),
                })
            .toList(),
        vietqr = object(json['vietqr']),
        broadcastNotifications = rows(json['broadcastNotifications']),
        hotKeywords = rows(json['hotKeywords']),
        activePopup = json['activePopup'] is Map
            ? object(json['activePopup'])
            : null,
        paymentConfig = object(json['paymentConfig']),
        zaloMiniApp = object(json['zaloMiniApp']),
        cms = object(object(json['cms'])['content_json'] ?? json['storefront']),
        delivery = object(json['delivery']),
        orderRequestContractVersion =
            integer(json['orderRequestContractVersion']),
        areas = deliveryAreas(json),
        deliveryZones = rows(json['deliveryZones']),
        branchId = str(object(json['branch'])['id'] ?? json['branchId']),
        branchName = str(object(json['branch'])['name']),
        storeAddress = str(object(json['branch'])['address']),
        supportPhone = str(object(json['branch'])['supportPhone'] ??
            object(json['delivery'])['supportPhone']),
        pauseReason = str(object(json['branch'])['pauseReason']),
        acceptingOrders = object(json['branch'])['acceptingNewOrders'] != false,
        hasBrowsePagination =
            object(json['catalogPagination'])['supported'] == true;
  final List<Product> products;
  final List<Json> categories,
      promotions,
      crossSellRules,
      shortVideos,
      deliveryZones,
      broadcastNotifications,
      hotKeywords;
  final Json cms, delivery, vietqr, paymentConfig, zaloMiniApp;
  final Json? activePopup;
  final int orderRequestContractVersion;
  final List<String> areas;
  final String branchId, branchName, storeAddress, supportPhone, pauseReason;
  final bool hasBrowsePagination, crossSellFallbackEnabled;
  String get storeName => str(cms['storeName']).trim().isNotEmpty
      ? str(cms['storeName']).trim()
      : branchName.isNotEmpty
          ? branchName
          : 'KONNI MART';
  final bool acceptingOrders;

  List<Product> variantsOf(Product product) => product.groupId.isEmpty
      ? [product]
      : products.where((p) => p.groupId == product.groupId).toList();

  bool matchesDeliveryArea(String address, String zoneName,
      {bool requireHint = false}) {
    final zone =
        deliveryZones.where((row) => row['name'] == zoneName).firstOrNull;
    if (zone == null && !requireHint) return true;
    final ward = normalizeAddressWords(zoneName.split(',').first)
        .replaceFirst(RegExp(r'^(phuong|xa|thi tran) '), '');
    final keywords = zone?['ward_keywords'];
    final addressWords = ' ${normalizeAddressWords(address)} ';
    return [ward, if (keywords is List) ...keywords.whereType<String>()]
        .map(normalizeAddressWords)
        .any((key) => key.isNotEmpty && addressWords.contains(' $key '));
  }
}

String orderId(Json order) => str(order['id'] ?? order['orderId']);

bool orderIsClosed(Json order) {
  final statuses = object(order['statuses']);
  return ['completed', 'cancelled']
          .contains(statuses['order'] ?? order['status']) ||
      statuses['fulfillment'] == 'delivered';
}

String statusLabel(Object? value) => switch (str(value)) {
      'pending' => 'Chờ cửa hàng xác nhận',
      'confirmed' => 'Đã xác nhận',
      'picking' => 'Đang soạn',
      'packed' => 'Đã đóng gói',
      'awaiting_customer' => 'Chờ bạn xác nhận',
      'out_for_delivery' || 'shipping' => 'Đang giao',
      'delivered' => 'Đã giao',
      'completed' => 'Hoàn thành',
      'returned_to_branch' => 'Đã chuyển hàng về cửa hàng',
      'delivery_failed' => 'Giao thất bại',
      'cancel_requested' => 'Đã gửi yêu cầu hủy',
      'cancelled' => 'Đã hủy',
      'paid' => 'Đã thanh toán',
      'requested' => 'Đã gửi yêu cầu',
      'approved' => 'Đã duyệt',
      'rejected' => 'Đã từ chối',
      'awaiting_second_approver' => 'Chờ duyệt bổ sung',
      'refunded' => 'Đã hoàn tiền',
      'unpaid' => 'Chưa thanh toán',
      'pending_collection' => 'Chờ thu tiền',
      'not_applicable' || 'none' || '' => '—',
      String other => other,
    };

int orderAmount(Json order) {
  final amounts = object(order['amounts']);
  final fulfilled = object(amounts['fulfilled']);
  final agreed = object(amounts['agreed']);
  return integer(
      fulfilled['payableVnd'] ?? order['total'] ?? agreed['payableVnd']);
}

String formatCompactSoldCount(int count) {
  if (count <= 0) return '';
  if (count < 1000) return '$count';
  if (count < 1000000) {
    final k = count / 1000;
    final decimals = (count % 1000) < 100 ? 0 : 1;
    return '${k.toStringAsFixed(decimals).replaceAll('.', ',')}k';
  }
  return '${(count / 1000000).toStringAsFixed(1).replaceAll('.', ',')}tr';
}
