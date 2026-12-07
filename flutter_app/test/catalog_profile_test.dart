// ignore_for_file: deprecated_member_use
import 'dart:convert';
import 'dart:io';

import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:konni_mart/product_detail.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:konni_mart/api.dart';
import 'package:konni_mart/shop.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    const font = String.fromEnvironment('KONNI_TEST_FONT');
    const icons = String.fromEnvironment('KONNI_TEST_ICON_FONT');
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
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });
  Json sku(String id, String label) => {
        'id': id,
        'sku_code': 'TEST-$id',
        'name': 'Bỉm kiểm thử',
        'category_id': 'diapers',
        'product_group_id': 'group-test',
        'variant_label': label,
        'variant_attributes': {'size': label},
        'unit_label': '64 miếng',
        'price_vnd': 24000,
        'stock': 3,
        'origin': '',
        'target_market': 'Nhật Bản',
        'import_channel': '',
        'image_url': '/front.png',
        'gallery_urls': ['/front.png', '/back.png', 'javascript:alert(1)'],
        'purchaseEligibility': {
          'allowed': label.isNotEmpty,
          'reasons': label.isEmpty ? ['VARIANT_LABEL_REQUIRED'] : []
        },
      };
  Shop shopWith(List<Json> products) => Shop(StoreApi(
      base: 'https://profile.example.invalid',
      client: MockClient((r) async => http.Response(
          jsonEncode({
            'catalogSchemaVersion': 2,
            'branch': {'id': 'branch', 'acceptingNewOrders': true},
            'categories': [
              {'id': 'diapers', 'name': 'Bỉm'}
            ],
            'products': products,
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'}))));

  test(
      'Shop preserves explicit variants, safe gallery and distinct market/origin',
      () async {
    final shop = shopWith([sku('m', 'M'), sku('l', 'L')]);
    await shop.initialize();
    final product = shop.product('m')!;
    expect(product.groupId, 'group-test');
    expect(product.variantLabel, 'M');
    expect(product.origin, '');
    expect(product.targetMarket, 'Nhật Bản');
    expect(product.images, [
      'https://profile.example.invalid/front.png',
      'https://profile.example.invalid/back.png'
    ]);
    expect(shop.catalog!.variantsOf(product).map((p) => p.id), ['m', 'l']);
    expect(product.displayUnit, 'M · 64 miếng');
  });
  test(
      'Incomplete grouped SKU cannot enter cart through quantity or add action',
      () async {
    final shop = shopWith([sku('missing', '')]);
    await shop.initialize();
    expect(shop.product('missing')!.purchasable, isFalse);
    await shop.setQuantity('missing', 1);
    expect(shop.cart, isEmpty);
    await expectLater(
        shop.addToCart('missing', 1,
            expectedBranch: 'branch',
            expectedPrice: 24000,
            expectedUnit: '64 miếng'),
        throwsA(isA<ApiError>()
            .having((e) => e.code, 'code', 'PRODUCT_PROFILE_INCOMPLETE')));
  });
  testWidgets(
      'Gallery and variant selection preserve existing SKU cart at narrow large text',
      (tester) async {
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final shop = shopWith([sku('m', 'M'), sku('l', 'L')]);
    await shop.initialize();
    await shop.setQuantity('m', 1);
    final capture = GlobalKey();
    await tester.pumpWidget(MaterialApp(
        theme: ThemeData(
            fontFamily: const String.fromEnvironment('KONNI_TEST_FONT').isEmpty
                ? null
                : 'Acceptance',
            colorScheme: ColorScheme.fromSeed(
                seedColor: const Color(0xffc8102e),
                primary: const Color(0xffc8102e)),
            scaffoldBackgroundColor: const Color(0xfffffdfb)),
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: RepaintBoundary(key: capture, child: child!)),
        home: ProductPage(shop: shop, product: shop.product('m')!)));
    await tester.pumpAndSettle();
    final nextImage = find.byKey(const Key('gallery-image-1'));
    await tester.ensureVisible(nextImage);
    await tester.pumpAndSettle();
    await tester.tap(nextImage);
    await tester.pump();
    expect(find.text('Ảnh 2 / 2'), findsOneWidget);
    final option = find.byKey(const Key('variant-l'));
    await Scrollable.ensureVisible(tester.element(option), alignment: 0.15);
    await tester.pumpAndSettle();
    await tester.tap(option);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('detail-sku-l')), findsOneWidget);
    expect(shop.cart, {'m': 1});
    expect(tester.takeException(), isNull);
    const artifacts = String.fromEnvironment('KONNI_TEST_ARTIFACTS');
    if (artifacts.isNotEmpty)
      await tester.runAsync(() async {
        final boundary =
            capture.currentContext!.findRenderObject() as RenderRepaintBoundary;
        final image = await boundary.toImage(pixelRatio: 1);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        await Directory(artifacts).create(recursive: true);
        await File(artifacts + '/phase2-detail-320-200.png')
            .writeAsBytes(bytes!.buffer.asUint8List());
        image.dispose();
      });
  });
}
