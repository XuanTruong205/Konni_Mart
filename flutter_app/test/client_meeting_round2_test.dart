// ignore_for_file: deprecated_member_use
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:konni_mart/api.dart';
import 'package:konni_mart/cart.dart';
import 'package:konni_mart/checkout.dart';
import 'package:konni_mart/home.dart';
import 'package:konni_mart/product_detail.dart';
import 'package:konni_mart/shop.dart';

Future<Shop> _buildRound2Shop() async {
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
      {'id': 'milk', 'name': 'Sữa nội địa Nhật'},
      {'id': 'diaper', 'name': 'Bỉm tã cho bé'},
    ],
    'products': [
      {
        'id': 'p1',
        'sku_code': 'MEIJI-0',
        'category_id': 'milk',
        'name': 'Sữa Meiji số 0 nội địa Nhật 800g',
        'brand': 'Meiji',
        'unit_label': 'Lon 800g',
        'price_vnd': 525000,
        'compare_at_price_vnd': 580000,
        'stock': 20,
        'sold_count': 154,
        'rating_avg': 5.0,
        'rating_count': 8,
      },
      {
        'id': 'p2',
        'sku_code': 'MORI-9',
        'category_id': 'milk',
        'name': 'Sữa Morinaga Chilmil số 9 800g',
        'brand': 'Morinaga',
        'unit_label': 'Lon 800g',
        'price_vnd': 445000,
        'compare_at_price_vnd': 445000,
        'stock': 15,
        'sold_count': 89,
      },
      {
        'id': 'p3',
        'sku_code': 'MERR-M',
        'category_id': 'diaper',
        'name': 'Bỉm Merries dán size M 64 miếng',
        'brand': 'Merries',
        'unit_label': 'Bịch',
        'price_vnd': 345000,
        'compare_at_price_vnd': 345000,
        'stock': 12,
        'sold_count': 210,
      },
      {
        'id': 'p4',
        'sku_code': 'COMBO-DS',
        'category_id': 'diaper',
        'name': 'Combo đi sinh chuẩn Nhật',
        'brand': 'Konni',
        'unit_label': 'Bộ',
        'price_vnd': 1200000,
        'compare_at_price_vnd': 1200000,
        'stock': 5,
        'sold_count': 30,
        'tags': ['combo'],
      },
    ],
    'promotions': [],
    'crossSellRules': [
      {
        'id': 'cs1',
        'title': 'Thường mua cùng nhau',
        'anchorProductId': 'p1',
        'suggestedProductIds': ['p2', 'p3'],
        'displayScope': 'both',
      },
    ],
    'paymentConfig': {
      'codEnabled': true,
      'vietqrEnabled': true,
      'creditCardEnabled': true,
      'momoEnabled': true,
      'zalopayEnabled': true,
    },
    'deliveryZones': [
      {'id': 'cam-ranh', 'name': 'Nội thành Cam Ranh', 'base_fee_vnd': 15000},
    ],
    'slotTemplates': [],
    'cms': {'content_json': {}},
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
        if (request.url.path.endsWith('/reviews')) {
          return http.Response(
            jsonEncode({'reviews': []}),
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
  return shop;
}

void main() {
  testWidgets(
      'HomePage replaces Combo/New Arrivals with category shelves after Best Sellers and shows sold counts',
      (tester) async {
    final shop = await _buildRound2Shop();
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HomePage(
            shop: shop,
            onBrowse: ({String categoryId = '', bool offers = false}) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Removed sections
    expect(find.text('Combo đi sinh & Gói tiết kiệm'), findsNothing);
    expect(find.text('Hàng mới về'), findsNothing);
    expect(find.text('Sản phẩm nổi bật'), findsNothing);

    // Flash Sale card shows sold count
    expect(find.text('Đã bán 154'), findsWidgets);

    final scroll = find
        .byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down)
        .first;
    await tester.scrollUntilVisible(find.text('Sản phẩm bán chạy'), 250,
        scrollable: scroll);
    expect(find.text('Sản phẩm bán chạy'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('Sữa nội địa Nhật'), 250,
        scrollable: scroll);
    expect(find.text('Sữa nội địa Nhật'), findsWidgets);

    await tester.scrollUntilVisible(find.text('Bỉm tã cho bé'), 250,
        scrollable: scroll);
    expect(find.text('Bỉm tã cho bé'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Cart and ProductPage omit Thường mua cùng nhau cross-sell section',
      (tester) async {
    final shop = await _buildRound2Shop();
    await shop.setQuantity('p1', 1);

    await tester.pumpWidget(MaterialApp(home: CartRoute(shop: shop)));
    await tester.pumpAndSettle();
    expect(find.text('Thường mua cùng nhau'), findsNothing);
    expect(find.text('Mua kèm deal sốc'), findsNothing);

    await tester.pumpWidget(
      MaterialApp(home: ProductPage(shop: shop, product: shop.product('p1')!)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Thường mua cùng nhau'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Checkout shows COD, VietQR, Credit Card, ZaloPay, and MoMo cleanly',
      (tester) async {
    final shop = await _buildRound2Shop();
    await shop.setQuantity('p1', 1);
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(
      MaterialApp(home: CheckoutPage(shop: shop)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    final scroll = find
        .byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down)
        .first;
    await tester.scrollUntilVisible(
      find.text('Thẻ tín dụng / Ghi nợ (Visa, Mastercard, JCB)'),
      250,
      scrollable: scroll,
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Thanh toán khi nhận hàng (COD)'), findsOneWidget);
    expect(find.text('Chuyển khoản VietQR 1 chạm'), findsOneWidget);
    expect(find.text('Thẻ tín dụng / Ghi nợ (Visa, Mastercard, JCB)'), findsOneWidget);
    expect(find.text('Ví điện tử ZaloPay'), findsOneWidget);
    expect(find.text('Ví điện tử MoMo'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
