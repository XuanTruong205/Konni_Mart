// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:konni_mart/api.dart';
import 'package:konni_mart/catalog.dart';
import 'package:konni_mart/shop.dart';

final catalogData = <String, dynamic>{
  'branch': {'id': 'konni-main', 'acceptingNewOrders': true},
  'products': [
    {
      'id': 'short',
      'name': 'Cam',
      'unit_label': '1kg',
      'price_vnd': 30000,
      'stock': 5
    },
    {
      'id': 'long',
      'name': 'Sữa tươi nguyên kem không đường',
      'unit_label': 'Hộp 1 lít',
      'price_vnd': 45000,
      'compare_at_price_vnd': 55000,
      'stock': 5
    },
    {
      'id': 'empty',
      'name': 'Bánh mì',
      'unit_label': '',
      'price_vnd': 25000,
      'stock': 0
    },
    {
      'id': 'four',
      'name': 'Rau cải',
      'unit_label': '500g',
      'price_vnd': 20000,
      'stock': 3
    },
  ],
};

Future<Shop> renderGrid(WidgetTester tester,
    {double width = 390,
    double scale = 1,
    TargetPlatform platform = TargetPlatform.android}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final shop = Shop(StoreApi(
      base: 'https://alignment.example.invalid',
      client: MockClient(
          (_) async => throw StateError('No API expected in layout test'))));
  shop.catalog = Catalog.fromJson(catalogData);
  await tester.pumpWidget(MaterialApp(
      theme: ThemeData(platform: platform),
      builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!),
      home: Scaffold(
          body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: ListenableBuilder(
                  listenable: shop,
                  builder: (context, _) =>
                      ProductGrid(products: shop.products, shop: shop))))));
  await tester.pumpAndSettle();
  return shop;
}

Finder tile(String id) =>
    find.byWidgetPredicate((w) => w is ProductTile && w.product.id == id);
Finder within(String id, Finder matching) =>
    find.descendant(of: tile(id), matching: matching);

void main() {
  testWidgets(
      'Same row has equal card height, price and cart baseline despite long names and discounts',
      (tester) async {
    await renderGrid(tester);
    final left = tester.getRect(tile('short')),
        right = tester.getRect(tile('long'));
    expect(left.height, closeTo(right.height, .5),
        reason: 'Card heights must match');
    final priceA = tester.getTopLeft(within('short', find.text('30.000 ₫'))).dy;
    final priceB = tester.getTopLeft(within('long', find.text('45.000 ₫'))).dy;
    expect(priceA, closeTo(priceB, .5), reason: 'Current prices must align');
    final buttonA = tester.getRect(within('short', find.byType(FilledButton)));
    final buttonB = tester.getRect(within('long', find.byType(FilledButton)));
    expect(buttonA.top, closeTo(buttonB.top, .5));
    expect(buttonA.bottom, closeTo(buttonB.bottom, .5));
  });

  testWidgets(
      'Missing unit, old price and sold-out state keep every initial row uniform',
      (tester) async {
    await renderGrid(tester);
    final cards = [
      for (final id in ['short', 'long', 'empty', 'four'])
        tester.getRect(tile(id))
    ];
    for (final card in cards) {
      expect(card.height, closeTo(cards.first.height, .5));
    }
    expect(cards[2].top, closeTo(cards[3].top, .5));
    expect(cards[2].top - cards[0].bottom, closeTo(10, .5));
    expect(find.text('Hết hàng'), findsOneWidget);
    expect(find.text('55.000 ₫'), findsOneWidget);
  });

  testWidgets(
      'Add and quantity controls stay aligned even when stock-limit hint appears',
      (tester) async {
    final shop = await renderGrid(tester);
    for (final quantity in [1, 5]) {
      shop.cart['short'] = quantity;
      shop.notifyListeners();
      await tester.pumpAndSettle();
      final quantityControl = within('short', find.byType(QuantityControl));
      final controls = tester.getRect(find
          .descendant(of: quantityControl, matching: find.byType(DecoratedBox))
          .last);
      final add = tester.getRect(within('long', find.byType(FilledButton)));
      expect(controls.top, closeTo(add.top, .5));
      expect(controls.bottom, closeTo(add.bottom, .5));
      expect(tester.getSize(tile('short')).height,
          closeTo(tester.getSize(tile('long')).height, .5));
      expect(tester.takeException(), isNull);
    }
    expect(find.text('Đã đạt số lượng còn lại'), findsOneWidget);
  });

  for (final width in [320.0, 720.0, 1000.0]) {
    testWidgets('Row widths and price positions match at ${width.toInt()}px',
        (tester) async {
      await renderGrid(tester, width: width);
      final left = tester.getRect(tile('short')),
          right = tester.getRect(tile('long'));
      expect(left.height, closeTo(right.height, .5));
      expect(left.width, closeTo(right.width, .5));
      expect(
          tester.getTopLeft(within('short', find.text('30.000 ₫'))).dy,
          closeTo(
              tester.getTopLeft(within('long', find.text('45.000 ₫'))).dy, .5));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
      '200% text at 320px uses one full-width column and no clipped control',
      (tester) async {
    await renderGrid(tester, width: 320, scale: 2);
    final first = tester.getRect(tile('short')),
        second = tester.getRect(tile('long'));
    expect(first.width, closeTo(288, .5));
    expect(second.top - first.bottom, closeTo(10, .5));
    expect(tester.takeException(), isNull);
  });
  testWidgets('Desktop density keeps cart actions at the same 44px height',
      (tester) async {
    final shop = await renderGrid(tester, platform: TargetPlatform.windows);
    final add = within('long', find.byType(FilledButton));
    expect(tester.getSize(add).height, closeTo(44, .5));
    final before = tester.getRect(add);
    shop.cart['short'] = 5;
    shop.notifyListeners();
    await tester.pumpAndSettle();
    final control = find
        .descendant(
            of: within('short', find.byType(QuantityControl)),
            matching: find.byType(DecoratedBox))
        .last;
    expect(tester.getRect(control).top, closeTo(tester.getRect(add).top, .5));
    expect(tester.getRect(add).bottom, closeTo(before.bottom, .5),
        reason: 'Stock hint must not move the purchase action');
  });
}
