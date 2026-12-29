// ignore_for_file: deprecated_member_use
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:konni_mart/api.dart';
import 'package:konni_mart/catalog.dart';
import 'package:konni_mart/home_sections.dart';
import 'package:konni_mart/konni_theme.dart';
import 'package:konni_mart/member_screens.dart';
import 'package:konni_mart/motion_ui.dart';
import 'package:konni_mart/orders.dart';
import 'package:konni_mart/shop.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<Shop> _makePromoShop({String initialCoupon = ''}) async {
  SharedPreferences.setMockInitialValues({
    if (initialCoupon.isNotEmpty) 'konni.coupon': initialCoupon,
    'konni.cart': jsonEncode({'p-meiji': 2}),
  });
  FlutterSecureStorage.setMockInitialValues({});
  final api = StoreApi(
    base: 'https://test.invalid',
    client: MockClient((r) async {
      return http.Response(
        jsonEncode({
          'branch': {
            'id': 'konni-main',
            'name': 'Konni Mart Cam Ranh',
            'acceptingNewOrders': true,
          },
          'products': [
            {
              'id': 'p-meiji',
              'name': 'Sữa Meiji số 0 nội địa Nhật 800g',
              'brand': 'Meiji',
              'price_vnd': 160000,
              'unit_label': 'Lon',
              'stock': 10,
              'purchasable': true,
            },
          ],
          'promotions': [
            {
              'code': 'SAKURA15',
              'title': 'Giảm 15% hàng Nhật Bản',
              'type': 'percent',
              'percent': 15,
              'fixedAmount': 0,
              'minimum': 200000,
              'maximum': 50000,
            },
            {
              'code': 'FREESHIPJP',
              'title': 'Miễn phí giao hàng đơn từ 150.000đ',
              'type': 'freeship',
              'percent': 0,
              'fixedAmount': 0,
              'minimum': 150000,
              'maximum': 25000,
            },
          ],
        }),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    }),
  );
  final shop = Shop(api);
  await shop.initialize();
  return shop;
}

Future<Shop> _makeOrderShop() async {
  SharedPreferences.setMockInitialValues({});
  FlutterSecureStorage.setMockInitialValues({});
  final api = StoreApi(
    base: 'https://test.invalid',
    client: MockClient((r) async {
      return http.Response(
        jsonEncode({
          'branch': {
            'id': 'konni-main',
            'name': 'Konni Mart Cam Ranh',
            'address': '35 Đường 22/8',
            'supportPhone': '0906500104',
            'acceptingNewOrders': true,
          },
          'products': const [],
        }),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    }),
  );
  final shop = Shop(api);
  await shop.initialize();
  return shop;
}

void main() {
  testWidgets(
      'KonniSakuraBurst plays finitely in normal and subtle modes, skips under disableAnimations, and uses zero Opacity saveLayers',
      (tester) async {
    for (final subtle in [false, true]) {
      var seq = 0;
      late StateSetter setHostState;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (_, setState) {
                setHostState = setState;
                return KonniSakuraBurst(
                  trigger: seq,
                  subtle: subtle,
                  child: const SizedBox(
                    width: 280,
                    height: 220,
                    child: Center(child: Text('Sakura Host')),
                  ),
                );
              },
            ),
          ),
        ),
      );

      // Before trigger: no petal painter active.
      expect(
        find.descendant(
          of: find.byType(KonniSakuraBurst),
          matching: find.byType(CustomPaint),
        ),
        findsNothing,
      );

      setHostState(() => seq++);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 240));

      expect(
        find.descendant(
          of: find.byType(KonniSakuraBurst),
          matching: find.byType(CustomPaint),
        ),
        findsOneWidget,
      );
      expect(find.byType(Opacity), findsNothing);

      // Must settle finitely (zero infinite loops).
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(KonniSakuraBurst),
          matching: find.byType(CustomPaint),
        ),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    }

    // Reduced-motion short-circuit: autoPlay & trigger schedule zero petal paints.
    var seq = 0;
    late StateSetter setHostState;
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: Scaffold(
            body: StatefulBuilder(
              builder: (_, setState) {
                setHostState = setState;
                return KonniSakuraBurst(
                  autoPlay: true,
                  trigger: seq,
                  child: const SizedBox(
                    width: 240,
                    height: 180,
                    child: Center(child: Text('No Motion Host')),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    setHostState(() => seq++);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(
      find.descendant(
        of: find.byType(KonniSakuraBurst),
        matching: find.byType(CustomPaint),
      ),
      findsNothing,
    );
    expect(tester.binding.transientCallbackCount, 0);
    expect(tester.takeException(), isNull);

    // Mid-flight reduced-motion flip must stop the active controller immediately.
    var disableMidFlight = false;
    var triggerMidFlight = 0;
    late StateSetter setMidState;
    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (_, setState) {
            setMidState = setState;
            return MediaQuery(
              data: MediaQueryData(disableAnimations: disableMidFlight),
              child: Scaffold(
                body: KonniSakuraBurst(
                  trigger: triggerMidFlight,
                  child: const SizedBox(
                    width: 240,
                    height: 180,
                    child: Center(child: Text('Mid Flight Host')),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
    setMidState(() => triggerMidFlight++);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 180));
    expect(
      find.descendant(
        of: find.byType(KonniSakuraBurst),
        matching: find.byType(CustomPaint),
      ),
      findsOneWidget,
    );
    setMidState(() => disableMidFlight = true);
    await tester.pump();
    expect(
      find.descendant(
        of: find.byType(KonniSakuraBurst),
        matching: find.byType(CustomPaint),
      ),
      findsNothing,
    );
    expect(tester.binding.transientCallbackCount, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'OrderReceiptPage uses KonniSakuraBurst (no DuoConfettiBurst) on both summary and details views',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final shop = await _makeOrderShop();
    final order = <String, dynamic>{
      'id': 'ord-sakura-1',
      'order_number': 'KM-2026-099',
      'status': 'pending',
      'statuses': {'order': 'pending', 'fulfillment': 'unassigned'},
      'total_vnd': 320000,
      'delivery': {
        'receiver_name': 'Minh Anh',
        'receiver_phone': '0906500104',
        'address': '35 Đường 22/8, Cam Linh',
      },
      'payment': {'method': 'cod', 'status': 'unpaid'},
      'items': [
        {
          'product_name': 'Sữa Meiji số 0 nội địa Nhật 800g',
          'quantity': 1,
          'unit_price_vnd': 320000,
          'line_total_vnd': 320000,
        },
      ],
    };

    await tester.pumpWidget(
      MaterialApp(
        theme: buildKonniTheme(),
        home: OrderReceiptPage(shop: shop, order: order),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 260));

    expect(find.byType(KonniSakuraBurst), findsOneWidget);
    expect(find.byType(DuoConfettiBurst), findsNothing);
    expect(find.byType(Opacity), findsNothing);

    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Xem biên lai'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 260));
    expect(find.byType(KonniSakuraBurst), findsOneWidget);
    expect(find.byType(DuoConfettiBurst), findsNothing);

    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'HomeBannerCarousel scrubs expanding pill dots continuously and shifts copy parallax during drag without overflow',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    // 1x1 transparent PNG data URI so image parallax runs synchronously with no HTTP.
    const sampleImg =
        'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';
    final banners = <Map<String, dynamic>>[
      {
        'title': 'Tuần lễ Hàng Nhật',
        'subtitle': 'Ưu đãi lên đến 30%',
        'image': sampleImg,
      },
      {
        'title': 'Chăm sóc Mẹ & Bé',
        'subtitle': 'Bỉm sữa nội địa',
        'image': sampleImg,
      },
      {
        'title': 'Mỹ phẩm chính hãng',
        'subtitle': 'Nhập khẩu trực tiếp',
      },
    ];

    await tester.pumpWidget(
      MaterialApp(
        theme: buildKonniTheme(),
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: HomeBannerCarousel(
              banners: banners,
              onOpenBanner: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    List<double> dotWidths() {
      final dots = find.descendant(
        of: find.byKey(const Key('home-banner-dots')),
        matching: find.byWidgetPredicate(
          (w) =>
              w is Container &&
              w.decoration is BoxDecoration &&
              (w.decoration as BoxDecoration).borderRadius ==
                  BorderRadius.circular(999),
        ),
      );
      return tester.widgetList(dots).map((w) => tester.getSize(find.byWidget(w)).width).toList();
    }

    final initialWidths = dotWidths();
    expect(initialWidths.length, 3);
    expect(initialWidths[0], closeTo(19.0, 0.2));
    expect(initialWidths[1], closeTo(5.5, 0.2));
    expect(initialWidths[2], closeTo(5.5, 0.2));

    // Mid-drag (~half page): pill widths must interpolate live before release.
    final center = tester.getCenter(find.byType(PageView));
    final pageWidth = tester.getSize(find.byType(PageView)).width;
    final gesture = await tester.startGesture(center);
    // Cross touch slop first so PageView attaches the drag, then move half a page.
    await gesture.moveBy(const Offset(-24, 0));
    await tester.pump();
    await gesture.moveBy(Offset(-pageWidth * 0.5, 0));
    await tester.pump();

    final midWidths = dotWidths();
    expect(midWidths[0], lessThan(18.0));
    expect(midWidths[0], greaterThan(6.5));
    expect(midWidths[1], greaterThan(6.5));
    expect(midWidths[1], lessThan(18.0));

    // Depth parallax physics: while dragging left (slide 0 -> 1, delta < 0),
    // background image MUST lag RIGHT (+dx, slower than slide frame) while
    // foreground copy glides LEFT (-dx, faster than background).
    final copyTransform = find
        .ancestor(
          of: find.text('Tuần lễ Hàng Nhật'),
          matching: find.byType(Transform),
        )
        .first;
    final copyTx =
        tester.widget<Transform>(copyTransform).transform.getTranslation().x;
    expect(copyTx, lessThan(-2.0),
        reason: 'Foreground copy must shift left ahead of the lagging background.');

    final bgTransforms = find.descendant(
      of: find.byType(PageView),
      matching: find.ancestor(
        of: find.byType(ProductImage).first,
        matching: find.byType(Transform),
      ),
    );
    final bgTranslate = bgTransforms
        .evaluate()
        .map((e) => e.widget as Transform)
        .firstWhere((t) => t.transform.getTranslation().x.abs() > 0.1);
    final bgTx = bgTranslate.transform.getTranslation().x;
    expect(bgTx, greaterThan(2.0),
        reason: 'Background image must lag right (slower than slide frame).');

    // Continue drag past midpoint so zero-velocity release snaps to page 1.
    await gesture.moveBy(Offset(-pageWidth * 0.2, 0));
    await tester.pump();
    await gesture.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    final settledWidths = dotWidths();
    expect(settledWidths[0], closeTo(5.5, 0.2));
    expect(settledWidths[1], closeTo(19.0, 0.2));
    expect(settledWidths[2], closeTo(5.5, 0.2));

    // Reduced-motion dot tap must jump cleanly without asserting on Duration.zero.
    await tester.pumpWidget(
      MaterialApp(
        theme: buildKonniTheme(),
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(390, 844),
            disableAnimations: true,
          ),
          child: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: HomeBannerCarousel(
                banners: banners,
                onOpenBanner: (_) {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    final dot3 = find.bySemanticsLabel('Banner 3 / 3');
    expect(dot3, findsOneWidget);
    await tester.tap(dot3);
    await tester.pump();
    expect(tester.takeException(), isNull);
    final jumpedTo3 = dotWidths();
    expect(jumpedTo3[2], closeTo(19.0, 0.2));
    expect(jumpedTo3[1], closeTo(5.5, 0.2));

    final dot1 = find.bySemanticsLabel('Banner 1 / 3');
    await tester.tap(dot1);
    await tester.pump();
    expect(tester.takeException(), isNull);
    final jumpedTo1 = dotWidths();
    expect(jumpedTo1[0], closeTo(19.0, 0.2));
    expect(jumpedTo1[2], closeTo(5.5, 0.2));

    // Edge case: 6+ banners on 320px narrow mobile screen must not overflow.
    tester.view.physicalSize = const Size(320, 740);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildKonniTheme(),
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: TickerMode(
              enabled: false,
              child: HomeBannerCarousel(
                banners: List.generate(
                  6,
                  (i) => {'title': 'Ưu đãi Nhật ${i + 1}', 'subtitle': 'Khám phá'},
                ),
                onOpenBanner: (_) {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    // Cleanly dispose carousel timer before test finishes.
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
      'PromotionsPage voucher Stamp Sweep animates on apply, keeps OutlinedButton/FilledButton keys & 44dp targets, respects disableAnimations, and avoids Opacity/overflow at 320px 200%',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final shop = await _makePromoShop();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildKonniTheme(),
        home: PromotionsPage(shop: shop),
      ),
    );
    await tester.pumpAndSettle();

    final cardA = find.byKey(const Key('promo-card-SAKURA15'));
    final cardB = find.byKey(const Key('promo-card-FREESHIPJP'));
    int sheenCount(Finder card) => find
        .descendant(
          of: card,
          matching: find.byWidgetPredicate(
            (w) =>
                w is CustomPaint &&
                w.painter.runtimeType.toString() == '_VoucherStubSheenPainter',
          ),
        )
        .evaluate()
        .length;

    expect(sheenCount(cardA), 0);
    expect(sheenCount(cardB), 0);

    final applyBtn = find.byKey(const Key('promo-apply-SAKURA15'));
    expect(applyBtn, findsOneWidget);
    expect(tester.getSize(applyBtn).height, greaterThanOrEqualTo(44));

    await tester.tap(applyBtn);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 180));

    // Mid-flight stamp sheen CustomPaint is mounted inside the active voucher card only.
    expect(sheenCount(cardA), 1);
    expect(sheenCount(cardB), 0);
    expect(find.byType(Opacity), findsNothing);
    expect(find.text('Đang dùng'), findsOneWidget);

    // Rapidly switch to voucher B mid-flight: card A's sheen must stop immediately
    // while card B starts its own Stamp Sweep.
    await tester.tap(find.byKey(const Key('promo-apply-FREESHIPJP')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 140));
    expect(sheenCount(cardA), 0,
        reason: 'Deactivated voucher must stop its in-flight sheen immediately.');
    expect(sheenCount(cardB), 1);

    await tester.pumpAndSettle();
    expect(sheenCount(cardB), 0);
    expect(shop.coupon, 'FREESHIPJP');

    // Re-apply SAKURA15 and settle cleanly for the rest of assertions.
    await tester.tap(applyBtn);
    await tester.pumpAndSettle();
    expect(shop.coupon, 'SAKURA15');
    expect(tester.widget<OutlinedButton>(applyBtn).onPressed, isNotNull);
    expect(tester.getSize(applyBtn).height, greaterThanOrEqualTo(44));

    // Narrow 320px / 200% text scaling overflow check with active applied voucher.
    tester.view.physicalSize = const Size(320, 740);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildKonniTheme(),
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 740),
            textScaler: TextScaler.linear(2.0),
            disableAnimations: true,
          ),
          child: PromotionsPage(shop: shop),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final overflowErr = tester.takeException();
    expect(overflowErr, isNull, reason: 'Overflow details: $overflowErr');
    expect(tester.binding.transientCallbackCount, 0);
  });
}
