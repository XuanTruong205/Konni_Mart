// ignore_for_file: deprecated_member_use
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:konni_mart/api.dart';
import 'package:konni_mart/notifications_page.dart';
import 'package:konni_mart/order_history_ui.dart';
import 'package:konni_mart/shop.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response _json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status,
        headers: {'content-type': 'application/json; charset=utf-8'});

Shop _makeNotifShop() {
  return Shop(StoreApi(
    base: 'https://notif.example.invalid',
    client: MockClient((r) async {
      final path = r.url.path;
      if (path.endsWith('/catalog')) {
        return _json({
          'branch': {
            'id': 'cam-ranh',
            'acceptingNewOrders': true,
            'supportPhone': '0906 50 01 04',
          },
          'categories': [
            {'id': 'milk', 'name': 'Sữa'}
          ],
          'cms': {
            'content_json': {
              'announcement': 'Freeship nội thành Cam Ranh hôm nay',
            },
          },
          'broadcastNotifications': [
            {
              'id': 'bc-1',
              'title': 'Sữa Meiji mới về date 2028',
              'body': 'Hàng nội địa Nhật vừa cập bến kho Cam Ranh',
              'category': 'restock',
              'actionTarget': 'product:p1',
              'startsAt': '2026-12-15T08:00:00Z',
            },
            {
              'id': 'bc-promo',
              'title': 'Flash Sale 20h tối nay',
              'body': 'Giảm đến 20% hàng Mẹ & Bé',
              'category': 'promo',
              'startsAt': '2026-12-15T10:00:00Z',
            },
          ],
          'promotions': [
            {
              'code': 'KONNI20K',
              'title': 'Giảm 20.000đ đơn từ 199.000đ',
              'type': 'fixed_amount',
              'fixedAmount': 20000,
              'minimum': 199000,
              'maximum': 20000,
            },
          ],
          'deliveryZones': [],
          'products': [
            {
              'id': 'p1',
              'name': 'Sữa Meiji Số 0',
              'category_id': 'milk',
              'price_vnd': 525000,
              'unit_label': 'Lon',
              'stock': 10,
              'active': true,
            },
          ],
        });
      }
      if (path.endsWith('/orders')) {
        return _json({
          'orders': [
            {
              'id': 'KM261215-0001',
              'statuses': {'order': 'completed', 'fulfillment': 'delivered'},
              'paymentMethod': 'cod',
              'createdAt': '2026-12-15T02:33:00Z',
              'lines': [
                {'productId': 'p1', 'qty': 1},
              ],
            },
            {
              'id': 'KM261215-0002',
              'statuses': {'order': 'confirmed', 'fulfillment': 'shipping'},
              'paymentMethod': 'cod',
              'createdAt': '2026-12-15T05:10:00Z',
              'lines': [
                {'productId': 'p1', 'qty': 1},
              ],
            },
          ],
        });
      }
      if (path.endsWith('/member/notifications')) {
        return _json({'tickets': [], 'returns': []});
      }
      if (path.endsWith('/member/me')) {
        return _json({
          'authenticated': true,
          'customer': {
            'id': 'cust-notif-1',
            'fullName': 'Xuân Trường',
            'phone': '0334750241',
            'memberCode': 'KM12345678',
            'referralCode': 'KONNIABCDE',
          },
          'loyalty': {
            'enabled': true,
            'pointsBalance': 55,
            'tier': {'id': 'member', 'name': 'Thành viên'},
            'ledger': [
              {
                'id': 11,
                'pointsDelta': 5,
                'reason': 'Điểm danh ngày 1/7',
                'createdAt': '2026-12-15T07:00:00Z',
              },
            ],
          },
          'addressesCount': 0,
          'ordersSummary': {},
        });
      }
      if (path.endsWith('/member/addresses')) {
        return _json({'addresses': []});
      }
      return _json({});
    }),
  ));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({
      'konni.buyer.session.notif.example.invalid': 'notif_session_token',
    });
  });

  testWidgets(
      'NotificationsPage renders Shopee-style sections, filters 4 tabs, saves promo 1-tap, and marks all read',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final shop = _makeNotifShop();
    await shop.initialize();
    await shop.setQuantity('p1', 2);

    OrderGroup? openedGroup;
    var openedCart = false;
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(useMaterial3: true),
      home: NotificationsPage(
        shop: shop,
        onOpenOrders: ([g]) => openedGroup = g,
        onOpenCart: () => openedCart = true,
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Thông báo'), findsOneWidget);
    expect(find.text('Cập nhật đơn hàng'), findsOneWidget);
    expect(find.text('Cập nhật mới nhất'), findsOneWidget);
    expect(find.text('Xem thêm'), findsOneWidget);
    expect(find.text('Đọc Tất Cả'), findsOneWidget);

    // Order updates display up to 2 cards with unread badge
    expect(shop.orderUnreadCount, 2);
    expect(find.text('Đang giao'), findsOneWidget);
    expect(find.text('Đã hoàn tất đơn'), findsOneWidget);

    // Featured tab shows mixed feed
    expect(find.text('Sữa Meiji mới về date 2028'), findsOneWidget);
    expect(find.text('Flash Sale 20h tối nay'), findsOneWidget);
    expect(find.text('Giảm 20.000đ đơn từ 199.000đ'), findsOneWidget);

    // Switch to Khuyến mãi tab -> shows only promo notifications & 1-tap Lưu mã works
    await tester.tap(find.byKey(const Key('notif-tab-promo')));
    await tester.pumpAndSettle();
    expect(find.text('Sữa Meiji mới về date 2028'), findsNothing);
    expect(find.text('Giảm 20.000đ đơn từ 199.000đ'), findsOneWidget);
    await tester.tap(find.text('Lưu mã').first);
    await tester.pump();
    expect(shop.isVoucherSaved('KONNI20K'), isTrue);
    await tester.pump(const Duration(seconds: 4));

    // Switch to Điểm & Quà tab -> shows loyalty ledger
    await tester.tap(find.byKey(const Key('notif-tab-loyalty')));
    await tester.pumpAndSettle();
    expect(find.text('+5 điểm thành viên'), findsOneWidget);
    expect(find.text('Điểm danh ngày 1/7'), findsOneWidget);

    // Switch to Tin Konni tab -> shows store broadcasts & CMS announcement
    await tester.tap(find.byKey(const Key('notif-tab-store')));
    await tester.pumpAndSettle();
    expect(find.text('Sữa Meiji mới về date 2028'), findsOneWidget);
    expect(find.text('Tin từ Konni Mart'), findsOneWidget);

    // Tap Đọc Tất Cả -> resets unread count to 0
    expect(shop.unreadNotificationCount, greaterThan(0));
    await tester.tap(find.text('Đọc Tất Cả'));
    await tester.pumpAndSettle();
    expect(shop.unreadNotificationCount, 0);

    // Verify cart icon and Xem thêm callbacks
    await tester.tap(find.text('Xem thêm'));
    await tester.pumpAndSettle();
    expect(openedGroup, OrderGroup.all);

    expect(openedCart, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('NotificationsPage has zero overflow at 320px with 200% text scaling',
      (tester) async {
    tester.view.physicalSize = const Size(320, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final shop = _makeNotifShop();
    await shop.initialize();

    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(useMaterial3: true),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: const TextScaler.linear(2.0)),
        child: child!,
      ),
      home: NotificationsPage(shop: shop),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
