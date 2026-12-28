// ignore_for_file: deprecated_member_use
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:konni_mart/api.dart';
import 'package:konni_mart/chat_page.dart';
import 'package:konni_mart/main.dart';
import 'package:konni_mart/product_detail.dart';
import 'package:konni_mart/shop.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response _json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status,
        headers: {'content-type': 'application/json; charset=utf-8'});

Shop _makeChatShop({bool authenticated = true, int initialUnread = 2}) {
  var unread = authenticated ? initialUnread : 0;
  var nextMsgId = 10;
  final messages = <Json>[
    {
      'id': 1,
      'conversationId': 'conv-1',
      'senderType': 'system',
      'senderName': 'Konni Mart Cam Ranh',
      'messageType': 'system',
      'body': 'Xin chào! Konni Mart Cam Ranh (07:30 – 21:30) sẵn sàng tư vấn cho mẹ ạ.',
      'payload': const {},
      'createdAt': DateTime.now().toIso8601String(),
    },
    {
      'id': 2,
      'conversationId': 'conv-1',
      'senderType': 'staff',
      'senderName': 'Tư vấn viên Mai',
      'messageType': 'product_card',
      'body': 'Mẹ tham khảo sữa Meiji số 0 Date 2028 mới về ạ!',
      'payload': {
        'productId': 'prod-meiji',
        'name': 'Sữa Meiji Infant Formula Số 0 (800g)',
        'unit': 'Lon 800g',
        'image': '',
        'priceVnd': 525000,
        'stock': 12,
      },
      'createdAt': DateTime.now().toIso8601String(),
    },
  ];

  return Shop(StoreApi(
    base: 'https://chat.example.invalid',
    client: MockClient((r) async {
      final path = r.url.path;
      if (path.endsWith('/catalog')) {
        return _json({
          'branch': {
            'id': 'cam-ranh',
            'storeName': 'KONNI MART',
            'acceptingNewOrders': true,
            'supportPhone': '0906 50 01 04',
          },
          'categories': [
            {'id': 'cat-milk', 'name': 'Sữa Nhật'},
          ],
          'deliveryZones': [],
          'promotions': [],
          'products': [
            {
              'id': 'prod-meiji',
              'name': 'Sữa Meiji Infant Formula Số 0 (800g)',
              'category_id': 'cat-milk',
              'price_vnd': 525000,
              'unit_label': 'Lon 800g',
              'stock': 12,
              'active': true,
            },
          ],
        });
      }
      if (path.endsWith('/sessions/bootstrap')) {
        return _json({'sessionToken': 'token_chat_test_123'});
      }
      if (path.endsWith('/member/me')) {
        if (!authenticated) {
          return _json({'authenticated': false});
        }
        return _json({
          'authenticated': true,
          'customer': {
            'id': 'cust-chat-1',
            'fullName': 'Mẹ Cam Ranh',
            'phone': '0334750241',
            'memberCode': 'KM88990011',
          },
          'loyalty': {
            'enabled': true,
            'pointsBalance': 120,
            'pointValueVnd': 100,
            'tier': {'id': 'member', 'name': 'Thành viên'},
          },
          'addressesCount': 0,
          'ordersSummary': {'total': 0},
        });
      }
      if (path.endsWith('/member/chat/unread')) {
        return _json({'unreadCount': unread});
      }
      if (path.endsWith('/member/chat/read') && r.method == 'POST') {
        unread = 0;
        return _json({'ok': true});
      }
      if (path.endsWith('/member/chat/thread')) {
        return _json({
          'conversation': {'id': 'conv-1', 'status': 'open', 'unreadForCustomer': unread},
          'messages': messages,
          'quickPrompts': ['Tư vấn chọn sữa theo tuổi bé', 'Kiểm tra Date lô hàng'],
          'storeHours': '07:30 – 21:30',
          'supportPhone': '0906 50 01 04',
          'isStoreOpen': true,
        });
      }
      if (path.endsWith('/member/chat/messages') && r.method == 'POST') {
        final b = jsonDecode(r.body) as Json;
        final type = b['messageType'] ?? 'text';
        final created = <String, dynamic>{
          'id': ++nextMsgId,
          'conversationId': 'conv-1',
          'senderType': 'customer',
          'senderName': 'Mẹ Cam Ranh',
          'messageType': type,
          'body': b['body'] ?? '',
          'payload': type == 'product_card'
              ? {
                  'productId': b['productId'] ?? 'prod-meiji',
                  'name': 'Sữa Meiji Infant Formula Số 0 (800g)',
                  'unit': 'Lon 800g',
                  'image': '',
                  'priceVnd': 525000,
                  'stock': 12,
                }
              : const <String, dynamic>{},
          'createdAt': DateTime.now().toIso8601String(),
        };
        messages.add(created);
        return _json({'replayed': false, 'message': created}, 201);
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
      'konni.buyer.session.chat.example.invalid': 'saved_session_token_chat',
    });
  });

  testWidgets('openShopChat requires phone login when unauthenticated',
      (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    final shop = _makeChatShop(authenticated: false);
    await shop.initialize();

    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(useMaterial3: true),
      home: Scaffold(
        body: Builder(
          builder: (context) => ElevatedButton(
            onPressed: () => openShopChat(context, shop),
            child: const Text('Mở Chat'),
          ),
        ),
      ),
    ));

    await tester.tap(find.text('Mở Chat'));
    await tester.pumpAndSettle();

    expect(find.text('Đăng nhập bằng số điện thoại'), findsOneWidget);
    expect(find.text('Konni Mart Cam Ranh'), findsNothing);
  });

  testWidgets(
      'ChatPage renders product context, sends 1-tap product_card, sends text, and adds shop suggested product to cart',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final shop = _makeChatShop(authenticated: true, initialUnread: 2);
    await shop.initialize();
    await shop.refreshChatUnread();
    expect(shop.unreadChatCount, 2);

    final product = shop.product('prod-meiji')!;
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(useMaterial3: true),
      home: ChatPage(shop: shop, initialProduct: product),
    ));
    await tester.pumpAndSettle();

    // Opening ChatPage clears unread badge via markChatRead
    expect(shop.unreadChatCount, 0);

    // Product context banner + staff suggested product bubble rendered
    expect(find.text('Gửi sản phẩm này'), findsOneWidget);
    expect(find.text('Mẹ tham khảo sữa Meiji số 0 Date 2028 mới về ạ!'),
        findsOneWidget);

    // Tap "Thêm vào giỏ" inside staff product card
    await tester.tap(find.text('Thêm vào giỏ'));
    await tester.pump();
    expect(shop.cart['prod-meiji'], 1);
    await tester.pump(const Duration(seconds: 4));

    // Send 1-tap context product card
    await tester.tap(find.text('Gửi sản phẩm này'));
    await tester.pumpAndSettle();
    expect(find.text('Gửi sản phẩm này'), findsNothing);
    expect(find.textContaining('Mình muốn hỏi tư vấn sản phẩm'), findsOneWidget);

    // Send custom text message
    await tester.enterText(
        find.byType(TextField), 'Giao Cam Ranh chiều nay kịp không shop?');
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Giao Cam Ranh chiều nay kịp không shop?'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('KonniMart AppBar shows Chat unread badge and ProductPage shows Chat button',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final shop = _makeChatShop(authenticated: true, initialUnread: 3);
    await shop.initialize();
    await shop.refreshChatUnread();

    await tester.pumpWidget(KonniMart(shop: shop, showSplash: false));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();

    expect(find.byTooltip('Chat tư vấn'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);

    final product = shop.product('prod-meiji')!;
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(useMaterial3: true),
      home: ProductPage(shop: shop, product: product),
    ));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('detail-chat')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
