// ignore_for_file: deprecated_member_use
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:konni_mart/api.dart';
import 'package:konni_mart/vietnam_address.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async { await VietnamAddressDirectory.load(); });
  test(
      'snapshot has 34 provinces, 3321 unique wards and resolves only same-province codes',
      () async {
    final d = VietnamAddressDirectory.fromJson(jsonDecode(
        await rootBundle.loadString('assets/vietnam-divisions-v2.json')));
    expect(d.provinces.length, 34);
    expect(
        d.provinces.fold<int>(0, (n, p) => n + rows(p['wards']).length), 3321);
    expect(d.resolve({'provinceCode': 56, 'wardCode': 22432})?['wardName'],
        'Phường Cam Linh');
    expect(
        d.resolve({'provinceCode': 1, 'wardCode': 22432})?['wardCode'], isNull);
    expect(d.resolve({'provinceCode': 99999}), isNull);
    expect(
        composeAdministrativeAddress(' 35 đường 22/8 ',
            d.resolve({'provinceCode': 56, 'wardCode': 22432})),
        '35 đường 22/8, Phường Cam Linh, Tỉnh Khánh Hòa');
  });
  testWidgets(
      'search without accents, choose ward, changing province clears ward; closing preserves value',
      (t) async {
    Json? value;
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: StatefulBuilder(
                builder: (c, update) => VietnamAddressFields(
                    value: value,
                    enabled: true,
                    onChanged: (v) => update(() => value = v))))));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('address-province')));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'khanh hoa');
    await t.pumpAndSettle();
    await t.tap(find.text('Tỉnh Khánh Hòa'));
    await t.pumpAndSettle();
    expect(value?['provinceCode'], 56);
    expect(value?['wardCode'], isNull);
    await t.tap(find.byKey(const Key('address-ward')));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'cam linh');
    await t.pumpAndSettle();
    await t.tap(find.text('Phường Cam Linh'));
    await t.pumpAndSettle();
    expect(value?['wardCode'], 22432);
    await t.tap(find.byKey(const Key('address-province')));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Đóng danh sách'));
    await t.pumpAndSettle();
    expect(value?['wardCode'], 22432);
    await t.tap(find.byKey(const Key('address-province')));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'ha noi');
    await t.pumpAndSettle();
    await t.tap(find.text('Thành phố Hà Nội'));
    await t.pumpAndSettle();
    expect(value?['provinceCode'], 1);
    expect(value?['wardCode'], isNull);
    expect(t.takeException(), isNull);
  });
  for (final width in [360.0, 390.0, 430.0])
    testWidgets('picker keeps large text within viewport $width', (t) async {
      t.view.physicalSize = Size(width, 850);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await t.pumpWidget(MaterialApp(
          builder: (c, child) => MediaQuery(
              data: MediaQuery.of(c)
                  .copyWith(textScaler: const TextScaler.linear(2)),
              child: child!),
          home: const Scaffold(
              body: VietnamAddressFields(
                  value: null, enabled: true, onChanged: ignore))));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('address-province')));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    });
}

void ignore(Json? _) {}
