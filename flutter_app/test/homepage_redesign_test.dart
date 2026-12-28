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
import 'package:konni_mart/main.dart';
import 'package:konni_mart/purchase_ui.dart';
import 'package:konni_mart/shop.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response _jsonReply(Object value, [int status = 200]) => http.Response(
      jsonEncode(value),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

Map<String, dynamic> _fullCatalog() => {
      'branch': {
        'id': 'konni-main',
        'name': 'KONNI MART Cam Ranh',
        'address': '35 Đường 22/8, Cam Ranh',
        'supportPhone': '0906 50 01 04',
        'acceptingNewOrders': true,
      },
      'cms': {
        'content_json': {
          'storeName': 'KONNI MART',
          'heroTitle': 'Hàng Nhật nội địa chính hãng',
          'heroSubtitle': 'Tuyển chọn từ Nhật Bản cho mẹ, bé & gia đình.',
          'banners': [
            {
              'id': 'b1',
              'title': 'Ưu đãi Sữa & Bỉm Nhật',
              'subtitle': 'Giảm đến 25% hôm nay',
              'target': 'sale',
              'active': true,
            },
            {
              'id': 'b2',
              'title': 'Combo Mẹ & Bé chuẩn Nhật',
              'subtitle': 'Đủ món thiết yếu cho bé yêu',
              'target': 'all',
              'active': true,
            },
          ],
          'announcement': 'Miễn phí giao nội thành Cam Ranh đơn từ 500k.',
        },
      },
      'categories': [
        {'id': 'sua', 'name': 'Sữa & Ăn dặm'},
        {'id': 'bim', 'name': 'Bỉm & Tã'},
        {'id': 'binh', 'name': 'Bình sữa'},
        {'id': 'me', 'name': 'Mẹ & Bé'},
        {'id': 'thucpham', 'name': 'Thực phẩm Nhật'},
        {'id': 'giadung', 'name': 'Gia dụng'},
      ],
      'products': [
        {
          'id': 'p1',
          'name': 'Sữa Meiji số 0 nội địa Nhật',
          'category_id': 'sua',
          'brand': 'Meiji',
          'unit_label': '800g',
          'stock': 12,
          'price_vnd': 520000,
          'compare_at_price_vnd': 650000,
          'tags': ['ban-chay'],
          'rating_avg': 4.9,
          'rating_count': 18,
        },
        {
          'id': 'p2',
          'name': 'Bỉm dán Merries size M 64 miếng',
          'category_id': 'bim',
          'brand': 'Merries',
          'unit_label': '64 miếng',
          'stock': 8,
          'price_vnd': 365000,
          'tags': ['moi'],
          'rating_avg': 0,
          'rating_count': 0,
        },
        {
          'id': 'p3',
          'name': 'Bình sữa Pigeon PPSU 240ml',
          'category_id': 'binh',
          'brand': 'Pigeon',
          'unit_label': '240ml',
          'stock': 15,
          'price_vnd': 310000,
        },
        {
          'id': 'p4',
          'name': 'Sữa Morinaga Hagukumi số 0',
          'category_id': 'sua',
          'brand': 'Morinaga',
          'unit_label': '800g',
          'stock': 10,
          'price_vnd': 485000,
        },
      ],
      'deliveryZones': [
        {'id': 'z1', 'name': 'Phường Cam Linh, TP. Cam Ranh', 'active': true},
      ],
      'promotions': [
        {'code': 'KONNI20', 'title': 'Giảm 20.000đ', 'minimum': 300000},
      ],
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  testWidgets('Render đầy đủ 10 khu vực trang chủ, thông báo và rating thực tế',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final shop = Shop(StoreApi(
      base: 'https://redesign.invalid',
      client: MockClient((r) async => _jsonReply(_fullCatalog())),
    ));
    await tester.pumpWidget(KonniMart(shop: shop));
    await tester.pumpAndSettle();

    // 1. Minimal Header (Chat + Notifications; Favorites moved to Account tab)
    expect(find.text('KONNI MART'), findsWidgets);
    expect(find.byTooltip('Chat tư vấn'), findsOneWidget);
    expect(find.byTooltip('Thông báo'), findsOneWidget);
    expect(
        find.descendant(
            of: find.byType(AppBar), matching: find.byTooltip('Yêu thích')),
        findsNothing);

    // 2. Search Bar & 3. Banner Carousel
    expect(find.byType(BrowseSearch), findsOneWidget);
    expect(find.byType(HomeBannerCarousel), findsOneWidget);
    expect(find.text('Ưu đãi Sữa & Bỉm Nhật'), findsOneWidget);

    // Swipe carousel to slide 2
    await tester.drag(
      find.descendant(
        of: find.byType(HomeBannerCarousel),
        matching: find.byType(PageView),
      ),
      const Offset(-320, 0),
    );
    await tester.pumpAndSettle();
    expect(find.text('Combo Mẹ & Bé chuẩn Nhật'), findsOneWidget);

    // 4. Categories + 5. Flash Sale + Interactive Craving Filter Bar
    expect(find.byType(HomeCategoryGrid), findsOneWidget);
    expect(find.byType(FlashSaleSection), findsOneWidget);
    expect(find.text('Flash Sale'), findsOneWidget);
    expect(find.text('Đã bán 36/48'), findsNothing);
    expect(find.text('Sữa Meiji số 0 nội địa Nhật'), findsWidgets);
    expect(find.text('Bạn đang tìm gì?'), findsOneWidget);

    final homeScroll = find
        .byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down)
        .first;

    // 6. Best Sellers & 7. New Arrivals & 8. Featured Products
    await tester.scrollUntilVisible(find.text('Sản phẩm bán chạy'), 250,
        scrollable: homeScroll);
    expect(find.text('Sản phẩm bán chạy'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('Hàng mới về'), 250,
        scrollable: homeScroll);
    expect(find.text('Hàng mới về'), findsOneWidget);
    expect(find.text('0.0 (0)'), findsNothing);

    await tester.scrollUntilVisible(find.text('Sản phẩm nổi bật'), 250,
        scrollable: homeScroll);
    expect(find.text('Sản phẩm nổi bật'), findsOneWidget);
    expect(find.text('Konni lựa chọn'), findsOneWidget);

    // 9. Featured Brands
    await tester.scrollUntilVisible(find.text('Thương hiệu Nhật Bản'), 250,
        scrollable: homeScroll);
    expect(find.text('Thương hiệu Nhật Bản'), findsOneWidget);
    await tester.drag(homeScroll, const Offset(0, -250));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(FeaturedBrandsSection),
        matching: find.text('Pigeon'),
      ),
      findsOneWidget,
    );
    expect(find.text('Xem chính sách cửa hàng & giao hàng'), findsNothing);

    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Hiển thị Skeleton Loading khi tải và Error State có nút Thử lại',
      (tester) async {
    final shop = Shop(StoreApi(
      base: 'https://redesign.invalid',
      client: MockClient((r) async => _jsonReply(_fullCatalog())),
    ));
    shop.loading = true;
    shop.catalog = null;

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ListenableBuilder(
          listenable: shop,
          builder: (context, _) => HomePage(
            shop: shop,
            onBrowse: ({String categoryId = '', bool offers = false}) {},
          ),
        ),
      ),
    ));
    await tester.pump();
    expect(find.byType(HomeSkeletonLoader), findsOneWidget);

    shop.loading = false;
    shop.error = 'Mất kết nối máy chủ.';
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ListenableBuilder(
          listenable: shop,
          builder: (context, _) => HomePage(
            shop: shop,
            onBrowse: ({String categoryId = '', bool offers = false}) {},
          ),
        ),
      ),
    ));
    await tester.pump();
    expect(find.text('Không thể tải danh mục'), findsOneWidget);
    expect(find.text('Tải lại danh mục'), findsOneWidget);

    await tester.tap(find.text('Tải lại danh mục'));
    await tester.pumpAndSettle();
    expect(shop.catalog, isNotNull);
    expect(find.byType(HomeBannerCarousel), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  for (final width in [320.0, 390.0, 1280.0]) {
    testWidgets('Responsive layout không lỗi tràn khung ở chiều rộng ${width.toInt()}px',
        (tester) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final shop = Shop(StoreApi(
        base: 'https://redesign.invalid',
        client: MockClient((r) async => _jsonReply(_fullCatalog())),
      ));
      await tester.pumpWidget(KonniMart(shop: shop));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('Render thứ tự section động từ CMS backend và ẩn section khi tắt',
      (tester) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final dynamicCatalog = _fullCatalog();
    final content = Map<String, dynamic>.from(dynamicCatalog['cms']['content_json'] as Map);
    content['sections'] = [
      {'id': 'header_search', 'title': 'Header', 'visible': true, 'order': 0, 'limit': 1},
      {'id': 'brands', 'title': 'Thương hiệu ưu tiên từ CMS', 'visible': true, 'order': 1, 'limit': 4},
      {'id': 'banners', 'title': 'Banner', 'visible': true, 'order': 2, 'limit': 4},
      {'id': 'flash_sale', 'title': 'Flash Sale', 'visible': false, 'order': 3, 'limit': 4},
      {'id': 'featured', 'title': 'Gợi ý CMS Tùy chỉnh', 'visible': true, 'order': 4, 'limit': 4},
    ];
    dynamicCatalog['cms'] = {'content_json': content};

    final shop = Shop(StoreApi(
      base: 'https://redesign.invalid',
      client: MockClient((r) async => _jsonReply(dynamicCatalog)),
    ));
    await tester.pumpWidget(KonniMart(shop: shop));
    await tester.pumpAndSettle();

    expect(find.text('Thương hiệu ưu tiên từ CMS'), findsOneWidget);
    expect(find.byType(HomeBannerCarousel), findsOneWidget);
    expect(find.byType(FlashSaleSection), findsNothing);
    // Brands section renders ABOVE Banner Carousel because order 1 < order 2
    final brandsTop = tester.getTopLeft(find.text('Thương hiệu ưu tiên từ CMS')).dy;
    final bannerTop = tester.getTopLeft(find.byType(HomeBannerCarousel)).dy;
    expect(brandsTop, lessThan(bannerTop));
    await tester.pumpWidget(const SizedBox());
  });
}
