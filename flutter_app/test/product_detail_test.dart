// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:konni_mart/api.dart';
import 'package:konni_mart/cart.dart';
import 'package:konni_mart/catalog.dart';
import 'package:konni_mart/checkout.dart';
import 'package:konni_mart/shop.dart';
import 'package:konni_mart/vietnam_address.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

Json data(
        {int price = 30000,
        int stock = 5,
        bool accepting = true,
        String branch = 'konni-main',
        String unit = '500g'}) =>
    {
      'branch': {'id': branch, 'acceptingNewOrders': accepting},
      'categories': [
        {'id': 'veg', 'name': 'Rau củ'}
      ],
      'products': [
        {
          'id': 'a',
          'name': 'Cà rốt hữu cơ',
          'category_id': 'veg',
          'unit_label': unit,
          'brand': 'Konni',
          'origin': 'Đà Lạt',
          'storage_mode': 'chilled',
          'price_vnd': price,
          'compare_at_price_vnd': 40000,
          'stock': stock,
          'description': 'Cà rốt được đóng gói theo quy cách trên bao bì.'
        },
        {
          'id': 'b',
          'name': 'Bí đỏ',
          'category_id': 'veg',
          'price_vnd': 12000,
          'stock': 2
        },
        {
          'id': 'c',
          'name': 'Táo',
          'category_id': 'fruit',
          'price_vnd': 20000,
          'stock': 3
        },
      ],
    };
http.Response reply(Object value, [int status = 200]) =>
    http.Response(jsonEncode(value), status,
        headers: {'content-type': 'application/json; charset=utf-8'});

Shop makeShop(
        {Json Function()? catalog,
        Future<http.Response> Function(http.Request)? handle}) =>
    Shop(StoreApi(
        base: 'https://detail.example.invalid',
        client: MockClient((r) async {
          if (handle != null) return handle(r);
          expect(r.method, 'GET');
          if (r.url.path.endsWith('/catalog'))
            return reply(catalog?.call() ?? data());
          if (r.url.path.endsWith('/reviews')) return reply({'reviews': []});
          throw StateError('Unexpected endpoint ${r.url.path}');
        })));

Future<void> renderDetail(WidgetTester tester, Shop shop,
    {double width = 390, double scale = 1}) async {
  tester.view.physicalSize = Size(width, 850);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  if (shop.catalog == null) await shop.initialize();
  final product = shop.product('a')!;
  await tester.pumpWidget(MaterialApp(
      theme: ThemeData(platform: TargetPlatform.android, useMaterial3: true),
      builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!),
      home: ProductPage(shop: shop, product: product)));
  await tester.pumpAndSettle();
}

Finder chosen(int quantity) => find.byWidgetPredicate(
    (w) => w is Semantics && w.properties.label == 'Số lượng chọn $quantity');
Finder get add => find.byKey(const Key('detail-add'));
Finder get buy => find.byKey(const Key('detail-buy'));
Future<void> increase(WidgetTester tester, [int times = 1]) async {
  final plus = find.byTooltip('Tăng số lượng chọn');
  await tester.ensureVisible(plus);
  await tester.pumpAndSettle();
  for (var i = 0; i < times; i++) {
    await tester.tap(plus);
    await tester.pumpAndSettle();
  }
}

class ControlledStore extends InMemorySharedPreferencesStore {
  ControlledStore() : super.empty();
  bool fail = false;
  Completer<void>? gate;
  final writes = <String>[];
  @override
  Future<bool> setValue(String type, String key, Object value) async {
    if (key == 'flutter.konni.cart') {
      writes.add(value.toString());
      final wait = gate;
      gate = null;
      if (wait != null) await wait.future;
      if (fail) return false;
    }
    return super.setValue(type, key, value);
  }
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

  test(
      'Add is cumulative, persisted and protected by current branch, price, unit, stock and pending state',
      () async {
    var current = data();
    final shop = makeShop(catalog: () => current);
    await shop.initialize();
    final result = await shop.addToCart('a', 2,
        expectedBranch: 'konni-main',
        expectedPrice: 30000,
        expectedUnit: '500g');
    expect(result.persisted, isTrue);
    expect(shop.cart['a'], 2);
    await shop.addToCart('a', 1,
        expectedBranch: 'konni-main',
        expectedPrice: 30000,
        expectedUnit: '500g');
    expect(shop.cart['a'], 3);
    Future<CartAddition> send(
            {String branch = 'konni-main',
            int price = 30000,
            String unit = '500g',
            int count = 1}) =>
        shop.addToCart('a', count,
            expectedBranch: branch, expectedPrice: price, expectedUnit: unit);
    await expectLater(
        send(count: 3),
        throwsA(isA<ApiError>()
            .having((e) => e.code, 'code', 'INSUFFICIENT_STOCK')));
    await expectLater(
        send(branch: 'wrong'),
        throwsA(
            isA<ApiError>().having((e) => e.code, 'code', 'BRANCH_CHANGED')));
    await expectLater(
        send(price: 1),
        throwsA(
            isA<ApiError>().having((e) => e.code, 'code', 'PRODUCT_CHANGED')));
    await expectLater(
        send(unit: '1kg'),
        throwsA(
            isA<ApiError>().having((e) => e.code, 'code', 'PRODUCT_CHANGED')));
    current = data(accepting: false);
    await shop.refresh();
    await expectLater(
        send(),
        throwsA(
            isA<ApiError>().having((e) => e.code, 'code', 'BRANCH_PAUSED')));
    shop.unavailablePending = 'Đơn cần kiểm tra';
    await expectLater(
        send(),
        throwsA(
            isA<ApiError>().having((e) => e.code, 'code', 'CHECKOUT_LOCKED')));
    expect(shop.cart['a'], 3);
  });

  test(
      'Save failure keeps one addition and retry only persists, without adding again',
      () async {
    final store = ControlledStore();
    SharedPreferencesStorePlatform.instance = store;
    final shop = makeShop();
    await shop.initialize();
    store.fail = true;
    final result = await shop.addToCart('a', 2,
        expectedBranch: 'konni-main',
        expectedPrice: 30000,
        expectedUnit: '500g');
    expect(result.persisted, isFalse);
    expect(shop.cart['a'], 2);
    store.fail = false;
    expect(await shop.persistCart(), isTrue);
    expect(shop.cart['a'], 2);
    expect(jsonDecode((await store.getAll())['flutter.konni.cart']! as String),
        {'a': 2});
  });

  test('Cart writes serialize and duplicate in-flight additions are rejected',
      () async {
    final store = ControlledStore();
    SharedPreferencesStorePlatform.instance = store;
    final shop = makeShop();
    await shop.initialize();
    final gate = Completer<void>();
    store.gate = gate;
    final first = shop.addToCart('a', 1,
        expectedBranch: 'konni-main',
        expectedPrice: 30000,
        expectedUnit: '500g');
    await expectLater(
        shop.addToCart('a', 1,
            expectedBranch: 'konni-main',
            expectedPrice: 30000,
            expectedUnit: '500g'),
        throwsA(isA<ApiError>().having((e) => e.code, 'code', 'CART_BUSY')));
    final second = shop.setQuantity('a', 2);
    gate.complete();
    await first;
    await second;
    expect(shop.cart['a'], 2);
    expect(store.writes.map((s) => object(jsonDecode(s))['a']), [1, 2]);
    expect(
        object(jsonDecode(
            (await store.getAll())['flutter.konni.cart']! as String))['a'],
        2);
  });

  test(
      'Concurrent refresh shares the same request instead of racing catalog snapshots',
      () async {
    final response = Completer<http.Response>();
    var calls = 0;
    final shop = makeShop(handle: (r) async {
      calls++;
      return response.future;
    });
    final first = shop.refresh(), second = shop.refresh();
    expect(identical(first, second), isTrue);
    await Future<void>.delayed(Duration.zero);
    expect(calls, 1);
    response.complete(reply(data()));
    await Future.wait([first, second]);
    expect(shop.product('a')!.price, 30000);
    expect(shop.loading, isFalse);
  });

  testWidgets(
      'A shop constructed before runAsync can persist its first cart write',
      (tester) async {
    final shop = makeShop();
    await tester.runAsync(() async {
      await shop.initialize();
      await shop.setQuantity('a', 1);
    });
    expect(shop.cart['a'], 1);
  });

  testWidgets(
      'Inline quantity is a draft; add uses it and opens a real cart with a working Back',
      (tester) async {
    final shop = makeShop();
    await renderDetail(tester, shop);
    await increase(tester);
    expect(shop.cart, isEmpty);
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(shop.cart['a'], 2);
    expect(find.text('Đã thêm 2 sản phẩm vào giỏ.'), findsOneWidget);
    await tester.tap(find.text('Xem giỏ'));
    await tester.pumpAndSettle();
    expect(find.byType(CartRoute), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Tiến hành thanh toán'),200,scrollable:find.byType(Scrollable).first);
    expect(find.text('Tiến hành thanh toán'), findsOneWidget);
    await tester.tap(find.byType(BackButton).first);
    await tester.pumpAndSettle();
    expect(find.byType(ProductPage), findsOneWidget);
    expect(chosen(2), findsOneWidget);
  });

  testWidgets(
      'Buy now uses selected amount without a second quantity sheet or changing the cart',
      (tester) async {
    final shop = makeShop();
    await shop.initialize();
    await shop.setQuantity('a', 1);
    await shop.setQuantity('b', 1);
    await renderDetail(tester, shop);
    await increase(tester);
    await tester.tap(buy);
    await tester.pumpAndSettle();
    final checkout = tester.widget<CheckoutPage>(find.byType(CheckoutPage));
    expect(checkout.buyNow, ('a', 2));
    expect(find.text('Chọn số lượng'), findsNothing);
    expect(shop.cart, {'a': 1, 'b': 1});
  });

  testWidgets('Paused store blocks both actions and never shows false success',
      (tester) async {
    final shop = makeShop(catalog: () => data(accepting: false));
    await renderDetail(tester, shop);
    expect(tester.widget<OutlinedButton>(add).onPressed, isNull);
    expect(tester.widget<FilledButton>(buy).onPressed, isNull);
    expect(find.text('Cửa hàng đang tạm ngưng nhận đơn.'), findsOneWidget);
    expect(find.textContaining('Đã thêm'), findsNothing);
    expect(shop.cart, isEmpty);
  });

  testWidgets(
      'Price or unit changes require acknowledgement and preserve selected quantity',
      (tester) async {
    var server = data();
    final shop = makeShop(catalog: () => server);
    await renderDetail(tester, shop);
    await increase(tester);
    server = data(price: 35000, unit: '600g');
    await shop.refresh();
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(buy).onPressed, isNull);
    expect(find.text('Đã xem thông tin mới'), findsOneWidget);
    await tester.tap(find.text('Đã xem thông tin mới'));
    await tester.pumpAndSettle();
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(shop.cart['a'], 2);
    expect(chosen(2), findsOneWidget);
  });

  testWidgets(
      'Stock decreases require a deliberate adjustment, and a pending request locks buying',
      (tester) async {
    var server = data();
    final shop = makeShop(catalog: () => server);
    await renderDetail(tester, shop);
    await increase(tester, 2);
    server = data(stock: 2);
    await shop.refresh();
    await tester.pumpAndSettle();
    expect(chosen(3), findsOneWidget);
    expect(tester.widget<FilledButton>(buy).onPressed, isNull);
    await tester.tap(find.text('Chọn 2 sản phẩm'));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(buy).onPressed, isNotNull);
    shop.unavailablePending = 'Cần kiểm tra đơn trước.';
    shop.notifyListeners();
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(buy).onPressed, isNull);
    expect(tester.widget<OutlinedButton>(add).onPressed, isNull);
    await tester.tap(find.text('Xem đơn đang kiểm tra'));
    await tester.pumpAndSettle();
    expect(find.text('Đang kiểm tra đơn đã gửi'), findsOneWidget);
  });

  testWidgets(
      'No room to add to the existing cart still permits a separate Buy now',
      (tester) async {
    final shop = makeShop();
    await shop.initialize();
    await shop.setQuantity('a', 5);
    await renderDetail(tester, shop);
    expect(tester.widget<OutlinedButton>(add).onPressed, isNull);
    expect(tester.widget<FilledButton>(buy).onPressed, isNotNull);
  });

  testWidgets('Double tap while revalidating adds once', (tester) async {
    Completer<http.Response>? gate;
    final shop = makeShop(handle: (r) async {
      if (r.url.path.endsWith('/reviews')) return reply({'reviews': []});
      if (gate != null) return gate.future;
      return reply(data());
    });
    await renderDetail(tester, shop);
    gate = Completer<http.Response>();
    await tester.tap(add);
    await tester.tap(add);
    await tester.pump();
    expect(shop.cart, isEmpty);
    gate.complete(reply(data()));
    await tester.pumpAndSettle();
    expect(shop.cart['a'], 1);
  });

  testWidgets('UI retry after failed persistence does not add a second time',
      (tester) async {
    final store = ControlledStore();
    SharedPreferencesStorePlatform.instance = store;
    final shop = makeShop();
    await renderDetail(tester, shop);
    store.fail = true;
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(find.text('Thử lưu lại'), findsOneWidget);
    expect(shop.cart['a'], 1);
    store.fail = false;
    await tester.tap(find.text('Thử lưu lại'));
    await tester.pumpAndSettle();
    expect(shop.cart['a'], 1);
    expect(find.text('Đã lưu giỏ hàng trên thiết bị.'), findsOneWidget);
  });

  testWidgets('Review failure is separate from empty state and can be retried',
      (tester) async {
    var fail = true;
    final shop = makeShop(
        handle: (r) async => r.url.path.endsWith('/reviews')
            ? fail
                ? reply({'message': 'Offline'}, 503)
                : reply({'reviews': []})
            : reply(data()));
    await renderDetail(tester, shop);
    await tester.scrollUntilVisible(find.text('Tải lại đánh giá'), 250,
        scrollable: find.byType(Scrollable).first);
    expect(find.text('Sản phẩm chưa có đánh giá.'), findsNothing);
    expect(tester.widget<FilledButton>(buy).onPressed, isNotNull);
    fail = false;
    await tester.dragFrom(const Offset(190, 450), const Offset(0, -220));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Tải lại đánh giá'));
    await tester.tap(find.text('Tải lại đánh giá'));
    await tester.pumpAndSettle();
    expect(find.text('Sản phẩm chưa có đánh giá.'), findsOneWidget);
  });

  testWidgets(
      'Zoom closes back to the selection, and product attributes use real fields',
      (tester) async {
    final shop = makeShop();
    await renderDetail(tester, shop);
    await tester.tap(find.byKey(const Key('detail-image')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('detail-zoom')), findsOneWidget);
    await tester.tap(find.byType(CloseButton));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Bảo quản mát'), 200,
        scrollable: find.byType(Scrollable).first);
    expect(find.text('Konni'), findsOneWidget);
    expect(find.text('Nguồn gốc'), findsOneWidget);
  });

  testWidgets(
      'Removed product blocks actions; new branch requires explicit acknowledgement',
      (tester) async {
    var server = data();
    final shop = makeShop(catalog: () => server);
    await renderDetail(tester, shop);
    server = data(branch: 'new-branch');
    await shop.refresh();
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(buy).onPressed, isNull);
    await tester.tap(find.text('Đã xem thông tin mới'));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(buy).onPressed, isNotNull);
    server = {...data(branch: 'new-branch'), 'products': []};
    await shop.refresh();
    await tester.pumpAndSettle();
    expect(find.text('Ngừng bán'), findsOneWidget);
    expect(tester.widget<FilledButton>(buy).onPressed, isNull);
  });

  testWidgets(
      'Refresh failure retains product and a retry; reviews do not masquerade as catalog errors',
      (tester) async {
    var fail = false;
    final shop = makeShop(
        handle: (r) async => r.url.path.endsWith('/reviews')
            ? reply({'reviews': []})
            : fail
                ? reply({'message': 'Offline'}, 503)
                : reply(data()));
    await renderDetail(tester, shop);
    fail = true;
    await shop.refresh();
    await tester.pumpAndSettle();
    expect(find.text('Cà rốt hữu cơ'), findsOneWidget);
    expect(find.text('Tải lại sản phẩm'), findsOneWidget);
    expect(tester.widget<FilledButton>(buy).onPressed, isNull);
    fail = false;
    await tester.tap(find.text('Tải lại sản phẩm'));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(buy).onPressed, isNotNull);
  });

  testWidgets(
      '320px and 200% text keep actions equal height and quantity accessible',
      (tester) async {
    final shop = makeShop();
    await renderDetail(tester, shop, width: 320, scale: 2);
    expect(tester.takeException(), isNull);
    expect(tester.getSize(add).height, closeTo(tester.getSize(buy).height, .5));
    await increase(tester);
    expect(chosen(2), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
