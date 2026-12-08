// ignore_for_file: deprecated_member_use
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:konni_mart/api.dart';
import 'package:konni_mart/product_detail.dart';
import 'package:konni_mart/shop.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response _jsonReply(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status,
        headers: {'content-type': 'application/json; charset=utf-8'});

Json _catalogPayload() => {
      'branch': {'id': 'cam-ranh', 'acceptingNewOrders': true},
      'categories': [
        {'id': 'bottles', 'name': 'Bình sữa & phụ kiện'}
      ],
      'deliveryZones': [
        {
          'id': 'zone-cam-linh',
          'name': 'Phường Cam Linh',
          'active': true,
          'fee_vnd': 15000,
          'free_shipping_threshold_vnd': 300000,
          'eta_text': '30 - 45 phút',
        }
      ],
      'products': [
        {
          'id': 'p-160',
          'sku_code': 'PIGEON-160',
          'name': 'Bình Sữa Pigeon PPSU Thế Hệ 3 Cổ Rộng 160ml',
          'category_id': 'bottles',
          'brand': 'Pigeon',
          'origin': 'Nhật Bản',
          'storage_mode': 'ambient',
          'product_group_id': 'pigeon-ppsu',
          'variant_label': '160ml',
          'variant_attributes': {
            'capacity': '160ml',
            'age': '0–1 tháng',
            'material': 'Nhựa PPSU cao cấp',
          },
          'unit_label': 'Núm SS',
          'price_vnd': 349000,
          'compare_at_price_vnd': 385000,
          'stock': 8,
          'rating_avg': 4.8,
          'rating_count': 24,
          'target_market': 'Nội địa Nhật Bản',
          'import_channel': 'Chính hãng',
          'barcode': '4902508003520',
          'description':
              'Bình sữa cổ rộng chất liệu PPSU chịu nhiệt cao, đi kèm núm ti siêu mềm mô phỏng ti mẹ tự nhiên cho bé từ sơ sinh.',
          'image_url': '/p160-1.png',
          'gallery_urls': ['/p160-1.png', '/p160-2.png'],
        },
        {
          'id': 'p-240',
          'sku_code': 'PIGEON-240',
          'name': 'Bình Sữa Pigeon PPSU Thế Hệ 3 Cổ Rộng 240ml',
          'category_id': 'bottles',
          'brand': 'Pigeon',
          'origin': 'Nhật Bản',
          'storage_mode': 'ambient',
          'product_group_id': 'pigeon-ppsu',
          'variant_label': '240ml',
          'variant_attributes': {
            'capacity': '240ml',
            'age': '3 tháng+',
            'material': 'Nhựa PPSU cao cấp',
          },
          'unit_label': 'Núm M',
          'price_vnd': 379000,
          'compare_at_price_vnd': 410000,
          'stock': 5,
          'description': 'Bình sữa dung tích 240ml cho bé từ 3 tháng tuổi.',
          'image_url': '/p240-1.png',
          'gallery_urls': ['/p240-1.png'],
        },
        {
          'id': 'p-related',
          'sku_code': 'PIGEON-NIPPLE',
          'name': 'Núm Ti Pigeon Cổ Rộng Size M',
          'category_id': 'bottles',
          'brand': 'Pigeon',
          'unit_label': 'Hộp 2 cái',
          'price_vnd': 149000,
          'compare_at_price_vnd': 175000,
          'stock': 12,
        },
      ],
    };

Shop _makeShop() => Shop(StoreApi(
      base: 'https://redesign.example.invalid',
      client: MockClient((r) async {
        if (r.url.path.endsWith('/catalog')) return _jsonReply(_catalogPayload());
        if (r.url.path.endsWith('/reviews')) {
          return _jsonReply({
            'reviews': [
              {
                'displayName': 'Mẹ Bắp',
                'rating': 5,
                'comment': 'Bình nhẹ, bé hợp tác ti ngay từ lần đầu.',
              }
            ]
          });
        }
        throw StateError('Unexpected request ${r.url.path}');
      }),
    ));

Future<void> _pumpDetail(
  WidgetTester tester,
  Shop shop, {
  double width = 390,
  double scale = 1,
}) async {
  tester.view.physicalSize = Size(width, 860);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await shop.initialize();
  await tester.pumpWidget(MaterialApp(
    theme: ThemeData(platform: TargetPlatform.android, useMaterial3: true),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(scale)),
      child: child!,
    ),
    home: ProductPage(shop: shop, product: shop.product('p-160')!),
  ));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  testWidgets(
      'Gallery horizontal swipe updates pagination indicator and SKU/brand/rating render accurately',
      (tester) async {
    final shop = _makeShop();
    await _pumpDetail(tester, shop);

    expect(find.text('PIGEON'), findsOneWidget);
    expect(find.text('Mã SP: PIGEON-160'), findsOneWidget);
    expect(find.text('4.8 (24 đánh giá)'), findsOneWidget);
    expect(find.text('Ảnh 1 / 2'), findsOneWidget);

    await tester.drag(find.byType(PageView), const Offset(-320, 0));
    await tester.pumpAndSettle();
    expect(find.text('Ảnh 2 / 2'), findsOneWidget);

    await tester.tap(find.byKey(const Key('gallery-image-0')));
    await tester.pumpAndSettle();
    expect(find.text('Ảnh 1 / 2'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Variant cards switch SKU, update price/subtotal, and delivery + related sections render real data',
      (tester) async {
    final shop = _makeShop();
    await shop.initialize();
    await shop.selectDeliveryArea(_catalogPayload()['deliveryZones'][0] as Json);
    await _pumpDetail(tester, shop);

    // Increase quantity to 2 and verify subtotal updates (349.000 * 2 = 698.000).
    await tester.scrollUntilVisible(
      find.byTooltip('Tăng số lượng chọn'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.byTooltip('Tăng số lượng chọn'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Tăng số lượng chọn'));
    await tester.pumpAndSettle();
    expect(find.text('698.000 ₫'), findsOneWidget);

    // Delivery fees & ETA + Related products.
    await tester.scrollUntilVisible(
      find.text('Phí giao: 15.000 ₫'),
      240,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Miễn phí từ 300.000 ₫'), findsOneWidget);
    expect(find.text('Dự kiến: 30 - 45 phút'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Sản phẩm liên quan'),
      240,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Núm Ti Pigeon Cổ Rộng Size M'), findsOneWidget);

    // Scroll back up to variant cards and switch to 240ml.
    await tester.scrollUntilVisible(
      find.byKey(const Key('variant-p-240')),
      -260,
      scrollable: find.byType(Scrollable).first,
    );
    await Scrollable.ensureVisible(
      tester.element(find.byKey(const Key('variant-p-240'))),
      alignment: 0.25,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('variant-p-240')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('detail-sku-p-240')), findsOneWidget);
    expect(find.text('Mã SP: PIGEON-240'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final width in [320.0, 390.0, 430.0]) {
    testWidgets(
        'Redesigned ProductPage has zero overflow at ${width}px with 200% text scaling',
        (tester) async {
      final shop = _makeShop();
      await _pumpDetail(tester, shop, width: width, scale: 2);
      expect(tester.takeException(), isNull);
    });
  }
}
