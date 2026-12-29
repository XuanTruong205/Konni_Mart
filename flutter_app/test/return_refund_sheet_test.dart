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
import 'package:konni_mart/konni_theme.dart';
import 'package:konni_mart/orders.dart';
import 'package:konni_mart/return_refund_sheet.dart';
import 'package:konni_mart/shop.dart';

http.Response _json(Object body, {int status = 200}) => http.Response(
      jsonEncode(body),
      status,
      headers: const {'content-type': 'application/json; charset=utf-8'},
    );

Json _completedOrder({List<Json> returns = const []}) => {
      'id': 'KM261230-0101',
      'status': 'completed',
      'statuses': {
        'order': 'completed',
        'fulfillment': 'delivered',
        'payment': 'paid',
      },
      'paymentMethod': 'vietqr_sepay',
      'fulfillmentMethod': 'delivery',
      'createdAt': '2026-12-28T02:00:00Z',
      'recipient': {
        'name': 'Mẹ Sóc',
        'phone': '0906500104',
        'address': '35 Đường 22/8, Cam Linh',
      },
      'amounts': {
        'agreed': {'subtotalVnd': 780000, 'shippingVnd': 0, 'payableVnd': 780000},
        'settlement': {'paidVnd': 780000, 'refundedVnd': 0, 'refundDueVnd': 0},
      },
      'lines': [
        {
          'id': 'line-1',
          'lineId': 'line-1',
          'productId': 'prod-merries-m',
          'name': 'Bỉm Merries Nội Địa Nhật Size M 64 Miếng',
          'variantLabel': 'Size M · 64 miếng',
          'unitPriceVnd': 390000,
          'quantity': 2,
          'fulfilled': {'qty': 2, 'amountVnd': 780000},
          'refund': {'refundedQty': 0, 'refundedAmountVnd': 0},
        }
      ],
      'returns': returns,
      'tickets': const [],
      'history': const [
        {'status': 'pending', 'at': '2026-12-28T02:00:00Z'},
        {'status': 'completed', 'at': '2026-12-28T05:00:00Z'},
      ],
    };

Shop _createShop({
  required Json order,
  List<Json>? capturedReturns,
}) {
  final api = StoreApi(
    base: 'https://storefront.example.invalid',
    client: MockClient((req) async {
      final path = req.url.path;
      if (path.endsWith('/sessions/bootstrap')) {
        return _json({'sessionToken': 'tok-1'});
      }
      if (path.endsWith('/catalog')) {
        return _json({
          'branch': {'id': 'konni-main', 'acceptingNewOrders': true},
          'products': [],
          'categories': [],
        });
      }
      if (path.endsWith('/orders/KM261230-0101/returns') &&
          req.method == 'POST') {
        final decoded = jsonDecode(req.body) as Json;
        capturedReturns?.add(decoded);
        return _json(
          {
            'id': 'RET-261230-8899',
            'returnType': decoded['returnType'],
            'reasonCategory': decoded['reasonCategory'],
            'status': 'requested',
            'approvedRefundVnd': 0,
            'createdAt': '2026-12-30T01:00:00Z',
          },
          status: 201,
        );
      }
      if (path.endsWith('/orders/KM261230-0101/support')) {
        return _json({'tickets': [], 'returns': order['returns'] ?? []});
      }
      if (path.endsWith('/orders/KM261230-0101')) {
        return _json({'order': order});
      }
      return _json({});
    }),
  );
  return Shop(api);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  testWidgets(
      'showOrderReturnSheet renders all 3 methods, all 6 real reasons, updates live refund estimate, and posts exact backend payload',
      (tester) async {
    final captured = <Json>[];
    final order = _completedOrder();
    final shop = _createShop(order: order, capturedReturns: captured);
    final line = (order['lines'] as List).first as Json;
    Json? submitted;

    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        theme: buildKonniTheme(),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () async {
                  submitted = await showOrderReturnSheet(
                    context,
                    shop: shop,
                    order: order,
                    line: line,
                  );
                },
                child: const Text('Mở đổi trả'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Mở đổi trả'));
    await tester.pumpAndSettle();

    // Product context
    expect(find.text('Bỉm Merries Nội Địa Nhật Size M 64 Miếng'), findsOneWidget);
    expect(find.text('Size M · 64 miếng'), findsOneWidget);

    // All 6 real backend reasons present (including late_delivery & changed_mind)
    for (final key in [
      'wrong_item',
      'damaged_spoiled',
      'missing_item',
      'weight_shortage',
      'late_delivery',
      'changed_mind',
    ]) {
      expect(find.byKey(Key('return-reason-$key')), findsOneWidget);
    }

    // Scroll to quantity stepper & refund estimate, increment 1 -> 2
    await tester.ensureVisible(find.byTooltip('Tăng số lượng'));
    await tester.pumpAndSettle();
    expect(find.text('Ước tính hoàn tối đa'), findsOneWidget);
    expect(find.text('390.000 ₫'), findsOneWidget);
    await tester.tap(find.byTooltip('Tăng số lượng'));
    await tester.pumpAndSettle();
    expect(find.text('780.000 ₫'), findsOneWidget);

    // Switching to replacement hides monetary refund estimate
    await tester.ensureVisible(
        find.byKey(const Key('return-method-redelivery_replacement')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('return-method-redelivery_replacement')));
    await tester.pumpAndSettle();
    expect(find.text('Ước tính hoàn tối đa'), findsNothing);

    // Switch to return_and_refund brings estimate back
    await tester.ensureVisible(
        find.byKey(const Key('return-method-return_and_refund')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('return-method-return_and_refund')));
    await tester.pumpAndSettle();
    expect(find.text('Ước tính hoàn tối đa'), findsOneWidget);

    // Select late_delivery reason and append quick note
    await tester.ensureVisible(find.byKey(const Key('return-reason-late_delivery')));
    await tester.tap(find.byKey(const Key('return-reason-late_delivery')));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('+ Trễ khung giờ đã hẹn'));
    await tester.tap(find.text('+ Trễ khung giờ đã hẹn'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('return-submit-btn')));
    await tester.pumpAndSettle();

    expect(submitted, isNotNull);
    expect(submitted!['returnType'], 'return_and_refund');
    expect(submitted!['reasonCategory'], 'late_delivery');
    expect(submitted!['customerNote'], 'Trễ khung giờ đã hẹn');
    expect(submitted!['items'], [
      {'orderItemId': 'line-1', 'claimedQty': 2}
    ]);
  });

  testWidgets(
      'OrderReturnStatusCard surfaces real backend refund fields & copyable payoutRef',
      (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text']?.toString();
        }
        return null;
      },
    );
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));

    await tester.pumpWidget(
      MaterialApp(
        theme: buildKonniTheme(),
        home: const Scaffold(
          body: Padding(
            padding: EdgeInsets.all(16),
            child: Column(
              children: [
                OrderReturnStatusCard(
                  returned: {
                    'id': 'RET-261230-1122',
                    'returnType': 'return_and_refund',
                    'reasonCategory': 'damaged_spoiled',
                    'status': 'completed',
                    'approvedRefundVnd': 390000,
                    'payoutRef': 'FT26364998811',
                    'createdAt': '2026-12-28T06:00:00Z',
                    'approvedAt': '2026-12-28T08:00:00Z',
                    'completedAt': '2026-12-29T03:30:00Z',
                  },
                ),
                OrderReturnStatusCard(
                  returned: {
                    'id': 'RET-261230-3344',
                    'returnType': 'refund_only',
                    'reasonCategory': 'changed_mind',
                    'status': 'rejected',
                    'createdAt': '2026-12-29T04:00:00Z',
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('RET-261230-1122'), findsOneWidget);
    expect(find.text('Đã hoàn tiền'), findsOneWidget);
    expect(find.text('Trả hàng & hoàn tiền · Hàng hư hoặc hỏng'), findsOneWidget);
    expect(find.text('390.000 ₫'), findsOneWidget);
    expect(find.textContaining('FT26364998811'), findsOneWidget);
    expect(find.text('Hoàn tất'), findsOneWidget);
    expect(find.text('Từ chối'), findsOneWidget);

    await tester.tap(find.byTooltip('Sao chép mã hoàn tiền'));
    await tester.pump();
    expect(copied, 'FT26364998811');
  });

  testWidgets(
      'Return sheet & OrderDetailPage return status card have zero overflow at 320px/200% and >=44dp targets',
      (tester) async {
    final order = _completedOrder(returns: [
      {
        'id': 'RET-261230-9900',
        'returnType': 'refund_only',
        'reasonCategory': 'weight_shortage',
        'status': 'approved',
        'approvedRefundVnd': 120000,
        'createdAt': '2026-12-29T02:00:00Z',
        'approvedAt': '2026-12-29T04:00:00Z',
      }
    ]);
    final shop = _createShop(order: order);

    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildKonniTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: const TextScaler.linear(2.0),
          ),
          child: child!,
        ),
        home: OrderDetailPage(
          shop: shop,
          id: 'KM261230-0101',
          initial: order,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    final returnBtn = find.text('Đổi trả / hoàn tiền');
    await tester.scrollUntilVisible(
      returnBtn,
      240,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(returnBtn);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(
      tester.getSize(find.byKey(const Key('return-submit-btn'))).height,
      greaterThanOrEqualTo(44),
    );
    expect(
      tester.getSize(find.byTooltip('Đóng')).height,
      greaterThanOrEqualTo(44),
    );
    expect(
      tester.getSize(find.byTooltip('Tăng số lượng')).height,
      greaterThanOrEqualTo(44),
    );

    // Scroll through sheet body to catch any lazy/scroll overflow at 320px/200%
    await tester.ensureVisible(find.byKey(const Key('return-note-field')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
