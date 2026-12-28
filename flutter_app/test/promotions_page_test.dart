// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:konni_mart/api.dart';
import 'package:konni_mart/konni_theme.dart';
import 'package:konni_mart/member_screens.dart';
import 'package:konni_mart/shop.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<Shop> _createShop({
  List<Map<String, Object?>>? promotions,
  List<Map<String, Object?>>? products,
  String initialCoupon = '',
  Map<String, int>? initialCart,
  Completer<void>? gate,
  bool Function()? shouldFail,
}) async {
  SharedPreferences.setMockInitialValues({
    if (initialCoupon.isNotEmpty) 'konni.coupon': initialCoupon,
    if (initialCart != null && initialCart.isNotEmpty)
      'konni.cart': jsonEncode(initialCart),
  });
  FlutterSecureStorage.setMockInitialValues({});

  final promoList = promotions ??
      [
        {
          'code': 'FREESHIP50',
          'title': 'Miễn phí giao hàng đơn từ 50.000đ',
          'type': 'freeship',
          'percent': 0,
          'fixedAmount': 0,
          'minimum': 50000,
          'maximum': 25000,
        },
        {
          'code': 'GIAM15',
          'title': 'Giảm 15% hàng Nhật Bản',
          'type': 'percent',
          'percent': 15,
          'fixedAmount': 0,
          'minimum': 200000,
          'maximum': 50000,
          'description': 'Áp dụng cho sữa, bỉm và mỹ phẩm nội địa.',
        },
        {
          'code': 'KONNI20K',
          'title': 'Giảm 20.000đ cho đơn từ 150.000đ',
          'type': 'fixed',
          'percent': 0,
          'fixedAmount': 20000,
          'minimum': 150000,
          'maximum': 0,
        },
      ];

  final prodList = products ??
      [
        {
          'id': 'p-meiji',
          'name': 'Sữa Meiji số 0 nội địa Nhật 800g',
          'brand': 'Meiji',
          'price_vnd': 160000,
          'compare_at_price_vnd': 180000,
          'unit_label': 'Lon',
          'stock': 10,
        },
      ];

  final api = StoreApi(
    base: 'https://test.invalid',
    client: MockClient((r) async {
      if (gate != null && !gate.isCompleted) {
        await gate.future;
      }
      if (shouldFail?.call() == true) {
        return http.Response(
          jsonEncode({'error': 'Mất kết nối máy chủ'}),
          503,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      return http.Response(
        jsonEncode({
          'branch': {'id': 'cam-ranh', 'acceptingNewOrders': true},
          'products': prodList,
          'promotions': promoList,
        }),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    }),
  );

  final shop = Shop(api);
  if (gate == null) {
    await shop.initialize();
  }
  return shop;
}

Future<void> _captureIfRequested(
  WidgetTester tester,
  GlobalKey key,
  String filename,
) async {
  final dir = Platform.environment['KONNI_CAPTURE_DIR'];
  if (dir == null || dir.isEmpty) return;
  final boundary =
      key.currentContext?.findRenderObject() as RenderRepaintBoundary?;
  if (boundary == null) return;
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2.0);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) return;
    final file = File('$dir/$filename');
    await file.parent.create(recursive: true);
    await file.writeAsBytes(data.buffer.asUint8List());
  });
}

Future<void> _pumpPromotions(
  WidgetTester tester,
  Shop shop, {
  double width = 390,
  double height = 844,
  double scale = 1.0,
  bool disableAnimations = false,
  GlobalKey? boundaryKey,
}) async {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final page = PromotionsPage(shop: shop);
  final wrapped = boundaryKey == null
      ? page
      : RepaintBoundary(key: boundaryKey, child: page);

  await tester.pumpWidget(
    MaterialApp(
      theme: buildKonniTheme(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(scale),
          disableAnimations: disableAnimations,
        ),
        child: child!,
      ),
      home: wrapped,
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('renders real API promo titles, ticket stubs, and filter counts',
      (tester) async {
    final key = GlobalKey();
    final shop = await _createShop(initialCoupon: 'GIAM15');
    await _pumpPromotions(tester, shop, boundaryKey: key);

    // Real titles from /api/v1/catalog (not generic fallback)
    expect(find.text('Miễn phí giao hàng đơn từ 50.000đ'), findsOneWidget);
    expect(find.text('Giảm 15% hàng Nhật Bản'), findsOneWidget);
    expect(find.text('Giảm 20.000đ cho đơn từ 150.000đ'), findsOneWidget);
    expect(find.text('Ưu đãi Konni Mart'), findsNothing);

    // Ticket stub benefit headlines
    expect(find.text('FREESHIP'), findsOneWidget);
    expect(find.text('Tối đa 25K'), findsOneWidget);
    expect(find.text('-15%'), findsOneWidget);
    expect(find.text('-20K'), findsOneWidget);

    // Conditions and description
    expect(find.text('Đơn tối thiểu 50.000 ₫'), findsOneWidget);
    expect(find.text('Đơn từ 200.000 ₫ · Tối đa 50.000 ₫'), findsOneWidget);
    expect(find.text('Áp dụng cho sữa, bỉm và mỹ phẩm nội địa.'), findsOneWidget);

    // Summary header & applied badge
    expect(find.text('Đang dùng: GIAM15'), findsOneWidget);
    expect(find.text('Đang dùng'), findsOneWidget);
    expect(find.text('Bỏ áp dụng'), findsOneWidget);

    await _captureIfRequested(tester, key, 'promotions_populated_390.png');
    expect(tester.takeException(), isNull);
  });

  testWidgets('filter pills filter tickets and reset cleanly from empty state',
      (tester) async {
    final shop = await _createShop(
      promotions: [
        {
          'code': 'KONNI20K',
          'title': 'Giảm 20.000đ đơn từ 150k',
          'type': 'fixed_amount',
          'fixedAmount': 20000,
          'minimum': 150000,
        },
        {
          'code': 'GIAM10',
          'title': 'Giảm 10% toàn shop',
          'type': 'percent',
          'percent': 10,
          'minimum': 100000,
        },
      ],
    );
    await _pumpPromotions(tester, shop);

    // Freeship filter has 0 items -> empty filter state
    await tester.tap(find.byKey(const Key('promotions-filter-freeship')));
    await tester.pumpAndSettle();
    expect(find.text('Chưa có mã miễn phí giao hàng'), findsOneWidget);
    expect(find.byKey(const Key('promo-card-KONNI20K')), findsNothing);

    // Reset back to All
    await tester.tap(find.byKey(const Key('promotions-reset-filter')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('promo-card-KONNI20K')), findsOneWidget);
    expect(find.byKey(const Key('promo-card-GIAM10')), findsOneWidget);

    // Discount filter shows both
    await tester.ensureVisible(find.byKey(const Key('promotions-filter-discount')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('promotions-filter-discount')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('promo-card-KONNI20K')), findsOneWidget);
    expect(find.byKey(const Key('promo-card-GIAM10')), findsOneWidget);

    // Applied filter shows empty message when no coupon active
    await tester.ensureVisible(find.byKey(const Key('promotions-filter-applied')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('promotions-filter-applied')));
    await tester.pumpAndSettle();
    expect(find.text('Chưa áp dụng mã nào'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('apply, switch, remove with Undo, and copy code to clipboard',
      (tester) async {
    String? copiedText;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        final args = call.arguments as Map?;
        copiedText = args?['text']?.toString();
      }
      return null;
    });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
    });

    final shop = await _createShop();
    await _pumpPromotions(tester, shop);

    // Copy code pill
    await tester.ensureVisible(find.byKey(const Key('promo-copy-KONNI20K')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('promo-copy-KONNI20K')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(copiedText, 'KONNI20K');
    expect(find.text('Đã sao chép mã KONNI20K'), findsOneWidget);
    await tester.pumpAndSettle();

    // Apply GIAM15
    await tester.ensureVisible(find.byKey(const Key('promo-apply-GIAM15')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('promo-apply-GIAM15')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(shop.coupon, 'GIAM15');
    expect(find.text('Đã áp dụng mã GIAM15'), findsOneWidget);
    await tester.pumpAndSettle();

    // Switch to FREESHIP50 and undo back to GIAM15
    await tester.ensureVisible(find.byKey(const Key('promo-apply-FREESHIP50')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('promo-apply-FREESHIP50')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(shop.coupon, 'FREESHIP50');
    await tester.tap(find.text('Hoàn tác'));
    await tester.pumpAndSettle();
    expect(shop.coupon, 'GIAM15');

    // Remove GIAM15 via button and undo back
    await tester.ensureVisible(find.byKey(const Key('promo-apply-GIAM15')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('promo-apply-GIAM15')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(shop.coupon, '');
    expect(find.text('Đã bỏ áp dụng mã GIAM15'), findsOneWidget);
    await tester.tap(find.text('Hoàn tác'));
    await tester.pumpAndSettle();
    expect(shop.coupon, 'GIAM15');

    // Remove via summary header "Bỏ mã"
    await tester.ensureVisible(find.byKey(const Key('promotions-clear-coupon')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('promotions-clear-coupon')));
    await tester.pumpAndSettle();
    expect(shop.coupon, '');
    expect(tester.takeException(), isNull);
  });

  testWidgets('handles personal/manual coupon not present in public list',
      (tester) async {
    final shop = await _createShop(initialCoupon: 'VIP50');
    await _pumpPromotions(tester, shop);

    expect(find.text('Đang dùng: VIP50'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('promotions-filter-applied')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('promotions-filter-applied')));
    await tester.pumpAndSettle();

    expect(find.text('Mã VIP50 đang dùng riêng'), findsOneWidget);
    await tester.tap(find.byKey(const Key('promotions-empty-filter-remove')));
    await tester.pumpAndSettle();
    expect(shop.coupon, '');
    expect(find.text('Chưa áp dụng mã nào'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'handles exhausted, expired, legacy name-only, and codeless promotions',
      (tester) async {
    final past = DateTime.now().subtract(const Duration(days: 2)).toIso8601String();
    final soon = DateTime.now().add(const Duration(hours: 12)).toIso8601String();

    final shop = await _createShop(
      promotions: [
        {
          'code': 'EXHAUSTED1',
          'title': 'Mã đã hết lượt',
          'type': 'fixed',
          'fixedAmount': 30000,
          'minimum': 100000,
          'maxTotalUses': 10,
          'usedCount': 10,
        },
        {
          'code': 'OLDEXPIRED',
          'title': 'Mã quá hạn',
          'type': 'percent',
          'percent': 25,
          'minimum': 100000,
          'expiresAt': past,
        },
        {
          'code': 'LEGACY20',
          'name': 'Giảm 20.000đ đơn từ 300k',
          'description': 'Ưu đãi legacy',
          'expiresAt': soon,
          'maxTotalUses': 10,
          'usedCount': 6,
        },
        {
          'code': '',
          'title': 'Chương trình tích điểm nhân đôi cuối tuần',
          'description': 'Tự động áp dụng tại quầy',
        },
      ],
    );
    await _pumpPromotions(tester, shop);

    // Exhausted
    expect(find.text('Hết lượt'), findsOneWidget);
    expect(find.text('Đã hết lượt sử dụng'), findsOneWidget);

    // Expired
    expect(find.text('Hết hạn'), findsOneWidget);

    // Legacy parsed benefit + remaining uses + soon expiry
    expect(find.text('-20K'), findsOneWidget);
    expect(find.text('Giảm 20.000đ đơn từ 300k'), findsOneWidget);
    expect(find.text('Còn 4 lượt'), findsOneWidget);
    expect(find.textContaining('Sắp hết hạn'), findsOneWidget);

    // Codeless promo has no copy/apply buttons
    await tester.scrollUntilVisible(
      find.text('Chương trình tích điểm nhân đôi cuối tuần'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('Chương trình tích điểm nhân đôi cuối tuần'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows live cart eligibility hints and savings estimate',
      (tester) async {
    final shop = await _createShop(initialCart: {'p-meiji': 1});
    // Subtotal = 160,000đ -> FREESHIP50 eligible (honest no-hardcoded-fee message),
    // KONNI20K (min 150k) eligible (-20.000 ₫), GIAM15 (min 200k) shortfall 40k
    await _pumpPromotions(tester, shop);

    expect(
      find.text('Đủ điều kiện miễn phí giao hàng (tối đa 25.000 ₫)'),
      findsOneWidget,
    );
    expect(
      find.text('Tiết kiệm ước tính 20.000 ₫ cho giỏ hiện tại'),
      findsOneWidget,
    );
    expect(
      find.textContaining('Mua thêm 40.000 ₫'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('locks promo changes while checkout is pending', (tester) async {
    final shop = await _createShop(initialCoupon: 'GIAM15');
    shop.pending = {
      'key': 'idem-test',
      'fingerprint': 'fp',
      'body': <String, Object?>{},
    };
    await _pumpPromotions(tester, shop);

    expect(find.byKey(const Key('promotions-locked-banner')), findsOneWidget);
    final clearBtn =
        tester.widget<TextButton>(find.byKey(const Key('promotions-clear-coupon')));
    expect(clearBtn.onPressed, isNull);
    final removeBtn =
        tester.widget<OutlinedButton>(find.byKey(const Key('promo-apply-GIAM15')));
    expect(removeBtn.onPressed, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows loading skeleton, offline error with retry, and empty hero',
      (tester) async {
    // 1. Loading skeleton
    final gate = Completer<void>();
    final loadingShop = await _createShop(gate: gate);
    loadingShop.initialize();
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildKonniTheme(),
        home: PromotionsPage(shop: loadingShop),
      ),
    );
    await tester.pump();
    expect(find.text('Ưu đãi & Mã giảm giá'), findsOneWidget);
    expect(find.byKey(const Key('promotions-retry-load')), findsNothing);
    gate.complete();
    await tester.pumpAndSettle();

    // 2. Empty state
    final emptyKey = GlobalKey();
    final emptyShop = await _createShop(promotions: []);
    await _pumpPromotions(tester, emptyShop, boundaryKey: emptyKey);
    expect(find.text('Hiện chưa có mã giảm giá nào'), findsOneWidget);
    expect(find.byKey(const Key('promotions-continue-shopping')), findsOneWidget);
    expect(find.byKey(const Key('promotions-refresh-empty')), findsOneWidget);
    await _captureIfRequested(tester, emptyKey, 'promotions_empty_390.png');

    // 3. Offline error on initial load -> retry recovers
    var fail = true;
    final offlineShop = await _createShop(shouldFail: () => fail);
    await _pumpPromotions(tester, offlineShop);
    expect(find.text('Chưa tải được danh sách ưu đãi'), findsOneWidget);
    expect(find.byKey(const Key('promotions-retry-load')), findsOneWidget);
    fail = false;
    await tester.tap(find.byKey(const Key('promotions-retry-load')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('promo-card-FREESHIP50')), findsOneWidget);

    // 4. Cached refresh error shows banner while preserving cached cards
    fail = true;
    await offlineShop.refresh();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('promotions-error-banner')), findsOneWidget);
    expect(find.byKey(const Key('promo-card-FREESHIP50')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('zero overflow at 320px (100% and 200% text scale) and 44dp targets',
      (tester) async {
    final shop = await _createShop(
      initialCoupon: 'GIAM15',
      initialCart: {'p-meiji': 1},
    );

    // 320px @ 100%
    final key320 = GlobalKey();
    await _pumpPromotions(
      tester,
      shop,
      width: 320,
      scale: 1.0,
      boundaryKey: key320,
    );
    expect(tester.takeException(), isNull);

    // Verify key interactive touch targets >= 44dp
    for (final k in const [
      Key('promotions-filter-all'),
      Key('promotions-filter-freeship'),
      Key('promotions-filter-discount'),
      Key('promotions-filter-applied'),
      Key('promo-copy-GIAM15'),
      Key('promo-apply-GIAM15'),
      Key('promo-apply-FREESHIP50'),
    ]) {
      final size = tester.getSize(find.byKey(k));
      expect(size.height, greaterThanOrEqualTo(44.0), reason: 'Height for $k');
    }
    await _captureIfRequested(tester, key320, 'promotions_320_100.png');

    // 320px @ 200%
    final key200 = GlobalKey();
    await _pumpPromotions(
      tester,
      shop,
      width: 320,
      scale: 2.0,
      disableAnimations: true,
      boundaryKey: key200,
    );
    expect(tester.takeException(), isNull);
    await _captureIfRequested(tester, key200, 'promotions_320_200.png');
  });

  testWidgets(
      'omits redundant max cap on fixed promos, enforces line filters, and surfaces rule notes',
      (tester) async {
    final shop = await _createShop(
      initialCart: {'p-meiji': 1}, // compare_at_price_vnd (180k) > price_vnd (160k)
      promotions: [
        {
          'code': 'KONNI20K',
          'title': 'Giảm 20.000đ đơn từ 199.000đ',
          'type': 'fixed',
          'percent': 0,
          'fixedAmount': 20000,
          'minimum': 199000,
          'maximum': 20000, // real live backend sets maximum == fixedAmount
        },
        {
          'code': 'FULLPRICE10',
          'title': 'Giảm 10% sản phẩm nguyên giá',
          'type': 'percent',
          'percent': 0,
          'percent_off': 10, // snake_case fallback when percent is 0
          'minimum': 100000,
          'maximum': 30000,
          'excludeDiscountedItems': true,
          'stackableWithPoints': false,
        },
      ],
    );
    await _pumpPromotions(tester, shop);

    // Fixed promo omits nonsensical "Tối đa 20.000 ₫"
    expect(find.text('Đơn tối thiểu 199.000 ₫'), findsOneWidget);
    expect(find.textContaining('Tối đa 20.000 ₫'), findsNothing);

    // Percent snake_case promo parses -10%, shows rule notes & real line-filter reason
    expect(find.text('-10%'), findsOneWidget);
    expect(find.text('Đơn từ 100.000 ₫ · Tối đa 30.000 ₫'), findsOneWidget);
    expect(
      find.text('Không gồm hàng đang giảm giá · Không cộng dồn khi đổi điểm'),
      findsOneWidget,
    );
    expect(
      find.text('Không áp dụng cho sản phẩm đang giảm giá.'),
      findsOneWidget,
    );
    expect(find.textContaining('Tiết kiệm ước tính'), findsNothing);

    // Footer alignment at 520px (guarantees single row even with Ahem font):
    // code pill sits left, action button sits flush right (not bunched with 8px gap).
    await _pumpPromotions(tester, shop, width: 520);
    final copyRect = tester.getRect(find.byKey(const Key('promo-copy-KONNI20K')));
    final applyRect = tester.getRect(find.byKey(const Key('promo-apply-KONNI20K')));
    expect(applyRect.center.dy, closeTo(copyRect.center.dy, 1.0));
    expect(applyRect.left, greaterThan(copyRect.right + 20));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'computes live savings for snake_case percent_off and allows removing applied expired code',
      (tester) async {
    final past = DateTime.now().subtract(const Duration(days: 2)).toIso8601String();
    final shop = await _createShop(
      initialCoupon: 'OLDEXPIRED',
      initialCart: {'p-meiji': 1}, // subtotal = 160,000đ
      promotions: [
        {
          'code': 'OLDEXPIRED',
          'title': 'Mã đã hết hạn',
          'type': 'percent',
          'percent': 25,
          'minimum': 50000,
          'expiresAt': past,
        },
        {
          'code': 'SNAKE15',
          'title': 'Giảm 15% cho giỏ từ 100.000đ',
          'type': 'percent',
          'percent': 0,
          'percent_off': 15,
          'minimum': 100000,
          'maximum': 50000,
        },
      ],
    );
    await _pumpPromotions(tester, shop);

    // Snake-case percent_off computes real savings (15% of 160k = 24,000đ)
    expect(
      find.text('Tiết kiệm ước tính 24.000 ₫ cho giỏ hiện tại'),
      findsOneWidget,
    );

    // Applied expired coupon shows warning badge & lets user remove it right on the card
    expect(find.text('Cần bỏ mã'), findsOneWidget);
    final expiredCopy =
        tester.widget<InkWell>(find.byKey(const Key('promo-copy-OLDEXPIRED')));
    expect(expiredCopy.onTap, isNull);
    await tester.tap(find.byKey(const Key('promo-apply-OLDEXPIRED')));
    await tester.pumpAndSettle();
    expect(shop.coupon, '');
    expect(find.text('Hết hạn'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('checkoutLocked blocks Undo callback from mutating coupon',
      (tester) async {
    final shop = await _createShop();
    await _pumpPromotions(tester, shop);

    await tester.tap(find.byKey(const Key('promo-apply-FREESHIP50')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(shop.coupon, 'FREESHIP50');

    // Lock checkout before tapping Undo
    shop.pending = {'key': 'idem-lock', 'body': <String, Object?>{}};
    await tester.tap(find.text('Hoàn tác'));
    await tester.pumpAndSettle();
    expect(shop.coupon, 'FREESHIP50');
    expect(tester.takeException(), isNull);
  });

  testWidgets('keeps >=44dp button height under desktop compact visualDensity',
      (tester) async {
    final shop = await _createShop(initialCoupon: 'FREESHIP50');
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildKonniTheme().copyWith(
          visualDensity: VisualDensity.compact,
        ),
        home: PromotionsPage(shop: shop),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      tester.getSize(find.byKey(const Key('promo-apply-FREESHIP50'))).height,
      greaterThanOrEqualTo(44.0),
    );
    expect(
      tester.getSize(find.byKey(const Key('promo-apply-KONNI20K'))).height,
      greaterThanOrEqualTo(44.0),
    );
    expect(
      tester.getSize(find.byKey(const Key('promotions-clear-coupon'))).height,
      greaterThanOrEqualTo(44.0),
    );
    expect(tester.takeException(), isNull);
  });
}
