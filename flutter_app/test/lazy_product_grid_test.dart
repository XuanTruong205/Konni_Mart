// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:konni_mart/api.dart';
import 'package:konni_mart/catalog.dart';
import 'package:konni_mart/shop.dart';

void main() {
  testWidgets('catalog rows mount near viewport and remain equally aligned',
      (tester) async {
    tester.view.physicalSize = const Size(390, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final shop = Shop(StoreApi(base: 'https://test.invalid'));
    final products = [
      for (var i = 0; i < 48; i++)
        Product.fromJson({
          'id': 'p$i',
          'name': 'Hàng Nhật kiểm thử $i',
          'stock': 10,
          'price_vnd': 100000,
          'unit_label': 'Hộp',
          'image_url': 'invalid',
        })
    ];
    final grid = ProductGrid(products: products, shop: shop);
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: CustomScrollView(slivers: [
      grid.asSliver(),
    ]))));
    await tester.pump();
    expect(find.byType(ProductTile).evaluate().length, lessThan(16));
    expect(find.byKey(const ValueKey('p47')), findsNothing);
    final tiles = find.byType(ProductTile);
    final first = tester.getRect(tiles.at(0)),
        second = tester.getRect(tiles.at(1));
    expect(first.height, closeTo(second.height, .1));
    expect(first.top, closeTo(second.top, .1));
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -500));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    shop.dispose();
  });
}
