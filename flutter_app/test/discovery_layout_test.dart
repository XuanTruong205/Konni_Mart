// ignore_for_file: deprecated_member_use
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:konni_mart/api.dart';
import 'package:konni_mart/catalog.dart';
import 'package:konni_mart/shop.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    const font = String.fromEnvironment('KONNI_TEST_FONT'),
        icons = String.fromEnvironment('KONNI_TEST_ICON_FONT');
    for (final pair in [
      ('Acceptance', font),
      ('Roboto', font),
      ('MaterialIcons', icons)
    ]) {
      if (pair.$2.isEmpty) continue;
      final loader = FontLoader(pair.$1)
        ..addFont(File(pair.$2).readAsBytes().then(ByteData.sublistView));
      await loader.load();
    }
  });
  for (final width in [320.0, 390.0, 430.0])
    testWidgets(
        'real search entry restores query with readable cards at $width / 200%',
        (tester) async {
      tester.view.physicalSize = Size(width, 850);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final shop = Shop(StoreApi(
          base: 'https://test.invalid',
          client: MockClient((r) async => http.Response(
              jsonEncode({
                'items': [
                  {
                    'id': 'test-m',
                    'sku_code': 'TEST-M',
                    'name': 'Bỉm nội địa Nhật — dữ liệu kiểm thử',
                    'category_id': 'baby',
                    'unit_label': '64 miếng',
                    'variant_label': 'Size M',
                    'brand': 'Thương hiệu kiểm thử',
                    'stock': 2,
                    'price_vnd': 240000,
                    'image_url': 'invalid-image'
                  }
                ],
                'hasMore': false,
                'branchId': 'branch'
              }),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'}))));
      shop.catalog = Catalog.fromJson({
        'branch': {'id': 'branch'}
      });
      shop.lastSearchQuery = 'bim M';
      final capture = GlobalKey();
      await tester.pumpWidget(MaterialApp(
          theme: ThemeData(
              fontFamily:
                  const String.fromEnvironment('KONNI_TEST_FONT').isEmpty
                      ? null
                      : 'Acceptance',
              scaffoldBackgroundColor: const Color(0xfffffdfb),
              colorScheme: ColorScheme.fromSeed(
                  seedColor: const Color(0xffc8102e),
                  primary: const Color(0xffc8102e))),
          builder: (c, child) => MediaQuery(
              data: MediaQuery.of(c)
                  .copyWith(textScaler: const TextScaler.linear(2)),
              child: RepaintBoundary(key: capture, child: child!)),
          home: Scaffold(body: BrowseSearch(shop: shop))));
      await tester.tap(find.text('bim M'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pumpAndSettle();
      expect(find.text('bim M'), findsOneWidget);
      expect(find.text('Size M · 64 miếng'), findsOneWidget);
      expect(tester.takeException(), isNull);
      final artifact = const String.fromEnvironment('KONNI_TEST_ARTIFACTS');
      if (artifact.isNotEmpty)
        await tester.runAsync(() async {
          final boundary = capture.currentContext!.findRenderObject()
              as RenderRepaintBoundary;
          final image = await boundary.toImage(pixelRatio: 1);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          await Directory(artifact).create(recursive: true);
          await File('$artifact/search-${width.toInt()}-200.png')
              .writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        });
    });
}
