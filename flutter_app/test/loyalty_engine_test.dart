// ignore_for_file: deprecated_member_use
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:konni_mart/api.dart';
import 'package:konni_mart/checkout.dart';
import 'package:konni_mart/growth_widgets.dart';
import 'package:konni_mart/member_screens.dart';
import 'package:konni_mart/shop.dart';
import 'package:konni_mart/vietnam_address.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response _json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status,
        headers: {'content-type': 'application/json; charset=utf-8'});

Shop _makeLoyaltyShop({
  int initialPoints = 800,
  String? blockedReasonOnQuote,
  List<Json>? initialRedeemedVouchers,
}) {
  var points = initialPoints;
  final redeemedVouchers = <Json>[...?initialRedeemedVouchers];
  final policy = <String, dynamic>{
    'pointValueVnd': 100,
    'onlineEarnVndPerPoint': 10000,
    'inStoreEarnVndPerPoint': 10000,
    'redeemEnabled': true,
    'minRedeemPoints': 1,
    'maxRedeemPctOfSubtotal': 50,
    'maxRedeemVndPerOrder': 0,
    'minOrderVndToRedeem': 0,
    'applyPointsToShipping': false,
  };

  final rewardCatalog = <Json>[
    {
      'id': '11111111-1111-4111-8111-111111111111',
      'title': 'Voucher giảm 15.000 ₫',
      'description': 'Áp dụng cho đơn từ 150.000đ',
      'pointsCost': 100,
      'type': 'fixed_amount',
      'fixedAmount': 15000,
      'percent': 0,
      'maximum': 0,
      'minimum': 150000,
      'validDays': 30,
      'stockLimit': null,
      'redeemedCount': 0,
    },
  ];

  Json buildLoyaltyJson() => {
        'enabled': true,
        'pointsBalance': points,
        'pointValueVnd': 100,
        'lifetimeSpentVnd': 500000,
        'tier': {'id': 'member', 'name': 'Thành viên', 'bonusRate': 1.0},
        'nextTier': {'id': 'silver', 'name': 'Hạng Bạc', 'minSpend': 2000000},
        'policy': policy,
        'rewardCatalog': rewardCatalog,
        'redeemedVouchers': redeemedVouchers,
        'ledger': [
          {
            'id': 1,
            'entryType': 'checkin',
            'pointsDelta': 50,
            'balanceAfter': points,
            'reason': 'Quà chào mừng thành viên',
            'createdAt': DateTime.now().toIso8601String(),
          },
        ],
      };

  return Shop(StoreApi(
    base: 'https://loyalty.example.invalid',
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
            {'id': 'cat-milk', 'name': 'Sữa Nhật'},
          ],
          'deliveryZones': [
            {
              'id': 'zone-national',
              'name': 'Giao hàng toàn quốc (Chuyển phát nhanh 2-4 ngày)',
              'active': true,
              'fee_vnd': 35000,
              'ward_keywords': ['Giao hàng toàn quốc'],
            },
          ],
          'promotions': [
            {
              'code': 'KONNI10K',
              'title': 'Giảm 10.000đ đơn từ 100.000đ',
              'type': 'fixed_amount',
              'fixedAmount': 10000,
              'minimum': 100000,
              'maximum': 10000,
            },
          ],
          'products': [
            {
              'id': 'prod-milk',
              'name': 'Sữa Glico Icreo Nhật Bản',
              'category_id': 'cat-milk',
              'price_vnd': 100000,
              'unit_label': 'Hộp',
              'stock': 10,
              'active': true,
            },
          ],
        });
      }
      if (path.endsWith('/sessions/bootstrap')) {
        return _json({'sessionToken': 'token_loyalty_test_123'});
      }
      if (path.endsWith('/member/me')) {
        return _json({
          'authenticated': true,
          'customer': {
            'id': 'cust-loyalty-1',
            'fullName': 'Mẹ Cam Ranh',
            'phone': '0334750241',
            'defaultOosAction': 'remove_item',
            'memberCode': 'KM99887766',
            'referralCode': 'KONNI9988',
          },
          'loyalty': buildLoyaltyJson(),
          'gamification': {
            'settings': {'checkinEnabled': true, 'referralEnabled': true},
            'checkin': {
              'checkedInToday': false,
              'streakDay': 0,
              'nextDay': 1,
              'dailyRewards': [5, 5, 10, 10, 15, 15, 50],
              'nextRewardPoints': 5,
            },
            'referral': {
              'code': 'KONNI9988',
              'referrerPoints': 30,
              'refereePoints': 30,
            },
          },
          'addressesCount': 1,
          'ordersSummary': {'total': 0},
        });
      }
      if (path.endsWith('/member/addresses')) {
        return _json({
          'addresses': [
            {
              'id': 'addr-1',
              'label': 'Nhà riêng',
              'recipientName': 'Xuân Trường',
              'recipientPhone': '0334750241',
              'streetLine': 'số nhà 23',
              'wardName': 'Phường Bạch Mai',
              'wardCode': '00292',
              'districtName': 'Quận Hai Bà Trưng',
              'districtCode': '007',
              'provinceName': 'Thành phố Hà Nội',
              'provinceCode': '01',
              'deliveryArea': 'Giao hàng toàn quốc (Chuyển phát nhanh 2-4 ngày)',
              'deliveryZoneId': 'zone-national',
              'isDefault': true,
            },
          ],
        });
      }
      if (path.endsWith('/orders')) {
        return _json({'orders': []});
      }
      if (path.endsWith('/quote')) {
        final body = jsonDecode(r.body) as Json;
        final redeem = integer(body['redeemPoints']);
        const subtotal = 100000;
        const shipping = 35000;
        final maxPts = blockedReasonOnQuote != null ? 0 : 500;
        final ptsRedeemed =
            blockedReasonOnQuote == null && redeem > 0 ? redeem.clamp(0, maxPts) : 0;
        final ptsDiscount = ptsRedeemed * 100;
        final total = subtotal + shipping - ptsDiscount;
        return _json({
          'fingerprint': 'LOYALTY-TEST-FP',
          'subtotal': subtotal,
          'shipping': shipping,
          'discount': 0,
          'pointValueVnd': 100,
          'maxRedeemablePoints': maxPts,
          'maxRedeemableVnd': maxPts * 100,
          'redeemBlockedReason': blockedReasonOnQuote,
          'pointsRedeemed': ptsRedeemed,
          'pointsDiscount': ptsDiscount,
          'estimatedEarnPoints': 10,
          'total': total,
          'expiresAt': DateTime.now()
              .add(const Duration(minutes: 5))
              .toIso8601String(),
          'paymentMethods': [
            {'code': 'cod', 'name': 'Tiền mặt (COD)', 'enabled': true},
          ],
        });
      }
      if (path.endsWith('/member/loyalty/redeem-voucher') && r.method == 'POST') {
        points = (points - 100).clamp(0, 999999);
        final created = <String, dynamic>{
          'code': 'KMPTS-TEST99',
          'title': 'Voucher giảm 15.000 ₫',
          'description': 'Áp dụng cho đơn từ 150.000đ',
          'type': 'fixed_amount',
          'percent': 0,
          'fixedAmount': 15000,
          'maximum': 15000,
          'minimum': 150000,
          'expiresAt': DateTime.now()
              .add(const Duration(days: 30))
              .toIso8601String(),
          'pointsCost': 100,
          'stackableWithPoints': true,
        };
        redeemedVouchers.insert(0, created);
        return _json({
          'replayed': false,
          'voucher': created,
          'loyalty': buildLoyaltyJson(),
        });
      }
      return _json({});
    }),
  ));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await VietnamAddressDirectory.load();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({
      'konni.buyer.session.loyalty.example.invalid': 'saved_session_token_loyalty',
    });
  });

  testWidgets(
      'CheckoutPage applies 100d/pt + 50% cap and shows estimated earn points preview',
      (tester) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final shop = _makeLoyaltyShop(initialPoints: 800);
    await shop.initialize();

    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(useMaterial3: true),
      home: CheckoutPage(shop: shop, buyNow: const ('prod-milk', 1)),
    ));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();

    expect(find.text('Dùng 500 điểm thành viên'), findsOneWidget);
    expect(find.text('Giảm tối đa 50.000 ₫ (tối đa 50% tiền hàng)'),
        findsOneWidget);

    await tester.tap(find.text('Dùng 500 điểm thành viên'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();

    expect(find.text('Đang giảm 50.000 ₫ (1 điểm = 100 ₫)'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Hoàn tất đơn nhận +10 điểm thành viên'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Hoàn tất đơn nhận +10 điểm thành viên'), findsOneWidget);
    expect(find.text('Đổi 500 điểm thành viên'), findsOneWidget);
    expect(find.text('-50.000 ₫'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'CheckoutPage disables points toggle and displays blocked reason when ineligible',
      (tester) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final shop = _makeLoyaltyShop(
      initialPoints: 300,
      blockedReasonOnQuote: 'Đơn tối thiểu 150.000 ₫ mới được dùng điểm.',
    );
    await shop.initialize();

    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(useMaterial3: true),
      home: CheckoutPage(shop: shop, buyNow: const ('prod-milk', 1)),
    ));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();

    expect(
        find.text('Đơn tối thiểu 150.000 ₫ mới được dùng điểm.'), findsOneWidget);
    final switchTile = tester.widget<SwitchListTile>(
        find.byType(SwitchListTile).first);
    expect(switchTile.onChanged, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'LoyaltyPage shows dynamic policy card and redeems points for personal KMPTS voucher',
      (tester) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final shop = _makeLoyaltyShop(initialPoints: 500);
    await shop.initialize();

    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(useMaterial3: true),
      home: LoyaltyPage(shop: shop),
    ));
    await tester.pumpAndSettle();

    expect(find.text('500 điểm'), findsOneWidget);
    expect(find.text('Đổi điểm lấy Voucher'), findsOneWidget);
    expect(find.text('Voucher giảm 15.000 ₫'), findsOneWidget);

    await tester.ensureVisible(find.text('Đổi ngay'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Đổi ngay'));
    await tester.pumpAndSettle();

    expect(find.text('Xác nhận đổi Voucher'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Đổi ngay').last);
    await tester.pumpAndSettle();

    expect(shop.memberLoyalty?['pointsBalance'], 400);
    await tester.scrollUntilVisible(
      find.text('400 điểm'),
      -200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('400 điểm'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Voucher đổi điểm của bạn'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Voucher đổi điểm của bạn'), findsOneWidget);
    expect(find.textContaining('KMPTS-TEST99'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Cách tích & đổi điểm'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Cách tích & đổi điểm'), findsOneWidget);
    expect(find.textContaining('1 điểm = 100 ₫'), findsOneWidget);
    expect(find.textContaining('tối đa 50% tiền hàng'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'showVoucherPickerSheet renders personal redeemed vouchers at top',
      (tester) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final shop = _makeLoyaltyShop(
      initialPoints: 400,
      initialRedeemedVouchers: [
        {
          'code': 'KMPTS-MY50K',
          'title': 'Voucher đổi điểm 15.000 ₫',
          'type': 'fixed_amount',
          'fixedAmount': 15000,
          'minimum': 50000,
          'maximum': 15000,
        },
      ],
    );
    await shop.initialize();

    String? selected;
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(useMaterial3: true),
      home: Scaffold(
        body: Builder(
          builder: (context) => ElevatedButton(
            onPressed: () => showVoucherPickerSheet(
              context,
              shop,
              subtotal: 120000,
              quantities: const {'prod-milk': 1},
              onSelectCode: (code) => selected = code,
            ),
            child: const Text('Mở kho mã'),
          ),
        ),
      ),
    ));

    await tester.tap(find.text('Mở kho mã'));
    await tester.pumpAndSettle();

    expect(find.text('Voucher đổi từ điểm của bạn'), findsOneWidget);
    expect(find.text('Voucher đổi điểm 15.000 ₫'), findsOneWidget);

    await tester.tap(find.text('Dùng mã').first);
    await tester.pumpAndSettle();

    expect(selected, 'KMPTS-MY50K');
    expect(tester.takeException(), isNull);
  });
}
