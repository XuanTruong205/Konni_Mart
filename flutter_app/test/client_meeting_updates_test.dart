// ignore_for_file: deprecated_member_use
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:konni_mart/about_shop_page.dart';
import 'package:konni_mart/api.dart';
import 'package:konni_mart/catalog.dart';
import 'package:konni_mart/home_sections.dart';
import 'package:konni_mart/shop.dart';

Future<Shop> _buildTestShop({bool followedOa = false}) async {
  SharedPreferences.setMockInitialValues({});
  FlutterSecureStorage.setMockInitialValues({});
  final catalogPayload = {
    'contractVersion': 1,
    'branch': {
      'id': 'konni-main',
      'name': 'Konni Mart Cam Ranh',
      'address': '35 Đường 22/8, P. Cam Linh, TP. Cam Ranh',
      'acceptingNewOrders': true,
      'supportPhone': '0906 50 01 04',
    },
    'categories': [
      {'id': 'milk', 'name': 'Sữa & Bột'},
    ],
    'products': [
      {
        'id': 'p-meiji',
        'sku_code': 'MEIJI-0',
        'category_id': 'milk',
        'name': 'Sữa Meiji Nội Địa Nhật Số 0 800g',
        'brand': 'Meiji',
        'unit_label': 'Lon 800g',
        'price_vnd': 525000,
        'compare_at_price_vnd': 580000,
        'stock': 20,
        'sold_count': 128,
        'rating_avg': 4.9,
        'rating_count': 12,
      },
    ],
    'promotions': [],
    'deliveryZones': [],
    'slotTemplates': [],
    'zaloMiniApp': {
      'appId': 'test-app',
      'oaId': '1234567890',
      'oaName': 'Konni Mart Cam Ranh',
    },
    'cms': {
      'content_json': {
        'storeInfo': {
          'storeName': 'Konni Mart Cam Ranh',
          'aboutTitle': 'Về Konni Mart Cam Ranh',
          'aboutSubtitle': 'Hệ thống Siêu thị Nhật Bản chính hãng',
          'aboutStory': 'Chuyên hàng nội địa Nhật Bản và đồ dùng Mẹ & Bé.',
          'openingHours': '08:00 – 21:30 hàng ngày',
          'address': '35 Đường 22/8, P. Cam Linh, TP. Cam Ranh',
          'phone': '0906 50 01 04',
          'highlights': [
            {
              'title': '100% Nội địa Nhật',
              'description': 'Nguồn gốc rõ ràng, hóa đơn minh bạch',
            },
          ],
        },
        'zaloOaBanner': {
          'visible': true,
          'headline': 'Quan tâm OA để nhận các chương trình đặc quyền ưu đãi',
          'oaName': 'Konni Mart Cam Ranh',
          'ctaLabel': 'Quan tâm',
          'rewardPoints': 20,
          'hideAfterFollow': false,
        },
      },
    },
  };

  final shop = Shop(
    StoreApi(
      base: 'https://example.test',
      client: MockClient((request) async {
        if (request.url.path.endsWith('/catalog')) {
          return http.Response(
            jsonEncode(catalogPayload),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        return http.Response(
          jsonEncode({'ok': true}),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    ),
  );
  await shop.initialize();
  if (followedOa) {
    shop.memberCustomer = {'id': 'c1', 'zaloFollowedOa': true};
  }
  return shop;
}

void main() {
  test('formatCompactSoldCount formats ranges cleanly', () {
    expect(formatCompactSoldCount(0), '');
    expect(formatCompactSoldCount(-3), '');
    expect(formatCompactSoldCount(14), '14');
    expect(formatCompactSoldCount(999), '999');
    expect(formatCompactSoldCount(1000), '1k');
    expect(formatCompactSoldCount(1250), '1,3k');
    expect(formatCompactSoldCount(2500000), '2,5tr');
  });

  testWidgets('ProductTile shows sold count and holds 320px/200% without overflow',
      (tester) async {
    final shop = await _buildTestShop();
    final product = shop.product('p-meiji')!;
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 800),
            textScaler: TextScaler.linear(2.0),
          ),
          child: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(12),
              child: ProductGrid(products: [product], shop: shop),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Đã bán 128'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ZaloOaFollowBanner renders screenshot layout and followed state',
      (tester) async {
    final shop = await _buildTestShop();
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 800),
            textScaler: TextScaler.linear(2.0),
          ),
          child: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: ZaloOaFollowBanner(shop: shop, cms: shop.catalog!.cms),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(
      find.text('Quan tâm OA để nhận các chương trình đặc quyền ưu đãi'),
      findsOneWidget,
    );
    expect(find.text('+20 điểm'), findsOneWidget);
    expect(find.text('Konni Mart Cam Ranh'), findsOneWidget);
    expect(find.text('Quan tâm'), findsOneWidget);
    expect(tester.takeException(), isNull);

    final followedShop = await _buildTestShop(followedOa: true);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: ZaloOaFollowBanner(
              shop: followedShop,
              cms: followedShop.catalog!.cms,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Đã quan tâm'), findsOneWidget);
    expect(find.text('+20 điểm'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('HomeAboutShopCard opens AboutShopPage without overflow at 320px/200%',
      (tester) async {
    final shop = await _buildTestShop();
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 800),
            textScaler: TextScaler.linear(2.0),
          ),
          child: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: HomeAboutShopCard(shop: shop, cms: shop.catalog!.cms),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Về Konni Mart Cam Ranh'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const Key('home-about-shop-card')));
    await tester.pumpAndSettle();
    expect(find.byType(AboutShopPage), findsOneWidget);
    expect(
      find.text('Chuyên hàng nội địa Nhật Bản và đồ dùng Mẹ & Bé.'),
      findsOneWidget,
    );
    expect(find.text('100% Nội địa Nhật'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
