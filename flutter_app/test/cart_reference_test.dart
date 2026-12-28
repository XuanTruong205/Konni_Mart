// ignore_for_file: deprecated_member_use
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:konni_mart/api.dart';
import 'package:konni_mart/cart.dart';
import 'package:konni_mart/shop.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

void main() {
  setUpAll(() async {
    for (final pair in [
      ('Roboto', 'C:/Windows/Fonts/segoeui.ttf'),
      (
        'MaterialIcons',
        'D:/MyProjects/Konni_Flutter_Tools/flutter/bin/cache/artifacts/material_fonts/materialicons-regular.otf'
      )
    ]) {
      final file = File(pair.$2);
      if (!file.existsSync()) continue;
      await (FontLoader(pair.$1)
            ..addFont(file.readAsBytes().then(ByteData.sublistView)))
          .load();
    }
  });
  for (final width in [360.0, 375.0, 390.0, 412.0, 430.0]) {
    testWidgets('cart reference interactions and responsive $width',
        (tester) async {
      tester.view.physicalSize = Size(width, 850);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});
      final shop = Shop(StoreApi(
          base: 'https://test.invalid',
          client: MockClient((r) async => http.Response(
              jsonEncode({
                'branch': {'id': 'branch', 'acceptingNewOrders': true},
                'products': [
                  for (final id in ['a', 'b', 'c'])
                    {
                      'id': id,
                      'name': 'Sản phẩm kiểm thử ' + id,
                      'brand': 'Thương hiệu kiểm thử',
                      'price_vnd': 24000,
                      'compare_at_price_vnd': 30000,
                      'unit_label': 'Gói',
                      'stock': 5
                    }
                ]
              }),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'}))));
      await shop.initialize();
      await shop.setQuantity('a', 1);
      await shop.setQuantity('b', 1);
      final capture = GlobalKey();
      await tester.pumpWidget(MaterialApp(
          builder: (c, child) => RepaintBoundary(key: capture, child: child!),
          home: CartRoute(shop: shop)));
      await tester.pumpAndSettle();
      expect(find.text('(2 sản phẩm)'), findsOneWidget);
      const artifacts = String.fromEnvironment('KONNI_CART_ARTIFACTS');
      if (artifacts.isNotEmpty && width == 390)
        await tester.runAsync(() async {
          final boundary = capture.currentContext!.findRenderObject()
              as RenderRepaintBoundary;
          final image = await boundary.toImage(pixelRatio: 2);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          await File(artifacts + '/cart-widget-fixture-390.png')
              .writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        });
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip('Giảm số lượng').first);
      await tester.pumpAndSettle();
      expect(shop.cart['a'], 1);
      await tester.tap(find.byTooltip('Tăng số lượng').first);
      await tester.pumpAndSettle();
      expect(shop.cart['a'], 2);
      await tester.scrollUntilVisible(find.text('Tiến hành thanh toán'), 200,
          scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      expect(find.text('Tính khi thanh toán'), findsOneWidget);
      if (width == 390) {
        await tester.ensureVisible(find.byType(TextField));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'TESTONLY');
        await tester.tap(find.text('Áp dụng'));
        await tester.pumpAndSettle();
        expect(shop.coupon, 'TESTONLY');
        expect(find.textContaining('Đã lưu mã.'), findsOneWidget);
        expect(find.text('Tổng cộng'), findsNothing);
      }
      expect(find.text('72.000 ₫'), findsWidgets);
      await tester.scrollUntilVisible(find.text('Sản phẩm gợi ý cho bạn'), 150,
          scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      shop.dispose();
    });
  }
  testWidgets('empty cart has browse and no totals', (tester) async {
    final shop = Shop(StoreApi(base: 'https://test.invalid'));
    await tester.pumpWidget(MaterialApp(home: CartRoute(shop: shop)));
    await tester.pumpAndSettle();
    expect(find.text('Khám phá sản phẩm'), findsOneWidget);
    expect(find.text('Tổng tạm tính'), findsNothing);
  });
}
