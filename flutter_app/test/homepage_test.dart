// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:konni_mart/api.dart';
import 'package:konni_mart/catalog.dart';
import 'package:konni_mart/checkout.dart';
import 'package:konni_mart/main.dart';
import 'package:konni_mart/shop.dart';
import 'package:shared_preferences/shared_preferences.dart';

const base = 'https://home.example.invalid';
const zone = {
  'id': 'zone-a',
  'name': 'Phường Tân Phong, Quận 7',
  'active': true
};
const homeCatalog = {
  'branch': {'id': 'konni-main', 'acceptingNewOrders': true},
  'deliveryZones': [zone],
  'categories': [
    {'id': 'dairy', 'name': 'Sữa & trứng'},
    {'id': 'empty', 'name': 'Danh mục chưa có hàng'},
  ],
  'products': [
    {
      'id': 'milk',
      'name': 'Sữa tươi',
      'category_id': 'dairy',
      'unit_label': '1 lít',
      'stock': 2,
      'price_vnd': 30000,
      'compare_at_price_vnd': 35000
    },
    {
      'id': 'eggs',
      'name': 'Trứng gà',
      'category_id': 'dairy',
      'unit_label': '10 quả',
      'stock': 5,
      'price_vnd': 40000
    },
  ],
  'promotions': [
    {
      'title': 'Giảm 10.000đ',
      'code': 'HOME10',
      'minimum': 50000,
      'type': 'fixed'
    },
  ],
};

http.Response reply(Object value, [int status = 200]) =>
    http.Response(jsonEncode(value), status,
        headers: {'content-type': 'application/json; charset=utf-8'});

Shop publicShop([Json? catalog]) => Shop(StoreApi(
    base: base,
    client: MockClient((request) async {
      expect(request.method, 'GET');
      expect(request.url.path, '/api/v1/catalog');
      return reply(catalog ?? homeCatalog);
    })));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  testWidgets(
      'Mua trực tiếp ở trang chủ, giới hạn tồn và không tự tạo phiên khách',
      (tester) async {
    tester.view.physicalSize = const Size(390, 766);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final shop = publicShop({
      ...homeCatalog,
      'categories': [
        ...rows(homeCatalog['categories']),
        for (var i = 0; i < 8; i++)
          {'id': 'category-$i', 'name': 'Danh mục thực phẩm $i'}
      ],
      'products': [
        ...rows(homeCatalog['products']),
        for (var i = 0; i < 8; i++)
          {
            'id': 'product-$i',
            'name': 'Sản phẩm $i',
            'category_id': 'category-$i',
            'stock': 5,
            'price_vnd': 25000
          }
      ],
    });
    await tester.pumpWidget(KonniMart(shop: shop));
    await tester.pumpAndSettle();
    expect(find.text('Danh mục chưa có hàng'), findsNothing);
    final add = find.widgetWithText(FilledButton, 'Thêm vào giỏ').first;
    expect(tester.getBottomRight(add).dy, lessThan(700));
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(shop.cart['milk'], 1);
    await tester.tap(find.byTooltip('Tăng số lượng').first);
    await tester.pumpAndSettle();
    expect(shop.cart['milk'], 2);
    final plus = tester.widget<IconButton>(find
        .byWidgetPredicate((widget) =>
            widget is IconButton && widget.tooltip == 'Đã đạt số lượng còn lại')
        .first);
    expect(plus.onPressed, isNull);
    await tester.tap(find.byTooltip('Giảm số lượng').first);
    await tester.pumpAndSettle();
    expect(shop.cart['milk'], 1);
  });

  testWidgets('Chọn khu vực, lưu ưu đãi và điều hướng danh mục đúng ID',
      (tester) async {
    final shop = publicShop();
    await shop.initialize();
    String? category;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: ListenableBuilder(
      listenable: shop,
      builder: (context, _) => HomePage(
          shop: shop,
          onBrowse: ({String categoryId = '', bool offers = false}) {
            category = categoryId;
          }),
    ))));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chọn khu vực giao hàng'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Phường Tân Phong, Quận 7'));
    await tester.pumpAndSettle();
    expect(shop.deliveryPreference?['id'], 'zone-a');
    expect(find.text('Giao đến · Phường Tân Phong, Quận 7'), findsOneWidget);
    await tester.tap(find.text('Sữa & trứng'));
    expect(category, 'dairy');
    await tester.scrollUntilVisible(find.text('Lưu mã').hitTestable(), 150);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lưu mã'));
    await tester.pumpAndSettle();
    expect(shop.coupon, 'HOME10');
    expect(find.text('Đã lưu'), findsOneWidget);
    final restored = publicShop();
    await restored.initialize();
    expect(restored.deliveryPreference?['id'], 'zone-a');
  });

  test('Khu vực bị gỡ hoặc thuộc chi nhánh khác phải được chọn lại', () async {
    final shop = publicShop();
    await shop.initialize();
    await shop.selectDeliveryArea(zone);
    shop.catalog = Catalog.fromJson({...homeCatalog, 'deliveryZones': []});
    expect(shop.deliveryPreference, isNull);
    shop.catalog = Catalog.fromJson({
      ...homeCatalog,
      'branch': {'id': 'another-branch'}
    });
    expect(shop.deliveryPreference, isNull);
    await expectLater(
        shop.selectDeliveryArea({'id': 'unknown', 'name': 'Vùng cũ'}),
        throwsA(isA<ApiError>()));
  });

  test('Không tăng giỏ khi tạm ngưng nhận đơn hoặc có đơn chưa đọc được',
      () async {
    final shop = publicShop();
    await shop.initialize();
    await shop.setQuantity('milk', 1);
    shop.catalog = Catalog.fromJson({
      ...homeCatalog,
      'branch': {'id': 'konni-main', 'acceptingNewOrders': false}
    });
    await shop.setQuantity('milk', 2);
    expect(shop.cart['milk'], 1);
    await shop.setQuantity('milk', 0);
    expect(shop.cart, isEmpty);
    shop.catalog = Catalog.fromJson(homeCatalog);
    shop.unavailablePending = 'Chưa đọc được yêu cầu';
    await shop.setQuantity('milk', 1);
    expect(shop.cart, isEmpty);
  });

  test('Phản hồi lịch sử đến sau khi xóa phiên không được phục hồi đơn cũ',
      () async {
    FlutterSecureStorage.setMockInitialValues(
        {'konni.buyer.session.home.example.invalid': 'guest-a'});
    final response = Completer<http.Response>();
    final requested = Completer<void>();
    final shop = Shop(StoreApi(
        base: base,
        client: MockClient((request) async {
          if (request.url.path.endsWith('/catalog')) return reply(homeCatalog);
          expect(request.url.path, '/api/v1/orders');
          expect(request.headers['authorization'], 'Bearer guest-a');
          requested.complete();
          return response.future;
        })));
    await shop.initialize();
    final history = shop.refreshHomeContext();
    await requested.future;
    await shop.clearDevice();
    response.complete(reply({
      'orders': [
        {'id': 'KM261205-1'}
      ]
    }));
    await history;
    expect(shop.recentOrders, isEmpty);
    expect(shop.lastOrder, isNull);
  });

  testWidgets('Đơn đang kiểm tra hiện trên trang chủ và khóa nút thêm',
      (tester) async {
    final shop = publicShop();
    await shop.initialize();
    shop.pending = {'key': 'same-request'};
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: HomePage(
      shop: shop,
      onBrowse: ({String categoryId = '', bool offers = false}) {},
    ))));
    await tester.pumpAndSettle();
    expect(find.text('Đang kiểm tra đơn đã gửi'), findsOneWidget);
    final buttons = tester.widgetList<FilledButton>(
        find.widgetWithText(FilledButton, 'Thêm vào giỏ'));
    expect(buttons, isNotEmpty);
    expect(buttons.every((button) => button.onPressed == null), isTrue);
  });

  testWidgets('Lịch sử dùng đúng phiên, hiện đơn đang giao và món đã mua',
      (tester) async {
    FlutterSecureStorage.setMockInitialValues(
        {'konni.buyer.session.home.example.invalid': 'guest-a'});
    final shop = Shop(StoreApi(
        base: base,
        client: MockClient((request) async {
          if (request.url.path.endsWith('/catalog')) return reply(homeCatalog);
          expect(request.url.path, '/api/v1/orders');
          expect(request.headers['authorization'], 'Bearer guest-a');
          return reply({
            'orders': [
              {
                'id': 'KM261205-2',
                'statuses': {
                  'order': 'confirmed',
                  'fulfillment': 'out_for_delivery'
                }
              },
              {
                'id': 'KM261205-1',
                'statuses': {'order': 'completed'},
                'lines': [
                  {'productId': 'eggs'}
                ]
              },
            ]
          });
        })));
    await shop.initialize();
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: ListenableBuilder(
      listenable: shop,
      builder: (context, _) => HomePage(
          shop: shop,
          onBrowse: ({String categoryId = '', bool offers = false}) {}),
    ))));
    await tester.pumpAndSettle();
    expect(find.text('Đang giao'), findsOneWidget);
    expect(find.text('KM261205-2'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Sản phẩm đã mua'), 200);
    expect(find.text('Sản phẩm đã mua'), findsOneWidget);
  });

  testWidgets('Bố cục 320 điểm với chữ lớn không tràn', (tester) async {
    tester.view.physicalSize = const Size(320, 812);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final shop = publicShop();
    await shop.initialize();
    await tester.pumpWidget(MaterialApp(
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: child!),
        home: Scaffold(
            body: HomePage(
                shop: shop,
                onBrowse: (
                    {String categoryId = '', bool offers = false}) {}))));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Konni lựa chọn'), 150);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
      'Checkout dùng vùng đã chọn khi địa chỉ khớp, vẫn xác minh vùng sai',
      (tester) async {
    var quotes = 0;
    final shop = Shop(StoreApi(
        base: base,
        client: MockClient((request) async {
          if (request.url.path.endsWith('/catalog')) return reply(homeCatalog);
          if (request.url.path.endsWith('/bootstrap'))
            return reply({'sessionToken': 'guest-a'});
          expect(request.url.path, '/api/v1/checkout/quote');
          final payload = object(jsonDecode(request.body));
          expect(payload['deliveryArea'], zone['name']);
          quotes++;
          return reply({
            'fingerprint': 'home-quote',
            'total': 45000,
            'subtotal': 30000,
            'shipping': 15000
          });
        })));
    await shop.initialize();
    await shop.selectDeliveryArea(zone);
    await shop.setQuantity('milk', 1);
    shop.checkoutDraft = {
      'name': 'Nguyễn An',
      'phone': '0912345678',
      'address': '42 Nguyễn Đức Cảnh, Phường Tân Phong',
      'branch': 'konni-main'
    };
    await tester.pumpWidget(MaterialApp(home: CheckoutPage(shop: shop)));
    await tester.pumpAndSettle();
    expect(quotes, 1);
    expect(find.text('Đặt hàng · 45.000 ₫'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    shop.checkoutDraft = {
      'name': 'Nguyễn An',
      'phone': '0912345678',
      'address': '42 Đường Hoàng Hoa Thám, Hà Nội',
      'branch': 'konni-main'
    };
    await tester.pumpWidget(MaterialApp(home: CheckoutPage(shop: shop)));
    await tester.pumpAndSettle();
    expect(quotes, 1);
    expect(find.textContaining('Chưa tìm được khu vực giao'), findsOneWidget);
  });

  testWidgets('Đích banner đã gỡ phải thông báo, không mở nhầm danh mục',
      (tester) async {
    final shop = publicShop({
      ...homeCatalog,
      'cms': {
        'content_json': {
          'blocks': [
            {'id': 'hero', 'visible': true, 'order': 0}
          ],
          'banners': [
            {
              'id': 'old',
              'title': 'Ưu đãi đã thay đổi',
              'active': true,
              'target': 'product:removed'
            }
          ],
        }
      }
    });
    await shop.initialize();
    var opened = false;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: HomePage(
                shop: shop,
                onBrowse: ({String categoryId = '', bool offers = false}) =>
                    opened = true))));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ưu đãi đã thay đổi'));
    await tester.pumpAndSettle();
    expect(find.text('Nội dung này đã thay đổi'), findsOneWidget);
    expect(opened, isFalse);
  });

  testWidgets('Lỗi cập nhật giữ sản phẩm đã tải và có hành động thử lại',
      (tester) async {
    var requests = 0;
    final shop = Shop(StoreApi(
        base: base,
        client: MockClient((request) async {
          if (++requests == 1) return reply(homeCatalog);
          throw http.ClientException('offline');
        })));
    await shop.initialize();
    await shop.refresh();
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: HomePage(
                shop: shop,
                onBrowse: (
                    {String categoryId = '', bool offers = false}) {}))));
    await tester.pumpAndSettle();
    expect(find.textContaining('Chưa cập nhật được sản phẩm'), findsOneWidget);
    expect(shop.products, hasLength(2));
  });
  testWidgets('Danh mục lỗi tải vẫn cho kiểm tra yêu cầu đặt đơn đang chờ',
      (tester) async {
    final shop = publicShop();
    await shop.initialize();
    shop.catalog = null;
    shop.error = 'Không kết nối được với cửa hàng';
    shop.pending = {'key': 'existing-request'};
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: HomePage(
                shop: shop,
                onBrowse: (
                    {String categoryId = '', bool offers = false}) {}))));
    await tester.pumpAndSettle();
    expect(find.text('Đang kiểm tra đơn đã gửi'), findsOneWidget);
    expect(find.text('Kiểm tra trạng thái'), findsOneWidget);
    expect(find.text('Tải lại danh mục'), findsOneWidget);
  });
}
