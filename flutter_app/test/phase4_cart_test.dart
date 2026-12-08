// ignore_for_file: deprecated_member_use
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:konni_mart/api.dart';
import 'package:konni_mart/shop.dart';
import 'package:konni_mart/cart.dart';

Json catalog(
        {int price = 24000,
        int stock = 5,
        String label = 'M · 64 miếng',
        String version = '1',
        String branch = 'branch'}) =>
    {
      'catalogSchemaVersion': 2,
      'branch': {'id': branch, 'acceptingNewOrders': true},
      'products': [
        {
          'id': 'm',
          'sku_code': 'TEST-M',
          'name': 'Bỉm kiểm thử',
          'category_id': 'baby',
          'unit_label': 'Gói',
          'variant_label': label,
          'price_vnd': price,
          'stock': stock,
          'price_version': version
        }
      ]
    };
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });
  testWidgets(
      'cart keeps prior facts, requires explicit stock reduction and persisted review',
      (tester) async {
    var data = catalog();
    Shop make() => Shop(StoreApi(
        base: 'https://cart.test.invalid',
        client: MockClient((r) async => http.Response(jsonEncode(data), 200,
            headers: {'content-type': 'application/json; charset=utf-8'}))));
    final shop = make();
    await shop.initialize();
    await shop.setQuantity('m', 2);
    data = catalog(price: 26000, stock: 1, label: 'M · 60 miếng', version: '2');
    await shop.refresh();
    await tester.pumpWidget(MaterialApp(home: CartRoute(shop: shop)));
    await tester.pumpAndSettle();
    expect(shop.cart['m'], 2);
    expect(find.textContaining('24.000'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Tiến hành thanh toán'), 200,
        scrollable: find.byType(Scrollable).first);
    expect(
        tester
            .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Tiến hành thanh toán'))
            .onPressed,
        isNull);
    await tester.scrollUntilVisible(find.text('Dùng số lượng còn lại'), -200,
        scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text('Dùng số lượng còn lại'));
    await tester.pumpAndSettle();
    expect(shop.cart['m'], 1);
    await tester.tap(find.text('Xác nhận thông tin mới'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Tiến hành thanh toán'), 200,
        scrollable: find.byType(Scrollable).first);
    await tester.scrollUntilVisible(find.text('Tiến hành thanh toán'), 200,
        scrollable: find.byType(Scrollable).first);
    expect(
        tester
            .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Tiến hành thanh toán'))
            .onPressed,
        isNotNull);
    final restored = make();
    await restored.initialize();
    await tester.pumpWidget(MaterialApp(home: CartRoute(shop: restored)));
    await tester.pumpAndSettle();
    expect(find.text('Xác nhận thông tin mới'), findsNothing);
  });
  testWidgets(
      'legacy cart never invents old price; unselected unavailable lines do not block valid SKU',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'konni.cart': jsonEncode({'m': 1, 'archived': 1})
    });
    final shop = Shop(StoreApi(
        base: 'https://cart.test.invalid',
        client: MockClient((r) async => http.Response(
            jsonEncode(catalog()), 200,
            headers: {'content-type': 'application/json; charset=utf-8'}))));
    await shop.initialize();
    await shop.selectCartItems(['archived'], false);
    await tester.pumpWidget(MaterialApp(home: CartRoute(shop: shop)));
    await tester.pumpAndSettle();
    expect(find.textContaining('Giỏ cũ chưa lưu'), findsOneWidget);
    expect(find.textContaining('Giá khi thêm:'), findsNothing);
    await tester.tap(find.text('Xác nhận thông tin mới'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Tiến hành thanh toán'), 200,
        scrollable: find.byType(Scrollable).first);
    expect(
        tester
            .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Tiến hành thanh toán'))
            .onPressed,
        isNotNull);
    expect(shop.cart, {'m': 1, 'archived': 1});
  });
}
