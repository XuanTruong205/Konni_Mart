// ignore_for_file: deprecated_member_use
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:konni_mart/account_page.dart';
import 'package:konni_mart/api.dart';
import 'package:konni_mart/shop.dart';
import 'package:konni_mart/vietnam_address.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response _json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status,
        headers: {'content-type': 'application/json; charset=utf-8'});

Shop _makeShop({List<Json>? initialAddresses}) {
  var signedIn = false;
  final addresses = <Json>[...?initialAddresses];
  return Shop(StoreApi(
    base: 'https://member.example.invalid',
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
          'deliveryZones': [
            {
              'id': '00000000-0000-0000-0000-000000000001',
              'name': 'Phường Cam Linh',
              'active': true,
              'eta_text': '30 - 45 phút',
            }
          ],
          'promotions': [
            {
              'code': 'KONNI20',
              'name': 'Giảm 20.000đ đơn từ 300k',
              'description': 'Áp dụng cho khách hàng thành viên',
            }
          ],
          'products': [],
        });
      }
      if (path.endsWith('/sessions/bootstrap')) {
        return _json({'sessionToken': 'token_member_test_1234567890'});
      }
      if (path.endsWith('/orders')) {
        return _json({'orders': []});
      }
      if (path.endsWith('/auth/phone/request-otp')) {
        return _json({
          'ok': true,
          'phoneMasked': '090****104',
          'expiresInSeconds': 300,
          'deliveryChannel': 'pilot_demo',
          'demoOtp': '654321',
        });
      }
      if (path.endsWith('/auth/phone/verify-otp')) {
        signedIn = true;
        return _json({
          'customer': {
            'id': 'cust-1',
            'fullName': 'Mẹ Bắp',
            'phone': '0906500104',
            'defaultOosAction': 'remove_item',
          },
          'loyalty': {
            'enabled': true,
            'pointsBalance': 50,
            'lifetimeSpentVnd': 0,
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
            'ledger': [
              {
                'id': 1,
                'entryType': 'earn',
                'pointsDelta': 50,
                'balanceAfter': 50,
                'reason': 'Điểm chào mừng thành viên mới Konni Mart',
              }
            ],
          },
          'welcomeBonusAwarded': 50,
          'claimedOrders': 0,
        });
      }
      if (path.endsWith('/member/me')) {
        if (!signedIn) return _json({'authenticated': false});
        return _json({
          'authenticated': true,
          'customer': {
            'id': 'cust-1',
            'fullName': 'Mẹ Bắp',
            'phone': '0906500104',
            'defaultOosAction': 'remove_item',
          },
          'loyalty': {
            'enabled': true,
            'pointsBalance': 50,
            'lifetimeSpentVnd': 0,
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
            'ledger': [
              {
                'id': 1,
                'entryType': 'earn',
                'pointsDelta': 50,
                'balanceAfter': 50,
                'reason': 'Điểm chào mừng thành viên mới Konni Mart',
              }
            ],
          },
          'addressesCount': addresses.length,
          'ordersSummary': {
            'pending': 1,
            'processing': 0,
            'shipping': 0,
            'completed': 2,
          },
        });
      }
      if (path.endsWith('/member/addresses') && r.method == 'GET') {
        return _json({'addresses': addresses});
      }
      if (path.endsWith('/member/addresses') && r.method == 'POST') {
        final body = jsonDecode(r.body) as Json;
        final created = <String, dynamic>{
          'id': '00000000-0000-0000-0000-000000000099',
          ...body,
          'isDefault': true,
        };
        addresses
          ..clear()
          ..add(created);
        return _json({'address': created}, 201);
      }
      if (path.endsWith('/auth/logout')) {
        signedIn = false;
        return _json({'ok': true});
      }
      throw StateError('Unexpected request ${r.method} ${r.url.path}');
    }),
  ));
}

Future<void> _pumpAccount(
  WidgetTester tester,
  Shop shop, {
  double width = 390,
  double scale = 1,
}) async {
  tester.view.physicalSize = Size(width, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await shop.initialize();
  await tester.pumpWidget(MaterialApp(
    theme: ThemeData(useMaterial3: true),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(scale)),
      child: child!,
    ),
    home: Scaffold(body: AccountPage(shop: shop)),
  ));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await VietnamAddressDirectory.load();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  testWidgets(
      'Phone OTP login unlocks Member Hero, Loyalty history, and Address Book CRUD',
      (tester) async {
    final shop = _makeShop();
    await _pumpAccount(tester, shop);

    // Guest state shows login CTA
    expect(find.byKey(const Key('account-login-btn')), findsOneWidget);

    // Open Phone OTP auth sheet
    await tester.tap(find.byKey(const Key('account-login-btn')));
    await tester.pumpAndSettle();

    await tester.enterText(
        find.byKey(const Key('member-auth-phone')), '0906500104');
    await tester.enterText(find.byKey(const Key('member-auth-name')), 'Mẹ Bắp');
    await tester.tap(find.byKey(const Key('member-send-otp-btn')));
    await tester.pumpAndSettle();

    // Pilot demo OTP banner appears and 1-tap fills
    expect(find.byKey(const Key('member-fill-demo-otp')), findsOneWidget);
    await tester.tap(find.byKey(const Key('member-fill-demo-otp')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('member-verify-otp-btn')));
    await tester.pumpAndSettle();

    // Member card now displays name and tier/points
    expect(find.text('Mẹ Bắp'), findsOneWidget);
    expect(find.text('Thành viên · 50 điểm'), findsWidgets);

    // Open Loyalty page and confirm points ledger
    await tester.ensureVisible(find.byKey(const Key('account-loyalty-tile')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('account-loyalty-tile')));
    await tester.pumpAndSettle();
    expect(find.text('50 điểm'), findsOneWidget);
    expect(find.text('Điểm chào mừng thành viên mới Konni Mart'), findsOneWidget);

    // Navigate back and open Address Book
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('account-addresses-tile')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('account-addresses-tile')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('member-add-address-btn')), findsOneWidget);

    await tester.tap(find.byKey(const Key('member-add-address-btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('address-province')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Khanh Hoa');
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Khánh Hòa').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('address-ward')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Cam Linh');
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Cam Linh').last);
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const Key('addr-street-line')), '35 Đường 22/8');
    await tester.tap(find.byKey(const Key('addr-save-btn')));
    await tester.pumpAndSettle();

    expect(find.text('Mặc định'), findsOneWidget);
    expect(find.textContaining('35 Đường 22/8'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('AccountPage has zero overflow at 320px with 200% text scaling',
      (tester) async {
    final shop = _makeShop();
    await _pumpAccount(tester, shop, width: 320, scale: 2);
    expect(tester.takeException(), isNull);
  });
}
