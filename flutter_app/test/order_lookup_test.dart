import 'dart:convert';

// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:konni_mart/api.dart';
import 'package:konni_mart/order_lookup_page.dart';
import 'package:konni_mart/shop.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _baseUrl = 'https://storefront.example.invalid';

http.Response _jsonRes(Object? value, [int status = 200]) => http.Response(
      jsonEncode(value),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

Map<String, dynamic> _sampleOrder({
  String id = 'KM261215-0009',
  String orderStatus = 'confirmed',
  String fulfillmentStatus = 'out_for_delivery',
  String trackingCode = 'GHTK88990011',
  String carrier = 'ghtk',
}) =>
    {
      'id': id,
      'fulfillmentMethod': 'delivery',
      'paymentMethod': 'cod',
      'statuses': {
        'order': orderStatus,
        'fulfillment': fulfillmentStatus,
        'payment': 'unpaid',
      },
      'amounts': {
        'agreed': {'payableVnd': 385000},
        'fulfilled': {'payableVnd': 349000},
      },
      'shipment': {
        'id': 'SHP-1',
        'externalCarrier': carrier,
        'externalTrackingCode': trackingCode,
        'shipperName': 'Giao Hàng Tiết Kiệm',
        'status': 'out_for_delivery',
      },
      'lines': [
        {
          'lineId': 'line-1',
          'name': 'Bình Sữa Pigeon PPSU 160ml',
          'image': '',
          'unit': 'Bình',
          'agreed': {'qty': 1, 'lineTotalVnd': 349000},
          'fulfilled': {'qty': 1, 'lineTotalVnd': 349000},
        },
      ],
      'history': [
        {'status': 'pending', 'at': '2026-12-15T05:00:00Z'},
        {'status': 'confirmed', 'at': '2026-12-15T05:05:00Z'},
      ],
      'createdAt': '2026-12-15T05:00:00Z',
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  testWidgets('Chặn mã LOCAL- và SĐT sai trước khi gọi API', (tester) async {
    var apiCalls = 0;
    final shop = Shop(StoreApi(
      base: _baseUrl,
      client: MockClient((request) async {
        apiCalls++;
        return _jsonRes({});
      }),
    ));

    await tester.pumpWidget(MaterialApp(home: OrderLookupPage(shop: shop)));
    await tester.pumpAndSettle();

    await tester.enterText(
        find.byKey(const Key('lookup-code-input')), 'LOCAL-999');
    await tester.enterText(
        find.byKey(const Key('lookup-phone-input')), '0906500104');
    await tester.tap(find.byKey(const Key('lookup-submit-btn')));
    await tester.pump();

    expect(find.byKey(const Key('lookup-error-banner')), findsOneWidget);
    expect(find.textContaining('LOCAL-'), findsWidgets);
    expect(apiCalls, 0);

    await tester.enterText(
        find.byKey(const Key('lookup-code-input')), 'KM261215-0009');
    await tester.enterText(
        find.byKey(const Key('lookup-phone-input')), '0906');
    await tester.tap(find.byKey(const Key('lookup-submit-btn')));
    await tester.pump();

    expect(find.textContaining('10 số'), findsOneWidget);
    expect(apiCalls, 0);
  });

  testWidgets('Tự điền SĐT thành viên và hiển thị kết quả Timeline + vận đơn',
      (tester) async {
    final shop = Shop(StoreApi(
      base: _baseUrl,
      client: MockClient((request) async {
        if (request.url.path == '/api/v1/sessions/bootstrap') {
          return _jsonRes({'sessionToken': 'sess-token-1'});
        }
        expect(request.url.path, '/api/v1/orders/lookup-verify');
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['lookupCode'], 'KM261215-0009');
        expect(body['orderId'], 'KM261215-0009');
        expect(body['recipientPhone'], '0334750241');
        return _jsonRes({'order': _sampleOrder()});
      }),
    ));
    shop.memberCustomer = {
      'fullName': 'Xuân Trường',
      'phone': '+84334750241',
    };

    await tester.pumpWidget(MaterialApp(home: OrderLookupPage(shop: shop)));
    await tester.pumpAndSettle();

    final phoneField = tester.widget<TextField>(
        find.byKey(const Key('lookup-phone-input')));
    expect(phoneField.controller?.text, '0334750241');

    await tester.enterText(
        find.byKey(const Key('lookup-code-input')), 'KM261215-0009');
    await tester.tap(find.byKey(const Key('lookup-submit-btn')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('lookup-result-card')), findsOneWidget);
    expect(find.text('Đơn hàng #KM261215-0009'), findsOneWidget);
    expect(find.textContaining('GHTK88990011'), findsOneWidget);
    expect(find.text('Xem chi tiết đầy đủ'), findsOneWidget);
    expect(find.text('Bình Sữa Pigeon PPSU 160ml'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Lịch sử tra cứu trên máy'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Lịch sử tra cứu trên máy'), findsOneWidget);
  });

  testWidgets('Tra cứu theo mã vận đơn đối tác và hiển thị lỗi 404 rõ ràng',
      (tester) async {
    var shouldFail = false;
    final shop = Shop(StoreApi(
      base: _baseUrl,
      client: MockClient((request) async {
        if (request.url.path == '/api/v1/sessions/bootstrap') {
          return _jsonRes({'sessionToken': 'sess-token-1'});
        }
        if (shouldFail) {
          return _jsonRes(
            {
              'error': {
                'code': 'ORDER_NOT_FOUND',
                'message': 'Không tìm thấy đơn khớp thông tin xác minh.',
              },
            },
            404,
          );
        }
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['lookupCode'], 'GHTK88990011');
        return _jsonRes({'order': _sampleOrder()});
      }),
    ));

    await tester.pumpWidget(MaterialApp(home: OrderLookupPage(shop: shop)));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Mã vận đơn'));
    await tester.pumpAndSettle();

    await tester.enterText(
        find.byKey(const Key('lookup-code-input')), 'GHTK88990011');
    await tester.enterText(
        find.byKey(const Key('lookup-phone-input')), '0906500104');
    await tester.tap(find.byKey(const Key('lookup-submit-btn')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('lookup-result-card')), findsOneWidget);
    expect(find.text('Đơn hàng #KM261215-0009'), findsOneWidget);

    shouldFail = true;
    await tester.tap(find.byKey(const Key('lookup-submit-btn')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('lookup-error-banner')), findsOneWidget);
    expect(
      find.text('Không tìm thấy đơn khớp thông tin xác minh.'),
      findsOneWidget,
    );
  });
}
