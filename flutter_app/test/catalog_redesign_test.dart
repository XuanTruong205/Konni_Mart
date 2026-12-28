// ignore_for_file: deprecated_member_use
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:konni_mart/api.dart';
import 'package:konni_mart/catalog_page.dart';
import 'package:konni_mart/catalog_state.dart';
import 'package:konni_mart/main.dart';
import 'package:konni_mart/shop.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response _reply(Object value, [int status = 200]) =>
    http.Response(jsonEncode(value), status,
        headers: {'content-type': 'application/json; charset=utf-8'});

Map<String, dynamic> _richCatalog() => {
      'branch': {'id': 'cam-ranh', 'acceptingNewOrders': true},
      'categories': [
        {'id': 'mom-baby', 'name': 'Mẹ & Bé'},
        {'id': 'bottles', 'name': 'Bình sữa & phụ kiện', 'parent_id': 'mom-baby'},
        {'id': 'diapers', 'name': 'Tã & Bỉm'},
      ],
      'products': [
        {
          'id': 'p1',
          'name': 'Bình Sữa Pigeon PPSU 160ml',
          'category_id': 'bottles',
          'brand': 'Pigeon',
          'origin': 'Nhật Bản',
          'unit_label': '160ml · Núm SS',
          'price_vnd': 349000,
          'compare_at_price_vnd': 385000,
          'stock': 8,
          'rating_avg': 4.8,
          'rating_count': 40,
          'tags': ['best'],
        },
        {
          'id': 'p2',
          'name': 'Tã Dán Merries Size M',
          'category_id': 'diapers',
          'brand': 'Merries',
          'origin': 'Nhật Bản',
          'unit_label': '64 miếng',
          'price_vnd': 279000,
          'compare_at_price_vnd': 350000,
          'stock': 12,
          'rating_avg': 4.9,
          'rating_count': 15,
          'tags': ['new'],
        },
        {
          'id': 'p3',
          'name': 'Sữa tắm gội Pigeon Baby',
          'category_id': 'mom-baby',
          'brand': 'Pigeon',
          'origin': 'Thái Lan',
          'unit_label': '450ml',
          'price_vnd': 149000,
          'compare_at_price_vnd': 149000,
          'stock': 5,
          'rating_avg': 4.5,
          'rating_count': 5,
        },
      ],
    };

Shop _makeShop() => Shop(StoreApi(
      base: 'https://catalog-redesign.example.invalid',
      client: MockClient((r) async {
        if (r.url.path.endsWith('/catalog')) return _reply(_richCatalog());
        return _reply({'items': []});
      }),
    ));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  test('CatalogQuery filters by brand/origin and supports newest, bestSelling, biggestDiscount sorts', () {
    final products = Catalog.fromJson(_richCatalog()).products;

    expect(
      const CatalogQuery(brand: 'Pigeon').apply(products).map((p) => p.id),
      ['p1', 'p3'],
    );
    expect(
      const CatalogQuery(origin: 'Thái Lan').apply(products).map((p) => p.id),
      ['p3'],
    );
    expect(
      const CatalogQuery(sort: CatalogSort.newest).apply(products).first.id,
      'p2',
    );
    expect(
      const CatalogQuery(sort: CatalogSort.bestSelling).apply(products).first.id,
      'p1',
    );
    expect(
      const CatalogQuery(sort: CatalogSort.biggestDiscount)
          .apply(products)
          .first
          .id,
      'p2', // 20% off vs 9% off
    );
  });

  testWidgets('Danh mục tab displays Konni Mart header, 3-pill bar, sort sheet, and brand/origin filters', (tester) async {
    tester.view.physicalSize = const Size(390, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final shop = _makeShop();
    await tester.pumpWidget(KonniMart(shop: shop));
    await tester.pumpAndSettle();

    // Switch to Danh mục tab
    await tester.tap(find.byKey(const ValueKey('konni-nav-1')));
    await tester.pumpAndSettle();

    expect(find.text('KONNI MART'), findsOneWidget);
    expect(find.byKey(const ValueKey('konni-nav-2')), findsOneWidget);
    expect(find.text('Tất cả sản phẩm'), findsOneWidget);
    expect(find.text('3 sản phẩm'), findsOneWidget);
    expect(find.byKey(const Key('catalog-category')), findsOneWidget);
    expect(find.byKey(const Key('catalog-filters')), findsOneWidget);
    expect(find.byKey(const Key('catalog-sort')), findsOneWidget);

    // Open sort bottom sheet and choose "Giảm giá nhiều nhất"
    await tester.tap(find.byKey(const Key('catalog-sort')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Giảm giá nhiều nhất'));
    await tester.pumpAndSettle();
    expect(find.text('Giảm giá nhiều nhất'), findsOneWidget);

    // Open filter sheet and select Brand: Merries
    await tester.tap(find.byKey(const Key('catalog-filters')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, 'Merries'));
    await tester.pumpAndSettle();
    expect(find.text('Xem 1 sản phẩm'), findsOneWidget);
    await tester.tap(find.byKey(const Key('apply-catalog-filters')));
    await tester.pumpAndSettle();

    expect(find.text('1 sản phẩm phù hợp'), findsOneWidget);
    expect(find.text('Thương hiệu: Merries'), findsOneWidget);
    expect(find.text('Tã Dán Merries Size M'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Desktop viewport (1280px) renders sidebar filters and multi-column grid without overflow', (tester) async {
    tester.view.physicalSize = const Size(1280, 820);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final shop = _makeShop();
    await shop.initialize();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: CatalogPage(shop: shop, state: CatalogBrowseState()),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Khoảng giá nhanh'), findsOneWidget);
    final preset = find.widgetWithText(ChoiceChip, '100k – 300k');
    await tester.ensureVisible(preset);
    await tester.pumpAndSettle();
    await tester.tap(preset);
    await tester.pumpAndSettle();
    expect(find.text('2 sản phẩm phù hợp'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('CatalogPage uses server-side /api/v1/products/browse pagination when declared', (tester) async {
    tester.view.physicalSize = const Size(390, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final browseCalls = <String>[];
    final catalogBody = {
      ..._richCatalog(),
      'catalogPagination': {
        'supported': true,
        'browseEndpoint': '/api/v1/products/browse',
        'defaultLimit': 2,
      },
    };
    final allRows = (_richCatalog()['products'] as List);
    final shop = Shop(StoreApi(
      base: 'https://browse-pagination.example.invalid',
      client: MockClient((r) async {
        if (r.url.path.endsWith('/catalog')) return _reply(catalogBody);
        if (r.url.path.endsWith('/products/browse')) {
          browseCalls.add(r.url.query);
          final offset = int.parse(r.url.queryParameters['offset'] ?? '0');
          if (offset == 0) {
            return _reply({
              'branchId': 'cam-ranh',
              'items': allRows.take(2).toList(),
              'total': 3,
              'offset': 0,
              'limit': 2,
              'hasMore': true,
              'nextOffset': 2,
            });
          }
          return _reply({
            'branchId': 'cam-ranh',
            'items': allRows.skip(2).toList(),
            'total': 3,
            'offset': 2,
            'limit': 2,
            'hasMore': false,
            'nextOffset': null,
          });
        }
        return _reply({'items': []});
      }),
    ));

    await shop.initialize();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: CatalogPage(shop: shop, state: CatalogBrowseState()),
      ),
    ));
    await tester.pumpAndSettle();

    expect(browseCalls.length, 1);
    expect(find.text('3 sản phẩm'), findsOneWidget);
    expect(find.text('Bình Sữa Pigeon PPSU 160ml'), findsOneWidget);
    expect(find.text('Sữa tắm gội Pigeon Baby'), findsNothing);
    expect(find.byKey(const Key('catalog-load-more')), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('catalog-load-more')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('catalog-load-more')));
    await tester.pumpAndSettle();

    expect(browseCalls.length, 2);
    expect(find.text('Sữa tắm gội Pigeon Baby'), findsOneWidget);
    expect(find.byKey(const Key('catalog-load-more')), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
