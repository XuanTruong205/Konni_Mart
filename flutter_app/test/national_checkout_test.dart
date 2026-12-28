// ignore_for_file: deprecated_member_use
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
import 'package:konni_mart/vietnam_address.dart';

void main() {
  setUpAll(() async { await VietnamAddressDirectory.load(); });
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });
  testWidgets(
      'national address composes quote and persists codes locally',
      (t) async {
    Json? quote;
    final shop = Shop(StoreApi(
        base: 'https://test.invalid',
        client: MockClient((r) async {
          Object result = {};
          if (r.url.path.endsWith('/catalog'))
            result = {
              'branch': {'id': 'branch','address':'Cam Ranh, Khánh Hòa'},
              'products': [
                {
                  'id': 'p',
                  'name': 'Kiểm thử',
                  'price_vnd': 24000,
                  'stock': 2,
                  'unit_label': 'Hộp'
                }
              ],
              'deliveryZones': [
                {
                  'id': 'z',
                  'name': 'Phường Cam Linh',
                  'ward_keywords': ['Cam Linh']
                }
              ]
            };
          if (r.url.path.endsWith('/bootstrap'))
            result = {'sessionToken': 'TEST'};
          if (r.url.path.endsWith('/quote')) {
            quote = object(jsonDecode(r.body));
            result = {
              'fingerprint': 'TEST',
              'subtotal': 24000,
              'shipping': 0,
              'total': 24000,
              'discount': 0,
              'expiresAt': DateTime.now()
                  .add(const Duration(minutes: 5))
                  .toIso8601String()
            };
          }
          return http.Response(jsonEncode(result), 200,
              headers: {'content-type': 'application/json; charset=utf-8'});
        })));
    await shop.initialize();
    await shop.setQuantity('p', 1);
    await t.pumpWidget(MaterialApp(home: CheckoutPage(shop: shop)));
    await t.pumpAndSettle();
    expect(find.textContaining('Nhập tên người nhận từ'), findsNothing);
    expect(find.text('Kiểm tra lại số điện thoại Việt Nam.'), findsNothing);

    final fields = find.byType(TextFormField);
    await t.enterText(fields.at(0), 'Người nhận');
    await t.pump();
    expect(find.text('Kiểm tra lại số điện thoại Việt Nam.'), findsNothing);
    await t.enterText(fields.at(1), '0912345678');
    await t.tap(find.byKey(const Key('address-province')));await t.pumpAndSettle();await t.enterText(find.byType(TextField).last,'khanh hoa');await t.pumpAndSettle();await t.tap(find.text('Tỉnh Khánh Hòa'));await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('address-ward')));await t.pumpAndSettle();await t.enterText(find.byType(TextField).last,'cam linh');await t.pumpAndSettle();await t.tap(find.text('Phường Cam Linh'));await t.pumpAndSettle();
    await t.enterText(find.byType(TextFormField).at(2), '35 đường 22/8');
    await t.pump(const Duration(milliseconds: 650));
    await t.pumpAndSettle();
    expect(find.text('Địa chỉ đầy đủ: 35 đường 22/8, Phường Cam Linh, Tỉnh Khánh Hòa'),
        findsOneWidget);
    expect(quote?['deliveryAddress'], '35 đường 22/8, Phường Cam Linh, Tỉnh Khánh Hòa');
    await Scrollable.ensureVisible(
      t.element(find.text('Lưu cho lần sau')),
      alignment: 0.25,
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Lưu cho lần sau'));
    await t.pumpAndSettle();
    await Scrollable.ensureVisible(
      t.element(find.text('Xong')),
      alignment: 0.25,
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Xong'));
    await t.pumpAndSettle();
    final saved=object(jsonDecode((await shop.api.storage.read(key:'konni.saved-recipient'))!));expect(object(saved['administrativeAddress'])['wardCode'],22432);expect(saved['streetDetail'],'35 đường 22/8');
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });
}
