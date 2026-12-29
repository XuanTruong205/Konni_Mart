// ignore_for_file: deprecated_member_use
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:konni_mart/api.dart';
import 'package:konni_mart/home_sections.dart';
import 'package:konni_mart/konni_theme.dart';
import 'package:konni_mart/main.dart';
import 'package:konni_mart/member_screens.dart';
import 'package:konni_mart/motion_ui.dart';
import 'package:konni_mart/orders.dart';
import 'package:konni_mart/quick_add_sheet.dart';
import 'package:konni_mart/shop.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _catalogPayload() => {
      'branch': {
        'id': 'konni-main',
        'name': 'Konni Mart Cam Ranh',
        'address': '35 Đường 22/8',
        'supportPhone': '0906500104',
        'acceptingNewOrders': true,
      },
      'categories': [
        {'id': 'diapers', 'name': 'Bỉm tã'},
        {'id': 'milk', 'name': 'Sữa'},
      ],
      'products': [
        {
          'id': 'merries-m',
          'product_group_id': 'merries-group',
          'variant_label': 'Size M (64 miếng)',
          'name': 'Bỉm Merries Nội Địa Nhật Size M',
          'category_id': 'diapers',
          'price_vnd': 180000,
          'compare_at_price_vnd': 210000,
          'unit_label': 'bịch',
          'stock': 8,
          'purchasable': true,
          'rating_count': 40,
        },
        {
          'id': 'merries-l',
          'product_group_id': 'merries-group',
          'variant_label': 'Size L (54 miếng)',
          'name': 'Bỉm Merries Nội Địa Nhật Size L',
          'category_id': 'diapers',
          'price_vnd': 320000,
          'compare_at_price_vnd': 350000,
          'unit_label': 'bịch',
          'stock': 6,
          'purchasable': true,
          'rating_count': 28,
        },
        {
          'id': 'wipes-1',
          'name': 'Khăn ướt Pigeon Nhật',
          'category_id': 'diapers',
          'price_vnd': 45000,
          'unit_label': 'gói',
          'stock': 10,
          'purchasable': true,
          'tags': ['moi'],
          'rating_count': 12,
        },
        {
          'id': 'milk-1',
          'name': 'Combo Sữa Meiji Nhật',
          'category_id': 'milk',
          'price_vnd': 495000,
          'unit_label': 'combo',
          'stock': 5,
          'purchasable': true,
          'tags': ['combo'],
          'rating_count': 55,
        },
      ],
      'deliveryZones': [
        {
          'id': 'cam-linh',
          'name': 'P. Cam Linh',
          'fee_vnd': 15000,
          'free_shipping_threshold_vnd': 300000,
        },
      ],
      'cms': {'content_json': {}},
    };

Future<Shop> _makeShop() async {
  final shop = Shop(StoreApi(
    base: 'https://phase1.example.invalid',
    client: MockClient((request) async {
      final path = request.url.path;
      if (path.endsWith('/sessions/bootstrap')) {
        return http.Response(
          jsonEncode({'sessionToken': 'token_phase1_test_1234567890'}),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (path.endsWith('/orders')) {
        return http.Response(
          jsonEncode({'orders': []}),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (path.endsWith('/auth/phone/request-otp')) {
        return http.Response(
          jsonEncode({'ok': true, 'demoOtp': '123456', 'phoneMasked': '090***0104'}),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (path.endsWith('/auth/phone/verify-otp')) {
        return http.Response(
          jsonEncode({
            'token': 'member-token-test',
            'welcomeBonusAwarded': 20,
            'claimedOrders': 1,
            'customer': {
              'id': 'cust-1',
              'phone': '0906500104',
              'fullName': 'Minh Anh',
              'defaultOosAction': 'remove_item',
            },
            'loyalty': {
              'enabled': true,
              'pointsBalance': 120,
              'lifetimeSpentVnd': 0,
            },
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      return http.Response(
        jsonEncode(_catalogPayload()),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    }),
  ));
  await shop.initialize();
  return shop;
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  tearDown(() {
    expect(KonniSheetDepth.instance.currentDepth, 0.0);
  });

  testWidgets(
      'Quick-Add depth sheet scales background route, slides variant pill, updates live DuoPriceCounter, and resets depth on close',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final shop = await _makeShop();
    final merriesM = shop.product('merries-m')!;

    await tester.pumpWidget(
      MaterialApp(
        theme: buildKonniTheme(),
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: FilledButton(
                onPressed: () => showQuickAddSheet(
                  context,
                  shop: shop,
                  initialProduct: merriesM,
                ),
                child: const Text('Mở Quick Add'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(KonniSheetDepth.instance.currentDepth, 0.0);

    await tester.tap(find.text('Mở Quick Add'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 140));
    expect(KonniSheetDepth.instance.currentDepth, greaterThan(0.0));

    await tester.pumpAndSettle();
    expect(KonniSheetDepth.instance.currentDepth, closeTo(1.0, 0.01));
    expect(find.byType(AnimatedAlign), findsWidgets);

    // Switch variant -> price updates in live DuoPriceCounter
    await tester.tap(find.text('Size L (54 miếng)'));
    await tester.pumpAndSettle();
    expect(find.text('320.000 ₫'), findsWidgets);

    // Increase qty -> total updates to 640.000 ₫
    await tester.tap(find.byTooltip('Tăng số lượng'));
    await tester.pumpAndSettle();
    expect(find.text('640.000 ₫'), findsOneWidget);

    await tester.tap(find.byKey(const Key('quick-add-submit')));
    await tester.pumpAndSettle();

    expect(shop.cart['merries-l'], 2);
    expect(KonniSheetDepth.instance.currentDepth, 0.0);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Quick-Add sheet respects 320px + 200% text scaling and disableAnimations',
      (tester) async {
    tester.view.physicalSize = const Size(320, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final shop = await _makeShop();
    final merriesM = shop.product('merries-m')!;

    await tester.pumpWidget(
      MaterialApp(
        theme: buildKonniTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            disableAnimations: true,
            textScaler: const TextScaler.linear(2.0),
          ),
          child: child!,
        ),
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: FilledButton(
                onPressed: () => showQuickAddSheet(
                  context,
                  shop: shop,
                  initialProduct: merriesM,
                ),
                child: const Text('Mở'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mở'));
    await tester.pumpAndSettle();

    // Depth must remain 0 when animations are disabled.
    expect(KonniSheetDepth.instance.currentDepth, 0.0);
    expect(find.text('Chọn phân loại'), findsOneWidget);
    expect(tester.takeException(), isNull);

    Navigator.of(tester.element(find.byKey(const Key('quick-add-submit')))).pop();
    await tester.pumpAndSettle();
  });

  testWidgets(
      'Cart freeship banner animates progress with DuoXpProgressBar and pops check on threshold crossing',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final shop = await _makeShop();
    await shop.selectDeliveryArea({
      'id': 'cam-linh',
      'name': 'P. Cam Linh',
      'fee_vnd': 15000,
      'free_shipping_threshold_vnd': 300000,
    });
    final merriesM = shop.product('merries-m')!;
    await shop.addToCart(
      merriesM.id,
      1,
      expectedBranch: 'konni-main',
      expectedPrice: merriesM.price,
      expectedUnit: merriesM.unit,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: buildKonniTheme(),
        home: Scaffold(
          body: ListenableBuilder(
            listenable: shop,
            builder: (_, __) => CartPage(shop: shop, browse: () {}),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(DuoXpProgressBar), findsOneWidget);
    expect(find.byIcon(Icons.local_shipping_outlined), findsOneWidget);
    expect(find.byIcon(Icons.check_circle_rounded), findsNothing);

    // Cross threshold: 180.000 -> 360.000 (>= 300.000)
    await shop.setQuantity('merries-m', 2);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 220));
    expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
    await tester.pumpAndSettle();

    expect(find.textContaining('Miễn phí vận chuyển'), findsWidgets);

    // Drop back below threshold: 360.000 -> 180.000
    await shop.setQuantity('merries-m', 1);
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.local_shipping_outlined), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'PhoneAuthSheet welcome morph uses FadeTransition (no Opacity saveLayer) and auto-pops true',
      (tester) async {
    for (final disableAnimations in [false, true]) {
      final shop = await _makeShop();
      bool? authResult;

      await tester.pumpWidget(
        MaterialApp(
          theme: buildKonniTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(disableAnimations: disableAnimations),
            child: child!,
          ),
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: FilledButton(
                  onPressed: () async {
                    authResult = await showPhoneAuthSheet(context, shop);
                  },
                  child: const Text('Đăng nhập'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Đăng nhập'));
      await tester.pumpAndSettle();

      await tester.enterText(
          find.byKey(const Key('member-auth-phone')), '0906500104');
      await tester.enterText(
          find.byKey(const Key('member-auth-name')), 'Minh Anh');
      await tester.tap(find.byKey(const Key('member-send-otp-btn')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('member-fill-demo-otp')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('member-verify-otp-btn')));
      await tester.pump();

      if (!disableAnimations) {
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('Chào mừng trở lại,\nMinh Anh'), findsOneWidget);
        expect(find.byType(Opacity), findsNothing);
        await tester.pumpAndSettle();
      } else {
        await tester.pumpAndSettle();
      }

      expect(authResult, isTrue);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets(
      'Splash gate uses FadeTransition (no AnimatedOpacity), exits cleanly, and skips immediately with zero extra tickers under disableAnimations',
      (tester) async {
    for (final disableAnimations in [false, true]) {
      final shop = await _makeShop();
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          FakeAccessibilityFeatures(disableAnimations: disableAnimations);

      if (disableAnimations) {
        final baseShop = await _makeShop();
        await tester.pumpWidget(KonniMart(shop: baseShop, showSplash: false));
        await tester.pump();
        final baseTickers = tester.binding.transientCallbackCount;

        await tester.pumpWidget(KonniMart(shop: shop, showSplash: true));
        await tester.pump();
        // Overlay must be gone immediately at frame 1 without waiting 1520ms.
        expect(find.text('Hàng nội địa Nhật · Mẹ & Bé chính hãng'), findsNothing);
        expect(
          tester.binding.transientCallbackCount,
          lessThanOrEqualTo(baseTickers),
          reason:
              'Splash AnimationController must not tick when disableAnimations is true',
        );
        await tester.pumpAndSettle();
      } else {
        await tester.pumpWidget(KonniMart(shop: shop, showSplash: true));
        await tester.pump(const Duration(milliseconds: 250));
        expect(find.text('Konni '), findsNothing); // RichText
        expect(find.text('Hàng nội địa Nhật · Mẹ & Bé chính hãng'),
            findsOneWidget);
        expect(find.byType(AnimatedOpacity), findsNothing);

        // Midway exit
        await tester.pump(const Duration(milliseconds: 1000));
        await tester.pumpAndSettle();
      }

      // Splash overlay is completely removed after settling.
      expect(find.text('Hàng nội địa Nhật · Mẹ & Bé chính hãng'), findsNothing);
      expect(tester.takeException(), isNull);
    }
    tester.platformDispatcher.clearAccessibilityFeaturesTestValue();
  });

  testWidgets(
      'HomeCravingSection slides directionally left/right with non-occluded sliding pill highlight',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final shop = await _makeShop();

    await tester.pumpWidget(
      MaterialApp(
        theme: buildKonniTheme(),
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: HomeCravingSection(
              shop: shop,
              onBrowse: ({String categoryId = '', bool offers = false}) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Sliding pill overlay is measured and sits ABOVE inactive chip backgrounds (3-layer stack).
    final pill = find.byType(AnimatedPositioned);
    expect(pill, findsOneWidget);
    final pillStack = tester.widget<Stack>(
      find.ancestor(of: pill, matching: find.byType(Stack)).first,
    );
    expect(pillStack.children.length, greaterThanOrEqualTo(3));

    // Horizontal chip scroll clips cleanly at section boundaries.
    final chipScroll = tester.widget<SingleChildScrollView>(
      find
          .ancestor(
            of: find.byKey(const ValueKey('craving-chip-recommended')),
            matching: find.byType(SingleChildScrollView),
          )
          .first,
    );
    expect(chipScroll.clipBehavior, isNot(Clip.none));

    // Tap chip to the RIGHT ("Ưu đãi tốt") -> incoming enters RIGHT (+dx), outgoing exits LEFT (-dx)
    await tester.tap(find.byKey(const ValueKey('craving-chip-deals')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));

    final dealsList = find.byKey(const ValueKey('craving-list-deals'));
    final recOutList = find.byKey(const ValueKey('craving-list-recommended'));
    final dealsSlide = tester.widget<SlideTransition>(
      find.ancestor(of: dealsList, matching: find.byType(SlideTransition)).first,
    );
    final recOutSlide = tester.widget<SlideTransition>(
      find.ancestor(of: recOutList, matching: find.byType(SlideTransition)).first,
    );
    expect(dealsSlide.position.value.dx, greaterThan(0.0));
    expect(recOutSlide.position.value.dx, lessThan(0.0));

    await tester.pumpAndSettle();

    // Tap chip to the LEFT ("Gợi ý hôm nay") -> incoming list slides from negative dx
    await tester.tap(find.byKey(const ValueKey('craving-chip-recommended')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));

    final recList = find.byKey(const ValueKey('craving-list-recommended'));
    final recSlide = tester.widget<SlideTransition>(
      find.ancestor(of: recList, matching: find.byType(SlideTransition)).first,
    );
    expect(recSlide.position.value.dx, lessThan(0.0));

    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'OrderReceiptPage staggers summary card and action row cleanly at 320px / 200% text scale',
      (tester) async {
    tester.view.physicalSize = const Size(320, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final shop = await _makeShop();

    await tester.pumpWidget(
      MaterialApp(
        theme: buildKonniTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(2.0)),
          child: child!,
        ),
        home: OrderReceiptPage(
          shop: shop,
          order: const {
            'id': 'KM261229-0099',
            'paymentMethod': 'bank_transfer',
            'amounts': {
              'agreed': {'payableVnd': 345000},
            },
            'recipient': {
              'name': 'Minh Anh',
              'phone': '0906500104',
              'address': '35 Đường 22/8, P. Cam Linh, TP. Cam Ranh',
            },
            'lines': [
              {'name': 'Bỉm Merries Size M', 'qty': 1},
            ],
          },
        ),
      ),
    );

    await tester.pump(const Duration(milliseconds: 120));
    expect(find.byKey(const ValueKey('receipt-summary-card')), findsOneWidget);
    expect(find.byKey(const ValueKey('receipt-actions-row')), findsOneWidget);
    expect(find.byType(KonniStaggerIn), findsWidgets);

    await tester.pumpAndSettle();
    expect(find.text('Mã đơn #KM261229-0099'), findsOneWidget);
    expect(find.text('Theo dõi đơn'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Quick-Add close button >= 44x44, stacked sheets preserve outer depth, and unmount cleans up',
      (tester) async {
    final shop = await _makeShop();
    final merriesM = shop.product('merries-m')!;
    final merriesL = shop.product('merries-l')!;
    BuildContext? hostContext;

    await tester.pumpWidget(
      MaterialApp(
        theme: buildKonniTheme(),
        home: Scaffold(
          body: Builder(
            builder: (context) {
              hostContext = context;
              return const Text('Host');
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    showQuickAddSheet(hostContext!, shop: shop, initialProduct: merriesM);
    await tester.pumpAndSettle();
    expect(KonniSheetDepth.instance.currentDepth, closeTo(1.0, 0.01));

    final closeBtn = find.byTooltip('Đóng');
    expect(closeBtn, findsOneWidget);
    final closeSize = tester.getSize(closeBtn);
    expect(closeSize.width, greaterThanOrEqualTo(44));
    expect(closeSize.height, greaterThanOrEqualTo(44));

    final sheetContext = tester.element(find.byKey(const Key('quick-add-submit')));
    showQuickAddSheet(sheetContext, shop: shop, initialProduct: merriesL);
    await tester.pumpAndSettle();

    // Popping inner stacked sheet preserves outer sheet depth
    Navigator.of(hostContext!).pop();
    await tester.pumpAndSettle();
    expect(KonniSheetDepth.instance.currentDepth, greaterThan(0.5));

    // Unmounting app while outer sheet is open cleans up without throwing
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(KonniSheetDepth.instance.currentDepth, 0.0);
  });

  testWidgets(
      'PhoneAuthSheet OTP demo row and Welcome overlay have zero overflow at 320x568 / 200%',
      (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final shop = await _makeShop();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildKonniTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(2.0)),
          child: child!,
        ),
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: FilledButton(
                onPressed: () => showPhoneAuthSheet(context, shop),
                child: const Text('Login'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Login'));
    await tester.pumpAndSettle();

    final authScroll = find
        .descendant(
          of: find.byType(CustomScrollView),
          matching: find.byType(Scrollable),
        )
        .first;
    final phone = find.byKey(const Key('member-auth-phone'));
    await tester.scrollUntilVisible(phone, 160, scrollable: authScroll);
    await tester.ensureVisible(phone);
    await tester.pumpAndSettle();
    await tester.enterText(phone, '0906500104');

    final sendBtn = find.byKey(const Key('member-send-otp-btn'));
    await tester.scrollUntilVisible(sendBtn, 160, scrollable: authScroll);
    await tester.ensureVisible(sendBtn);
    await tester.pumpAndSettle();
    await tester.tap(sendBtn);
    await tester.pumpAndSettle();

    final fillOtp = find.byKey(const Key('member-fill-demo-otp'));
    await tester.scrollUntilVisible(fillOtp, -160, scrollable: authScroll);
    await tester.ensureVisible(fillOtp);
    await tester.pumpAndSettle();
    await tester.tap(fillOtp);
    await tester.pumpAndSettle();

    final verifyBtn = find.byKey(const Key('member-verify-otp-btn'));
    await tester.scrollUntilVisible(verifyBtn, 160, scrollable: authScroll);
    await tester.ensureVisible(verifyBtn);
    await tester.pumpAndSettle();
    await tester.tap(verifyBtn);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.textContaining('Chào mừng trở lại'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpAndSettle();
  });
}
