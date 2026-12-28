// ignore_for_file: deprecated_member_use
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:konni_mart/api.dart';
import 'package:konni_mart/catalog.dart';
import 'package:konni_mart/quick_add_sheet.dart';
import 'package:konni_mart/shop.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _catalogJson() => {
      'branch': {
        'id': 'konni-main',
        'name': 'Konni Mart Cam Ranh',
        'address': '35 Đường 22/8',
        'supportPhone': '0906500104',
        'acceptingNewOrders': true,
      },
      'categories': [
        {'id': 'diapers', 'name': 'Bỉm tã'},
      ],
      'products': [
        {
          'id': 'merries-m',
          'product_group_id': 'merries-group',
          'variant_label': 'Size M (64 miếng)',
          'name': 'Bỉm Merries Nội Địa Nhật Size M',
          'category_id': 'diapers',
          'price_vnd': 345000,
          'compare_at_price_vnd': 380000,
          'unit_label': 'bịch',
          'stock': 5,
          'purchasable': true,
        },
        {
          'id': 'merries-l',
          'product_group_id': 'merries-group',
          'variant_label': 'Size L (54 miếng)',
          'name': 'Bỉm Merries Nội Địa Nhật Size L',
          'category_id': 'diapers',
          'price_vnd': 365000,
          'unit_label': 'bịch',
          'stock': 4,
          'purchasable': true,
        },
        {
          'id': 'wipes-1',
          'name': 'Khăn ướt Pigeon Nhật',
          'category_id': 'diapers',
          'price_vnd': 45000,
          'unit_label': 'gói',
          'stock': 10,
          'purchasable': true,
        },
      ],
      'deliveryZones': [],
      'cms': {'content_json': {}},
    };

Future<Shop> _makeShop() async {
  final shop = Shop(StoreApi(
    base: 'https://quickadd.invalid',
    client: MockClient(
      (_) async => http.Response(
        jsonEncode(_catalogJson()),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      ),
    ),
  ));
  await shop.initialize();
  return shop;
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  testWidgets(
      'Multi-variant product opens Quick-Add sheet, switches variant, updates qty & adds to cart at 320px',
      (tester) async {
    tester.view.physicalSize = const Size(320, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final shop = await _makeShop();
    final merriesM = shop.product('merries-m')!;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListenableBuilder(
            listenable: shop,
            builder: (context, _) => SizedBox(
              width: 220,
              height: 410,
              child: ProductTile(shop: shop, product: merriesM),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(FilledButton, 'Thêm vào giỏ'));
    await tester.pumpAndSettle();

    expect(find.text('Chọn phân loại'), findsOneWidget);
    expect(find.text('Size L (54 miếng)'), findsOneWidget);

    await tester.tap(find.text('Size L (54 miếng)'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Tăng số lượng'));
    await tester.pumpAndSettle();

    expect(find.text('2'), findsOneWidget);

    await tester.tap(find.byKey(const Key('quick-add-submit')));
    await tester.pumpAndSettle();

    expect(shop.cart['merries-l'], 2);
    expect(shop.cart['merries-m'], isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Single-variant product floating + button adds 1 directly without opening sheet',
      (tester) async {
    final shop = await _makeShop();
    final wipes = shop.product('wipes-1')!;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListenableBuilder(
            listenable: shop,
            builder: (context, _) => SizedBox(
              width: 200,
              height: 410,
              child: ProductTile(shop: shop, product: wipes),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('Thêm nhanh Khăn ướt Pigeon Nhật'));
    await tester.pumpAndSettle();

    expect(find.text('Chọn phân loại'), findsNothing);
    expect(shop.cart['wipes-1'], 1);
    expect(variantsForProduct(shop, wipes).length, 1);
  });
}
