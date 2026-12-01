import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:konni_mart/api.dart';
import 'package:konni_mart/catalog.dart';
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
    expect(find.text('Đi chợ tươi mỗi ngày'), findsOneWidget);
    await tester.tap(find.text('Giỏ hàng').last);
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
    expect(restored.pending?['key'], key);
    expect(orderId(await restored.recover()), 'KM261201-1');
    expect(restored.pending, isNull);
    expect(restored.cart, isEmpty);
    expect(sends, 1);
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
