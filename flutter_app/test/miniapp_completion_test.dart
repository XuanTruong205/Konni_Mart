// ignore_for_file: deprecated_member_use
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:konni_mart/account_page.dart';
import 'package:konni_mart/api.dart';
import 'package:konni_mart/member_screens.dart';
import 'package:konni_mart/orders.dart';
import 'package:konni_mart/shop.dart';
import 'package:konni_mart/zalo_bridge.dart';

http.Response _jsonResp(Object data, {int status = 200}) =>
    http.Response(jsonEncode(data), status,
        headers: {'content-type': 'application/json; charset=utf-8'});

Shop _buildCompletionShop({
  required Future<http.Response> Function(http.Request) handler,
}) =>
    Shop(StoreApi(
      base: 'https://completion.example.invalid',
      client: MockClient(handler),
    ));

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
  });

  test('zalo_bridge defaults cleanly outside Zalo runtime', () async {
    expect(isZaloMiniAppRuntime(), isFalse);
    final id = await requestZaloIdentity();
    expect(id.ok, isFalse);
    expect(id.reason, 'NOT_IN_ZALO');
    final follow = await followZaloOfficialAccount('123456789');
    expect(follow.ok, isFalse);
    expect(follow.reason, 'NOT_IN_ZALO');
  });

  testWidgets('OrderPaymentPage renders ZaloPay payment card and transfer fallback',
      (tester) async {
    var createdSession = false;
    final shop = _buildCompletionShop(handler: (r) async {
      final path = r.url.path;
      if (path.endsWith('/sessions/bootstrap')) {
        return _jsonResp({'sessionToken': 'tok-zlp-1'});
      }
      if (path.endsWith('/catalog')) {
        return _jsonResp({
          'branch': {'id': 'konni-main', 'acceptingNewOrders': true},
          'paymentConfig': {
            'zalopayEnabled': true,
            'zalopayPhone': '0906500104',
          },
          'products': [],
        });
      }
      if (path.endsWith('/zalopay-create')) {
        createdSession = true;
        return _jsonResp({
          'mode': 'zalopay_transfer',
          'orderId': 'KM261224-0001',
          'amount': 185000,
          'zalopayPhone': '0906500104',
          'accountName': 'KONNI MART CAM RANH',
          'transferContent': 'KONNIKM2612240001',
        });
      }
      if (path.endsWith('/orders/KM261224-0001')) {
        return _jsonResp({
          'id': 'KM261224-0001',
          'paymentMethod': 'zalopay',
          'statuses': {'order': 'pending', 'payment': 'pending_online'},
          'amounts': {
            'agreed': {'payableVnd': 185000}
          },
        });
      }
      return _jsonResp({});
    });

    await shop.initialize();
    final order = {
      'id': 'KM261224-0001',
      'paymentMethod': 'zalopay',
      'statuses': {'order': 'pending', 'payment': 'pending_online'},
      'amounts': {
        'agreed': {'payableVnd': 185000}
      },
    };

    await tester.pumpWidget(MaterialApp(
      home: OrderPaymentPage(shop: shop, order: order),
    ));
    await tester.pumpAndSettle();

    expect(createdSession, isTrue);
    expect(find.text('Thanh toán Ví ZaloPay'), findsOneWidget);
    expect(find.text('Thanh toán qua Ví ZaloPay'), findsOneWidget);
    expect(find.text('Chuyển nhanh'), findsOneWidget);
    expect(find.textContaining('0906500104'), findsWidgets);
    expect(find.text('Mở ZaloPay'), findsOneWidget);
  });

  testWidgets('Review dialog renders photo upload button with 0/4 counter',
      (tester) async {
    final shop = _buildCompletionShop(handler: (r) async {
      final path = r.url.path;
      if (path.endsWith('/sessions/bootstrap')) {
        return _jsonResp({'sessionToken': 'tok-rev-1'});
      }
      if (path.endsWith('/catalog')) {
        return _jsonResp({
          'branch': {'id': 'konni-main', 'acceptingNewOrders': true},
          'products': [],
        });
      }
      if (path.endsWith('/orders/KM-DEL-1')) {
        return _jsonResp({
          'id': 'KM-DEL-1',
          'createdAt': '2026-12-24T01:00:00Z',
          'statuses': {
            'order': 'completed',
            'fulfillment': 'delivered',
            'payment': 'paid',
          },
          'amounts': {
            'agreed': {'payableVnd': 320000},
            'fulfilled': {'payableVnd': 320000},
          },
          'lines': [
            {
              'productId': 'prod-1',
              'lineId': 'line-1',
              'name': 'Sữa Meiji Infant Formula Số 0',
              'unit': 'Lon 800g',
              'agreed': {'qty': 1, 'lineTotalVnd': 320000},
              'fulfilled': {'qty': 1, 'lineTotalVnd': 320000},
            }
          ],
        });
      }
      if (path.endsWith('/support')) {
        return _jsonResp({'tickets': [], 'returns': []});
      }
      return _jsonResp({});
    });

    await shop.initialize();
    await tester.pumpWidget(MaterialApp(
      home: OrderDetailPage(shop: shop, id: 'KM-DEL-1'),
    ));
    await tester.pumpAndSettle();

    final reviewBtn = find.text('Đánh giá');
    await tester.scrollUntilVisible(
      reviewBtn,
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(reviewBtn, findsOneWidget);
    await tester.tap(reviewBtn);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('review-add-photo-btn')), findsOneWidget);
    expect(find.text('Thêm ảnh (0/4)'), findsOneWidget);
  });

  testWidgets('Zalo login config, signInWithZalo, and AccountPage Zalo OA tile work cleanly',
      (tester) async {
    var verifiedZalo = false;
    var signedIn = false;
    final shop = _buildCompletionShop(handler: (r) async {
      final path = r.url.path;
      if (path.endsWith('/sessions/bootstrap')) {
        return _jsonResp({'sessionToken': 'tok-zalo-1'});
      }
      if (path.endsWith('/catalog')) {
        return _jsonResp({
          'branch': {
            'id': 'konni-main',
            'acceptingNewOrders': true,
            'supportPhone': '0906 50 01 04',
          },
          'zaloMiniApp': {
            'appId': '1234567890123456',
            'oaId': '987654321',
            'oaName': 'Konni Mart Cam Ranh',
          },
          'products': [],
        });
      }
      if (path.endsWith('/auth/zalo-verify')) {
        verifiedZalo = true;
        signedIn = true;
        return _jsonResp({
          'customerId': 'cust-z1',
          'name': 'Mẹ Sóc',
          'avatar': '',
          'memberCode': 'KMZALO01',
          'referralCode': 'KONNIZ1',
          'zaloFollowedOa': false,
          'claimedOrders': 0,
          'welcomeBonusAwarded': 50,
        });
      }
      if (path.endsWith('/member/me')) {
        if (!signedIn) return _jsonResp({'authenticated': false});
        return _jsonResp({
          'authenticated': true,
          'customer': {
            'id': 'cust-z1',
            'fullName': 'Mẹ Sóc',
            'phone': '',
            'memberCode': 'KMZALO01',
            'referralCode': 'KONNIZ1',
            'zaloUserId': 'zalo-u1',
            'zaloFollowedOa': false,
          },
          'loyalty': {
            'enabled': true,
            'pointsBalance': 50,
            'tier': {'id': 'member', 'name': 'Thành viên', 'bonusRate': 1.0},
          },
          'ordersSummary': {'pending': 0, 'processing': 0, 'shipping': 0, 'completed': 0},
        });
      }
      if (path.endsWith('/orders')) return _jsonResp({'orders': []});
      if (path.endsWith('/member/addresses')) return _jsonResp({'addresses': []});
      return _jsonResp({});
    });

    await shop.initialize();
    expect(shop.catalog?.zaloMiniApp['appId'], '1234567890123456');

    final authRes = await shop.signInWithZalo(
      zaloUserId: 'zalo-u1',
      displayName: 'Mẹ Sóc',
    );
    expect(verifiedZalo, isTrue);
    expect(authRes['welcomeBonusAwarded'], 50);
    expect(shop.isMemberSignedIn, isTrue);

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: AccountPage(shop: shop)),
    ));
    await tester.pumpAndSettle();

    final oaTile = find.byKey(const Key('account-zalo-oa-tile'));
    await tester.scrollUntilVisible(
      oaTile,
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(oaTile, findsOneWidget);
    expect(find.text('Quan tâm Zalo OA Konni Mart'), findsOneWidget);

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (ctx) => FilledButton(
            onPressed: () => showPhoneAuthSheet(ctx, shop),
            child: const Text('Mở Auth'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('Mở Auth'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('member-zalo-quick-login-btn')), findsOneWidget);
  });
}
