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
import 'package:konni_mart/shop.dart';
import 'package:konni_mart/checkout.dart';

http.Response reply(Object b, [int status = 200]) =>
    http.Response(jsonEncode(b), status,
        headers: {'content-type': 'application/json; charset=utf-8'});
Json data(int price) => {
      'branch': {'id': 'branch'},
      'products': [
        {
          'id': 'm',
          'sku_code': 'TEST-M',
          'name': 'Bỉm kiểm thử',
          'category_id': 'baby',
          'unit_label': 'Gói M',
          'stock': 5,
          'price_vnd': price,
          'price_version': '$price'
        }
      ],
      'deliveryZones': [
        {
          'id': 'zone',
          'name': 'Phường Cam Linh',
          'ward_keywords': ['Cam Linh']
        }
      ]
    };
Json quoted(int price) => {
      'fingerprint': 'quote-$price',
      'total': price,
      'subtotal': price,
      'shipping': 0,
      'discount': 0
    };
Future<Shop> ready(Future<http.Response> Function(http.Request) handle) async {
  final shop = Shop(StoreApi(
      base: 'https://checkout.test.invalid', client: MockClient(handle)));
  await shop.initialize();
  await shop.setQuantity('m', 1);
  shop.checkoutDraft = {
    'name': 'Khách kiểm thử',
    'phone': '0912345678',
    'address': '35 Đường 22/8, Phường Cam Linh'
  };
  return shop;
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });
  testWidgets(
      'catalog changes invalidate an in-flight quote and require cart review',
      (tester) async {
    final first = Completer<http.Response>();
    var price = 24000;
    var calls = 0;
    final shop = await ready((r) async {
      if (r.url.path.endsWith('/catalog')) return reply(data(price));
      if (r.url.path.endsWith('/sessions/bootstrap'))
        return reply({'sessionToken': 'test-session-123456789'});
      if (r.url.path.endsWith('/checkout/quote')) {
        calls++;
        if (calls == 1) return first.future;
        return reply(quoted(price));
      }
      throw StateError('Unexpected endpoint');
    });
    await tester.pumpWidget(MaterialApp(home: CheckoutPage(shop: shop)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(calls, 1);
    price = 26000;
    await shop.refresh();
    first.complete(reply(quoted(24000)));
    await tester.pumpAndSettle();
    expect(find.text('Đặt hàng · 24.000 ₫'), findsNothing);
    expect(find.textContaining('kiểm tra lại giỏ', findRichText: true),
        findsOneWidget);
    expect(shop.cart['m'], 1);
    expect(find.text('Khách kiểm thử · 0912345678'), findsOneWidget);
  });
  testWidgets('expired quote recalculates and waits for a new explicit confirmation',(tester)async{
    var calls=0;var sends=0;
    final shop=await ready((r)async{
      if(r.url.path.endsWith('/catalog'))return reply(data(24000));
      if(r.url.path.endsWith('/sessions/bootstrap'))return reply({'sessionToken':'test-session-123456789'});
      if(r.url.path.endsWith('/orders')){sends++;return reply({},500);}
      calls++;
      return reply({...quoted(24000),'fingerprint':'quote-$calls','total':calls==1?24000:26000,'shipping':calls==1?0:2000,'expiresAt':DateTime.now().add(Duration(seconds:calls==1?3:1800)).toIso8601String()});
    });
    await tester.pumpWidget(MaterialApp(home:CheckoutPage(shop:shop)));await tester.pumpAndSettle();expect(find.text('24.000 ₫'),findsWidgets);expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton,'Đặt hàng')).onPressed,isNotNull);
    await tester.pump(const Duration(seconds:4));await tester.pumpAndSettle();expect(calls,2);expect(sends,0);expect(find.text('26.000 ₫'),findsWidgets);expect(shop.cart['m'],1);
    await tester.pumpWidget(const SizedBox());
  });
  for(final invalid in [{'total':24000,'subtotal':24000,'shipping':5000,'discount':0},{'total':24000.5,'subtotal':24000,'shipping':0,'discount':0},{'total':23000,'subtotal':24000,'shipping':-1000,'discount':0}])testWidgets('invalid quote components cannot enable order: $invalid',(tester)async{
    final shop=await ready((r)async{
      if(r.url.path.endsWith('/catalog'))return reply(data(24000));
      if(r.url.path.endsWith('/sessions/bootstrap'))return reply({'sessionToken':'test-session-123456789'});
      return reply({'fingerprint':'bad-quote',...invalid});
    });
    await tester.pumpWidget(MaterialApp(home:CheckoutPage(shop:shop)));await tester.pumpAndSettle();
    expect(find.text('Báo giá không hợp lệ hoặc đã hết hạn.'),findsOneWidget);expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton,'Đặt hàng')).onPressed,isNull);
  });

}
