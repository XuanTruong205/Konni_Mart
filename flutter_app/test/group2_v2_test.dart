// ignore_for_file: deprecated_member_use
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:konni_mart/api.dart';
import 'package:konni_mart/catalog_page.dart';
import 'package:konni_mart/catalog_state.dart';
import 'package:konni_mart/chat_page.dart';
import 'package:konni_mart/konni_theme.dart';
import 'package:konni_mart/member_screens.dart';
import 'package:konni_mart/notifications_page.dart';
import 'package:konni_mart/shop.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response _json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status,
        headers: {'content-type': 'application/json; charset=utf-8'});

Shop _makeTestShop({
  required bool authenticated,
  bool failChat = false,
  bool failCatalogRefresh = false,
  bool emptyNotifs = false,
  bool emptyLedger = false,
  int points = 500,
}) {
  var catalogCalls = 0;
  return Shop(StoreApi(
    base: 'https://group2.example.invalid',
    client: MockClient((r) async {
      final path = r.url.path;
      if (path.endsWith('/catalog')) {
        catalogCalls++;
        if (failCatalogRefresh && catalogCalls > 1) {
          return _json({'message': 'Mất kết nối tạm thời'}, 503);
        }
        return _json({
          'branch': {
            'id': 'cam-ranh',
            'storeName': 'KONNI MART',
            'acceptingNewOrders': true,
            'supportPhone': '0906 50 01 04',
          },
          'categories': [
            {'id': 'cat-milk', 'name': 'Sữa Nhật'},
            {'id': 'cat-diaper', 'name': 'Bỉm Nhật'},
          ],
          'deliveryZones': [],
          'promotions': emptyNotifs
              ? []
              : [
                  {
                    'code': 'KONNI30K',
                    'title': 'Giảm 30.000đ đơn từ 299.000đ',
                    'minimum': 299000,
                    'maximum': 30000,
                  },
                ],
          'products': [
            {
              'id': 'prod-meiji',
              'name': 'Sữa Meiji Infant Formula Số 0 (800g)',
              'category_id': 'cat-milk',
              'brand': 'Meiji',
              'origin': 'Nhật Bản',
              'price_vnd': 525000,
              'unit_label': 'Lon 800g',
              'stock': 12,
              'active': true,
            },
            {
              'id': 'prod-merries',
              'name': 'Tã Dán Merries Size M',
              'category_id': 'cat-diaper',
              'brand': 'Merries',
              'origin': 'Nhật Bản',
              'price_vnd': 289000,
              'original_price_vnd': 340000,
              'unit_label': 'Bịch',
              'stock': 8,
              'active': true,
            },
          ],
        });
      }
      if (path.endsWith('/sessions/bootstrap')) {
        return _json({'sessionToken': 'token_g2_test'});
      }
      if (path.endsWith('/member/me')) {
        if (!authenticated) return _json({'authenticated': false});
        return _json({
          'authenticated': true,
          'customer': {
            'id': 'cust-1',
            'fullName': 'Nguyễn Minh Anh',
            'phone': '0906500104',
          },
          'addresses': [],
          'loyalty': {
            'enabled': true,
            'pointsBalance': points,
            'pointValueVnd': 100,
            'lifetimeSpentVnd': 1200000,
            'tier': {'id': 'member', 'name': 'Thành viên', 'bonusRate': 1.0},
            'nextTier': {
              'id': 'silver',
              'name': 'Hạng Bạc',
              'minSpend': 2000000,
            },
            'policy': {
              'pointValueVnd': 100,
              'onlineEarnVndPerPoint': 10000,
              'redeemEnabled': true,
              'minRedeemPoints': 1,
              'maxRedeemPctOfSubtotal': 50,
            },
            'rewardCatalog': [
              {
                'id': 'rw-1',
                'title': 'Voucher giảm 15.000 ₫',
                'description': 'Áp dụng đơn từ 150.000đ',
                'pointsCost': 100,
                'minimum': 150000,
                'validDays': 30,
                'stockLimit': null,
                'redeemedCount': 0,
              },
            ],
            'redeemedVouchers': [
              {
                'code': 'KMPTS-ABCD',
                'title': 'Giảm 15.000 ₫',
                'minimum': 150000,
                'expiresAt': '2027-01-30T00:00:00.000Z',
              },
            ],
            'ledger': emptyLedger
                ? []
                : [
                    {
                      'id': 1,
                      'pointsDelta': 50,
                      'reason': 'Quà chào mừng thành viên',
                      'orderId': 'KM-1001',
                      'createdAt': '2026-12-20T09:00:00.000Z',
                    },
                    {
                      'id': 2,
                      'pointsDelta': -100,
                      'reason': 'Đổi voucher KMPTS-ABCD',
                      'createdAt': '2026-12-22T14:30:00.000Z',
                    },
                  ],
          },
          'addressesCount': 0,
          'ordersSummary': {'total': 0},
        });
      }
      if (path.endsWith('/member/addresses')) {
        return _json({'addresses': []});
      }
      if (path.endsWith('/chat/thread')) {
        if (failChat) {
          return _json({'message': 'Không kết nối được phòng tư vấn.'}, 500);
        }
        return _json({
          'conversationId': 'conv-g2',
          'isStoreOpen': true,
          'storeHours': '07:30 – 21:30',
          'supportPhone': '0906 50 01 04',
          'quickPrompts': [
            'Tư vấn chọn sữa theo tuổi bé',
            'Kiểm tra Date lô hàng mới nhất',
          ],
          'messages': [
            {
              'id': 1,
              'senderType': 'system',
              'messageType': 'system',
              'body': 'Konni Mart Cam Ranh sẵn sàng hỗ trợ mẹ.',
            },
            {
              'id': 2,
              'senderType': 'staff',
              'senderName': 'Tư vấn viên Mai',
              'messageType': 'product_card',
              'body': 'Mẹ xem sữa Meiji nhé!',
              'payload': {
                'productId': 'prod-meiji',
                'name': 'Sữa Meiji Infant Formula Số 0 (800g)',
                'unit': 'Lon 800g',
                'image': '',
                'priceVnd': 525000,
              },
            },
            {
              'id': 3,
              'senderType': 'customer',
              'messageType': 'order_card',
              'body': 'Kiểm tra giúp mình đơn này nhé.',
              'payload': {
                'orderId': 'KM-9001',
                'payableVnd': 525000,
                'itemCount': 1,
              },
            },
          ],
        });
      }
      if (path.endsWith('/chat/read')) return _json({'ok': true});
      if (path.endsWith('/chat/unread')) return _json({'unreadCount': 0});
      if (path.endsWith('/orders')) {
        return _json({
          'orders': emptyNotifs
              ? []
              : [
                  {
                    'id': 'KM-20261229-001',
                    'status': 'confirmed',
                    'createdAt': '2026-12-29T08:00:00.000Z',
                    'updatedAt': '2026-12-29T09:00:00.000Z',
                    'items': [
                      {
                        'productId': 'prod-meiji',
                        'name': 'Sữa Meiji',
                        'quantity': 1,
                      }
                    ],
                    'amounts': {
                      'agreed': {'payableVnd': 525000}
                    },
                  },
                ],
        });
      }
      if (path.endsWith('/support-tickets')) return _json({'tickets': []});
      if (path.endsWith('/returns')) return _json({'returns': []});
      return _json({});
    }),
  ));
}

Widget _wrap(
  Widget child, {
  double textScale = 1.0,
  bool disableAnim = false,
  EdgeInsets viewInsets = EdgeInsets.zero,
  EdgeInsets padding = EdgeInsets.zero,
}) {
  return MaterialApp(
    theme: buildKonniTheme(),
    builder: (context, w) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: TextScaler.linear(textScale),
        disableAnimations: disableAnim,
        viewInsets: viewInsets,
        padding: padding,
      ),
      child: w!,
    ),
    home: child,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({
      'konni.buyer.session.group2.example.invalid': 'saved_session_token_g2',
    });
  });

  testWidgets('CatalogPage V2 pills are >= 44dp and sheets open cleanly at 320px/200%',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final shop = _makeTestShop(authenticated: true);
    await shop.initialize();

    await tester.pumpWidget(
      _wrap(Scaffold(body: CatalogPage(shop: shop, state: CatalogBrowseState()))),
    );
    await tester.pumpAndSettle();

    expect(tester.getSize(find.byKey(const Key('catalog-category'))).height,
        greaterThanOrEqualTo(44));
    expect(tester.getSize(find.byKey(const Key('catalog-filters'))).height,
        greaterThanOrEqualTo(44));
    expect(tester.getSize(find.byKey(const Key('catalog-sort'))).height,
        greaterThanOrEqualTo(44));

    // Open sort sheet
    await tester.tap(find.byKey(const Key('catalog-sort')));
    await tester.pumpAndSettle();
    expect(find.text('Sắp xếp sản phẩm'), findsOneWidget);
    await tester.tap(find.byTooltip('Đóng'));
    await tester.pumpAndSettle();

    // Open category sheet
    await tester.tap(find.byKey(const Key('catalog-category')));
    await tester.pumpAndSettle();
    expect(find.text('Bạn muốn mua gì?'), findsOneWidget);
    await tester.tap(find.byTooltip('Đóng'));
    await tester.pumpAndSettle();

    // Switch to 320px + 200% text scaling and open filter sheet
    tester.view.physicalSize = const Size(320, 760);
    await tester.pumpWidget(
      _wrap(
        Scaffold(body: CatalogPage(shop: shop, state: CatalogBrowseState())),
        textScale: 2.0,
        disableAnim: true,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('catalog-filters')));
    await tester.pumpAndSettle();
    expect(find.text('Lọc sản phẩm'), findsOneWidget);
    expect(tester.getSize(find.byKey(const Key('apply-catalog-filters'))).height,
        greaterThanOrEqualTo(48));
    expect(tester.takeException(), isNull);
  });

  testWidgets('NotificationsPage V2 has frameless AppBar, >= 44dp controls, and handles empty/error',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final shop = _makeTestShop(authenticated: true);
    await shop.initialize();

    await tester.pumpWidget(_wrap(NotificationsPage(shop: shop), disableAnim: true));
    await tester.pumpAndSettle();

    final appBar = tester.widget<AppBar>(find.byType(AppBar));
    expect(appBar.bottom, isNull);
    expect(appBar.scrolledUnderElevation, 0);
    expect(tester.getSize(find.text('Đọc Tất Cả')).height, greaterThanOrEqualTo(12));
    expect(tester.getSize(find.widgetWithText(TextButton, 'Đọc Tất Cả')).height,
        greaterThanOrEqualTo(44));
    expect(tester.getSize(find.widgetWithText(TextButton, 'Lưu mã').first).height,
        greaterThanOrEqualTo(44));
    expect(tester.takeException(), isNull);

    // Empty state
    final emptyShop = _makeTestShop(
      authenticated: true,
      emptyNotifs: true,
      emptyLedger: true,
    );
    await emptyShop.initialize();
    await tester.pumpWidget(
      _wrap(NotificationsPage(shop: emptyShop), textScale: 2.0, disableAnim: true),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Chưa có thông báo trong mục'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Error banner state
    final errShop = _makeTestShop(authenticated: true, failCatalogRefresh: true);
    await errShop.initialize();
    await errShop.refresh();
    tester.view.physicalSize = const Size(320, 760);
    await tester.pumpWidget(
      _wrap(NotificationsPage(shop: errShop), textScale: 2.0, disableAnim: true),
    );
    await tester.pumpAndSettle();
    expect(find.text('Thử lại'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ChatPage V2 has frameless AppBar, >= 44dp controls, and zero overflow at 320px/200%',
      (tester) async {
    tester.view.physicalSize = const Size(320, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final shop = _makeTestShop(authenticated: true);
    await shop.initialize();

    await tester.pumpWidget(_wrap(
      ChatPage(
        shop: shop,
        initialProduct: shop.product('prod-meiji'),
        initialOrder: const {'id': 'KM-9001', 'total': 525000},
      ),
      textScale: 2.0,
      disableAnim: true,
    ));
    await tester.pumpAndSettle();

    final appBar = tester.widget<AppBar>(find.byType(AppBar));
    expect(appBar.bottom, isNull);
    expect(appBar.scrolledUnderElevation, 0);
    expect(tester.getSize(find.widgetWithText(FilledButton, 'Gửi sản phẩm này')).height,
        greaterThanOrEqualTo(44));
    expect(tester.getSize(find.widgetWithText(FilledButton, 'Gửi đơn hàng này')).height,
        greaterThanOrEqualTo(44));
    expect(tester.getSize(find.byTooltip('Gửi tin nhắn')).height,
        greaterThanOrEqualTo(44));
    expect(tester.takeException(), isNull);
  });

  testWidgets('ChatPage V2 error state shows >= 48dp retry pill CTA at 320px/200%',
      (tester) async {
    tester.view.physicalSize = const Size(320, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final errShop = _makeTestShop(authenticated: true, failChat: true);
    await errShop.initialize();
    await tester.pumpWidget(_wrap(
      ChatPage(shop: errShop),
      textScale: 2.0,
      disableAnim: true,
    ));
    await tester.pumpAndSettle();
    expect(find.text('Không kết nối được phòng tư vấn.'), findsOneWidget);
    expect(tester.getSize(find.widgetWithText(FilledButton, 'Thử lại')).height,
        greaterThanOrEqualTo(48));
    expect(tester.takeException(), isNull);
  });

  testWidgets('LoyaltyPage V2 guest view has frameless AppBar and >= 48dp pill CTA at 320px/200%',
      (tester) async {
    tester.view.physicalSize = const Size(320, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final guestShop = _makeTestShop(authenticated: false);
    await guestShop.initialize();
    await tester.pumpWidget(_wrap(
      LoyaltyPage(shop: guestShop),
      textScale: 2.0,
      disableAnim: true,
    ));
    await tester.pumpAndSettle();

    final guestAppBar = tester.widget<AppBar>(find.byType(AppBar));
    expect(guestAppBar.bottom, isNull);
    expect(guestAppBar.scrolledUnderElevation, 0);
    expect(tester.getSize(find.widgetWithText(FilledButton, 'Đăng nhập bằng SĐT')).height,
        greaterThanOrEqualTo(48));
    expect(tester.takeException(), isNull);
  });

  testWidgets('LoyaltyPage V2 signed-in view has >= 44dp CTAs and zero overflow at 320px/200%',
      (tester) async {
    tester.view.physicalSize = const Size(320, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final memberShop = _makeTestShop(authenticated: true, points: 500);
    await memberShop.initialize();
    expect(memberShop.isMemberSignedIn, isTrue);
    await tester.pumpWidget(_wrap(
      LoyaltyPage(shop: memberShop),
      textScale: 2.0,
      disableAnim: true,
    ));
    await tester.pumpAndSettle();

    expect(find.text('500 điểm'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.widgetWithText(FilledButton, 'Đổi ngay'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(tester.getSize(find.widgetWithText(FilledButton, 'Đổi ngay')).height,
        greaterThanOrEqualTo(44));
    await tester.scrollUntilVisible(
      find.widgetWithText(FilledButton, 'Sao chép'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(tester.getSize(find.widgetWithText(FilledButton, 'Sao chép')).height,
        greaterThanOrEqualTo(44));
    await tester.scrollUntilVisible(
      find.text('Quà chào mừng thành viên'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Quà chào mừng thành viên'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('LoyaltyPage V2 shows clean empty ledger state', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final emptyLedgerShop = _makeTestShop(authenticated: true, emptyLedger: true);
    await emptyLedgerShop.initialize();
    expect(emptyLedgerShop.isMemberSignedIn, isTrue);
    await tester.pumpWidget(_wrap(
      LoyaltyPage(shop: emptyLedgerShop),
      textScale: 1.0,
      disableAnim: true,
    ));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.textContaining('Chưa có giao dịch điểm nào.'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.textContaining('Chưa có giao dịch điểm nào.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Group 2 regression guards: 320px pill widths, notif header wrap, short FilterSheet, Chat 2.5x',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    // 1. CatalogPage 320px 1.0x pills do not truncate to ~46px
    tester.view.physicalSize = const Size(320, 760);
    final shop = _makeTestShop(authenticated: true);
    await shop.initialize();
    await tester.pumpWidget(_wrap(
      Scaffold(body: CatalogPage(shop: shop, state: CatalogBrowseState())),
      textScale: 1.0,
    ));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.text('Danh mục')).width, greaterThanOrEqualTo(70));
    expect(tester.getSize(find.text('Bộ lọc')).width, greaterThanOrEqualTo(60));
    expect(tester.getSize(find.text('Sắp xếp')).width, greaterThanOrEqualTo(60));

    // 2. FilterSheet short viewport + keyboard open + safe area
    tester.view.physicalSize = const Size(390, 540);
    await tester.pumpWidget(_wrap(
      Scaffold(body: CatalogPage(shop: shop, state: CatalogBrowseState())),
      viewInsets: const EdgeInsets.only(bottom: 300),
      padding: const EdgeInsets.only(top: 44, bottom: 34),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('catalog-filters')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // 3. NotificationsPage 320px 200% order header does not collapse when unread > 0
    tester.view.physicalSize = const Size(320, 760);
    final errShop = _makeTestShop(authenticated: true, failCatalogRefresh: true);
    await errShop.initialize();
    await errShop.refresh();
    await tester.pumpWidget(_wrap(
      NotificationsPage(shop: errShop),
      textScale: 2.0,
      disableAnim: true,
    ));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Cập nhật đơn hàng'),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    expect(tester.getSize(find.text('Cập nhật đơn hàng')).width,
        greaterThanOrEqualTo(180));
    expect(tester.takeException(), isNull);

    // 4. ChatPage 320px 2.5x AppBar scales smoothly without overflow
    await tester.pumpWidget(_wrap(
      ChatPage(shop: shop),
      textScale: 2.5,
      disableAnim: true,
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // 5. LoyaltyPage hero subtitle passes AA contrast (not washed-out white70)
    await tester.pumpWidget(_wrap(
      LoyaltyPage(shop: shop),
      textScale: 1.0,
      disableAnim: true,
    ));
    await tester.pumpAndSettle();
    final sub = tester.widget<Text>(find.textContaining('Tương đương '));
    expect((sub.style?.color?.a ?? 0), greaterThanOrEqualTo(0.88));
    expect(tester.takeException(), isNull);
  });
}
