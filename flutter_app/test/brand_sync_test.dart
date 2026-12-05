// ignore_for_file: deprecated_member_use
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:konni_mart/api.dart';
import 'package:konni_mart/catalog.dart';
import 'package:konni_mart/main.dart';
import 'package:konni_mart/shop.dart';

Json catalogData(
        {String name = 'KONNI MART Cam Ranh',
        String address = '35 Đường 22/8, Cam Ranh'}) =>
    {
      'branch': {
        'id': 'konni-main',
        'name': 'Tên điểm bán trong Admin',
        'address': address,
        'supportPhone': '0906500104',
        'acceptingNewOrders': true
      },
      'cms': {
        'content_json': {
          'storeName': name,
          'heroTitle': 'Hàng Nhật cho mẹ, bé và gia đình',
          'heroSubtitle': 'Xem rõ thông tin, chọn đúng quy cách.',
          'banners': [
            {'title': 'Khám phá cửa hàng', 'target': 'all', 'active': true}
          ]
        }
      },
      'categories': [
        {'id': 'diapers', 'name': 'Bỉm & tã'},
        {'id': 'formula', 'name': 'Sữa & dinh dưỡng'}
      ],
      'products': [],
      'deliveryZones': [],
    };
http.Response response(Object data) => http.Response(jsonEncode(data), 200,
    headers: {'content-type': 'application/json; charset=utf-8'});

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });
  testWidgets(
      'CMS and branch metadata render with an honest empty catalog; all target opens catalog without session writes',
      (tester) async {
    final shop = Shop(StoreApi(
        base: 'https://brand.invalid',
        client: MockClient((request) async {
          expect(request.method, 'GET');
          expect(request.url.path, '/api/v1/catalog');
          return response(catalogData());
        })));
    await shop.initialize();
    var browsed = false;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: ListenableBuilder(
                listenable: shop,
                builder: (context, _) => HomePage(
                    shop: shop,
                    onBrowse: ({String categoryId = '', bool offers = false}) {
                      browsed = true;
                    })))));
    await tester.pumpAndSettle();
    expect(find.text('Hàng Nhật cho mẹ, bé và gia đình'), findsOneWidget);
    expect(find.text('Bỉm & tã'), findsOneWidget);
    expect(find.text('Thêm vào giỏ'), findsNothing);
    await tester.tap(find.text('Khám phá sản phẩm'));
    expect(browsed, isTrue);
    await tester.scrollUntilVisible(find.text('35 Đường 22/8, Cam Ranh'), 150,
        scrollable: find.byType(Scrollable).first);
    expect(find.text('35 Đường 22/8, Cam Ranh'), findsOneWidget);
    await tester.scrollUntilVisible(
        find.text('Cửa hàng đang cập nhật sản phẩm'), 150,
        scrollable: find.byType(Scrollable).first);
    expect(find.text('Cửa hàng đang cập nhật sản phẩm'), findsOneWidget);
  });
  testWidgets(
      'Admin CMS/address changes reach the open app after the public refresh interval',
      (tester) async {
    var reads = 0;
    final shop = Shop(StoreApi(
        base: 'https://brand.invalid',
        client: MockClient((request) async {
          expect(request.method, 'GET');
          reads++;
          return response(catalogData(
              name: reads > 1
                  ? 'KONNI MART — nội dung mới'
                  : 'KONNI MART Cam Ranh',
              address: reads > 1
                  ? 'Địa chỉ mới do Admin cập nhật'
                  : '35 Đường 22/8, Cam Ranh'));
        })));
    await tester.pumpWidget(KonniMart(shop: shop));
    await tester.pumpAndSettle();
    expect(reads, 1);
    await tester.pump(const Duration(seconds: 46));
    await tester.pumpAndSettle();
    expect(reads, 2);
    expect(shop.catalog!.storeName, 'KONNI MART — nội dung mới');
    expect(shop.catalog!.storeAddress, 'Địa chỉ mới do Admin cập nhật');
    expect(find.text('KONNI MART — nội dung mới'), findsWidgets);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets(
      'No delivery zones shows an explanatory sheet, never a default fee',
      (tester) async {
    final shop = Shop(StoreApi(
        base: 'https://brand.invalid',
        client: MockClient((_) async => response(catalogData()))));
    await shop.initialize();
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: HomePage(
                shop: shop,
                onBrowse: (
                    {String categoryId = '', bool offers = false}) {}))));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chọn khu vực giao hàng'));
    await tester.pumpAndSettle();
    expect(
        find.text(
            'Cửa hàng chưa công bố khu vực giao. Bạn vẫn có thể xem sản phẩm.'),
        findsOneWidget);
    expect(shop.deliveryPreference, isNull);
    expect(find.text('25.000'), findsNothing);
  });
  testWidgets(
      'Cam Ranh empty content and long dynamic copy fit 320px at 200% text size',
      (tester) async {
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final shop = Shop(StoreApi(
        base: 'https://brand.invalid',
        client: MockClient((_) async => response(catalogData()))));
    await shop.initialize();
    await tester.pumpWidget(MaterialApp(
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: child!),
        home: Scaffold(
            body: HomePage(
                shop: shop,
                onBrowse: (
                    {String categoryId = '', bool offers = false}) {}))));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('35 Đường 22/8, Cam Ranh'), 150,
        scrollable: find.byType(Scrollable).first);
    expect(tester.takeException(), isNull);
  });
}
