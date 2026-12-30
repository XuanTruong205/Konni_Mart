// ignore_for_file: deprecated_member_use
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:konni_mart/api.dart';
import 'package:konni_mart/gamification_widgets.dart';
import 'package:konni_mart/konni_theme.dart';
import 'package:konni_mart/member_screens.dart';
import 'package:konni_mart/orders.dart';
import 'package:konni_mart/shop.dart';
import 'package:konni_mart/variant_comparison.dart';

http.Response _json(Object data, {int status = 200}) => http.Response(
      jsonEncode(data),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

Future<Shop> _makeShop({
  Json? vietqrConfig,
  List<Json>? products,
}) async {
  final shop = Shop(
    StoreApi(
      base: 'https://remaining-v2.test.invalid',
      client: MockClient((r) async {
        final path = r.url.path;
        if (path.endsWith('/sessions/bootstrap')) {
          return _json({'sessionToken': 'rem-v2-session-123'});
        }
        if (path.endsWith('/catalog')) {
          return _json({
            'branch': {
              'id': 'branch-1',
              'acceptingNewOrders': true,
              'address': '35 Đường 22/8, P. Cam Linh, TP. Cam Ranh',
              'supportPhone': '0906 50 01 04',
            },
            if (vietqrConfig != null) 'vietqr': vietqrConfig,
            'products': products ??
                [
                  {
                    'id': 'm-size',
                    'product_group_id': 'merries-nb',
                    'sku_code': 'MR-M',
                    'name': 'Bỉm Merries Size M 64 miếng',
                    'unit_label': 'Bịch 64 miếng',
                    'brand': 'Merries',
                    'origin': 'Nhật Bản',
                    'target_market': 'Nội địa Nhật',
                    'import_channel': 'Chính ngạch',
                    'barcode': '4901301230843',
                    'stock': 8,
                    'price_vnd': 365000,
                    'variant_attributes': {'size': 'M', 'pack': '64 miếng'},
                  },
                  {
                    'id': 'l-size',
                    'product_group_id': 'merries-nb',
                    'sku_code': 'MR-L',
                    'name': 'Bỉm Merries Size L 54 miếng',
                    'unit_label': 'Bịch 54 miếng',
                    'brand': 'Merries',
                    'origin': 'Nhật Bản',
                    'target_market': 'Nội địa Nhật',
                    'import_channel': 'Chính ngạch',
                    'barcode': '4901301230850',
                    'stock': 0,
                    'price_vnd': 365000,
                    'variant_attributes': {'size': 'L', 'pack': '54 miếng'},
                  },
                ],
          });
        }
        if (path.endsWith('/orders/KM261230-7777')) {
          return _json({
            'id': 'KM261230-7777',
            'paymentMethod': 'bank_transfer',
            'statuses': {'order': 'pending', 'payment': 'pending_online'},
            'amounts': {
              'agreed': {'payableVnd': 365000},
            },
          });
        }
        return _json({});
      }),
    ),
  );
  await shop.initialize();
  return shop;
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  testWidgets(
      'ReferralPage renders signed-out prompt cleanly at 320px / 200% text scale with zero Opacity',
      (tester) async {
    tester.view.physicalSize = const Size(320, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final shop = await _makeShop();

    await tester.pumpWidget(
      MaterialApp(
        theme: buildKonniTheme(),
        builder: (c, child) => MediaQuery(
          data: MediaQuery.of(c)
              .copyWith(textScaler: const TextScaler.linear(2.0)),
          child: child!,
        ),
        home: ReferralPage(shop: shop),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Giới thiệu bạn bè'), findsOneWidget);
    expect(find.text('Chia sẻ mã'), findsOneWidget);
    expect(find.text('Bạn nhập mã'), findsOneWidget);
    expect(find.text('Cả hai nhận điểm'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Đăng nhập / Tạo mã giới thiệu'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Đăng nhập / Tạo mã giới thiệu'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Chưa có lượt mời thành công'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Chưa có lượt mời thành công'), findsOneWidget);
    expect(find.byType(Opacity), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'OrderPaymentPage never shows hardcoded fake bank account when vietqr is unconfigured',
      (tester) async {
    tester.view.physicalSize = const Size(320, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final shop = await _makeShop();
    final order = <String, dynamic>{
      'id': 'KM261230-7777',
      'paymentMethod': 'bank_transfer',
      'statuses': {'order': 'pending', 'payment': 'pending_online'},
      'amounts': {
        'agreed': {'payableVnd': 365000},
      },
    };

    await tester.pumpWidget(
      MaterialApp(
        theme: buildKonniTheme(),
        home: OrderPaymentPage(shop: shop, order: order),
      ),
    );
    await tester.pump();

    expect(find.text('Chưa cấu hình tài khoản ngân hàng tự động'), findsOneWidget);
    expect(find.textContaining('0099999999678'), findsNothing);
    expect(find.textContaining('MBBank'), findsNothing);
    expect(find.textContaining('970436'), findsNothing);
    expect(find.text('Sao chép Zalo / Hotline 0906 50 01 04'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'OrderPaymentPage shows real configured VietQR details and copy-all button',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final shop = await _makeShop(
      vietqrConfig: const {
        'bankBin': '970415',
        'bankName': 'VietinBank',
        'accountNo': '101872345678',
        'accountName': 'CONG TY KONNI MART',
        'transferPrefix': 'KM',
      },
    );
    final order = <String, dynamic>{
      'id': 'KM261230-7777',
      'paymentMethod': 'bank_transfer',
      'statuses': {'order': 'pending', 'payment': 'pending_online'},
      'amounts': {
        'agreed': {'payableVnd': 365000},
      },
    };

    await tester.pumpWidget(
      MaterialApp(
        theme: buildKonniTheme(),
        home: OrderPaymentPage(shop: shop, order: order),
      ),
    );
    await tester.pump();

    expect(find.text('Quét mã QR bằng ứng dụng ngân hàng'), findsOneWidget);
    expect(find.text('Sao chép tất cả thông tin CK'), findsOneWidget);
    expect(find.text('VietinBank'), findsOneWidget);
    expect(find.text('101872345678'), findsOneWidget);
    expect(find.text('CONG TY KONNI MART'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'VariantComparison renders side-by-side matrix on wide view, handles 320px/200%, and empty state',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final shop = await _makeShop();

    await tester.pumpWidget(
      MaterialApp(
        theme: buildKonniTheme(),
        home: VariantComparison(
          shop: shop,
          groupId: 'merries-nb',
          currentId: 'm-size',
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Tiêu chí'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const Key('compare-m-size')),
      300,
      scrollable: find.descendant(
        of: find.byKey(const Key('variant-comparison')),
        matching: find.byType(Scrollable),
      ),
    );
    expect(find.byKey(const Key('compare-m-size')), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const Key('compare-l-size')),
      300,
      scrollable: find.descendant(
        of: find.byKey(const Key('variant-comparison')),
        matching: find.byType(Scrollable),
      ),
    );
    expect(find.byKey(const Key('compare-l-size')), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Narrow 320px @ 200% text scaling -> stacks cleanly without matrix overflow
    tester.view.physicalSize = const Size(320, 740);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildKonniTheme(),
        builder: (c, child) => MediaQuery(
          data: MediaQuery.of(c)
              .copyWith(textScaler: const TextScaler.linear(2.0)),
          child: child!,
        ),
        home: VariantComparison(
          shop: shop,
          groupId: 'merries-nb',
          currentId: 'm-size',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Tiêu chí'), findsNothing);
    expect(find.byKey(const Key('compare-m-size')), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Empty group -> composed empty state
    await tester.pumpWidget(
      MaterialApp(
        theme: buildKonniTheme(),
        home: VariantComparison(
          shop: shop,
          groupId: 'missing-group',
          currentId: 'x',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Nhóm sản phẩm tạm ngừng bán'), findsOneWidget);
    expect(find.text('Quay lại'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'AddressEditorPage uses soft V2 layout with >=44dp save button and zero overflow at 320px/200%',
      (tester) async {
    tester.view.physicalSize = const Size(320, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final shop = await _makeShop();

    await tester.pumpWidget(
      MaterialApp(
        theme: buildKonniTheme(),
        builder: (c, child) => MediaQuery(
          data: MediaQuery.of(c)
              .copyWith(textScaler: const TextScaler.linear(2.0)),
          child: child!,
        ),
        home: AddressEditorPage(shop: shop),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('Thêm địa chỉ mới'), findsOneWidget);
    expect(
      tester.getSize(find.byKey(const Key('addr-save-btn'))).height,
      greaterThanOrEqualTo(44),
    );
    expect(tester.takeException(), isNull);
  });
}
