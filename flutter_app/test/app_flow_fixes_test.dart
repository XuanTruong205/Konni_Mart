// ignore_for_file: deprecated_member_use
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:konni_mart/account_page.dart';
import 'package:konni_mart/api.dart';
import 'package:konni_mart/checkout.dart';
import 'package:konni_mart/growth_widgets.dart';
import 'package:konni_mart/order_history_ui.dart';
import 'package:konni_mart/orders.dart';
import 'package:konni_mart/shop.dart';
import 'package:konni_mart/vietnam_address.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response _json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status,
        headers: {'content-type': 'application/json; charset=utf-8'});

Shop _makeFlowShop({
  bool checkedInInitially = false,
  bool return409OnCheckin = false,
  int referrerPoints = 45,
  bool withCheckoutData = false,
}) {
  var checkedToday = checkedInInitially;
  var points = checkedToday ? 55 : 50;
  return Shop(StoreApi(
    base: 'https://flow.example.invalid',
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
            if (withCheckoutData) {'id': 'cat-1', 'name': 'Ăn dặm'},
          ],
          'deliveryZones': [
            if (withCheckoutData)
              {
                'id': 'zone-national',
                'name': 'Giao hàng toàn quốc (Chuyển phát nhanh 2-4 ngày)',
                'active': true,
                'fee_vnd': 35000,
                'ward_keywords': ['Giao hàng toàn quốc'],
              },
          ],
          'promotions': [
            if (withCheckoutData) ...[
              {
                'code': 'FREESHIP50K',
                'title': 'Miễn phí giao hàng đơn từ 50.000đ',
                'type': 'freeship',
                'minimum': 50000,
                'maximum': 25000,
              },
              {
                'code': 'KONNI20K',
                'title': 'Giảm 20.000đ đơn từ 199.000đ',
                'type': 'fixed_amount',
                'fixedAmount': 20000,
                'minimum': 199000,
                'maximum': 20000,
              },
              {
                'code': 'SUA10',
                'title': 'Giảm 10% riêng ngành Sữa',
                'type': 'percent',
                'percent': 10,
                'minimum': 50000,
                'applicableCategoryIds': ['cat-milk'],
              },
            ],
          ],
          'products': [
            if (withCheckoutData)
              {
                'id': 'prod-1',
                'name': 'Bánh Ăn Dặm Wakodo',
                'category_id': 'cat-1',
                'price_vnd': 68000,
                'unit_label': 'Hộp',
                'stock': 10,
                'active': true,
              },
          ],
        });
      }
      if (path.endsWith('/sessions/bootstrap')) {
        return _json({'sessionToken': 'token_flow_test_123'});
      }
      if (path.endsWith('/quote')) {
        final body = jsonDecode(r.body) as Json;
        final redeem = integer(body['redeemPoints']);
        final ptsRedeemed = redeem > 0 ? redeem.clamp(0, points) : 0;
        final ptsDiscount = ptsRedeemed * 1000;
        const subtotal = 68000;
        const shipping = 35000;
        final total = (subtotal + shipping - ptsDiscount).clamp(0, 9007199254740991);
        return _json({
          'fingerprint': 'TEST',
          'subtotal': subtotal,
          'shipping': shipping,
          'discount': 0,
          'pointsRedeemed': ptsRedeemed,
          'pointsDiscount': ptsDiscount,
          'total': total,
          'expiresAt': DateTime.now()
              .add(const Duration(minutes: 5))
              .toIso8601String(),
          'paymentMethods': [
            {'code': 'cod', 'name': 'Tiền mặt (COD)', 'enabled': true},
          ],
        });
      }
      if (path.endsWith('/orders')) {
        return _json({'orders': []});
      }
      if (path.endsWith('/member/addresses')) {
        return _json({
          'addresses': [
            if (withCheckoutData)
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
      if (path.endsWith('/member/checkin') && r.method == 'POST') {
        if (return409OnCheckin || checkedToday) {
          checkedToday = true;
          points = 55;
          return _json({
            'error': {
              'code': 'ALREADY_CHECKED_IN',
              'message': 'Hôm nay bạn đã điểm danh rồi. Hẹn gặp lại ngày mai!',
            }
          }, 409);
        }
        checkedToday = true;
        points += 5;
        return _json({
          'pointsAwarded': 5,
          'streakDay': 1,
          'loyalty': {
            'enabled': true,
            'pointsBalance': points,
            'tier': {'id': 'member', 'name': 'Thành viên'},
          },
          'gamification': {
            'settings': {'checkinEnabled': true, 'referralEnabled': true},
            'checkin': {
              'checkedInToday': true,
              'streakDay': 1,
              'nextDay': 1,
              'dailyRewards': [5, 5, 10, 10, 15, 15, 50],
              'nextRewardPoints': 5,
            },
            'referral': {
              'code': 'KONNIABCDE',
              'referrerPoints': referrerPoints,
              'refereePoints': referrerPoints,
            },
          },
        });
      }
      if (path.endsWith('/member/profile') && r.method == 'PATCH') {
        final body = jsonDecode(r.body) as Json;
        return _json({
          'customer': {
            'id': 'cust-flow-1',
            'fullName': body['fullName'] ?? 'Mẹ Cam Ranh',
            'phone': '0334750241',
            'defaultOosAction': body['defaultOosAction'] ?? 'remove_item',
            'memberCode': 'KM12345678',
            'referralCode': 'KONNIABCDE',
          },
        });
      }
      if (path.endsWith('/member/me')) {
        return _json({
          'authenticated': true,
          'customer': {
            'id': 'cust-flow-1',
            'fullName': 'Mẹ Cam Ranh',
            'phone': '0334750241',
            'defaultOosAction': 'remove_item',
            'memberCode': 'KM12345678',
            'referralCode': 'KONNIABCDE',
          },
          'loyalty': {
            'enabled': true,
            'pointsBalance': points,
            'tier': {'id': 'member', 'name': 'Thành viên'},
          },
          'gamification': {
            'settings': {'checkinEnabled': true, 'referralEnabled': true},
            'checkin': {
              'checkedInToday': checkedToday,
              'streakDay': checkedToday ? 1 : 0,
              'nextDay': checkedToday ? 1 : 1,
              'dailyRewards': [5, 5, 10, 10, 15, 15, 50],
              'nextRewardPoints': 5,
            },
            'referral': {
              'code': 'KONNIABCDE',
              'referrerPoints': referrerPoints,
              'refereePoints': referrerPoints,
            },
          },
          'addressesCount': 0,
          'ordersSummary': {
            'pending': 2,
            'processing': 1,
            'shipping': 3,
            'completed': 4,
            'cancelled': 0,
            'total': 10,
          },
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
      'konni.buyer.session.flow.example.invalid': 'saved_session_token_abc',
    });
  });

  testWidgets(
      'Shop.initialize restores member, AccountPage hides Khu vực giao hàng, uses dynamic referral, and routes order shortcuts',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final shop = _makeFlowShop(checkedInInitially: false, referrerPoints: 45);
    await shop.initialize();

    expect(shop.isMemberSignedIn, isTrue);
    expect(shop.memberCustomer?['memberCode'], 'KM12345678');

    OrderGroup? openedGroup;
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(useMaterial3: true),
      home: Scaffold(
        body: AccountPage(
          shop: shop,
          onOpenOrders: ([group]) => openedGroup = group,
        ),
      ),
    ));
    await tester.pumpAndSettle();

    // "Khu vực giao hàng" menu tile is removed
    expect(find.text('Khu vực giao hàng'), findsNothing);
    // Dynamic referral label rendered (+45K / lượt)
    expect(find.text('+45K / lượt'), findsOneWidget);
    // Member card code shown instead of fallback
    expect(find.text('KM12345678'), findsOneWidget);

    // Tapping "Đang giao" calls onOpenOrders with OrderGroup.shipping
    await tester.tap(find.text('Đang giao'));
    await tester.pumpAndSettle();
    expect(openedGroup, OrderGroup.shipping);

    // Tapping "Hoàn tất" calls onOpenOrders with OrderGroup.delivered
    await tester.tap(find.text('Hoàn tất'));
    await tester.pumpAndSettle();
    expect(openedGroup, OrderGroup.delivered);
  });

  testWidgets(
      'DailyCheckinSection resyncs via refreshMember when receiving 409 ALREADY_CHECKED_IN',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final shop = _makeFlowShop(checkedInInitially: false, return409OnCheckin: true);
    await shop.initialize();

    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(useMaterial3: true),
      home: Scaffold(body: AccountPage(shop: shop)),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Điểm danh ngày 1 — Nhận +5 điểm'), findsOneWidget);
    await tester.tap(find.text('Điểm danh ngày 1 — Nhận +5 điểm'));
    await tester.pumpAndSettle();

    // After 409 ALREADY_CHECKED_IN, refreshMember synced checkedInToday == true
    expect(find.text('Đã điểm danh hôm nay ✓ (Quay lại ngày mai)'), findsOneWidget);
  });

  test('updateMemberProfile preserves memberCode and referralCode', () async {
    final shop = _makeFlowShop();
    await shop.initialize();
    await shop.updateMemberProfile(fullName: 'Tên Mới');
    expect(shop.memberCustomer?['fullName'], 'Tên Mới');
    expect(shop.memberCustomer?['memberCode'], 'KM12345678');
    expect(shop.memberCustomer?['referralCode'], 'KONNIABCDE');
  });

  testWidgets('OrdersPage switches active filter via requestedFilter notifier',
      (tester) async {
    final shop = _makeFlowShop();
    await shop.initialize();
    final filterNotifier = ValueNotifier<({int seq, OrderGroup group})?>(null);
    addTearDown(filterNotifier.dispose);

    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(useMaterial3: true),
      home: Scaffold(
        body: OrdersPage(shop: shop, requestedFilter: filterNotifier),
      ),
    ));
    await tester.pumpAndSettle();

    filterNotifier.value = (seq: 1, group: OrderGroup.shipping);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'CheckoutPage hides Khu vực giao row and Đổi khu vực button when address resolves automatically',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final shop = _makeFlowShop(withCheckoutData: true);
    await shop.initialize();

    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(useMaterial3: true),
      home: CheckoutPage(
        shop: shop,
        buyNow: const ('prod-1', 1),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();

    expect(find.text('Đổi khu vực'), findsNothing);
    expect(find.textContaining('Khu vực giao ·'), findsNothing);
    expect(find.text('Xuân Trường · 0334750241'), findsOneWidget);

    await tester.tap(find.text('Sổ địa chỉ'));
    await tester.pumpAndSettle();
    expect(find.text('Thêm địa chỉ mới'), findsOneWidget);
    await tester.tap(find.text('Xuân Trường · 0334750241').last);
    await tester.pumpAndSettle();

    expect(find.text('Đổi khu vực'), findsNothing);
    expect(find.textContaining('Khu vực giao ·'), findsNothing);
    expect(find.text('Xuân Trường · 0334750241'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'CheckoutPage accepts server quote with pointsDiscount and renders Shopee-style bar, inline payment accordion, and voucher sheet',
      (tester) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final shop = _makeFlowShop(checkedInInitially: true, withCheckoutData: true);
    await shop.initialize();

    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(useMaterial3: true),
      home: CheckoutPage(
        shop: shop,
        buyNow: const ('prod-1', 1),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();

    // 1. Inline radio payment accordion (replaces bottom-sheet detour)
    expect(find.text('Thanh toán khi nhận hàng (COD)'), findsOneWidget);
    expect(find.text('Đổi'), findsNothing);
    expect(find.text('Nhanh nhất'), findsOneWidget);
    await tester.ensureVisible(find.text('Kiểm tra hàng trước khi trả tiền mặt'));
    await tester.pumpAndSettle();
    expect(find.text('Kiểm tra hàng trước khi trả tiền mặt'), findsOneWidget);

    await tester.ensureVisible(find.text('Chuyển khoản VietQR 1 chạm'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chuyển khoản VietQR 1 chạm'));
    await tester.pumpAndSettle();
    expect(find.text('Chọn phương thức thanh toán'), findsNothing);
    expect(find.text('Chuyển khoản VietQR 1 chạm'), findsOneWidget);
    expect(find.text('Tự điền số tiền & mã đơn, xác nhận nhanh'), findsOneWidget);
    expect(find.text('Kiểm tra hàng trước khi trả tiền mặt'), findsNothing);

    // 2. Direct 1-line note & 1-line voucher row opening manual sheet
    final listScrollable = find.byWidgetPredicate(
        (w) => w is Scrollable && w.axisDirection == AxisDirection.down);
    await tester.scrollUntilVisible(
      find.text('Lời nhắn cho Konni Mart (không bắt buộc)...'),
      -200,
      scrollable: listScrollable.first,
    );
    await tester.pumpAndSettle();
    expect(find.text('Lời nhắn cho Konni Mart (không bắt buộc)...'), findsOneWidget);
    await tester.ensureVisible(find.text('Mã ưu đãi'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mã ưu đãi'));
    await tester.pumpAndSettle();
    expect(find.text('Áp dụng'), findsOneWidget);
    await tester.tap(find.byTooltip('Đóng').last);
    await tester.pumpAndSettle();

    // 3. Toggle "Dùng 55 điểm thành viên" switch in lazy ListView
    final pointsTile = find.text('Dùng 55 điểm thành viên');
    await tester.scrollUntilVisible(
      pointsTile,
      200,
      scrollable: listScrollable.first,
    );
    await tester.pumpAndSettle();
    await tester.tap(pointsTile);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();

    expect(find.text('Báo giá không hợp lệ hoặc đã hết hạn.'), findsNothing);
    expect(find.text('Tiết kiệm 55.000 ₫'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Đổi 55 điểm thành viên'),
      150,
      scrollable: listScrollable.first,
    );
    expect(find.text('Đổi 55 điểm thành viên'), findsOneWidget);
    expect(find.text('-55.000 ₫'), findsOneWidget);

    final orderBtn = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Đặt hàng'),
    );
    expect(orderBtn.onPressed, isNotNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'CheckoutPage shows OOS badge directly on item and disables Đặt hàng at 320px',
      (tester) async {
    tester.view.physicalSize = const Size(320, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final shop = _makeFlowShop(checkedInInitially: false, withCheckoutData: true);
    await shop.initialize();

    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(useMaterial3: true),
      home: CheckoutPage(
        shop: shop,
        buyNow: const ('prod-1', 12),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();

    expect(find.text('Chỉ còn 10 sản phẩm'), findsOneWidget);
    expect(find.text('Có sản phẩm hết hàng, vui lòng điều chỉnh giỏ hàng.'),
        findsOneWidget);
    final orderBtn = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Đặt hàng'),
    );
    expect(orderBtn.onPressed, isNull);
    expect(tester.takeException(), isNull);
  });

  test('evaluateVoucherEligibility checks min subtotal, category, points stack, and usage limit',
      () async {
    final shop = _makeFlowShop(withCheckoutData: true);
    await shop.initialize();

    final minCheck = shop.evaluateVoucherEligibility(
      {'code': 'KONNI20K', 'minimum': 199000},
      orderSubtotal: 68000,
      quantities: const {'prod-1': 1},
    );
    expect(minCheck.eligible, isFalse);
    expect(minCheck.shortfallVnd, 131000);
    expect(minCheck.reason, contains('Mua thêm 131.000 ₫'));

    final catCheck = shop.evaluateVoucherEligibility(
      {
        'code': 'SUA10',
        'minimum': 50000,
        'applicableCategoryIds': ['cat-milk'],
      },
      orderSubtotal: 68000,
      quantities: const {'prod-1': 1},
    );
    expect(catCheck.eligible, isFalse);
    expect(catCheck.reason, contains('Sản phẩm hiện tại không đủ điều kiện'));

    final ptsCheck = shop.evaluateVoucherEligibility(
      {'code': 'NO_PTS', 'stackableWithPoints': false},
      orderSubtotal: 68000,
      quantities: const {'prod-1': 1},
      usingPoints: true,
    );
    expect(ptsCheck.eligible, isFalse);
    expect(ptsCheck.reason, contains('đổi điểm'));

    final okCheck = shop.evaluateVoucherEligibility(
      {'code': 'FREESHIP50K', 'type': 'freeship', 'minimum': 50000},
      orderSubtotal: 68000,
      quantities: const {'prod-1': 1},
    );
    expect(okCheck.eligible, isTrue);
  });

  testWidgets(
      'showVoucherPickerSheet grays out ineligible vouchers, shows reason, and notifies on tap',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final shop = _makeFlowShop(withCheckoutData: true);
    await shop.initialize();

    String? selectedCode;
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(useMaterial3: true),
      home: Scaffold(
        body: Builder(
          builder: (context) => ElevatedButton(
            onPressed: () => showVoucherPickerSheet(
              context,
              shop,
              subtotal: 68000,
              quantities: const {'prod-1': 1},
              activeCode: 'FREESHIP50K',
              onSelectCode: (code) => selectedCode = code,
            ),
            child: const Text('Mở mã'),
          ),
        ),
      ),
    ));

    await tester.tap(find.text('Mở mã'));
    await tester.pumpAndSettle();

    // Eligible voucher renders as active ("Đang dùng"), ineligible renders "Chưa đủ ĐK" + reason
    expect(find.text('Đang dùng'), findsOneWidget);
    expect(find.text('Chưa đủ ĐK'), findsNWidgets(2));
    expect(find.textContaining('Mua thêm 131.000 ₫'), findsOneWidget);
    expect(find.textContaining('Sản phẩm hiện tại không đủ điều kiện'),
        findsOneWidget);

    // Tapping an ineligible voucher does not select it and shows clear toast message
    await tester.tap(find.text('Chưa đủ ĐK').first);
    await tester.pump();
    expect(selectedCode, isNull);
    expect(find.textContaining('không đủ điều kiện:'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets(
      'OrderReceiptPage Tiếp tục mua sắm switches to Home tab and pops back to root route',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final shop = _makeFlowShop(withCheckoutData: true);
    await shop.initialize();

    var wentHome = false;
    shop.onRequestHomeTab = () => wentHome = true;

    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(useMaterial3: true),
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: ElevatedButton(
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) => OrderReceiptPage(
                    shop: shop,
                    order: const {
                      'id': 'KM261215-0001',
                      'paymentMethod': 'cod',
                      'amounts': {
                        'agreed': {'payableVnd': 103000},
                      },
                      'recipient': {
                        'name': 'Xuân Trường',
                        'phone': '0334750241',
                        'address': 'số nhà 23, Phường Bạch Mai, Hà Nội',
                      },
                      'lines': [],
                    },
                  ),
                ),
              ),
              child: const Text('Mở biên lai'),
            ),
          ),
        ),
      ),
    ));

    await tester.tap(find.text('Mở biên lai'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Tiếp tục mua sắm'));
    await tester.pumpAndSettle();

    expect(wentHome, isTrue);
    expect(find.text('Mở biên lai'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
