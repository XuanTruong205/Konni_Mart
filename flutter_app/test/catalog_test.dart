// ignore_for_file: deprecated_member_use
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:konni_mart/api.dart';
import 'package:konni_mart/catalog.dart';
import 'package:konni_mart/main.dart';
import 'package:konni_mart/shop.dart';
import 'package:shared_preferences/shared_preferences.dart';

final fixture = <String, dynamic>{
  'branch': {'id': 'konni-main', 'acceptingNewOrders': true},
  'categories': [
    {'id': 'veg', 'name': 'Rau củ'},
    {'id': 'fruit', 'name': 'Trái cây'},
    {'id': 'empty', 'name': 'Nhóm rỗng'},
    {'id': 'sold', 'name': 'Hàng chờ về'},
  ],
  'products': [
    {
      'id': 'a',
      'name': 'Cà rốt',
      'category_id': 'veg',
      'stock': 3,
      'price_vnd': 30000,
      'compare_at_price_vnd': 40000
    },
    {
      'id': 'b',
      'name': 'Bí đỏ',
      'category_id': 'veg',
      'stock': 0,
      'price_vnd': 20000
    },
    {
      'id': 'c',
      'name': 'Ổi',
      'category_id': 'fruit',
      'stock': 4,
      'price_vnd': 30000
    },
    {
      'id': 'd',
      'name': 'Dưa hấu',
      'category_id': 'fruit',
      'stock': 2,
      'price_vnd': 50000
    },
    {
      'id': 'e',
      'name': 'Hàng hết',
      'category_id': 'sold',
      'stock': 0,
      'price_vnd': 25000
    },
  ],
};

http.Response response(Object value, [int status = 200]) =>
    http.Response(jsonEncode(value), status,
        headers: {'content-type': 'application/json; charset=utf-8'});

Shop createShop([Future<http.Response> Function(http.Request)? handler]) =>
    Shop(StoreApi(
        base: 'https://catalog.example.invalid',
        client: MockClient(handler ??
            (r) async {
              expect(r.method, 'GET');
              if (r.url.path == '/api/v1/products/suggest')
                return response({
                  'items': rows(fixture['products'])
                      .where((p) => p['id'] == 'd')
                      .toList()
                });
              expect(r.url.path, '/api/v1/catalog');
              return response(fixture);
            })));

Future<void> showCatalog(
    WidgetTester tester, Shop shop, CatalogBrowseState state,
    {double width = 390, double scale = 1}) async {
  tester.view.physicalSize = Size(width, 850);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await shop.initialize();
  await tester.pumpWidget(MaterialApp(
      builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!),
      home: Scaffold(body: CatalogPage(shop: shop, state: state))));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  test('AND filters, inclusive prices, actual discounts and stable ordering',
      () {
    final products = Catalog.fromJson(fixture).products;
    expect(
        const CatalogQuery(
                category: 'veg',
                inStock: true,
                sale: true,
                minPrice: 30000,
                maxPrice: 30000)
            .apply(products)
            .map((p) => p.id),
        ['a']);
    expect(
        const CatalogQuery(sort: CatalogSort.priceLow)
            .apply(products)
            .map((p) => p.id),
        ['b', 'e', 'a', 'c', 'd']);
    expect(
        const CatalogQuery(sort: CatalogSort.priceHigh)
            .apply(products)
            .map((p) => p.id),
        ['d', 'a', 'c', 'e', 'b']);
    expect(
        const CatalogQuery(sort: CatalogSort.name)
            .apply(products)
            .map((p) => p.id),
        ['b', 'a', 'd', 'e', 'c']);
    final cleared = const CatalogQuery(
            category: 'fruit',
            inStock: true,
            sale: true,
            minPrice: 40000,
            sort: CatalogSort.name)
        .clearFilters();
    expect(cleared.filterCount, 0);
    expect(cleared.category, 'fruit');
    expect(cleared.sort, CatalogSort.name);
  });

  test(
      'Explicit group intent retains common filters, new branch resets context',
      () {
    final state = CatalogBrowseState(
        query: const CatalogQuery(inStock: true, minPrice: 20000));
    state.bindBranch('a');
    state.offset = 400;
    state.open(category: 'veg', sale: true);
    expect(state.query.category, 'veg');
    expect(state.query.inStock, isTrue);
    expect(state.query.minPrice, 20000);
    expect(state.offset, 0);
    state.bindBranch('b');
    expect(state.query.filterCount, 0);
    expect(state.query.category, '');
  });

  testWidgets(
      'Category sheet hides empty groups but retains sold-out group and real counts',
      (tester) async {
    final state = CatalogBrowseState();
    await showCatalog(tester, createShop(), state);
    await tester.tap(find.byKey(const Key('catalog-category')));
    await tester.pumpAndSettle();
    expect(find.text('Nhóm rỗng'), findsNothing);
    expect(find.text('Hàng chờ về'), findsOneWidget);
    expect(find.text('2 sản phẩm'), findsNWidgets(2));
    await tester.tap(find.text('Hàng chờ về'));
    await tester.pumpAndSettle();
    expect(state.query.category, 'sold');
    expect(find.textContaining('Các sản phẩm trong nhóm đang hết hàng'),
        findsOneWidget);
    expect(find.text('Hết hàng'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Thêm vào giỏ'), findsNothing);
  });

  testWidgets(
      'Filter drafts cancel, min/max invalid blocks, apply count and clear keep category/sort',
      (tester) async {
    final state = CatalogBrowseState(
        query:
            const CatalogQuery(category: 'veg', sort: CatalogSort.priceHigh));
    await showCatalog(tester, createShop(), state);
    await tester.tap(find.byKey(const Key('catalog-filters')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chỉ hiện món còn hàng'));
    await tester.pumpAndSettle();
    expect(find.text('Xem 1 sản phẩm'), findsOneWidget);
    await tester.tap(find.byTooltip('Đóng'));
    await tester.pumpAndSettle();
    expect(state.query.inStock, isFalse);
    await tester.tap(find.byKey(const Key('catalog-filters')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), '50000');
    await tester.enterText(find.byType(TextField).at(1), '20000');
    await tester.pump();
    expect(find.text('Giá từ phải nhỏ hơn hoặc bằng giá đến.'), findsOneWidget);
    expect(
        tester
            .widget<FilledButton>(
                find.byKey(const Key('apply-catalog-filters')))
            .onPressed,
        isNull);
    await tester.enterText(find.byType(TextField).at(0), '10000');
    await tester.enterText(find.byType(TextField).at(1), '15000');
    await tester.pump();
    await tester.tap(find.byKey(const Key('apply-catalog-filters')));
    await tester.pumpAndSettle();
    expect(find.text('0 sản phẩm phù hợp'), findsOneWidget);
    await tester.tap(find.text('Xóa bộ lọc').first);
    await tester.pumpAndSettle();
    expect(state.query.category, 'veg');
    expect(state.query.sort, CatalogSort.priceHigh);
    expect(find.text('2 sản phẩm'), findsOneWidget);
  });

  testWidgets('Applied chip removal preserves the other filters and sort',
      (tester) async {
    final state = CatalogBrowseState(
        query: const CatalogQuery(category: 'veg', inStock: true, sale: true));
    await showCatalog(tester, createShop(), state);
    final chip = tester
        .widget<InputChip>(find.widgetWithText(InputChip, 'Đang giảm giá'));
    chip.onDeleted!();
    await tester.pumpAndSettle();
    expect(state.query.sale, isFalse);
    expect(state.query.inStock, isTrue);
    expect(find.text('1 sản phẩm phù hợp'), findsOneWidget);
  });

  testWidgets(
      'Removed category is explicit and can recover through all products',
      (tester) async {
    final state =
        CatalogBrowseState(query: const CatalogQuery(category: 'removed'));
    await showCatalog(tester, createShop(), state);
    expect(find.text('Nhóm này không còn được bán.'), findsOneWidget);
    await tester.tap(find.text('Chọn nhóm khác'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tất cả sản phẩm'));
    await tester.pumpAndSettle();
    expect(state.query.category, '');
    expect(find.text('5 sản phẩm'), findsOneWidget);
  });

  testWidgets('Refresh failure retains products and exposes retry',
      (tester) async {
    var fail = false;
    final shop = createShop((r) async =>
        fail ? response({'message': 'Offline'}, 503) : response(fixture));
    await showCatalog(tester, shop, CatalogBrowseState());
    fail = true;
    await shop.refresh();
    await tester.pumpAndSettle();
    expect(
        find.textContaining('Đang hiển thị dữ liệu lần trước'), findsOneWidget);
    expect(find.text('Cà rốt'), findsOneWidget);
    expect(find.text('Thử lại'), findsOneWidget);
  });

  testWidgets('Search is global and returning preserves category query',
      (tester) async {
    final shop = createShop();
    final state = CatalogBrowseState(
        query: const CatalogQuery(category: 'veg', sale: true));
    await showCatalog(tester, shop, state);
    await tester.tap(find.text('Tìm toàn bộ sản phẩm'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'dua');
    await tester.pumpAndSettle();
    expect(find.text('Dưa hấu'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(state.query.category, 'veg');
    expect(state.query.sale, isTrue);
    expect(find.text('dua'), findsOneWidget);
  });

  testWidgets('Actual tab navigation retains filters and scroll position',
      (tester) async {
    tester.view.physicalSize = const Size(390, 766);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final shop = createShop((r) async => response({
          ...fixture,
          'products': [
            ...rows(fixture['products']),
            for (var i = 0; i < 10; i++)
              {
                'id': 'veg-$i',
                'name': 'Rau $i',
                'category_id': 'veg',
                'price_vnd': 40000,
                'stock': 5
              },
          ]
        }));
    await tester.pumpWidget(KonniMart(shop: shop));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('konni-nav-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('catalog-category')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rau củ'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('catalog-filters')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chỉ hiện món còn hàng'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('apply-catalog-filters')));
    await tester.pumpAndSettle();
    final page = tester.widget<CatalogPage>(find.byType(CatalogPage));
    final state = page.state;
    await tester.dragFrom(const Offset(195, 600), const Offset(0, -300));
    await tester.pumpAndSettle();
    final offset = state.offset;
    expect(offset, greaterThan(100));
    await tester.tap(find.byKey(const ValueKey('konni-nav-2')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('konni-nav-1')));
    await tester.pumpAndSettle();
    expect(state.query.category, 'veg');
    expect(state.query.inStock, isTrue);
    expect(state.offset, closeTo(offset, 1));
    expect(find.text('11 sản phẩm phù hợp'), findsOneWidget);
  });

  testWidgets(
      'Returning from product detail keeps filters and a live stock limit',
      (tester) async {
    final shop = createShop();
    final state = CatalogBrowseState(
        query: const CatalogQuery(category: 'veg', inStock: true));
    await showCatalog(tester, shop, state);
    await tester.tap(find.text('Cà rốt'));
    await tester.pumpAndSettle();
    expect(find.byType(ProductPage), findsOneWidget);
    await tester.tap(find.byType(BackButton).first);
    await tester.pumpAndSettle();
    expect(state.query.category, 'veg');
    expect(state.query.inStock, isTrue);
    expect(find.text('1 sản phẩm phù hợp'), findsOneWidget);
    shop.setQuantity('a', 3);
    await tester.pumpAndSettle();
    expect(
        tester
            .widget<IconButton>(find.byWidgetPredicate((w) =>
                w is IconButton && w.tooltip == 'Đã đạt số lượng còn lại'))
            .onPressed,
        isNull);
  });

  testWidgets(
      'Paused store and an unreadable pending request do not allow adding',
      (tester) async {
    final shop = createShop((r) async => response({
          ...fixture,
          'branch': {
            'id': 'konni-main',
            'acceptingNewOrders': false,
            'pauseReason': 'Cửa hàng nghỉ hôm nay.'
          }
        }));
    await showCatalog(tester, shop, CatalogBrowseState());
    expect(find.text('Cửa hàng nghỉ hôm nay.'), findsOneWidget);
    expect(
        tester
            .widget<IconButton>(find
                .byWidgetPredicate(
                    (w) => w is IconButton && w.tooltip == 'Thêm vào giỏ')
                .first)
            .onPressed,
        isNull);
    shop.catalog = Catalog.fromJson(fixture);
    shop.unavailablePending = 'Chưa đọc được yêu cầu đặt đơn.';
    shop.notifyListeners();
    await tester.pumpAndSettle();
    expect(find.text('Đang kiểm tra đơn đã gửi'), findsOneWidget);
    expect(
        tester
            .widget<IconButton>(find
                .byWidgetPredicate(
                    (w) => w is IconButton && w.tooltip == 'Thêm vào giỏ')
                .first)
            .onPressed,
        isNull);
  });

  testWidgets('320px and 200% text remain usable including both sheets',
      (tester) async {
    await showCatalog(
        tester,
        createShop(),
        CatalogBrowseState(
            query: const CatalogQuery(
                inStock: true, sale: true, minPrice: 0, maxPrice: 1000000000)),
        width: 320,
        scale: 2);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const Key('catalog-category')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip('Đóng'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('catalog-filters')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
