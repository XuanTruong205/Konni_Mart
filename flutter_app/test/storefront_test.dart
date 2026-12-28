import 'dart:convert';

// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:konni_mart/api.dart';
import 'package:konni_mart/catalog.dart';
import 'package:konni_mart/checkout.dart';
import 'package:konni_mart/main.dart';
import 'package:konni_mart/shop.dart';
import 'package:shared_preferences/shared_preferences.dart';

const endpoint = 'https://storefront.example.invalid';
const exampleCatalog = {
  'branch': {'id': 'konni-main', 'acceptingNewOrders': true},
  'products': [
    {
      'id': 'milk',
      'name': 'Sữa tươi',
      'unit_label': '1 lít',
      'stock': 2,
      'price_vnd': 30000
    },
  ],
  'categories': [],
};

http.Response json(Object? value, [int status = 200]) => http.Response(
      jsonEncode(value),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  testWidgets('Trang chủ lấy danh mục và điều hướng sang giỏ', (tester) async {
    final shop = Shop(StoreApi(
        base: endpoint,
        client: MockClient((request) async {
          expect(request.url.path, '/api/v1/catalog');
          return json(exampleCatalog);
        })));
    await tester.pumpWidget(KonniMart(shop: shop));
    await tester.pumpAndSettle();
    expect(find.text('KONNI MART'), findsOneWidget);
    expect(find.text('Konni lựa chọn'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('konni-nav-2')));
    await tester.pumpAndSettle();
    expect(find.text('Giỏ hàng đang trống.'), findsOneWidget);
  });

  test('Tìm tên sản phẩm tiếng Việt không dấu', () {
    expect(matchText('Sữa tươi Đà Lạt', 'sua tuoi da lat'), isTrue);
    expect(matchText('Sữa tươi Đà Lạt', 'rau cu'), isFalse);
  });

  test('Mất phản hồi sau khi tạo đơn, mở lại và lấy đúng mã đã đặt', () async {
    String? key;
    var sends = 0;
    final client = MockClient((request) async {
      final path = request.url.path;
      if (path.endsWith('/catalog')) return json(exampleCatalog);
      if (path.endsWith('/bootstrap'))
        return json({'sessionToken': 'test-guest'}, 201);
      expect(request.headers['authorization'], 'Bearer test-guest');
      if (path.endsWith('/orders')) {
        sends++;
        key = request.headers['idempotency-key'];
        expect(request.headers['x-contract-version'], '1');
        throw http.ClientException('response lost');
      }
      expect(path, '/api/v1/order-requests/$key');
      return json({
        'status': 'completed',
        'order': {'id': 'KM261201-1'}
      });
    });
    final before = Shop(StoreApi(base: endpoint, client: client));
    await before.initialize();
    await before.setQuantity('milk', 1);
    await expectLater(
        before.place({'items': before.items}), throwsA(isA<ApiError>()));
    expect(before.pending?['key'], key);
    final restored = Shop(StoreApi(base: endpoint, client: client));
    await restored.initialize();
    expect(orderId(restored.lastOrder ?? {}), 'KM261201-1');
    expect(restored.pending, isNull);
    expect(restored.cart, isEmpty);
    expect(sends, 1);
  });

  testWidgets('Tự báo giá, xác nhận lại khi giá đổi và mở đơn COD',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const order = {
      'id': 'KM261201-3',
      'statuses': {'order': 'pending', 'fulfillment': 'unassigned'},
      'amounts': {
        'agreed': {'payableVnd': 50000}
      },
      'recipient': {'name': 'Nguyễn An', 'address': '42 Nguyễn Đức Cảnh'},
    };
    var sent = 0;
    var quotes = 0;
    final shop = Shop(StoreApi(
        base: endpoint,
        client: MockClient((request) async {
          switch (request.url.path) {
            case '/api/v1/catalog':
              return json(exampleCatalog);
            case '/api/v1/sessions/bootstrap':
              return json({'sessionToken': 'test-guest'}, 201);
            case '/api/v1/checkout/quote':
              quotes++;
              return json({
                'fingerprint': 'test-quote-$quotes',
                'total': quotes == 1 ? 45000 : 50000,
                'subtotal': 30000,
                'shipping': quotes == 1 ? 15000 : 20000,
                'discount': 0
              });
            case '/api/v1/orders':
              sent++;
              final body = object(jsonDecode(request.body));
              expect(body['expectedFingerprint'], 'test-quote-$sent');
              expect(body['paymentMethod'], 'cod');
              final recipient = object(body['recipient']);
              expect(recipient['phone'], '0912345678');
              expect(recipient['address'], '42 Nguyễn Đức Cảnh');
              if (sent == 1) {
                return json({
                  'error': {
                    'code': 'QUOTE_CHANGED',
                    'message': 'Tổng tiền đã thay đổi.'
                  }
                }, 409);
              }
              return json(order, 201);
            case '/api/v1/orders/KM261201-3':
              return json(order);
            case '/api/v1/orders/KM261201-3/support':
              return json({'tickets': [], 'returns': []});
            default:
              fail('Unexpected request: ${request.url.path}');
          }
        })));
    await tester.runAsync(() async {
      await shop.initialize();
      await shop.setQuantity('milk', 1);
      await shop.api.storage.write(
          key: 'konni.saved-recipient',
          value: jsonEncode({
            'name': 'Nguyễn An',
            'phone': '+84 912 345 678',
            'address': '42 Nguyễn Đức Cảnh',
          }));
    });
    await tester.pumpWidget(MaterialApp(home: CheckoutPage(shop: shop)));
    await tester.pumpAndSettle();
    expect(find.text('Nguyễn An · 0912345678'), findsOneWidget);
    expect(find.text('Họ và tên'), findsNothing);
    expect(find.text('Lưu cho lần sau'), findsNothing);
    await tester.tap(find.text('Sửa'));
    await tester.pumpAndSettle();
    expect(find.text('Họ và tên'), findsOneWidget);
    final saved = find.widgetWithText(CheckboxListTile, 'Lưu cho lần sau');
    expect(tester.widget<CheckboxListTile>(saved).value, isTrue);
    await tester.tap(find.text('Xong'));
    await tester.pumpAndSettle();
    expect(find.text('Nguyễn An · 0912345678'), findsOneWidget);
    expect(find.text('Lưu cho lần sau'), findsNothing);
    expect(find.text('Kiểm tra phí và tổng tiền'), findsNothing);
    expect(quotes, 1);
    expect(find.text('45.000 ₫'), findsWidgets);
    expect(find.text('Giảm giá'), findsNothing);
    expect(sent, 0);
    await tester.tap(find.widgetWithText(FilledButton, 'Đặt hàng'));
    await tester.pumpAndSettle();
    expect(sent, 1);
    expect(quotes, 2);
    expect(find.text('50.000 ₫'), findsWidgets);
    expect(find.text('Đã gửi đơn'), findsNothing);
    await tester.tap(find.widgetWithText(FilledButton, 'Đặt hàng'));
    await tester.pumpAndSettle();
    expect(sent, 2);
    expect(find.text('Đã gửi đơn'), findsOneWidget);
    expect(find.text('Chờ cửa hàng xác nhận'), findsOneWidget);
    await tester.tap(find.text('Theo dõi đơn'));
    await tester.pumpAndSettle();
    expect(find.text('KM261201-3'), findsOneWidget);
    expect(find.text('Hủy đơn'), findsOneWidget);
  });

  testWidgets(
      'Checkout chỉ giao tận nơi, cho sửa địa chỉ sai và bỏ tùy chọn cũ',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({
      'konni.must-have': ['milk']
    });
    var quotes = 0;
    final shop = Shop(StoreApi(
        base: endpoint,
        client: MockClient((request) async {
          switch (request.url.path) {
            case '/api/v1/catalog':
              return json({
                ...exampleCatalog,
                'products': [
                  {
                    ...(exampleCatalog['products'] as List<Map<String, Object>>)
                        .first,
                    'sale_mode': 'weight',
                    'estimated_weight_grams': 500,
                  },
                ],
                'deliveryZones': [
                  {
                    'name': 'Phường Tân Phong, Quận 7',
                    'ward_keywords': ['tan phong', 'nguyen duc canh']
                  },
                ]
              });
            case '/api/v1/sessions/bootstrap':
              return json({'sessionToken': 'test-guest'}, 201);
            case '/api/v1/checkout/quote':
              quotes++;
              final body = object(jsonDecode(request.body));
              expect(body['fulfillmentMethod'], 'delivery');
              expect(body['deliveryAddress'],
                  '42 Nguyễn Đức Cảnh, Phường Tân Phong, Quận 7');
              expect(body['defaultOosAction'], 'remove_item');
              expect(body['allowUnderweightPct'], 0);
              expect(rows(body['items']).single['isMustHave'], isFalse);
              return json({
                'fingerprint': 'test-quote',
                'total': 30000,
                'subtotal': 30000,
                'shipping': 0,
                'discount': 0
              });
            default:
              fail('Unexpected request: ${request.url.path}');
          }
        })));
    await tester.runAsync(() async {
      await shop.initialize();
      await shop.setQuantity('milk', 1);
      shop.checkoutDraft = {
        'name': 'Nguyễn An',
        'phone': '0912345678',
        'address': '25 Đường thử, Hà Đông, Hà Nội',
        'area': 'Phường Tân Phong, Quận 7',
        'branch': 'konni-main',
        'pickup': true,
        'underweight': true,
        'shortage': 'ask_me',
      };
    });
    await tester.pumpWidget(MaterialApp(home: CheckoutPage(shop: shop)));
    await tester.pumpAndSettle();
    expect(quotes, 0);
    expect(
        find.textContaining('Địa chỉ chưa khớp khu vực giao'), findsOneWidget);
    expect(find.text('25 Đường thử, Hà Đông, Hà Nội'), findsOneWidget);
    expect(find.text('Nhận tại quầy'), findsNothing);
    expect(find.text('Thanh toán'), findsNothing);
    expect(find.text('Khi cửa hàng thiếu món'), findsNothing);
    expect(find.textContaining('Đồng ý nhận cân nhẹ'), findsNothing);
    await tester.enterText(find.byType(TextFormField).at(2),
        '42 Nguyễn Đức Cảnh, Phường Tân Phong, Quận 7');
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(quotes, 1);
    expect(find.text('Khu vực nhận hàng'), findsOneWidget);
    expect(find.text('30.000 ₫'), findsWidgets);
    await tester.scrollUntilVisible(find.text('Dự kiến trả khi nhận'),180,scrollable:find.byType(Scrollable).first);
    expect(find.text('Dự kiến trả khi nhận'), findsOneWidget);
  });

  testWidgets('Chờ khách chọn vùng trùng tên và khung giờ rồi mới báo giá',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const zoneA = 'Phường Tân Phong, Quận 7';
    const zoneB = 'Phường Tân Phong, Thành phố khác';
    final expiry = DateTime.now().toUtc().add(const Duration(hours: 1));
    final expiryText = expiry.toIso8601String();
    final delivery = {
      'areaId': 'zone-a',
      'slotId': 'slot-1',
      'verificationId': 'verified-1',
      'expiresAt': expiryText
    };
    var verifications = 0;
    var quotes = 0;
    final shop = Shop(StoreApi(
        base: endpoint,
        client: MockClient((request) async {
          switch (request.url.path) {
            case '/api/v1/catalog':
              return json({
                ...exampleCatalog,
                'delivery': {'contractVersion': 1},
                'deliveryZones': [
                  {'name': zoneA},
                  {'name': zoneB}
                ]
              });
            case '/api/v1/sessions/bootstrap':
              return json({'sessionToken': 'test-guest'}, 201);
            case '/api/v1/delivery/areas':
              return json({
                'areas': [
                  {'id': 'zone-a', 'name': zoneA, 'active': true},
                  {'id': 'zone-b', 'name': zoneB, 'active': true},
                ]
              });
            case '/api/v1/delivery/verify-address':
              verifications++;
              final body = object(jsonDecode(request.body));
              expect(body['areaId'], 'zone-a');
              return json({
                'status': 'verified',
                'areaId': 'zone-a',
                'address': body['address'],
                'verificationId': 'verified-1',
                'expiresAt': expiryText
              });
            case '/api/v1/delivery/slots':
              expect(request.url.queryParameters['areaId'], 'zone-a');
              return json({
                'slots': [
                  {
                    'id': 'slot-1',
                    'available': true,
                    'startsAt': expiry.toIso8601String(),
                    'endsAt':
                        expiry.add(const Duration(hours: 1)).toIso8601String(),
                    'cutoffAt': expiryText
                  }
                ]
              });
            case '/api/v1/checkout/quote':
              quotes++;
              expect(object(jsonDecode(request.body))['delivery'], delivery);
              return json({
                'fingerprint': 'quoted-slot',
                'total': 45000,
                'subtotal': 30000,
                'shipping': 15000,
                'discount': 0,
                'expiresAt': expiryText,
                'delivery': delivery
              });
            case '/api/v1/orders':
              return json({
                'error': {
                  'code': 'DELIVERY_SLOT_UNAVAILABLE',
                  'message': 'Khung giờ này vừa hết chỗ. Hãy chọn giờ khác.',
                }
              }, 409);
            default:
              fail('Unexpected request: ${request.url.path}');
          }
        })));
    await tester.runAsync(() async {
      await shop.initialize();
      await shop.setQuantity('milk', 1);
      shop.checkoutDraft = {
        'name': 'Nguyễn An',
        'phone': '0912345678',
        'address': '42 Nguyễn Đức Cảnh, Phường Tân Phong',
      };
    });
    await tester.pumpWidget(MaterialApp(home: CheckoutPage(shop: shop)));
    await tester.pumpAndSettle();
    expect(quotes, 0);
    expect(verifications, 0);
    await tester.tap(find.text('Chọn khu vực khớp địa chỉ'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(zoneA).last);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(verifications, 1);
    expect(quotes, 0);
    await tester.tap(find.text('Khung giờ giao'));
    await tester.pumpAndSettle();
    final start = expiry.add(const Duration(hours: 7));
    final finish = start.add(const Duration(hours: 1));
    final slotLabel = '${start.toIso8601String().substring(11, 16)} – '
        '${finish.toIso8601String().substring(11, 16)}';
    await tester.tap(find.text(slotLabel).last);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(quotes, 1);
    expect(find.text('45.000 ₫'), findsWidgets);
    await tester.tap(find.widgetWithText(FilledButton, 'Đặt hàng'));
    await tester.pumpAndSettle();
    expect(find.text('Tải lại khung giờ'), findsOneWidget);
    expect(find.text('Nguyễn An · 0912345678'), findsOneWidget);
    expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Đặt hàng'))
            .onPressed,
        isNull);
    expect(shop.pending, isNull);
    expect(shop.cart['milk'], 1);
    expect(quotes, 1);
  });

  test('Tồn thay đổi sau báo giá giữ nguyên giỏ và gỡ yêu cầu đã bị từ chối',
      () async {
    final shop = Shop(StoreApi(
        base: endpoint,
        client: MockClient((request) async {
          if (request.url.path.endsWith('/catalog'))
            return json(exampleCatalog);
          if (request.url.path.endsWith('/bootstrap'))
            return json({'token': 'test-guest'});
          return json({
            'error': {
              'code': 'INSUFFICIENT_STOCK',
              'message': 'Sữa còn 1 phần.'
            }
          }, 409);
        })));
    await shop.initialize();
    await shop.setQuantity('milk', 2);
    await expectLater(
        shop.place({'items': shop.items}),
        throwsA(isA<ApiError>()
            .having((error) => error.code, 'code', 'INSUFFICIENT_STOCK')));
    expect(shop.cart, {'milk': 2});
    expect(shop.pending, isNull);
  });

  test('Yêu cầu đang chờ không được gửi lại bằng một phiên khách khác',
      () async {
    var submits = 0;
    final client = MockClient((request) async {
      if (request.url.path.endsWith('/catalog')) return json(exampleCatalog);
      if (request.url.path.endsWith('/bootstrap'))
        return json({'token': 'test-guest'});
      submits++;
      throw http.ClientException('response lost');
    });
    final original = Shop(StoreApi(base: endpoint, client: client));
    await original.initialize();
    await original.setQuantity('milk', 1);
    await expectLater(
        original.place({'items': original.items}), throwsA(isA<ApiError>()));
    await original.api.storage.write(
        key: 'konni.buyer.session.storefront.example.invalid',
        value: 'another-session');
    final restored = Shop(StoreApi(base: endpoint, client: client));
    await restored.initialize();
    expect(restored.unavailablePending, isNotNull);
    expect(restored.cart, {'milk': 1});
    expect(submits, 1);
  });

  test('Mua ngay giữ nguyên cả món cùng SKU đã có trong giỏ', () async {
    final shop = Shop(StoreApi(
        base: endpoint,
        client: MockClient((request) async {
          if (request.url.path.endsWith('/catalog'))
            return json(exampleCatalog);
          if (request.url.path.endsWith('/bootstrap'))
            return json({'token': 'test-guest'});
          final body = object(jsonDecode(request.body));
          expect(rows(body['items']).single['qty'], 1);
          return json({'id': 'KM261201-4'}, 201);
        })));
    await shop.initialize();
    await shop.setQuantity('milk', 2);
    const buyNow = ('milk', 1);
    final order = await shop
        .place({'items': shop.checkoutItems(buyNow: buyNow)}, buyNow: buyNow);
    expect(orderId(order), 'KM261201-4');
    expect(shop.cart, {'milk': 2});
  });

  test('Khôi phục checkout một phần chỉ bỏ món đã chọn', () async {
    String? key;
    final twoProducts = {
      ...exampleCatalog,
      'products': [
        ...rows(exampleCatalog['products']),
        {
          'id': 'bread',
          'name': 'Bánh mì',
          'price_vnd': 65000,
          'stock': 6,
        }
      ],
    };
    final client = MockClient((request) async {
      final path = request.url.path;
      if (path.endsWith('/catalog')) return json(twoProducts);
      if (path.endsWith('/bootstrap')) return json({'token': 'test-guest'});
      if (path.endsWith('/orders')) {
        key = request.headers['idempotency-key'];
        final body = object(jsonDecode(request.body));
        expect(rows(body['items']).single['productId'], 'milk');
        throw http.ClientException('response lost');
      }
      expect(path, '/api/v1/order-requests/$key');
      return json({
        'status': 'completed',
        'order': {'id': 'KM261201-5'}
      });
    });
    final shop = Shop(StoreApi(base: endpoint, client: client));
    await shop.initialize();
    await shop.setQuantity('milk', 2);
    await shop.setQuantity('bread', 1);
    await shop.selectCartItems(['bread'], false);
    final selected = shop.selectedCartIds;
    expect(selected, {'milk'});
    await expectLater(
        shop.place({'items': shop.checkoutItems(selected: selected)},
            selected: selected),
        throwsA(isA<ApiError>()));

    final restored = Shop(StoreApi(base: endpoint, client: client));
    await restored.initialize();
    expect(orderId(restored.lastOrder ?? {}), 'KM261201-5');
    expect(restored.cart, {'bread': 1});
    expect(restored.selectedCartIds, isEmpty);
  });

  test('Gửi lại khi máy chủ chưa nhận và giữ cùng khóa và nội dung', () async {
    String? key;
    String? body;
    var sends = 0;
    var checks = 0;
    final client = MockClient((request) async {
      final path = request.url.path;
      if (path.endsWith('/catalog')) return json(exampleCatalog);
      if (path.endsWith('/bootstrap'))
        return json({'token': 'test-guest'}, 201);
      if (path.endsWith('/orders')) {
        sends++;
        if (sends == 1) {
          key = request.headers['idempotency-key'];
          body = request.body;
          throw http.ClientException('connection interrupted');
        }
        expect(request.headers['idempotency-key'], key);
        expect(request.body, body);
        return json({'id': 'KM261201-2'}, 201);
      }
      checks++;
      expect(path, '/api/v1/order-requests/$key');
      return json({'status': 'not_found', 'order': null});
    });
    final shop = Shop(StoreApi(base: endpoint, client: client));
    await shop.initialize();
    await shop.setQuantity('milk', 2);
    await expectLater(
        shop.place({'items': shop.items}), throwsA(isA<ApiError>()));
    expect(orderId(await shop.recover(resend: true)), 'KM261201-2');
    expect(checks, 1);
    expect(sends, 2);
    expect(shop.count, 0);
  });
}
