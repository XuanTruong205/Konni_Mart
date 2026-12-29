// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:konni_mart/account_page.dart';
import 'package:konni_mart/api.dart';
import 'package:konni_mart/cart.dart';
import 'package:konni_mart/catalog.dart';
import 'package:konni_mart/member_screens.dart';
import 'package:konni_mart/motion_ui.dart';
import 'package:konni_mart/order_history_ui.dart';
import 'package:konni_mart/purchase_ui.dart';
import 'package:konni_mart/retained_tabs.dart';
import 'package:konni_mart/shop.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response _jsonRes(Object body, {int status = 200}) => http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

Json _cartCatalog({bool acceptingNewOrders = true}) => {
      'catalogSchemaVersion': 2,
      'branch': {
        'id': 'konni-main',
        'name': 'Konni Mart Cam Ranh',
        'acceptingNewOrders': acceptingNewOrders,
      },
      'products': [
        {
          'id': 'p1',
          'sku_code': 'SKU-1',
          'name': 'Sữa Meiji số 0 nội địa Nhật 800g',
          'brand': 'Meiji',
          'price_vnd': 520000,
          'compare_at_price_vnd': 560000,
          'unit_label': 'Lon',
          'stock': 8,
          'purchasable': true,
        },
        {
          'id': 'p2',
          'sku_code': 'SKU-2',
          'name': 'Bỉm Merries nội địa Nhật size M',
          'brand': 'Merries',
          'price_vnd': 345000,
          'unit_label': 'Gói',
          'stock': 6,
          'purchasable': true,
        },
      ],
    };

Json _homeCatalog({int productCount = 12, String storeName = 'Konni Mart'}) => {
      'catalogSchemaVersion': 2,
      'branch': {
        'id': 'konni-main',
        'name': storeName,
        'storeName': storeName,
        'address': '35 Đường 22/8, Cam Linh, Cam Ranh',
        'supportPhone': '0906500104',
        'acceptingNewOrders': true,
      },
      'categories': [
        {'id': 'milk', 'name': 'Sữa Nhật'},
        {'id': 'diaper', 'name': 'Bỉm tã'},
        {'id': 'mom', 'name': 'Mẹ & Bé'},
        {'id': 'cosmetic', 'name': 'Mỹ phẩm'},
      ],
      'cms': {
        'heroEyebrow': 'Siêu thị Nhật Bản',
        'heroTitle': 'Chính hãng nội địa cho cả gia đình',
        'heroSubtitle': 'Giao nhanh trong ngày tại Cam Ranh',
        'banners': [
          {
            'id': 'b1',
            'title': 'Tuần lễ Mẹ & Bé',
            'subtitle': 'Ưu đãi sữa bỉm Nhật',
            'active': true,
            'target': 'sale',
          },
        ],
      },
      'products': [
        for (var i = 1; i <= productCount; i++)
          {
            'id': 'hp-$i',
            'sku_code': 'HP-$i',
            'name': 'Sản phẩm nội địa Nhật số $i',
            'brand': i.isEven ? 'Meiji' : 'Merries',
            'category_id': i.isEven ? 'milk' : 'diaper',
            'price_vnd': 120000 + i * 15000,
            'compare_at_price_vnd': 160000 + i * 15000,
            'unit_label': 'Hộp',
            'stock': 10,
            'purchasable': true,
          },
      ],
      'promotions': [
        {
          'code': 'SAKURA20',
          'title': 'Giảm 20.000đ đơn từ 300.000đ',
          'type': 'fixed',
          'fixedAmount': 20000,
          'minimum': 300000,
        },
      ],
    };

Future<Shop> _makeShop(
  Json catalog, {
  Map<String, int> cart = const {},
  Future<http.Response> Function(http.Request req)? handler,
}) async {
  SharedPreferences.setMockInitialValues({
    if (cart.isNotEmpty) 'konni.cart': jsonEncode(cart),
  });
  FlutterSecureStorage.setMockInitialValues({});
  final shop = Shop(
    StoreApi(
      base: 'https://phase3.invalid',
      client: MockClient((req) async {
        if (handler != null) return handler(req);
        return _jsonRes(catalog);
      }),
    ),
  );
  await shop.initialize();
  return shop;
}

double _gradientSlide(WidgetTester tester, Finder finder) {
  final box = tester.widget<DecoratedBox>(finder);
  final grad = (box.decoration as BoxDecoration).gradient! as LinearGradient;
  final matrix = grad.transform!.transform(const Rect.fromLTWH(0, 0, 100, 20))!;
  return matrix.storage[12];
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  group('Phase 3.1: Japanese Shimmer Skeleton', () {
    testWidgets(
        'KonniShimmer animates sheen sweep, pauses on TickerMode off, stops on disableAnimations, and uses zero Opacity/ShaderMask',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: TickerMode(
              enabled: true,
              child: KonniShimmer(
                child: KonniSkeletonBox(
                  key: Key('sk-box'),
                  width: 100,
                  height: 20,
                ),
              ),
            ),
          ),
        ),
      );

      final boxDecorFinder = find.descendant(
        of: find.byKey(const Key('sk-box')),
        matching: find.byType(DecoratedBox),
      );
      expect(find.byType(Opacity), findsNothing);
      expect(find.byType(ShaderMask), findsNothing);

      final slide0 = _gradientSlide(tester, boxDecorFinder);
      await tester.pump(const Duration(milliseconds: 520));
      final slide1 = _gradientSlide(tester, boxDecorFinder);
      expect(slide1, greaterThan(slide0));

      // Pause when TickerMode is disabled (e.g. hidden RetainedTabView tab).
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: TickerMode(
              enabled: false,
              child: KonniShimmer(
                child: KonniSkeletonBox(
                  key: Key('sk-box'),
                  width: 100,
                  height: 20,
                ),
              ),
            ),
          ),
        ),
      );
      final staticDecor = tester.widget<DecoratedBox>(boxDecorFinder);
      expect((staticDecor.decoration as BoxDecoration).gradient, isNull);
      expect(
        tester.hasRunningAnimations,
        isFalse,
      );

      // Static solid fallback when MediaQuery.disableAnimationsOf is true.
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
          home: const Scaffold(
            body: KonniShimmer(
              child: KonniSkeletonBox(
                key: Key('sk-box'),
                width: 100,
                height: 20,
              ),
            ),
          ),
        ),
      );
      final reducedDecor = tester.widget<DecoratedBox>(boxDecorFinder);
      expect((reducedDecor.decoration as BoxDecoration).gradient, isNull);
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets(
        'HomeSkeletonLoader, OrderHistorySkeleton & ShimmerBox share KonniShimmer and fit 320px/390px',
        (tester) async {
      for (final width in [320.0, 390.0]) {
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          const MaterialApp(home: Scaffold(body: HomeSkeletonLoader())),
        );
        await tester.pump(const Duration(milliseconds: 220));
        expect(find.byType(KonniShimmer), findsOneWidget);
        expect(find.byType(KonniSkeletonBox), findsWidgets);
        expect(find.byType(Opacity), findsNothing);
        expect(find.byType(ShaderMask), findsNothing);
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: KonniShimmer(
                child: Column(
                  children: [
                    OrderHistorySkeleton(),
                    OrderHistorySkeleton(),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 200));
        // Both cards reuse the single parent KonniShimmer controller.
        expect(find.byType(KonniShimmer), findsOneWidget);
        expect(find.byType(OrderHistorySkeleton), findsNWidgets(2));
        expect(tester.takeException(), isNull);

        // Standalone OrderHistorySkeleton wraps itself in KonniShimmer.
        await tester.pumpWidget(
          const MaterialApp(home: Scaffold(body: OrderHistorySkeleton())),
        );
        await tester.pump(const Duration(milliseconds: 120));
        expect(find.byType(KonniShimmer), findsOneWidget);
        expect(tester.takeException(), isNull);

        // ShimmerBox respects TickerMode.
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: TickerMode(
                enabled: false,
                child: SizedBox(
                  width: 80,
                  height: 80,
                  child: ShimmerBox(),
                ),
              ),
            ),
          ),
        );
        expect(tester.hasRunningAnimations, isFalse);
      }
    });

    testWidgets(
        'PolicyPage, AddressBookPage, PromotionsPage, FavoritesPage & CatalogPage wire KonniShimmer skeletons cleanly',
        (tester) async {
      // PolicyPage skeleton
      final policyGate = Completer<dynamic>();
      await tester.pumpWidget(
        MaterialApp(
          theme: buildKonniTheme(),
          home: PolicyPage(future: policyGate.future),
        ),
      );
      await tester.pump();
      expect(find.byType(KonniShimmer), findsOneWidget);
      policyGate.complete({'policies': []});
      await tester.pumpAndSettle();
      expect(find.byType(KonniShimmer), findsNothing);

      // PromotionsPage skeleton
      final promoGate = Completer<void>();
      final promoShop = Shop(
        StoreApi(
          base: 'https://promo.invalid',
          client: MockClient((_) async {
            await promoGate.future;
            return _jsonRes(_cartCatalog());
          }),
        ),
      );
      unawaited(promoShop.initialize());
      await tester.pump();
      await tester.pumpWidget(
        MaterialApp(
          theme: buildKonniTheme(),
          home: PromotionsPage(shop: promoShop),
        ),
      );
      await tester.pump();
      expect(find.byType(KonniShimmer), findsOneWidget);
      promoGate.complete();
      await tester.pumpAndSettle();
      expect(find.byType(KonniShimmer), findsNothing);

      // AddressBookPage skeleton
      final addrGate = Completer<http.Response>();
      final addrShop = await _makeShop(
        _cartCatalog(),
        handler: (req) async {
          if (req.url.path == '/api/v1/sessions/bootstrap') {
            return _jsonRes({'sessionToken': 'sess-addr-test'});
          }
          if (req.url.path == '/api/v1/member/addresses') {
            return addrGate.future;
          }
          return _jsonRes(_cartCatalog());
        },
      );
      addrShop.memberCustomer = {
        'id': 'cust-buyer',
        'fullName': 'Mẹ Bắp',
        'phone': '0906500104',
      };
      await tester.pumpWidget(
        MaterialApp(
          theme: buildKonniTheme(),
          home: AddressBookPage(shop: addrShop),
        ),
      );
      await tester.pump();
      expect(find.byType(KonniShimmer), findsOneWidget);
      addrGate.complete(_jsonRes({'addresses': []}));
      await tester.pumpAndSettle();
      expect(find.byType(KonniShimmer), findsNothing);

      // FavoritesPage skeleton
      final favGate = Completer<void>();
      final favShop = Shop(
        StoreApi(
          base: 'https://fav.invalid',
          client: MockClient((_) async {
            await favGate.future;
            return _jsonRes(_cartCatalog());
          }),
        ),
      );
      unawaited(favShop.initialize());
      await tester.pump();
      await tester.pumpWidget(
        MaterialApp(
          theme: buildKonniTheme(),
          home: FavoritesPage(shop: favShop),
        ),
      );
      await tester.pump();
      expect(find.byType(KonniShimmer), findsOneWidget);
      favGate.complete();
      await tester.pumpAndSettle();
      expect(find.byType(KonniShimmer), findsNothing);

      // CatalogPage cold browse skeleton (products empty + paginated browse loading)
      final browseGate = Completer<http.Response>();
      final browseShop = await _makeShop(
        {
          'catalogSchemaVersion': 2,
          'branch': {'id': 'konni-main', 'acceptingNewOrders': true},
          'catalogPagination': {'supported': true},
          'products': const [],
        },
        handler: (req) async {
          if (req.url.path.contains('/products/browse')) {
            return browseGate.future;
          }
          return _jsonRes({
            'catalogSchemaVersion': 2,
            'branch': {'id': 'konni-main', 'acceptingNewOrders': true},
            'catalogPagination': {'supported': true},
            'products': const [],
          });
        },
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: buildKonniTheme(),
          home: Scaffold(
            body: CatalogPage(shop: browseShop, state: CatalogBrowseState()),
          ),
        ),
      );
      await tester.pump();
      expect(find.bySemanticsLabel('Đang tải danh sách sản phẩm'), findsOneWidget);
      expect(find.byType(KonniShimmer), findsOneWidget);
      browseGate.complete(_jsonRes({
        'items': const [],
        'total': 0,
        'hasMore': false,
        'nextOffset': null,
      }));
      await tester.pumpAndSettle();
      expect(find.byType(KonniShimmer), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('Phase 3.2: Cart Rubber-band Swipe-to-Reveal Delete', () {
    testWidgets(
        'Swipe left reveals >=44x44 crimson trash pill, caps overscroll, deletes with Hoàn tác restoring qty, and keeps inline close button',
        (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final shop = await _makeShop(_cartCatalog(), cart: {'p1': 2, 'p2': 1});
      await tester.pumpWidget(
        MaterialApp(
          theme: buildKonniTheme(),
          home: CartRoute(shop: shop),
        ),
      );
      await tester.pumpAndSettle();

      // Hidden initially.
      expect(find.byKey(const Key('cart-swipe-delete-p1')), findsNothing);
      expect(find.byTooltip('Bỏ Sữa Meiji số 0 nội địa Nhật 800g'), findsOneWidget);

      final rowFinder = find.byKey(const ValueKey('cart-row-p1'));
      final gesture = await tester.startGesture(tester.getCenter(rowFinder));
      // Multi-step left drag triggers start + updates with rubber-band cap.
      await gesture.moveBy(const Offset(-30, 0));
      await tester.pump();
      await gesture.moveBy(const Offset(-190, 0));
      await tester.pump();

      final pillFinder = find.byKey(const Key('cart-swipe-delete-p1'));
      expect(pillFinder, findsOneWidget);
      final pillRect = tester.getRect(pillFinder);
      expect(pillRect.width, greaterThanOrEqualTo(44));
      expect(pillRect.height, greaterThanOrEqualTo(44));

      // Verify rubber-band resistance kept foreground displacement well below raw 220px.
      final fgTransform = tester
          .widgetList<Transform>(find.descendant(
            of: rowFinder,
            matching: find.byType(Transform),
          ))
          .map((t) => t.transform.storage[12])
          .reduce((a, b) => a < b ? a : b);
      expect(fgTransform, greaterThan(-120.0));
      expect(fgTransform, lessThan(-76.0));

      await gesture.up();
      await tester.pumpAndSettle();

      // Tap revealed crimson pill -> removes item and shows Hoàn tác toast.
      await tester.tap(pillFinder);
      await tester.pump(const Duration(milliseconds: 300));
      expect(shop.cart.containsKey('p1'), isFalse);
      expect(find.text('Hoàn tác'), findsOneWidget);

      // Tap Hoàn tác -> restores exact previous quantity (2).
      await tester.tap(find.text('Hoàn tác'));
      await tester.pumpAndSettle();
      expect(shop.cart['p1'], 2);
      expect(find.byKey(const Key('cart-swipe-delete-p1')), findsNothing);

      // Inline close button fallback still deletes with undo toast.
      await tester.tap(find.byTooltip('Bỏ Bỉm Merries nội địa Nhật size M'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(shop.cart.containsKey('p2'), isFalse);
      expect(find.text('Hoàn tác'), findsOneWidget);
      // Dismiss toast cleanly before test ends.
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'Opening second row closes first; vertical scroll closes open row; tapping open foreground closes without navigating',
        (tester) async {
      final shop = await _makeShop(_cartCatalog(), cart: {'p1': 1, 'p2': 1});
      await tester.pumpWidget(
        MaterialApp(
          theme: buildKonniTheme(),
          home: CartRoute(shop: shop),
        ),
      );
      await tester.pumpAndSettle();

      // Open row 1.
      await tester.drag(
        find.byKey(const ValueKey('cart-row-p1')),
        const Offset(-90, 0),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('cart-swipe-delete-p1')), findsOneWidget);

      // Open row 2 -> closes row 1.
      await tester.drag(
        find.byKey(const ValueKey('cart-row-p2')),
        const Offset(-90, 0),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('cart-swipe-delete-p1')), findsNothing);
      expect(find.byKey(const Key('cart-swipe-delete-p2')), findsOneWidget);

      // Tap open foreground on row 2 -> closes it without opening ProductPage.
      final row2Rect = tester.getRect(find.byKey(const ValueKey('cart-row-p2')));
      await tester.tapAt(Offset(row2Rect.left + 90, row2Rect.center.dy));
      await tester.pumpAndSettle();
      expect(find.byType(ProductPage), findsNothing);
      expect(find.byKey(const Key('cart-swipe-delete-p2')), findsNothing);

      // Open row 1 again, then scroll vertically -> closes row 1.
      await tester.drag(
        find.byKey(const ValueKey('cart-row-p1')),
        const Offset(-90, 0),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('cart-swipe-delete-p1')), findsOneWidget);

      await tester.drag(find.byType(ListView).first, const Offset(0, -140));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('cart-swipe-delete-p1')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'Swipe on cart row inside RetainedTabView claims horizontal gesture without switching tabs; right swipe on closed row does not claim',
        (tester) async {
      final shop = await _makeShop(_cartCatalog(), cart: {'p1': 1});
      var selectedTab = 1;
      var claimedCount = 0;

      await tester.pumpWidget(
        MaterialApp(
          theme: buildKonniTheme(),
          home: StatefulBuilder(
            builder: (context, setState) => Scaffold(
              body: NotificationListener<KonniHorizontalGestureNotification>(
                onNotification: (_) {
                  claimedCount++;
                  return false;
                },
                child: RetainedTabView(
                  index: selectedTab,
                  onIndexChanged: (next) => setState(() => selectedTab = next),
                  children: [
                    const Center(child: Text('Tab Catalog')),
                    CartPage(shop: shop, browse: () {}),
                    const Center(child: Text('Tab Orders')),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Left swipe on cart row reveals delete and stays on Cart tab (index 1).
      await tester.drag(
        find.byKey(const ValueKey('cart-row-p1')),
        const Offset(-95, 0),
      );
      await tester.pumpAndSettle();
      expect(selectedTab, 1);
      expect(find.byKey(const Key('cart-swipe-delete-p1')), findsOneWidget);

      // Right swipe to close stays on Cart tab.
      await tester.drag(
        find.byKey(const ValueKey('cart-row-p1')),
        const Offset(95, 0),
      );
      await tester.pumpAndSettle();
      expect(selectedTab, 1);
      expect(find.byKey(const Key('cart-swipe-delete-p1')), findsNothing);

      // Direct notification probe on closed row dragged right: should not claim.
      claimedCount = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildKonniTheme(),
          home: NotificationListener<KonniHorizontalGestureNotification>(
            onNotification: (_) {
              claimedCount++;
              return true;
            },
            child: CartRoute(shop: shop),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.drag(
        find.byKey(const ValueKey('cart-row-p1')),
        const Offset(80, 0),
      );
      await tester.pumpAndSettle();
      expect(claimedCount, 0);

      await tester.drag(
        find.byKey(const ValueKey('cart-row-p1')),
        const Offset(-80, 0),
      );
      await tester.pumpAndSettle();
      expect(claimedCount, greaterThan(0));
    });

    testWidgets(
        'Checkout lock disables swipe-to-reveal and auto-closes open row; discontinued line supports safe undo; 320px/200% fits cleanly',
        (tester) async {
      tester.view.physicalSize = const Size(320, 740);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final shop = await _makeShop(
        _cartCatalog(),
        cart: {'p1': 1, 'gone-sku': 2},
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: buildKonniTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              disableAnimations: true,
              textScaler: const TextScaler.linear(2),
            ),
            child: child!,
          ),
          home: CartRoute(shop: shop),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // Under disableAnimations, swipe snaps open immediately with no overflow.
      expect(shop.cart, {'p1': 1, 'gone-sku': 2});
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('cart-row-p1')),
        120,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.byKey(const ValueKey('cart-row-p1')));
      await tester.pump();
      final p1Rect0 = tester.getRect(find.byKey(const ValueKey('cart-row-p1')));
      final dragY0 = p1Rect0.center.dy.clamp(120.0, 620.0);
      await tester.dragFrom(
        Offset(p1Rect0.center.dx, dragY0),
        const Offset(-95, 0),
      );
      await tester.pump();
      expect(find.byKey(const Key('cart-swipe-delete-p1')), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Locking checkout auto-closes open row and blocks subsequent swipes.
      shop.pending = {'idempotencyKey': 'k-lock'};
      shop.notifyListeners();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('cart-swipe-delete-p1')), findsNothing);

      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('cart-row-p1')),
        120,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.byKey(const ValueKey('cart-row-p1')));
      await tester.pump();
      final p1Rect1 = tester.getRect(find.byKey(const ValueKey('cart-row-p1')));
      final dragY1 = p1Rect1.center.dy.clamp(120.0, 620.0);
      await tester.dragFrom(
        Offset(p1Rect1.center.dx, dragY1),
        const Offset(-110, 0),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('cart-swipe-delete-p1')), findsNothing);

      // Unlock and verify discontinued SKU swipe delete omits broken Hoàn tác button.
      shop.pending = null;
      shop.notifyListeners();
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('cart-row-gone-sku')),
        120,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.byKey(const ValueKey('cart-row-gone-sku')));
      await tester.pump();
      final goneRect =
          tester.getRect(find.byKey(const ValueKey('cart-row-gone-sku')));
      await tester.dragFrom(
        Offset(goneRect.center.dx, goneRect.center.dy.clamp(120.0, 620.0)),
        const Offset(-95, 0),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('cart-swipe-delete-gone-sku')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(shop.cart.containsKey('gone-sku'), isFalse);
      expect(find.text('Hoàn tác'), findsNothing);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  group('Phase 3.3: Home Scroll-Linked Header & Scroll-to-Top Pill', () {
    testWidgets(
        'Preserves exact search label, fades greeting smoothly with FadeTransition (zero Opacity), shows pill past 360px clearing bottom inset, and scrolls to top',
        (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const simulatedNavInset = 82.0;
      final shop = await _makeShop(_homeCatalog());
      await tester.pumpWidget(
        MaterialApp(
          theme: buildKonniTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              padding: const EdgeInsets.only(bottom: simulatedNavInset),
            ),
            child: child!,
          ),
          home: Scaffold(
            body: HomePage(
              shop: shop,
              onBrowse: ({String categoryId = '', bool offers = false}) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Tìm tên, thương hiệu hoặc quy cách'), findsOneWidget);
      expect(find.byType(Opacity), findsNothing);
      expect(find.byKey(const Key('home-scroll-to-top')), findsNothing);

      // Scroll slightly (28px): greeting fades without shifting height or using Opacity.
      final scrollable = find.byType(Scrollable).first;
      await tester.drag(scrollable, const Offset(0, -28));
      await tester.pump();
      expect(find.byType(Opacity), findsNothing);
      final greetingFade = tester.widget<FadeTransition>(
        find.ancestor(
          of: find.text('Hôm nay tìm gì cho gia đình?'),
          matching: find.byType(FadeTransition),
        ).first,
      );
      expect(greetingFade.opacity.value, lessThan(1.0));
      expect(greetingFade.opacity.value, greaterThan(0.0));

      // Scroll well past 360px -> floating Lên đầu trang pill appears above bottom inset.
      await tester.drag(scrollable, const Offset(0, -560));
      await tester.pumpAndSettle();

      final pillFinder = find.byKey(const Key('home-scroll-to-top'));
      expect(pillFinder, findsOneWidget);
      final pillRect = tester.getRect(pillFinder);
      expect(pillRect.height, greaterThanOrEqualTo(44));
      expect(pillRect.width, greaterThanOrEqualTo(44));
      expect(pillRect.bottom, lessThanOrEqualTo(844.0 - simulatedNavInset));

      // Tap pill -> scrolls smoothly back to offset 0 and hides pill.
      await tester.tap(pillFinder);
      await tester.pumpAndSettle();
      final pos = tester.state<ScrollableState>(scrollable).position;
      expect(pos.pixels, closeTo(0.0, 0.5));
      expect(find.byKey(const Key('home-scroll-to-top')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'HomePage honors disableAnimations (jumpTo 0, static greeting) and fits 320px at 200% text scaling even when scrolled past 400px',
        (tester) async {
      tester.view.physicalSize = const Size(320, 740);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final shop = await _makeShop(_homeCatalog());
      await tester.pumpWidget(
        MaterialApp(
          theme: buildKonniTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              disableAnimations: true,
              textScaler: const TextScaler.linear(2),
              padding: const EdgeInsets.only(bottom: 78),
            ),
            child: child!,
          ),
          home: Scaffold(
            body: HomePage(
              shop: shop,
              onBrowse: ({String categoryId = '', bool offers = false}) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final scrollable = find.byType(Scrollable).first;
      await tester.drag(scrollable, const Offset(0, -560));
      await tester.pump();
      final pillFinder = find.byKey(const Key('home-scroll-to-top'));
      expect(pillFinder, findsOneWidget);
      final pillRect = tester.getRect(pillFinder);
      expect(pillRect.height, greaterThanOrEqualTo(44));
      expect(pillRect.width, greaterThanOrEqualTo(44));
      expect(tester.takeException(), isNull);

      // Instant jump back to top under disableAnimations.
      await tester.tap(pillFinder);
      await tester.pump();
      final pos = tester.state<ScrollableState>(scrollable).position;
      expect(pos.pixels, closeTo(0.0, 0.5));
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'HomePage cmsChanged banner stacks cleanly below Lên đầu trang pill with zero overlap/overflow at 390px/100% and 320px/200%',
        (tester) async {
      for (final cfg in [
        (size: const Size(390, 844), scale: 1.0),
        (size: const Size(320, 740), scale: 2.0),
      ]) {
        tester.view.physicalSize = cfg.size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        var heroVersion = 1;
        Json cmsCatalog() => {
              ..._homeCatalog(),
              'cms': {
                'content_json': {
                  'heroEyebrow': 'Siêu thị Nhật Bản',
                  'heroTitle': 'Nội dung phiên bản $heroVersion',
                  'heroSubtitle': 'Giao nhanh trong ngày tại Cam Ranh',
                  'banners': [
                    {
                      'id': 'b1',
                      'title': 'Tuần lễ Mẹ & Bé',
                      'subtitle': 'Ưu đãi sữa bỉm Nhật',
                      'active': true,
                      'target': 'sale',
                    },
                  ],
                },
              },
            };

        final shop = await _makeShop(
          cmsCatalog(),
          handler: (_) async => _jsonRes(cmsCatalog()),
        );
        await tester.pumpWidget(
          MaterialApp(
            theme: buildKonniTheme(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                padding: const EdgeInsets.only(bottom: 78),
                textScaler: TextScaler.linear(cfg.scale),
              ),
              child: child!,
            ),
            home: Scaffold(
              body: ListenableBuilder(
                listenable: shop,
                builder: (_, __) => HomePage(
                  shop: shop,
                  onBrowse: ({String categoryId = '', bool offers = false}) {},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        heroVersion = 2;
        await shop.refresh();
        await tester.pumpAndSettle();

        await tester.drag(find.byType(Scrollable).first, const Offset(0, -560));
        await tester.pumpAndSettle();

        final pillRect =
            tester.getRect(find.byKey(const Key('home-scroll-to-top')));
        final cmsRect = tester.getRect(
          find
              .ancestor(
                of: find.text('Trang chủ có nội dung mới.'),
                matching: find.byType(Material),
              )
              .first,
        );
        expect(pillRect.overlaps(cmsRect), isFalse);
        expect(cmsRect.top - pillRect.bottom, greaterThanOrEqualTo(10.0));
        expect(cmsRect.bottom, lessThanOrEqualTo(cfg.size.height - 78.0));
        expect(tester.takeException(), isNull);
      }
    });
  });

  group('Phase 3 Regressions (review fixes)', () {
    testWidgets(
        'PromotionsSkeleton fits 320px without overflow, HomeSkeletonLoader respects declared bar widths, and KonniShimmer updates duration live',
        (tester) async {
      tester.view.physicalSize = const Size(320, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final promoGate = Completer<void>();
      final promoShop = Shop(
        StoreApi(
          base: 'https://promo320.invalid',
          client: MockClient((_) async {
            await promoGate.future;
            return _jsonRes(_cartCatalog());
          }),
        ),
      );
      unawaited(promoShop.initialize());
      await tester.pump();
      await tester.pumpWidget(
        MaterialApp(
          theme: buildKonniTheme(),
          home: PromotionsPage(shop: promoShop),
        ),
      );
      await tester.pump();
      expect(find.byType(KonniShimmer), findsOneWidget);
      expect(tester.takeException(), isNull);
      promoGate.complete();
      await tester.pumpAndSettle();

      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: HomeSkeletonLoader())),
      );
      await tester.pump();
      final greetingBox =
          find.byType(KonniSkeletonBox).evaluate().first.widget;
      final greetingRect = tester.getRect(find.byWidget(greetingBox));
      expect(greetingRect.width, closeTo(210.0, 0.5));
      expect(tester.takeException(), isNull);

      // Updating duration on an active KonniShimmer restarts cleanly.
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: KonniShimmer(
              duration: Duration(milliseconds: 1450),
              child: KonniSkeletonBox(
                key: Key('sk-dur'),
                width: 100,
                height: 20,
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: KonniShimmer(
              duration: Duration(milliseconds: 600),
              child: KonniSkeletonBox(
                key: Key('sk-dur'),
                width: 100,
                height: 20,
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 180));
      expect(tester.hasRunningAnimations, isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'Cart swipe has zero dead-zone after right overshoot, closes when tapping another row inline delete, survives deleting last item with Hoàn tác, and yields right swipe on closed row to RetainedTabView PageView',
        (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final shop = await _makeShop(_cartCatalog(), cart: {'p1': 2, 'p2': 1});
      await tester.pumpWidget(
        MaterialApp(
          theme: buildKonniTheme(),
          home: CartRoute(shop: shop),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Overshoot right past 0 then drag left again: zero dead-zone.
      final p1Row = find.byKey(const ValueKey('cart-row-p1'));
      final g = await tester.startGesture(tester.getCenter(p1Row));
      await g.moveBy(const Offset(-25, 0));
      await tester.pump();
      await g.moveBy(const Offset(-80, 0));
      await tester.pump();
      await g.moveBy(const Offset(180, 0));
      await tester.pump();
      await g.moveBy(const Offset(-50, 0));
      await tester.pump();
      final dx = tester
          .widgetList<Transform>(
            find.descendant(of: p1Row, matching: find.byType(Transform)),
          )
          .map((t) => t.transform.storage[12])
          .reduce((a, b) => a < b ? a : b);
      expect(dx, closeTo(-50.0, 0.5));
      await g.up();
      await tester.pumpAndSettle();

      // 2. Open p1, tap p2 inline close -> closes p1 AND deletes p2 cleanly.
      await tester.drag(p1Row, const Offset(-95, 0));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('cart-swipe-delete-p1')), findsOneWidget);
      await tester.tap(find.byTooltip('Bỏ Bỉm Merries nội địa Nhật size M'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 280));
      expect(shop.cart.containsKey('p2'), isFalse);
      expect(find.byKey(const Key('cart-swipe-delete-p1')), findsNothing);
      await tester.pumpAndSettle();

      // 3. Delete the LAST remaining item via swipe pill -> Hoàn tác survives empty-cart switch & restores qty 2.
      await tester.drag(p1Row, const Offset(-95, 0));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('cart-swipe-delete-p1')));
      await tester.pump(const Duration(milliseconds: 250));
      expect(shop.cart, isEmpty);
      expect(find.text('Hoàn tác'), findsOneWidget);
      await tester.tap(find.text('Hoàn tác'));
      await tester.pumpAndSettle();
      expect(shop.cart, {'p1': 2});

      // 4. Right-swipe on closed cart row inside RetainedTabView yields interactively to PageView.
      var selectedTab = 1;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildKonniTheme(),
          home: StatefulBuilder(
            builder: (context, setState) => Scaffold(
              body: RetainedTabView(
                index: selectedTab,
                onIndexChanged: (next) => setState(() => selectedTab = next),
                children: [
                  const Center(child: Text('Tab Catalog')),
                  CartPage(shop: shop, browse: () {}),
                  const Center(child: Text('Tab Orders')),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final closedRow = find.byKey(const ValueKey('cart-row-p1'));
      final rg = await tester.startGesture(tester.getCenter(closedRow));
      await rg.moveBy(const Offset(24, 0));
      await tester.pump();
      await rg.moveBy(const Offset(120, 0));
      await tester.pump();
      final midPixels =
          tester.state<ScrollableState>(find.byType(Scrollable).first).position.pixels;
      expect(midPixels, lessThan(390.0));
      await rg.up();
      await tester.pumpAndSettle();
      expect(selectedTab, 0);
      expect(tester.takeException(), isNull);
    });
  });
}
