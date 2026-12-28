// ignore_for_file: deprecated_member_use
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:konni_mart/account_page.dart';
import 'package:konni_mart/api.dart';
import 'package:konni_mart/gamification_widgets.dart';
import 'package:konni_mart/order_history_ui.dart';
import 'package:konni_mart/shop.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response _json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status,
        headers: {'content-type': 'application/json; charset=utf-8'});

Shop _makeV2AccountShop({
  bool startSignedIn = false,
  String fullName = 'Mẹ Bắp',
  String phone = '0906500104',
  String memberCode = 'KM88776655',
  bool loyaltyEnabled = true,
  bool checkinEnabled = true,
  int streakDay = 2,
  bool checkedInToday = false,
  int pointsBalance = 120,
  int lifetimeSpentVnd = 850000,
  int addressesCount = 2,
  bool zaloFollowedOa = true,
  Map<String, int>? ordersSummary,
  int promoCount = 3,
}) {
  var signedIn = startSignedIn;
  final summary = ordersSummary ??
      const {'pending': 2, 'processing': 1, 'shipping': 3, 'completed': 7};
  return Shop(StoreApi(
    base: 'https://v2acc.example.invalid',
    client: MockClient((r) async {
      final path = r.url.path;
      if (path.endsWith('/sessions/bootstrap')) {
        return _json({'sessionToken': 'token_v2_acc_test'});
      }
      if (path.endsWith('/catalog')) {
        return _json({
          'branch': {
            'id': 'cam-ranh',
            'storeName': 'Konni Mart Cam Ranh',
            'storeAddress': '35 Đường 22/8, P. Cam Linh, TP. Cam Ranh',
            'acceptingNewOrders': true,
            'supportPhone': '0906 50 01 04',
          },
          'zaloMiniApp': {
            'appId': '1234567890',
            'oaId': '9876543210',
          },
          'categories': [
            {'id': 'milk', 'name': 'Sữa'}
          ],
          'promotions': [
            for (var i = 0; i < promoCount; i++)
              {
                'code': 'KM$i',
                'name': 'Ưu đãi $i',
                'description': 'Mô tả ưu đãi $i',
              }
          ],
          'products': [],
        });
      }
      if (path.endsWith('/orders')) {
        return _json({'orders': []});
      }
      if (path.endsWith('/member/me')) {
        if (!signedIn) return _json({'authenticated': false});
        return _json({
          'authenticated': true,
          'customer': {
            'id': 'cust-v2',
            'fullName': fullName,
            'phone': phone,
            'memberCode': memberCode,
            'referralCode': 'KONNIV2',
            'zaloFollowedOa': zaloFollowedOa,
          },
          'loyalty': {
            'enabled': loyaltyEnabled,
            'pointsBalance': pointsBalance,
            'lifetimeSpentVnd': lifetimeSpentVnd,
            'pointValueVnd': 1000,
            'tier': {
              'id': 'member',
              'name': 'Thành viên',
              'minSpend': 0,
              'bonusRate': 1.0,
            },
            'nextTier': {
              'id': 'silver',
              'name': 'Hạng Bạc',
              'minSpend': 2000000,
              'bonusRate': 1.2,
            },
            'ledger': [],
          },
          'gamification': {
            'settings': {'checkinEnabled': checkinEnabled},
            'checkin': {
              'checkedInToday': checkedInToday,
              'streakDay': streakDay,
              'nextDay': streakDay + 1,
              'dailyRewards': [5, 5, 10, 10, 15, 15, 50],
            },
            'referral': {
              'code': 'KONNIV2',
              'referrerPoints': 40,
              'refereePoints': 30,
              'totalReferred': 2,
              'totalEarnedPoints': 80,
            },
            'memberCard': {
              'memberCode': memberCode,
            },
          },
          'addressesCount': addressesCount,
          'ordersSummary': summary,
        });
      }
      if (path.endsWith('/member/addresses')) {
        return _json({'addresses': []});
      }
      if (path.endsWith('/auth/logout')) {
        signedIn = false;
        return _json({'ok': true});
      }
      throw StateError('Unexpected request ${r.method} ${r.url.path}');
    }),
  ));
}

Future<void> _pumpPage(
  WidgetTester tester,
  Shop shop, {
  double width = 390,
  double height = 844,
  double scale = 1.0,
  bool disableAnimations = false,
  void Function([OrderGroup? group])? onOpenOrders,
}) async {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await shop.initialize();
  await tester.pumpWidget(MaterialApp(
    theme: ThemeData(useMaterial3: true),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: TextScaler.linear(scale),
        disableAnimations: disableAnimations,
      ),
      child: child!,
    ),
    home: Scaffold(
      body: AccountPage(shop: shop, onOpenOrders: onOpenOrders),
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({
      'konni.buyer.session.v2acc.example.invalid': 'tok_v2_acc',
    });
  });

  testWidgets('Guest state renders V2 hero benefits, metrics, and >=44dp CTA',
      (tester) async {
    final shop = _makeV2AccountShop(startSignedIn: false, promoCount: 4);
    await _pumpPage(tester, shop);

    expect(find.text('Tích điểm & ưu đãi mỗi đơn'), findsOneWidget);
    expect(find.text('+50 điểm chào mừng'), findsOneWidget);
    expect(find.text('Lưu địa chỉ'), findsOneWidget);
    expect(find.text('Thẻ quét tại quầy'), findsOneWidget);

    final loginBtn = find.byKey(const Key('account-login-btn'));
    expect(loginBtn, findsOneWidget);
    expect(tester.getSize(loginBtn).height, greaterThanOrEqualTo(44));

    // Metrics show real promo count
    expect(find.text('4'), findsOneWidget);
    // Logout card is hidden in guest state
    expect(find.byKey(const Key('account-logout-tile')), findsNothing);
    // Tier progress card is hidden in guest state
    expect(find.byKey(const Key('member-tier-progress-card')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Signed-in state shows formatted phone, barcode quick action, tier card, check-in streak, and routes all order groups',
      (tester) async {
    final shop = _makeV2AccountShop(
      startSignedIn: true,
      fullName: 'Mẹ Bắp',
      phone: '0906500104',
      memberCode: 'KM88776655',
      streakDay: 2,
      pointsBalance: 120,
      addressesCount: 2,
      zaloFollowedOa: true,
    );
    final opened = <OrderGroup?>[];
    await _pumpPage(tester, shop, onOpenOrders: ([g]) => opened.add(g));

    // Member hero shows name, formatted phone, tier pill, points, barcode CTA
    expect(find.text('Mẹ Bắp'), findsOneWidget);
    expect(find.text('0906 500 104'), findsOneWidget);
    expect(find.text('120'), findsWidgets);
    expect(find.byKey(const Key('account-hero-barcode-btn')), findsOneWidget);
    expect(
      tester.getSize(find.byKey(const Key('account-hero-barcode-btn'))).height,
      greaterThanOrEqualTo(44),
    );
    expect(
      tester.getSize(find.byKey(const Key('account-edit-profile-btn'))).height,
      greaterThanOrEqualTo(44),
    );

    // Embedded gamification cards are harmonized rounded cards
    expect(find.byKey(const Key('member-tier-progress-card')), findsOneWidget);
    expect(find.byKey(const Key('daily-checkin-card')), findsOneWidget);
    expect(find.text('Chuỗi 2/7 ngày'), findsOneWidget);
    expect(
      tester.getSize(find.byKey(const Key('daily-checkin-btn'))).height,
      greaterThanOrEqualTo(44),
    );

    // Order shortcuts route all 4 statuses + "Lịch sử đơn"
    final ordersCard = find.byKey(const Key('account-orders-card'));
    await tester.ensureVisible(ordersCard);
    await tester.pumpAndSettle();
    for (final entry in <(String, OrderGroup)>[
      ('Lịch sử đơn', OrderGroup.all),
      ('Chờ xác nhận', OrderGroup.pending),
      ('Chuẩn bị', OrderGroup.processing),
      ('Đang giao', OrderGroup.shipping),
      ('Hoàn tất', OrderGroup.delivered),
    ]) {
      await tester.tap(find.text(entry.$1));
      await tester.pumpAndSettle();
    }
    expect(opened, [
      OrderGroup.all,
      OrderGroup.pending,
      OrderGroup.processing,
      OrderGroup.shipping,
      OrderGroup.delivered,
    ]);

    // Hero barcode button opens barcode modal sheet
    await tester.scrollUntilVisible(
      find.byKey(const Key('account-hero-barcode-btn')),
      -200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('account-hero-barcode-btn')));
    await tester.pumpAndSettle();
    expect(find.text('Thẻ thành viên Konni Mart'), findsOneWidget);
    expect(find.text('KM88776655'), findsWidgets);
    await tester.tap(find.byTooltip('Đóng'));
    await tester.pumpAndSettle();

    // All key tiles are present with >=44dp height
    for (final k in [
      'account-member-card-tile',
      'account-referral-tile',
      'account-loyalty-tile',
      'account-addresses-tile',
      'account-promos-tile',
      'account-zalo-oa-tile',
      'account-logout-tile',
    ]) {
      final finder = find.byKey(Key(k));
      await tester.scrollUntilVisible(
        finder,
        240,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(finder, findsOneWidget);
      expect(tester.getSize(finder).height, greaterThanOrEqualTo(44));
    }

    // Dynamic referral reward + member code uniqueness
    expect(find.text('+40K / lượt'), findsOneWidget);
    expect(find.text('2 địa chỉ'), findsOneWidget);
    expect(find.text('Đã quan tâm'), findsOneWidget);
    expect(find.text('KM88776655'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Logout confirmation cancel keeps session, confirm logs out',
      (tester) async {
    final shop = _makeV2AccountShop(startSignedIn: true);
    await _pumpPage(tester, shop);

    final logoutTile = find.byKey(const Key('account-logout-tile'));
    await tester.scrollUntilVisible(
      logoutTile,
      260,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(logoutTile);
    await tester.pumpAndSettle();

    // Cancel keeps user signed in
    expect(find.text('Đăng xuất tài khoản?'), findsOneWidget);
    await tester.tap(find.text('Hủy'));
    await tester.pumpAndSettle();
    expect(shop.isMemberSignedIn, isTrue);

    // Confirm signs out and switches cleanly to guest hero
    await tester.tap(logoutTile);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Đăng xuất'));
    await tester.pumpAndSettle();
    expect(shop.isMemberSignedIn, isFalse);

    await tester.scrollUntilVisible(
      find.byKey(const Key('account-login-btn')),
      -300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('account-login-btn')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Edge cases: empty name/phone, disabled loyalty/checkin hide optional cards',
      (tester) async {
    final shop = _makeV2AccountShop(
      startSignedIn: true,
      fullName: '',
      phone: '',
      loyaltyEnabled: false,
      checkinEnabled: false,
    );
    await _pumpPage(tester, shop, disableAnimations: true);

    expect(find.text('Thành viên Konni Mart'), findsOneWidget);
    expect(find.byKey(const Key('member-tier-progress-card')), findsNothing);
    expect(find.byKey(const Key('daily-checkin-card')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Signed-in AccountPage has zero overflow at 320px with 200% text scaling',
      (tester) async {
    final shop = _makeV2AccountShop(
      startSignedIn: true,
      fullName: 'Nguyễn Thị Khánh Huyền Cam Ranh',
      phone: '0906500104',
      streakDay: 6,
      pointsBalance: 1250,
    );
    await _pumpPage(tester, shop, width: 320, scale: 2.0);
    expect(tester.takeException(), isNull);

    // Scroll all the way down to make sure offscreen cards & rows also render without overflow
    final scrollable = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.byKey(const Key('account-logout-tile')),
      300,
      scrollable: scrollable,
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Guest AccountPage has zero overflow at 320px with 200% text scaling and reduced motion',
      (tester) async {
    final shop = _makeV2AccountShop(startSignedIn: false);
    await _pumpPage(
      tester,
      shop,
      width: 320,
      scale: 2.0,
      disableAnimations: true,
    );
    final scrollable = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.byKey(const Key('account-zalo-oa-tile')),
      300,
      scrollable: scrollable,
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Parses string/num points & order counts, falls back to customer.name & memberCard.memberCode, handles +84 & emoji initial',
      (tester) async {
    final shop = Shop(StoreApi(
      base: 'https://v2acc.example.invalid',
      client: MockClient((r) async {
        final path = r.url.path;
        if (path.endsWith('/sessions/bootstrap')) {
          return _json({'sessionToken': 'token_v2_acc_test'});
        }
        if (path.endsWith('/catalog')) {
          return _json({
            'branch': {
              'id': 'cam-ranh',
              'storeName': 'Konni Mart Cam Ranh',
              'acceptingNewOrders': true,
              'supportPhone': '0906 50 01 04',
            },
            'categories': [],
            'promotions': [],
            'products': [],
          });
        }
        if (path.endsWith('/orders')) return _json({'orders': []});
        if (path.endsWith('/member/addresses')) return _json({'addresses': []});
        if (path.endsWith('/member/me')) {
          return _json({
            'authenticated': true,
            'customer': {
              'id': 'cust-edge',
              'name': '👩 Mẹ Sóc',
              'phone': '+84906500104',
              'memberCode': '',
            },
            'loyalty': {
              'enabled': true,
              'pointsBalance': '350',
              'lifetimeSpentVnd': 0,
              'tier': {'id': 'member', 'name': 'Thành viên', 'bonusRate': 1.0},
            },
            'gamification': {
              'settings': {'checkinEnabled': false},
              'memberCard': {'memberCode': 'KM99887766'},
            },
            'ordersSummary': {
              'pending': '4',
              'processing': 1.0,
              'shipping': '2',
              'completed': 125,
            },
          });
        }
        return _json({});
      }),
    ));
    await _pumpPage(tester, shop, disableAnimations: true);

    expect(find.text('👩 Mẹ Sóc'), findsOneWidget);
    expect(find.text('👩'), findsOneWidget);
    expect(find.text('0906 500 104'), findsOneWidget);
    expect(find.text('350'), findsOneWidget);
    expect(find.text('4'), findsOneWidget);
    expect(find.text('99+'), findsOneWidget);
    expect(find.text('125'), findsNothing);

    await tester.scrollUntilVisible(
      find.byKey(const Key('account-member-card-tile')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('KM99887766'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'showMemberBarcodeSheet has zero overflow at 320px with 200% text scaling and >=44dp copy button',
      (tester) async {
    final shop = _makeV2AccountShop(startSignedIn: true, fullName: 'Mẹ Bắp');
    await _pumpPage(tester, shop, width: 320, height: 640, scale: 2.0, disableAnimations: true);

    await tester.tap(find.byKey(const Key('account-hero-barcode-btn')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final copyBtn = find.widgetWithText(OutlinedButton, 'Sao chép mã thẻ');
    expect(copyBtn, findsOneWidget);
    expect(tester.getSize(copyBtn).height, greaterThanOrEqualTo(44));
    expect(find.byType(SingleChildScrollView), findsWidgets);
  });

  testWidgets(
      'AccountPage clears bottom floating nav inset and preserves Material inside hero card',
      (tester) async {
    final shop = _makeV2AccountShop(startSignedIn: true);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await shop.initialize();
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(useMaterial3: true),
      home: MediaQuery(
        data: const MediaQueryData(
          size: Size(390, 844),
          padding: EdgeInsets.only(bottom: 112),
        ),
        child: Scaffold(body: AccountPage(shop: shop)),
      ),
    ));
    await tester.pumpAndSettle();

    // Edit profile button has a Material ancestor inside the gradient ClipRRect so ripples render
    final editBtn = find.byKey(const Key('account-edit-profile-btn'));
    final clipRRect = find.ancestor(of: editBtn, matching: find.byType(ClipRRect)).first;
    expect(
      find.descendant(
        of: clipRRect,
        matching: find.byWidgetPredicate((w) => w is Material && w.type == MaterialType.transparency),
      ),
      findsOneWidget,
    );

    // ListView bottom padding clears the floating nav bar inset (112 + 24)
    final listView = tester.widget<ListView>(find.byType(ListView).first);
    final pad = listView.padding! as EdgeInsets;
    expect(pad.bottom, greaterThanOrEqualTo(112 + 20));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'AccountPage removes redundant Semantics wrappers and DailyCheckinSection has no zero-width borders',
      (tester) async {
    final semantics = tester.ensureSemantics();
    try {
      final shop = _makeV2AccountShop(startSignedIn: true, streakDay: 1);
      await _pumpPage(tester, shop, disableAnimations: true);

      // Single clean label on Lịch sử đơn (not duplicated "Xem lịch sử đơn hàng\nLịch sử đơn")
      final historyNode = tester.getSemantics(find.text('Lịch sử đơn'));
      expect(historyNode.label, 'Xem lịch sử đơn hàng');

      // Single clean tooltip/label on edit profile button (no duplicate Semantics wrapper)
      final editNode =
          tester.getSemantics(find.byKey(const Key('account-edit-profile-btn')));
      expect(editNode.tooltip, 'Chỉnh sửa hồ sơ');
      expect(editNode.label, isEmpty);

      // No BorderSide with width == 0.0 inside DailyCheckinSection
      final containers = tester.widgetList<Container>(
        find.descendant(
          of: find.byType(DailyCheckinSection),
          matching: find.byType(Container),
        ),
      );
      for (final c in containers) {
        final dec = c.decoration;
        if (dec is BoxDecoration && dec.border is Border) {
          final b = dec.border! as Border;
          expect(b.top.width, isNot(0.0));
          expect(b.bottom.width, isNot(0.0));
          expect(b.left.width, isNot(0.0));
          expect(b.right.width, isNot(0.0));
        }
      }
    } finally {
      semantics.dispose();
    }
  });
}
