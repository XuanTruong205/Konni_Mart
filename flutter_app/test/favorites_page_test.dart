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
import 'package:konni_mart/catalog.dart';
import 'package:konni_mart/konni_theme.dart';
import 'package:konni_mart/shop.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<Shop> _createShop({
  List<Map<String, Object?>>? products,
  List<String> initialFavorites = const [],
  List<String> backInStockIds = const [],
  Completer<void>? gate,
  bool Function()? shouldFail,
}) async {
  SharedPreferences.setMockInitialValues({
    if (initialFavorites.isNotEmpty) 'konni.favorites': initialFavorites,
    if (backInStockIds.isNotEmpty)
      'konni.back-in-stock-favorites': backInStockIds,
  });
  FlutterSecureStorage.setMockInitialValues({});
  final list = products ??
      [
        {
          'id': 'p-sale-in',
          'name': 'Sữa Meiji số 0 nội địa Nhật 800g',
          'brand': 'Meiji',
          'price_vnd': 520000,
          'compare_at_price_vnd': 590000,
          'unit_label': 'Lon',
          'stock': 8,
          'sold_count': 42,
        },
        {
          'id': 'p-reg-in',
          'name': 'Bỉm Merries dán size S 82 miếng',
          'brand': 'Merries',
          'price_vnd': 365000,
          'compare_at_price_vnd': 365000,
          'unit_label': 'Bịch',
          'stock': 5,
          'sold_count': 20,
        },
        {
          'id': 'p-oos-sale',
          'name': 'Nước rửa bình Arau Baby túi refill 450ml',
          'brand': 'Arau',
          'price_vnd': 115000,
          'compare_at_price_vnd': 139000,
          'unit_label': 'Túi',
          'stock': 0,
          'sold_count': 15,
        },
        {
          'id': 'p-unpurchasable',
          'name': 'Bột ăn dặm Wakodo vị bí đỏ',
          'brand': 'Wakodo',
          'price_vnd': 89000,
          'compare_at_price_vnd': 89000,
          'unit_label': 'Hộp',
          'stock': 3,
          'purchasable': false,
          'purchaseEligibility': {'purchasable': false},
        },
        {
          'id': 'p-suggest-1',
          'name': 'Kem dưỡng ẩm Pigeon Nhật Bản 50g',
          'brand': 'Pigeon',
          'price_vnd': 168000,
          'compare_at_price_vnd': 195000,
          'unit_label': 'Tuýp',
          'stock': 12,
          'sold_count': 60,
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
          'products': list,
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
  const artifacts = String.fromEnvironment('KONNI_FAV_ARTIFACTS');
  if (artifacts.isEmpty) return;
  await tester.runAsync(() async {
    await Directory(artifacts).create(recursive: true);
    final boundary =
        key.currentContext!.findRenderObject() as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 2);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    await File('$artifacts/$filename')
        .writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

ThemeData _testTheme() {
  final base = buildKonniTheme();
  return base.copyWith(
    textTheme: base.textTheme.apply(fontFamily: 'Roboto'),
    appBarTheme: base.appBarTheme.copyWith(
      titleTextStyle:
          base.appBarTheme.titleTextStyle?.copyWith(fontFamily: 'Roboto'),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: base.filledButtonTheme.style?.copyWith(
        textStyle: const WidgetStatePropertyAll(TextStyle(
          fontFamily: 'Roboto',
          fontSize: 14,
          fontWeight: FontWeight.w600,
        )),
      ),
    ),
  );
}

void main() {
  setUpAll(() async {
    for (final pair in [
      ('Roboto', 'C:/Windows/Fonts/segoeui.ttf'),
      (
        'MaterialIcons',
        'D:/MyProjects/Konni_Flutter_Tools/flutter/bin/cache/artifacts/material_fonts/materialicons-regular.otf',
      ),
    ]) {
      final file = File(pair.$2);
      if (!file.existsSync()) continue;
      await (FontLoader(pair.$1)
            ..addFont(file.readAsBytes().then(ByteData.sublistView)))
          .load();
    }
  });

  testWidgets('empty state shows frameless canvas, pill CTA, and real suggestions',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final shop = await _createShop();
    final captureKey = GlobalKey();
    var popped = false;

    await tester.pumpWidget(MaterialApp(
      theme: _testTheme(),
      builder: (_, child) => DefaultTextStyle.merge(
        style: const TextStyle(fontFamily: 'Roboto'),
        child: child!,
      ),
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async {
              await Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) => RepaintBoundary(
                    key: captureKey,
                    child: FavoritesPage(shop: shop),
                  ),
                ),
              );
              popped = true;
            },
            child: const Text('Mở yêu thích'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('Mở yêu thích'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold).last);
    expect(scaffold.backgroundColor, KonniColors.canvas);
    final appBar = tester.widget<AppBar>(find.byType(AppBar));
    expect(appBar.bottom, isNull);
    expect(appBar.elevation, 0);
    expect(appBar.titleSpacing, 4);

    expect(find.text('Sản phẩm yêu thích'), findsOneWidget);
    expect(find.text('Chưa có sản phẩm yêu thích'), findsOneWidget);
    expect(find.text('Tiếp tục mua sắm'), findsOneWidget);
    expect(find.text('Gợi ý cho mẹ & bé'), findsOneWidget);
    expect(find.text('Kem dưỡng ẩm Pigeon Nhật Bản 50g'), findsOneWidget);
    expect(find.text('Nước rửa bình Arau Baby túi refill 450ml'), findsNothing);
    expect(find.text('Bột ăn dặm Wakodo vị bí đỏ'), findsNothing);

    final ctaSize =
        tester.getSize(find.byKey(const Key('favorites-continue-shopping')));
    expect(ctaSize.height, greaterThanOrEqualTo(48));

    await _captureIfRequested(tester, captureKey, 'favorites-empty-390.png');

    await tester.tap(find.byKey(const Key('favorites-continue-shopping')));
    await tester.pumpAndSettle();
    expect(popped, isTrue);
  });

  testWidgets('stale favorites can be cleared cleanly', (tester) async {
    final shop = await _createShop(initialFavorites: ['removed-sku']);

    await tester.pumpWidget(MaterialApp(
      theme: _testTheme(),
      home: FavoritesPage(shop: shop),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Chưa có sản phẩm yêu thích'), findsOneWidget);
    expect(find.byKey(const Key('favorites-clear-stale')), findsOneWidget);

    await tester.tap(find.byKey(const Key('favorites-clear-stale')));
    await tester.pumpAndSettle();
    expect(find.text('Xóa tất cả yêu thích?'), findsOneWidget);
    await tester.tap(find.text('Xóa hết'));
    await tester.pumpAndSettle();

    expect(shop.favorites, isEmpty);
    expect(find.byKey(const Key('favorites-clear-stale')), findsNothing);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList('konni.favorites'), isNull);
  });

  testWidgets('filter pills, empty-filter reset, back-in-stock badge, and clear-all dialog',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final shop = await _createShop(
      initialFavorites: ['p-sale-in', 'p-reg-in', 'p-oos-sale', 'p-unpurchasable'],
      backInStockIds: ['p-reg-in'],
    );
    final captureKey = GlobalKey();

    await tester.pumpWidget(MaterialApp(
      theme: _testTheme(),
      builder: (_, child) => DefaultTextStyle.merge(
        style: const TextStyle(fontFamily: 'Roboto'),
        child: child!,
      ),
      home: RepaintBoundary(
        key: captureKey,
        child: FavoritesPage(shop: shop),
      ),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final rootAppBar = tester.widget<AppBar>(find.byType(AppBar));
    expect(rootAppBar.titleSpacing, 16);

    expect(find.text('1 có hàng lại'), findsOneWidget);
    expect(find.byKey(const Key('favorites-clear-all')), findsOneWidget);

    // Minimum 44dp touch targets including favorite remove hearts
    expect(
      tester.getSize(find.byKey(const Key('favorites-clear-all'))).height,
      greaterThanOrEqualTo(44),
    );
    final heartSize =
        tester.getSize(find.byKey(const ValueKey('favorite-toggle-p-sale-in')));
    expect(heartSize.width, greaterThanOrEqualTo(44));
    expect(heartSize.height, greaterThanOrEqualTo(44));
    for (final name in ['all', 'inStock', 'onSale']) {
      expect(
        tester.getSize(find.byKey(Key('favorites-filter-$name'))).height,
        greaterThanOrEqualTo(44),
      );
    }

    await _captureIfRequested(tester, captureKey, 'favorites-populated-390.png');

    // Filter: Còn hàng -> excludes OOS and unpurchasable
    await tester.tap(find.byKey(const Key('favorites-filter-inStock')));
    await tester.pumpAndSettle();
    expect(find.text('Sữa Meiji số 0 nội địa Nhật 800g'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Bỉm Merries dán size S 82 miếng'),
      160,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Bỉm Merries dán size S 82 miếng'), findsOneWidget);
    expect(find.text('Nước rửa bình Arau Baby túi refill 450ml'), findsNothing);
    expect(find.text('Bột ăn dặm Wakodo vị bí đỏ'), findsNothing);

    // Filter: Đang giảm giá -> only discounted items
    await tester.ensureVisible(find.byKey(const Key('favorites-filter-onSale')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('favorites-filter-onSale')));
    await tester.pumpAndSettle();
    expect(find.text('Sữa Meiji số 0 nội địa Nhật 800g'), findsOneWidget);
    expect(find.text('Nước rửa bình Arau Baby túi refill 450ml'), findsOneWidget);
    expect(find.text('Bỉm Merries dán size S 82 miếng'), findsNothing);

    // Unfavorite both sale items -> triggers empty-filter feedback
    await shop.toggleFavorite('p-sale-in');
    await shop.toggleFavorite('p-oos-sale');
    await tester.pumpAndSettle();

    expect(find.text('Chưa có sản phẩm đang giảm giá'), findsOneWidget);
    expect(find.byKey(const Key('favorites-reset-filter')), findsOneWidget);

    // Reset filter back to all
    await tester.tap(find.byKey(const Key('favorites-reset-filter')));
    await tester.pumpAndSettle();
    expect(find.text('Bỉm Merries dán size S 82 miếng'), findsOneWidget);

    // Clear all: cancel keeps items
    await tester.tap(find.byKey(const Key('favorites-clear-all')));
    await tester.pumpAndSettle();
    expect(find.text('Xóa tất cả yêu thích?'), findsOneWidget);
    await tester.tap(find.text('Giữ lại'));
    await tester.pumpAndSettle();
    expect(shop.favorites.length, 2);

    // Clear all: confirm clears everything and shows empty state
    await tester.tap(find.byKey(const Key('favorites-clear-all')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xóa hết').last);
    await tester.pumpAndSettle();
    expect(shop.favorites, isEmpty);
    expect(find.text('Chưa có sản phẩm yêu thích'), findsOneWidget);
    expect(find.text('Gợi ý cho mẹ & bé'), findsOneWidget);
  });

  for (final scenario in [
    (width: 320.0, height: 700.0, scale: 1.0, reduce: false, name: '320-1x'),
    (width: 390.0, height: 844.0, scale: 1.0, reduce: false, name: '390-1x'),
    (width: 320.0, height: 700.0, scale: 2.0, reduce: true, name: '320-2x'),
  ]) {
    testWidgets('responsive & no overflow (${scenario.name})', (tester) async {
      tester.view.physicalSize = Size(scenario.width, scenario.height);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final shop = await _createShop(
        initialFavorites: ['p-sale-in', 'p-reg-in', 'p-oos-sale'],
        backInStockIds: ['p-reg-in'],
      );
      final captureKey = GlobalKey();

      await tester.pumpWidget(MaterialApp(
        theme: _testTheme(),
        builder: (context, child) => DefaultTextStyle.merge(
          style: const TextStyle(fontFamily: 'Roboto'),
          child: MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(scenario.scale),
              disableAnimations: scenario.reduce,
            ),
            child: child!,
          ),
        ),
        home: RepaintBoundary(
          key: captureKey,
          child: FavoritesPage(shop: shop),
        ),
      ));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      if (scenario.name == '320-2x') {
        await _captureIfRequested(
          tester,
          captureKey,
          'favorites-populated-320-2x.png',
        );
      }

      // Also verify empty state at the same viewport/scale
      await shop.clearFavorites();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('empty-filter state handles 320px and 200% text scaling',
      (tester) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final shop = await _createShop(initialFavorites: ['p-reg-in']);
    await tester.pumpWidget(MaterialApp(
      theme: _testTheme(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: const TextScaler.linear(2.0),
          disableAnimations: true,
        ),
        child: child!,
      ),
      home: FavoritesPage(shop: shop),
    ));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const Key('favorites-filter-onSale')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('favorites-filter-onSale')));
    await tester.pumpAndSettle();
    expect(find.text('Chưa có sản phẩm đang giảm giá'), findsOneWidget);
    expect(find.byKey(const Key('favorites-reset-filter')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows skeleton loader while initial catalog is loading',
      (tester) async {
    final gate = Completer<void>();
    final shop = await _createShop(gate: gate);
    unawaited(shop.initialize());
    await tester.pump();

    await tester.pumpWidget(MaterialApp(
      theme: _testTheme(),
      home: FavoritesPage(shop: shop),
    ));
    await tester.pump();

    expect(find.text('Chưa có sản phẩm yêu thích'), findsNothing);
    expect(tester.takeException(), isNull);

    gate.complete();
    await tester.pumpAndSettle();
    expect(find.text('Chưa có sản phẩm yêu thích'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('initial catalog load error preserves saved favorites and retries cleanly',
      (tester) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    var fail = true;
    final shop = await _createShop(
      initialFavorites: ['p-sale-in', 'p-reg-in'],
      shouldFail: () => fail,
    );

    await tester.pumpWidget(MaterialApp(
      theme: _testTheme(),
      builder: (context, child) => DefaultTextStyle.merge(
        style: const TextStyle(fontFamily: 'Roboto'),
        child: MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: const TextScaler.linear(2.0),
            disableAnimations: true,
          ),
          child: child!,
        ),
      ),
      home: FavoritesPage(shop: shop),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Chưa tải được danh sách sản phẩm'), findsOneWidget);
    expect(find.text('Chưa có sản phẩm yêu thích'), findsNothing);
    expect(find.byKey(const Key('favorites-clear-stale')), findsNothing);
    expect(shop.favorites, containsAll(['p-sale-in', 'p-reg-in']));
    expect(
      tester.getSize(find.byKey(const Key('favorites-retry-load'))).height,
      greaterThanOrEqualTo(48),
    );
    expect(tester.takeException(), isNull);

    fail = false;
    await tester.tap(find.byKey(const Key('favorites-retry-load')));
    await tester.pumpAndSettle();

    expect(find.text('Chưa tải được danh sách sản phẩm'), findsNothing);
    expect(find.text('Sữa Meiji số 0 nội địa Nhật 800g'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Bỉm Merries dán size S 82 miếng'),
      160,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Bỉm Merries dán size S 82 miếng'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('refresh failure with cached catalog shows inline retry banner',
      (tester) async {
    var fail = false;
    final shop = await _createShop(
      initialFavorites: ['p-sale-in'],
      shouldFail: () => fail,
    );

    await tester.pumpWidget(MaterialApp(
      theme: _testTheme(),
      home: FavoritesPage(shop: shop),
    ));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('favorites-error-banner')), findsNothing);

    fail = true;
    await shop.refresh();
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('favorites-error-banner')), findsOneWidget);
    expect(find.text('Sữa Meiji số 0 nội địa Nhật 800g'), findsOneWidget);
    expect(tester.takeException(), isNull);

    fail = false;
    await tester.tap(find.byKey(const Key('favorites-banner-retry')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('favorites-error-banner')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('clear-all toast undo restores favorites and back-in-stock state',
      (tester) async {
    final shop = await _createShop(
      initialFavorites: ['p-sale-in', 'p-reg-in'],
      backInStockIds: ['p-reg-in'],
    );

    await tester.pumpWidget(MaterialApp(
      theme: _testTheme(),
      home: FavoritesPage(shop: shop),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('favorites-clear-all')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xóa hết').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(shop.favorites, isEmpty);
    expect(find.text('Hoàn tác'), findsOneWidget);

    await tester.tap(find.text('Hoàn tác'));
    await tester.pumpAndSettle();

    expect(shop.favorites, containsAll(['p-sale-in', 'p-reg-in']));
    expect(shop.backInStockFavoriteIds, contains('p-reg-in'));
    expect(find.text('1 có hàng lại'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getStringList('konni.favorites'),
      containsAll(['p-sale-in', 'p-reg-in']),
    );
    expect(
      prefs.getStringList('konni.back-in-stock-favorites'),
      contains('p-reg-in'),
    );
  });

  testWidgets('unfavoriting last item resets filter so next favorite is visible',
      (tester) async {
    final shop = await _createShop(initialFavorites: ['p-sale-in']);

    await tester.pumpWidget(MaterialApp(
      theme: _testTheme(),
      home: FavoritesPage(shop: shop),
    ));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const Key('favorites-filter-onSale')));
    await tester.tap(find.byKey(const Key('favorites-filter-onSale')));
    await tester.pumpAndSettle();
    expect(find.text('Sữa Meiji số 0 nội địa Nhật 800g'), findsOneWidget);

    await shop.toggleFavorite('p-sale-in');
    await tester.pumpAndSettle();
    expect(find.text('Chưa có sản phẩm yêu thích'), findsOneWidget);

    await shop.toggleFavorite('p-reg-in');
    await tester.pumpAndSettle();
    expect(find.text('Bỉm Merries dán size S 82 miếng'), findsOneWidget);
    expect(find.text('Chưa có sản phẩm đang giảm giá'), findsNothing);
  });

  testWidgets('back-in-stock badge excludes unpurchasable items', (tester) async {
    final shop = await _createShop(
      initialFavorites: ['p-unpurchasable'],
      backInStockIds: ['p-unpurchasable'],
    );

    await tester.pumpWidget(MaterialApp(
      theme: _testTheme(),
      home: FavoritesPage(shop: shop),
    ));
    await tester.pumpAndSettle();

    expect(find.text('1 có hàng lại'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
