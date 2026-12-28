import 'dart:convert';

// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:konni_mart/api.dart';
import 'package:konni_mart/member_screens.dart';
import 'package:konni_mart/shop.dart';
import 'package:konni_mart/vietnam_address.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _baseUrl = 'https://storefront.example.invalid';

http.Response _jsonRes(Object? value, [int status = 200]) => http.Response(
      jsonEncode(value),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

Shop _makeShop({
  Future<http.Response> Function(http.Request)? onRequest,
}) {
  final shop = Shop(StoreApi(
    base: _baseUrl,
    client: MockClient((request) async {
      if (request.url.path == '/api/v1/sessions/bootstrap') {
        return _jsonRes({'sessionToken': 'sess-token-1'});
      }
      if (onRequest != null) return onRequest(request);
      return _jsonRes({});
    }),
  ));
  shop.memberCustomer = {
    'fullName': 'Xuân Trường',
    'phone': '0334750241',
  };
  shop.catalog = Catalog.fromJson({
    'branch': {
      'id': 'konni-main',
      'name': 'Konni Mart Cam Ranh',
      'address': '35 Đường 22/8, Phường Cam Linh, TP. Cam Ranh, Khánh Hòa',
      'acceptingNewOrders': true,
    },
    'categories': [],
    'products': [],
    'deliveryZones': [
      {
        'id': '11111111-1111-4111-8111-111111111111',
        'name': 'Phường Cam Linh',
        'fee_vnd': 15000,
        'active': true,
      },
      {
        'id': '22222222-2222-4222-8222-222222222222',
        'name': 'Giao hàng toàn quốc (Chuyển phát nhanh 2–4 ngày)',
        'fee_vnd': 35000,
        'active': true,
      },
    ],
  });
  return shop;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await VietnamAddressDirectory.load();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  testWidgets(
      'Thêm địa chỉ mới để trống Tỉnh/Phường, không có Khu vực giao hàng và validate trước khi gửi API',
      (tester) async {
    var apiCalls = 0;
    final shop = _makeShop(onRequest: (req) async {
      apiCalls++;
      return _jsonRes({});
    });

    await tester.pumpWidget(MaterialApp(home: AddressEditorPage(shop: shop)));
    await tester.pumpAndSettle();

    expect(find.text('Thêm địa chỉ mới'), findsOneWidget);
    expect(find.text('Khu vực giao hàng'), findsNothing);
    expect(find.textContaining('Khánh Hòa'), findsNothing);

    await tester.tap(find.byKey(const Key('addr-save-btn')));
    await tester.pump();
    expect(find.byKey(const Key('addr-error-banner')), findsOneWidget);
    expect(apiCalls, 0);
  });

  testWidgets(
      'Chọn Hà Nội lưu provinceName đúng, districtName rỗng và tự gán zone Toàn quốc',
      (tester) async {
    Map<String, dynamic>? savedPayload;
    final shop = _makeShop(onRequest: (req) async {
      if (req.url.path == '/api/v1/member/addresses' && req.method == 'POST') {
        savedPayload = jsonDecode(req.body) as Map<String, dynamic>;
        return _jsonRes({
          'address': {'id': 'addr-1', ...savedPayload!},
        });
      }
      return _jsonRes({'addresses': []});
    });

    await tester.pumpWidget(MaterialApp(home: AddressEditorPage(shop: shop)));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('address-province')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Ha Noi');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Thành phố Hà Nội').last);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('address-ward')));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(ListTile).first);
    await tester.pumpAndSettle();

    await tester.enterText(
        find.byKey(const Key('addr-street-line')), 'E22 Mạn Bồi');
    await tester.tap(find.byKey(const Key('addr-save-btn')));
    await tester.pumpAndSettle();

    expect(savedPayload, isNotNull);
    expect(savedPayload!['provinceName'], 'Thành phố Hà Nội');
    expect(savedPayload!['districtName'], '');
    expect(savedPayload!['deliveryZoneId'],
        '22222222-2222-4222-8222-222222222222');
  });

  test('resolveDeliveryZoneForAddress khớp đúng Cam Ranh vs Toàn quốc', () {
    final zones = [
      {
        'id': 'z-cam-linh',
        'name': 'Phường Cam Linh',
        'active': true,
      },
      {
        'id': 'z-nationwide',
        'name': 'Giao hàng toàn quốc (Chuyển phát nhanh)',
        'active': true,
      },
    ];
    final local = resolveDeliveryZoneForAddress(
      zones,
      provinceName: 'Tỉnh Khánh Hòa',
      wardName: 'Phường Cam Linh',
      storeAddress: '35 Đường 22/8, Phường Cam Linh, TP. Cam Ranh, Khánh Hòa',
    );
    expect(local?['id'], 'z-cam-linh');

    final hanoi = resolveDeliveryZoneForAddress(
      zones,
      provinceName: 'Thành phố Hà Nội',
      wardName: 'Phường Phú Lương',
      storeAddress: '35 Đường 22/8, Phường Cam Linh, TP. Cam Ranh, Khánh Hòa',
    );
    expect(hanoi?['id'], 'z-nationwide');
  });

  testWidgets(
      'Sửa địa chỉ cũ không khớp danh mục hiển thị banner Địa chỉ cũ đã lưu',
      (tester) async {
    final shop = _makeShop();
    await tester.pumpWidget(MaterialApp(
      home: AddressEditorPage(
        shop: shop,
        existing: const {
          'id': 'addr-legacy',
          'label': 'Nhà riêng',
          'recipientName': 'Xuân Trường',
          'recipientPhone': '0334750241',
          'streetLine': 'Số 10',
          'wardName': 'Giao hàng toàn quốc (Chuyển phát nhanh)',
          'districtName': 'TP. Cam Ranh',
          'provinceName': 'Khánh Hòa',
          'isDefault': true,
        },
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('addr-legacy-reference')), findsOneWidget);
    expect(find.textContaining('Địa chỉ cũ đã lưu:'), findsOneWidget);
  });
}
