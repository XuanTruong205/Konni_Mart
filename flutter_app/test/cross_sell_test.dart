// ignore_for_file: deprecated_member_use
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:konni_mart/api.dart';
import 'package:konni_mart/growth_widgets.dart';
import 'package:konni_mart/shop.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response _reply(Object value, [int status = 200]) =>
    http.Response(jsonEncode(value), status,
        headers: {'content-type': 'application/json; charset=utf-8'});

Map<String, dynamic> _crossSellCatalog({
  bool fallbackEnabled = true,
  List<Map<String, dynamic>> rules = const [],
}) =>
    {
      'branch': {'id': 'cam-ranh', 'acceptingNewOrders': true},
      'crossSellFallbackEnabled': fallbackEnabled,
      'categories': [
        {'id': 'milk', 'name': 'Sữa Nhật'},
        {'id': 'accessories', 'name': 'Phụ kiện bình sữa'},
      ],
      'products': [
        {
          'id': 'anchor-milk',
          'sku_code': 'SKU-MILK',
          'name': 'Sữa Meiji Số 0',
          'category_id': 'milk',
          'unit_label': 'Lon 800g',
          'price_vnd': 520000,
          'stock': 10,
        },
        {
          'id': 'addon-bottle',
          'sku_code': 'SKU-BOT',
          'name': 'Bình Sữa Pigeon 160ml',
          'category_id': 'accessories',
          'unit_label': 'Bình',
          'price_vnd': 300000,
          'stock': 8,
        },
        {
          'id': 'addon-wipes',
          'sku_code': 'SKU-WIPES',
          'name': 'Khăn Ướt Wakodo',
          'category_id': 'accessories',
          'unit_label': 'Gói',
          'price_vnd': 45000,
          'stock': 20,
        },
      ],
      'crossSellRules': rules,
    };

Future<Shop> _initShop(Map<String, dynamic> catalog) async {
  SharedPreferences.setMockInitialValues({});
  FlutterSecureStorage.setMockInitialValues({});
  final api = StoreApi(
    base: 'https://example.test/api/v1',
    client: MockClient((req) async {
      if (req.url.path.endsWith('/catalog')) return _reply(catalog);
      return _reply({});
    }),
  );
  final shop = Shop(api);
  await shop.initialize();
  return shop;
}

void main() {
  test('resolveSmartCrossSell matches anchorCategoryIds, displayScope, schedule, title & deal price',
      () async {
    final now = DateTime.now();
    final catalog = _crossSellCatalog(
      fallbackEnabled: false,
      rules: [
        {
          'id': '11111111-1111-4111-8111-111111111111',
          'title': 'Deal bình sữa khi mua sữa Nhật',
          'subtitle': 'Giảm ngay 10% khi ghép đơn',
          'anchorCategoryIds': ['milk'],
          'suggestedProductIds': ['addon-bottle'],
          'displayScope': 'product_detail',
          'dealDiscountType': 'percent',
          'dealDiscountValue': 10,
          'startsAt': now.subtract(const Duration(hours: 1)).toIso8601String(),
          'expiresAt': now.add(const Duration(hours: 2)).toIso8601String(),
        },
        {
          'id': '22222222-2222-4222-8222-222222222222',
          'title': 'Chờ tương lai',
          'anchorCategoryIds': ['milk'],
          'suggestedProductIds': ['addon-wipes'],
          'displayScope': 'cart',
          'startsAt': now.add(const Duration(days: 1)).toIso8601String(),
        },
      ],
    );
    final shop = await _initShop(catalog);
    final milk = shop.product('anchor-milk')!;

    final pdPlan = resolveSmartCrossSell(shop, [milk], displayScope: 'product_detail');
    expect(pdPlan.title, 'Deal bình sữa khi mua sữa Nhật');
    expect(pdPlan.subtitle, 'Giảm ngay 10% khi ghép đơn');
    expect(pdPlan.offers, hasLength(1));
    expect(pdPlan.offers.first.product.id, 'addon-bottle');
    expect(pdPlan.offers.first.dealPrice, 270000);
    expect(pdPlan.offers.first.hasDeal, isTrue);

    // Cart scope skips product_detail-only rule and future-scheduled rule, and fallback is disabled.
    final cartPlan = resolveSmartCrossSell(shop, [milk], displayScope: 'cart');
    expect(cartPlan.offers, isEmpty);
  });

  testWidgets('SmartCrossSellSection renders deal price and records crossSellRuleId on add',
      (tester) async {
    final catalog = _crossSellCatalog(
      rules: [
        {
          'id': '11111111-1111-4111-8111-111111111111',
          'title': 'Ưu đãi ghép đơn bình sữa',
          'subtitle': 'Tiết kiệm 10%',
          'anchorProductId': 'anchor-milk',
          'suggestedProductIds': ['addon-bottle'],
          'displayScope': 'both',
          'dealDiscountType': 'percent',
          'dealDiscountValue': 10,
        },
      ],
    );
    final shop = await _initShop(catalog);
    final milk = shop.product('anchor-milk')!;
    final plan = resolveSmartCrossSell(shop, [milk], displayScope: 'product_detail');

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SmartCrossSellSection(
            shop: shop,
            offers: plan.offers,
            title: plan.title!,
            subtitle: plan.subtitle!,
          ),
        ),
      ),
    );

    expect(find.text('Ưu đãi ghép đơn bình sữa'), findsOneWidget);
    expect(find.text('-10% Deal'), findsOneWidget);
    expect(find.text('270.000 ₫'), findsOneWidget);
    expect(find.text('+ Mua kèm'), findsWidgets);

    await tester.tap(find.text('+ Mua kèm').first);
    await tester.pumpAndSettle();

    expect(shop.cart['addon-bottle'], 1);
    expect(
      shop.crossSellOrigins['addon-bottle'],
      '11111111-1111-4111-8111-111111111111',
    );
    final items = shop.checkoutItems();
    expect(items.first['crossSellRuleId'], '11111111-1111-4111-8111-111111111111');
  });
}
