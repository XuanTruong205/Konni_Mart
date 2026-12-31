// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:konni_mart/api.dart';
import 'package:konni_mart/orders.dart';
import 'package:konni_mart/order_history_ui.dart';
import 'package:konni_mart/shop.dart';

Json sample(
        {String state = 'pending',
        String fulfillment = 'unassigned',
        String id = 'KM-TEST-001'}) =>
    {
      'id': id,
      'createdAt': '2026-12-08T01:24:00Z',
      'statuses': {'order': state, 'fulfillment': fulfillment},
      'amounts': {
        'agreed': {'payableVnd': 24000},
        'fulfilled': {'payableVnd': 0}
      },
      'lines': [
        {
          'productId': 'p',
          'lineId': 'l',
          'name': 'Sản phẩm Nhật — dữ liệu kiểm thử',
          'unit': 'Hộp 800g',
          'agreed': {'qty': 1, 'unitPriceVnd': 24000, 'lineTotalVnd': 24000}
        }
      ],
    };
http.Response response(Object data, {int status = 200}) =>
    http.Response(jsonEncode(data), status,
        headers: {'content-type': 'application/json; charset=utf-8'});

class HistoryServer {
  List<Json> list = [sample()];
  Json current = sample();
  int gets = 0,
      detailGets = 0,
      cancels = 0,
      rebuys = 0,
      reviews = 0,
      tickets = 0,
      sessions = 0;
  bool fail = false;
  Completer<http.Response>? slowFirst;
  Json? mutation;
  String? key;
  Future<http.Response> handle(http.Request r) async {
    final path = r.url.path;
    if (path.endsWith('/sessions/bootstrap'))
      return response({'sessionToken': 'TEST-SESSION-${++sessions}'});
    if (path.endsWith('/catalog'))
      return response({
        'branch': {'id': 'TEST-BRANCH', 'acceptingNewOrders': true},
        'products': [
          {
            'id': 'p',
            'name': 'Sản phẩm kiểm thử',
            'price_vnd': 30000,
            'stock': 3,
            'unit_label': 'Hộp'
          }
        ]
      });
    if (path.endsWith('/orders')) {
      gets++;
      if (fail)
        return response(
            {'error': 'TEST_ERROR', 'message': 'Lỗi kết nối kiểm thử'},
            status: 503);
      if (gets == 1 && slowFirst != null) return slowFirst!.future;
      return response({'orders': list});
    }
    if (path.endsWith('/support'))
      return response({'tickets': [], 'returns': []});
    if (path.endsWith('/rebuy-preview')) {
      rebuys++;
      return response({
        'lines': [
          {
            'productId': 'p',
            'name': 'Sản phẩm kiểm thử',
            'requestedQty': 2,
            'availableStock': 3,
            'currentPriceVnd': 30000
          }
        ]
      });
    }
    if (r.method == 'POST') {
      mutation = object(jsonDecode(r.body));
      key = r.headers['Idempotency-Key'];
      if (path.endsWith('/cancel')) {
        cancels++;
        current = sample(state: 'cancelled');
        list = [current];
      }
      if (path.endsWith('/reviews')) reviews++;
      if (path.endsWith('/tickets')) tickets++;
      return response(current);
    }
    detailGets++;
    return response(current);
  }

  Future<Shop> make() async {
    final shop = Shop(StoreApi(
        base: 'https://history.test.invalid', client: MockClient(handle)));
    await shop.initialize();
    return shop;
  }
}

Future<void> showPage(WidgetTester tester, Shop shop,
    {VoidCallback? browse}) async {
  await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: OrdersPage(shop: shop, browse: browse))));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });
  test(
      'all groups are exclusive; cancellation wins over stale delivery, pending money uses agreed',
      () {
    final fixtures = [
      sample(),
      sample(state: 'confirmed', fulfillment: 'picking'),
      sample(state: 'confirmed', fulfillment: 'out_for_delivery'),
      sample(state: 'completed', fulfillment: 'delivered'),
      sample(state: 'cancelled', fulfillment: 'delivered')
    ];
    for (final item in fixtures) {
      expect(
          OrderGroup.values
              .where((g) => g != OrderGroup.all && g.matches(item))
              .length,
          1);
    }
    expect(orderGroup(fixtures.last), OrderGroup.cancelled);
    expect(orderCardTotal(sample()), 24000);
    expect(orderGroup(sample(state: 'cancel_requested', fulfillment: 'packed')),
        OrderGroup.processing);
    expect(orderCanCancel(sample(state: 'confirmed', fulfillment: 'shipping')),
        false);
    expect(
        orderCanCancel({
          ...sample(),
          'capabilities': {'canCancel': false}
        }),
        false);
  });
  test('LOCAL ids and aliases never appear in history', () async {
    final server = HistoryServer()
      ..list = [
        sample(),
        {'id': 'LOCAL-1'},
        {'orderId': 'LOCAL-2'},
        {'id': ''}
      ];
    final shop = await server.make();
    expect((await shop.api.orders()).map(orderId), ['KM-TEST-001']);
  });
  testWidgets(
      'empty, filtered and searched empty have distinct states and browse action',
      (t) async {
    final server = HistoryServer()..list = [];
    final shop = await server.make();
    var browsed = false;
    await showPage(t, shop, browse: () => browsed = true);
    expect(find.text('Bạn chưa có đơn hàng nào'), findsOneWidget);
    await t.tap(find.text('Khám phá sản phẩm'));
    expect(browsed, true);
    await t.enterText(find.byType(TextField), 'NO-ORDER');
    await t.pump(const Duration(milliseconds: 220));
    await t.pumpAndSettle();
    expect(find.text('Không tìm thấy mã đơn hàng'), findsOneWidget);
    expect(find.text('Bạn chưa có đơn hàng nào'), findsNothing);
    await t.tap(find.text('Xóa bộ lọc'));
    await t.pumpAndSettle();
    await t.tap(find.text('Chờ xác nhận'));
    await t.pumpAndSettle();
    expect(find.text('Chưa có đơn ở trạng thái này'), findsOneWidget);
  });
  testWidgets(
      'failed request is error, retry loads data; no false empty during loading',
      (t) async {
    final server = HistoryServer()..fail = true;
    final shop = await server.make();
    await showPage(t, shop);
    expect(find.text('Chưa tải được đơn hàng.'), findsOneWidget);
    expect(find.text('Bạn chưa có đơn hàng nào'), findsNothing);
    server.fail = false;
    await t.tap(find.text('Tải lại đơn hàng'));
    await t.pumpAndSettle();
    expect(find.text('Đơn hàng #KM-TEST-001'), findsOneWidget);
  });
  testWidgets(
      'search and tabs only filter current fetched list without network search',
      (t) async {
    final server = HistoryServer()
      ..list = [sample(), sample(id: 'KM-TEST-002', state: 'confirmed')];
    final shop = await server.make();
    await showPage(t, shop);
    final count = server.gets;
    await t.enterText(find.byType(TextField), 'test-002');
    await t.pump(const Duration(milliseconds: 220));
    await t.pumpAndSettle();
    expect(find.text('Đơn hàng #KM-TEST-001'), findsNothing);
    expect(find.text('Đơn hàng #KM-TEST-002'), findsOneWidget);
    expect(server.gets, count);
  });
  testWidgets('late old-session response cannot replace current buyer orders',
      (t) async {
    final server = HistoryServer()..slowFirst = Completer<http.Response>();
    final shop = await server.make();
    await t
        .pumpWidget(MaterialApp(home: Scaffold(body: OrdersPage(shop: shop))));
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    expect(find.byType(OrderHistorySkeleton), findsWidgets);
    await shop.api.resetSession();
    server.list = [sample(id: 'KM-NEW-BUYER')];
    shop.notifyListeners();
    await t.pumpAndSettle();
    server.slowFirst!.complete(response({
      'orders': [sample(id: 'KM-OLD-BUYER')]
    }));
    await t.pumpAndSettle();
    expect(find.text('Đơn hàng #KM-NEW-BUYER'), findsOneWidget);
    expect(find.text('Đơn hàng #KM-OLD-BUYER'), findsNothing);
  });
  testWidgets(
      'cancel action reloads detail and does not cancel an order already shipping',
      (t) async {
    final server = HistoryServer()
      ..current = sample(state: 'confirmed', fulfillment: 'out_for_delivery');
    final shop = await server.make();
    await showPage(t, shop);
    await t.tap(find.text('Hủy đơn'));
    await t.pumpAndSettle();
    expect(find.text('Lý do hủy'), findsNothing);
    expect(server.cancels, 0);
    expect(server.detailGets, 1);
    await t.pumpWidget(const SizedBox());
  });
  testWidgets('cancel form uses real endpoint with reason and idempotency key',
      (t) async {
    final server = HistoryServer();
    final shop = await server.make();
    await showPage(t, shop);
    await t.tap(find.text('Hủy đơn'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'Lý do kiểm thử');
    await t.pumpAndSettle();
    await t.tap(find.text('Gửi yêu cầu'));
    await t.pumpAndSettle();
    expect(server.cancels, 1);
    expect(server.mutation?['reason'], 'Lý do kiểm thử');
    expect(server.key, isNotEmpty);
    await t.pumpWidget(const SizedBox());
  });
  testWidgets(
      'rebuy preview then current stock/price adds items without creating an order',
      (t) async {
    final server = HistoryServer()
      ..current = sample(state: 'completed', fulfillment: 'delivered')
      ..list = [sample(state: 'completed', fulfillment: 'delivered')];
    final shop = await server.make();
    await showPage(t, shop);
    await t.tap(find.text('Mua lại'));
    await t.pumpAndSettle();
    expect(server.rebuys, 1);
    await t.tap(find.text('Thêm món còn hàng'));
    await t.pumpAndSettle();
    expect(shop.cart['p'], 2);
    expect(shop.product('p')?.price, 30000);
    expect(server.cancels, 0);
    await t.pumpWidget(const SizedBox());
  });
  testWidgets(
      'review action reuses detail review endpoint and never sends empty comment',
      (t) async {
    final server = HistoryServer()
      ..current = sample(state: 'completed', fulfillment: 'delivered')
      ..list = [sample(state: 'completed', fulfillment: 'delivered')];
    final shop = await server.make();
    await showPage(t, shop);
    await t.tap(find.text('Đánh giá'));
    await t.pumpAndSettle();
    expect(server.reviews, 0);
    await t.enterText(find.byType(TextField), 'Đánh giá kiểm thử');
    await t.pumpAndSettle();
    await t.tap(find.text('Gửi đánh giá'));
    await t.pumpAndSettle();
    expect(server.reviews, 1);
    expect(server.mutation?['productId'], 'p');
    expect(server.key, isNotEmpty);
    await t.pumpWidget(const SizedBox());
  });
  testWidgets(
      'review dialog supports star buttons and quick tags without HSD prompt',
      (t) async {
    final server = HistoryServer()
      ..current = sample(state: 'completed', fulfillment: 'delivered')
      ..list = [sample(state: 'completed', fulfillment: 'delivered')];
    final shop = await server.make();
    await showPage(t, shop);
    await t.tap(find.text('Đánh giá'));
    await t.pumpAndSettle();
    expect(find.text('Hạn sử dụng mới xa'), findsNothing);
    await t.tap(find.byKey(const Key('review-star-4')));
    await t.tap(find.text('Đóng gói cẩn thận'));
    await t.pumpAndSettle();
    await t.tap(find.text('Gửi đánh giá'));
    await t.pumpAndSettle();
    expect(server.reviews, 1);
    expect(server.mutation?['rating'], 4);
    expect(server.mutation?['freshDateVerified'], isNull);
    expect(server.mutation?['comment'], contains('Đóng gói cẩn thận'));
    await t.pumpWidget(const SizedBox());
  });
  testWidgets('timeline displays only supplied timestamps', (t) async {
    final order = sample(state: 'confirmed', fulfillment: 'out_for_delivery')
      ..['history'] = [
        {'status': 'pending', 'at': '2026-12-08T01:24:00Z'},
        {
          'status': 'confirmed',
          'fulfillment': 'out_for_delivery',
          'at': '2026-12-08T02:00:00Z'
        }
      ];
    await t.pumpWidget(
        MaterialApp(home: Scaffold(body: OrderTrackingTimeline(order: order))));
    expect(find.text('Đã xác nhận'), findsOneWidget);
    expect(find.text('08/12/2026, 09:00'), findsOneWidget);
    expect(find.text('08/12/2026, 08:24'), findsOneWidget);
    expect(find.text('Đã giao hàng'), findsOneWidget);
  });
  for (final width in [360.0, 375.0, 390.0, 412.0, 430.0])
    testWidgets('responsive order list and 200% text at $width', (t) async {
      t.view.physicalSize = Size(width, 900);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final server = HistoryServer();
      final shop = await server.make();
      await showPage(t, shop);
      expect(t.takeException(), isNull);
      await t.pumpWidget(MaterialApp(
          builder: (c, child) => MediaQuery(
              data: MediaQuery.of(c)
                  .copyWith(textScaler: const TextScaler.linear(2)),
              child: child!),
          home: Scaffold(body: OrdersPage(shop: shop))));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.text('Liên hệ KONNI MART'), findsNothing);
      await t.scrollUntilVisible(find.byType(OrderHistoryCard).last, 180,
          scrollable: find.byType(Scrollable).last);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    });

  testWidgets(
      'support sheet renders white category chips, quick prompts, hotline bar, and submits ticket at 320px',
      (t) async {
    t.view.physicalSize = const Size(320, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);

    final server = HistoryServer();
    final shop = await server.make();
    await t.pumpWidget(MaterialApp(
      home: OrderDetailPage(
        shop: shop,
        id: 'KM-TEST-001',
        initial: sample(),
      ),
    ));
    await t.pumpAndSettle();

    await t.tap(find.text('Cần hỗ trợ'));
    await t.pumpAndSettle();

    expect(find.text('Liên hệ hỗ trợ'), findsOneWidget);
    expect(find.text('Đơn hàng KM-TEST-001'), findsOneWidget);
    expect(find.text('Thiếu sản phẩm'), findsOneWidget);
    expect(find.text('Giao chậm / Đổi giờ'), findsOneWidget);
    expect(find.textContaining('Hotline / Zalo:'), findsOneWidget);
    expect(t.takeException(), isNull);

    await t.tap(find.text('Thiếu sản phẩm'));
    await t.pumpAndSettle();
    await t.tap(find.text('Nhờ cửa hàng kiểm tra tiến độ giao đơn này.'));
    await t.pumpAndSettle();
    await t.tap(find.text('Gửi yêu cầu'));
    await t.pumpAndSettle();

    expect(server.tickets, 1);
    expect(server.mutation?['category'], 'missing_item');
    expect(server.mutation?['subject'], 'Thiếu sản phẩm · KM-TEST-001');
    expect(server.mutation?['description'],
        'Nhờ cửa hàng kiểm tra tiến độ giao đơn này.');
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });
}
