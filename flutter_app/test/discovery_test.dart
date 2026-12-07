// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:konni_mart/api.dart';
import 'package:konni_mart/catalog.dart';
import 'package:konni_mart/shop.dart';

http.Response reply(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status,
        headers: {'content-type': 'application/json; charset=utf-8'});
Json item(String id) => {
      'id': id,
      'sku_code': id,
      'name': 'Bỉm $id',
      'category_id': 'baby',
      'unit_label': '64 miếng',
      'variant_label': 'Size M',
      'stock': 3,
      'price_vnd': 24000
    };
void main() {
  testWidgets(
      'search uses remote results, ignores old query and distinguishes failure from empty',
      (tester) async {
    final old = Completer<http.Response>();
    var failing = true;
    final shop = Shop(StoreApi(
        base: 'https://test.invalid',
        client: MockClient((r) async {
          final q = r.url.queryParameters['q'];
          if (q == 'cu') return old.future;
          if (q == 'loi' && failing)
            return reply({
              'error': {'message': 'Mạng lỗi'}
            }, 503);
          return reply({
            'branchId': 'branch',
            'items': q == 'moi' ? [item('new')] : [],
            'hasMore': false
          });
        })));
    shop.catalog = Catalog.fromJson({
      'branch': {'id': 'branch'},
      'products': []
    });
    await tester.pumpWidget(MaterialApp(
        home: Builder(
            builder: (c) => Scaffold(
                body: TextButton(
                    onPressed: () => showSearch<void>(
                        context: c,
                        delegate: ProductSearch(shop),
                        maintainState: true),
                    child: const Text('Tìm'))))));
    await tester.tap(find.text('Tìm'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'cu');
    await tester.pump(const Duration(milliseconds: 250));
    await tester.enterText(find.byType(TextField), 'moi');
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pumpAndSettle();
    expect(find.text('Bỉm new'), findsOneWidget);
    old.complete(reply({
      'items': [item('old')]
    }));
    await tester.pumpAndSettle();
    expect(find.text('Bỉm old'), findsNothing);
    await tester.tap(find.text('Xem tất cả kết quả'));
    await tester.pumpAndSettle();
    expect(find.text('Bỉm new'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'loi');
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pumpAndSettle();
    expect(find.text('Thử lại'), findsOneWidget);
    expect(find.text('Không tìm thấy sản phẩm phù hợp.'), findsNothing);
    failing = false;
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(find.text('Không tìm thấy sản phẩm phù hợp.'), findsOneWidget);
    await tester.tap(find.byTooltip('Xóa tìm kiếm'));
    await tester.pumpAndSettle();
    expect(find.text('Nhập tên, thương hiệu, quy cách hoặc mã sản phẩm.'),
        findsOneWidget);
  });
  testWidgets(
      'home keeps displayed CMS until explicit update while prices stay fresh',
      (tester) async {
    var title = 'Nội dung đang xem';
    var price = 24000;
    final shop = Shop(StoreApi(
        base: 'https://test.invalid',
        client: MockClient((r) async => reply({
              'branch': {'id': 'branch'},
              'products': [
                {...item('m'), 'price_vnd': price}
              ],
              'cms': {
                'content_json': {
                  'heroTitle': title,
                  'blocks': [
                    {'id': 'hero', 'visible': true, 'order': 0}
                  ]
                }
              }
            }))));
    await shop.refresh();
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: ListenableBuilder(
                listenable: shop,
                builder: (c, _) => HomePage(
                    shop: shop,
                    onBrowse: (
                        {String categoryId = '', bool offers = false}) {})))));
    await tester.pumpAndSettle();
    expect(find.text('Nội dung đang xem'), findsOneWidget);
    title = 'Nội dung vừa xuất bản';
    price = 26000;
    await shop.refresh();
    await tester.pumpAndSettle();
    expect(find.text('Nội dung đang xem'), findsOneWidget);
    expect(find.text('Nội dung vừa xuất bản'), findsNothing);
    expect(shop.product('m')!.price, 26000);
    await tester.tap(find.text('Cập nhật nội dung'));
    await tester.pumpAndSettle();
    expect(find.text('Nội dung vừa xuất bản'), findsOneWidget);
  });

  for (final width in [320.0, 390.0, 430.0])
    testWidgets(
        'compare same group without changing SKU at $width and 200% text',
        (tester) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final shop = Shop(StoreApi(
          base: 'https://test.invalid',
          client: MockClient((r) async => reply({
                'branch': {'id': 'branch'},
                'products': [
                  {
                    ...item('m'),
                    'product_group_id': 'group',
                    'variant_attributes': {'size': 'M'}
                  },
                  {
                    ...item('l'),
                    'product_group_id': 'group',
                    'variant_label': 'Size L',
                    'variant_attributes': {'size': 'L'}
                  },
                  {...item('other'), 'product_group_id': 'other-group'}
                ]
              }))));
      await shop.refresh();
      await tester.pumpWidget(MaterialApp(
          builder: (c, child) => MediaQuery(
              data: MediaQuery.of(c)
                  .copyWith(textScaler: const TextScaler.linear(2)),
              child: child!),
          home: ProductPage(shop: shop, product: shop.product('m')!)));
      await tester.pumpAndSettle();
      final button = find.text('So sánh quy cách');
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('compare-m')), findsOneWidget);
      expect(find.byKey(const Key('compare-other')), findsNothing);
      await tester.scrollUntilVisible(find.byKey(const Key('compare-l')), 400,
          scrollable: find.descendant(
              of: find.byKey(const Key('variant-comparison')),
              matching: find.byType(Scrollable)));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('compare-l')), findsOneWidget);
      expect(shop.cart, isEmpty);
      expect(tester.takeException(), isNull);
    });

  testWidgets(
      'pagination retries keep earlier results and deduplicate exact SKU',
      (tester) async {
    var fail = true;
    final shop = Shop(StoreApi(
        base: 'https://test.invalid',
        client: MockClient((r) async {
          if (r.url.queryParameters['offset'] == '2') {
            if (fail)
              return reply({
                'error': {'message': 'Tải tiếp bị lỗi'}
              }, 503);
            return reply({
              'items': [item('m'), item('l')],
              'branchId': 'branch',
              'hasMore': false
            });
          }
          return reply({
            'items': [item('m'), item('s')],
            'branchId': 'branch',
            'hasMore': true,
            'nextOffset': 2
          });
        })));
    shop.catalog = Catalog.fromJson({
      'branch': {'id': 'branch'}
    });
    await tester.pumpWidget(MaterialApp(
        home: Builder(
            builder: (c) => Scaffold(
                body: TextButton(
                    onPressed: () => showSearch<void>(
                        context: c,
                        delegate: ProductSearch(shop),
                        maintainState: true),
                    child: const Text('Tìm'))))));
    await tester.tap(find.text('Tìm'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'bim');
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pumpAndSettle();
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xem thêm sản phẩm'));
    await tester.pumpAndSettle();
    expect(find.text('Bỉm m'), findsOneWidget);
    expect(find.text('Thử lại'), findsOneWidget);
    fail = false;
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(find.text('Bỉm m'), findsOneWidget);
    expect(find.text('Bỉm l'), findsOneWidget);
    expect(find.text('Xem thêm sản phẩm'), findsNothing);
  });
  testWidgets('changing branch invalidates a pending search response',
      (tester) async {
    final pending = Completer<http.Response>();
    var branch = 'a';
    final shop = Shop(StoreApi(
        base: 'https://test.invalid',
        client: MockClient((r) async {
          if (r.url.path.endsWith('/catalog'))
            return reply({
              'branch': {'id': branch},
              'products': []
            });
          if (r.url.queryParameters['branch_id'] == 'a') return pending.future;
          return reply({
            'branchId': 'b',
            'items': [item('branch-b')]
          });
        })));
    await shop.refresh();
    await tester.pumpWidget(MaterialApp(
        home: Builder(
            builder: (c) => Scaffold(
                body: TextButton(
                    onPressed: () => showSearch<void>(
                        context: c,
                        delegate: ProductSearch(shop),
                        maintainState: true),
                    child: const Text('Tìm'))))));
    await tester.tap(find.text('Tìm'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'bim');
    await tester.pump(const Duration(milliseconds: 250));
    branch = 'b';
    await shop.refresh();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pumpAndSettle();
    expect(find.text('Bỉm branch-b'), findsOneWidget);
    pending.complete(reply({
      'branchId': 'a',
      'items': [item('branch-a')]
    }));
    await tester.pumpAndSettle();
    expect(find.text('Bỉm branch-a'), findsNothing);
  });
  testWidgets(
      'opening exact SKU and Back preserve full query and result scroll',
      (tester) async {
    final items = List.generate(20, (i) => item('n$i'));
    final shop = Shop(StoreApi(
        base: 'https://test.invalid',
        client: MockClient((r) async {
          if (r.url.path.endsWith('/catalog'))
            return reply({
              'branch': {'id': 'branch'},
              'products': items
            });
          if (r.url.path.endsWith('/reviews')) return reply({'reviews': []});
          return reply(
              {'branchId': 'branch', 'items': items, 'hasMore': false});
        })));
    await shop.refresh();
    await tester.pumpWidget(MaterialApp(
        home: Builder(
            builder: (c) => Scaffold(
                body: TextButton(
                    onPressed: () => showSearch<void>(
                        context: c,
                        delegate: ProductSearch(shop),
                        maintainState: true),
                    child: const Text('Tìm'))))));
    await tester.tap(find.text('Tìm'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'bim');
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pumpAndSettle();
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byKey(const Key('search-sku-n8')), 300,
        scrollable: find.descendant(
            of: find.byType(ListView), matching: find.byType(Scrollable)));
    await tester.pumpAndSettle();
    final controller =
        tester.widget<ListView>(find.byType(ListView)).controller!;
    final before = controller.offset;
    await tester.tap(find.byKey(const Key('search-sku-n8')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('detail-sku-n8')), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('bim'), findsOneWidget);
    expect(controller.offset, closeTo(before, 1));
    expect(find.byKey(const Key('search-sku-n8')), findsOneWidget);
  });
  testWidgets(
      'a catalog refresh under a pressed card cannot open a different SKU',
      (tester) async {
    var changed = false;
    final shop = Shop(StoreApi(
        base: 'https://test.invalid',
        client: MockClient((r) async => reply({
              'branch': {'id': 'branch'},
              'products': [if (!changed) item('first'), item('second')]
            }))));
    await shop.refresh();
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: ListenableBuilder(
                listenable: shop,
                builder: (c, _) =>
                    ProductGrid(shop: shop, products: shop.products)))));
    await tester.pumpAndSettle();
    final gesture =
        await tester.startGesture(tester.getCenter(find.text('Bỉm first')));
    await tester.pump(const Duration(milliseconds: 100));
    changed = true;
    await shop.refresh();
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
    expect(find.byType(ProductPage), findsNothing);
  });
}
