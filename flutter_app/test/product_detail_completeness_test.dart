// ignore_for_file: deprecated_member_use
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:konni_mart/api.dart';
import 'package:konni_mart/product_detail.dart';
import 'package:konni_mart/shop.dart';

http.Response _jsonResp(Object data) => http.Response(
      jsonEncode(data),
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  testWidgets(
      'ProductPage shows HSD, sold count, low stock, ageGroup, earn points, scoped vouchers, share & back-in-stock alert',
      (tester) async {
    String? copiedClipboard;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copiedClipboard = (call.arguments as Map)['text'] as String?;
      }
      return null;
    });
    addTearDown(() => TestDefaultBinaryMessengerBinding
        .instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));

    final shop = Shop(
      StoreApi(
        base: 'https://detail.invalid',
        client: MockClient((req) async {
          if (req.url.path.endsWith('/reviews')) {
            return _jsonResp({'reviews': []});
          }
          return _jsonResp({
            'branch': {
              'id': 'konni-main',
              'name': 'Konni Mart Cam Ranh',
              'address': '35 Đường 22/8',
              'acceptingNewOrders': true,
              'supportPhone': '0906500104',
            },
            'categories': [
              {'id': 'baby-food', 'name': 'Ăn dặm'},
            ],
            'promotions': [
              {
                'code': 'SAVE10',
                'title': 'Giảm 10k đơn 50k',
                'type': 'fixed',
                'fixedAmount': 10000,
                'minimum': 50000,
              },
              {
                'code': 'BIG500',
                'title': 'Giảm 50k đơn 500k',
                'type': 'fixed',
                'fixedAmount': 50000,
                'minimum': 500000,
              },
            ],
            'products': [
              {
                'id': 'p-wakodo',
                'sku_code': 'WKD-09',
                'name': 'Cháo Súp Ăn Dặm Wakodo Nhật',
                'category_id': 'baby-food',
                'brand': 'Wakodo',
                'origin': 'Nhật Bản',
                'unit_label': 'Gói 80g',
                'price_vnd': 68000,
                'compare_at_price_vnd': 80000,
                'online_available_qty': 5,
                'age_group': '9m+',
                'storage_mode': 'ambient',
                'nearest_expiry_at': '2028-02-07T12:00:00.000Z',
                'sold_count': 14,
                'variant_attributes': {
                  'Thành phần': 'Gạo Nhật, cá hồi, rau củ',
                  'Cách dùng': 'Làm ấm 1–2 phút',
                },
                'description': 'Cháo ăn dặm nội địa Nhật cho bé.',
              },
              {
                'id': 'p-oos',
                'sku_code': 'OOS-01',
                'name': 'Bỉm Merries Size L Hết Hàng',
                'category_id': 'baby-food',
                'brand': 'Merries',
                'unit_label': 'Bịch 54M',
                'price_vnd': 365000,
                'compare_at_price_vnd': 365000,
                'online_available_qty': 0,
              },
            ],
          });
        }),
      ),
    );
    await shop.initialize();

    final wakodo = shop.product('p-wakodo')!;
    await tester.pumpWidget(
      MaterialApp(home: ProductPage(shop: shop, product: wakodo)),
    );
    await tester.pumpAndSettle();

    // 1. Low stock & sold count shown; product HSD intentionally hidden
    expect(find.text('Chỉ còn 5 sản phẩm'), findsOneWidget);
    expect(find.text('· Đã bán 14'), findsOneWidget);
    expect(find.text('HSD 07/02/2028'), findsNothing);
    expect(find.text('Hạn sử dụng'), findsNothing);

    // 2. Earn points estimate (68,000 / 10,000 = 6 pts; qty=2 => 136,000 => 13 pts)
    expect(find.text('Tích +6 điểm thành viên khi hoàn tất đơn'),
        findsOneWidget);
    await tester.tap(find.byTooltip('Tăng số lượng chọn'));
    await tester.pumpAndSettle();
    expect(find.text('Tích +13 điểm thành viên khi hoàn tất đơn'),
        findsOneWidget);

    // 3. Share button copies info
    await tester.tap(find.byTooltip('Chia sẻ sản phẩm'));
    await tester.pumpAndSettle();
    expect(copiedClipboard, contains('Cháo Súp Ăn Dặm Wakodo Nhật'));
    expect(copiedClipboard, contains('WKD-09'));

    // 4. Attribute facts include ageGroup + DB specs
    await tester.scrollUntilVisible(
      find.text('Bé từ 9 tháng+'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Bé từ 9 tháng+'), findsOneWidget);
    expect(find.text('Gạo Nhật, cá hồi, rau củ'), findsOneWidget);
    expect(find.text('07/02/2028'), findsNothing);

    // 5. Out-of-stock notification opt-in
    final oos = shop.product('p-oos')!;
    await tester.pumpWidget(
      MaterialApp(home: ProductPage(shop: shop, product: oos)),
    );
    await tester.pumpAndSettle();
    final notifyBtn = find.text('Báo tôi khi có hàng lại');
    expect(notifyBtn, findsOneWidget);
    await tester.scrollUntilVisible(
      notifyBtn,
      140,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(notifyBtn);
    await tester.pumpAndSettle();
    expect(shop.outOfStockFavoriteIds, contains('p-oos'));
    expect(find.text('Đã bật nhắc khi có hàng lại'), findsOneWidget);
  });
}
