// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:konni_mart/api.dart';
import 'package:konni_mart/checkout.dart';
import 'package:konni_mart/konni_theme.dart';
import 'package:konni_mart/motion_ui.dart';
import 'package:konni_mart/order_history_ui.dart';
import 'package:konni_mart/orders.dart';
import 'package:konni_mart/shop.dart';

http.Response _json(Object data, {int status = 200}) => http.Response(
      jsonEncode(data),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

Json _orderFixture({
  String id = 'KM261230-0001',
  String orderState = 'pending',
  String fulfillment = 'unassigned',
  String fulfillmentMethod = 'delivery',
  int payableVnd = 240000,
  List<Json> history = const [],
  List<Json> shipments = const [],
}) =>
    {
      'id': id,
      'createdAt': '2026-12-30T01:00:00Z',
      'fulfillmentMethod': fulfillmentMethod,
      'statuses': {
        'order': orderState,
        'fulfillment': fulfillment,
        'payment': orderState == 'completed' ? 'paid' : 'unpaid',
      },
      'paymentMethod': 'cod',
      'amounts': {
        'agreed': {'payableVnd': payableVnd},
        'fulfilled': {'payableVnd': payableVnd},
      },
      'history': history,
      'shipments': shipments,
      'lines': [
        {
          'productId': 'p1',
          'lineId': 'l1',
          'name': 'Sữa Meiji Nội địa Nhật',
          'unit': 'Lon 800g',
          'agreed': {
            'qty': 1,
            'unitPriceVnd': payableVnd,
            'lineTotalVnd': payableVnd,
          },
        },
      ],
    };

Future<Shop> _makeCheckoutShop({
  Json paymentConfig = const {},
  int priceVnd = 240000,
  Completer<http.Response>? submitGate,
  void Function(String method)? onOrderPosted,
  Json? detailOrder,
}) async {
  final shop = Shop(
    StoreApi(
      base: 'https://tracking-motion.test.invalid',
      client: MockClient((r) async {
        final path = r.url.path;
        if (path.endsWith('/sessions/bootstrap')) {
          return _json({'sessionToken': 'motion-test-session-123456'});
        }
        if (path.endsWith('/catalog')) {
          return _json({
            'branch': {
              'id': 'branch-1',
              'acceptingNewOrders': true,
              'address': '35 Đường 22/8, Cam Linh, Cam Ranh',
              'supportPhone': '0906 50 01 04',
            },
            if (paymentConfig.isNotEmpty) 'paymentConfig': paymentConfig,
            'products': [
              {
                'id': 'p1',
                'sku_code': 'SKU-1',
                'name': 'Sữa Meiji Nội địa Nhật',
                'unit_label': 'Lon 800g',
                'stock': 10,
                'price_vnd': priceVnd,
              },
            ],
            'deliveryZones': [
              {
                'id': 'cam-linh',
                'name': 'Phường Cam Linh',
                'ward_keywords': ['Cam Linh'],
                'eta_text': '2 giờ',
              },
            ],
          });
        }
        if (path.endsWith('/checkout/quote')) {
          return _json({
            'fingerprint': 'quote-fp-1',
            'subtotal': priceVnd,
            'shipping': 0,
            'discount': 0,
            'total': priceVnd,
            'expiresAt': DateTime.now()
                .add(const Duration(minutes: 10))
                .toIso8601String(),
          });
        }
        if (path.endsWith('/orders') && r.method == 'POST') {
          final body = object(jsonDecode(r.body));
          onOrderPosted?.call(str(body['paymentMethod']));
          if (submitGate != null) {
            return submitGate.future;
          }
          return _json(
            _orderFixture(id: 'KM261230-9999')
              ..['paymentMethod'] = str(body['paymentMethod']),
          );
        }
        if (path.endsWith('/support')) {
          return _json({'tickets': [], 'returns': []});
        }
        return _json(detailOrder ?? _orderFixture());
      }),
    ),
  );
  await shop.initialize();
  await shop.setQuantity('p1', 1);
  shop.checkoutDraft = {
    'name': 'Nguyễn Minh Anh',
    'phone': '0912345678',
    'address': '35 Đường 22/8, Phường Cam Linh',
    'area': 'cam-linh',
    'branch': 'branch-1',
  };
  return shop;
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  testWidgets(
      'KonniOrderBlurOverlay uses BackdropFilter, blocks taps, avoids Opacity saveLayers, and settles under disableAnimations & hidden TickerMode',
      (tester) async {
    var underlyingTaps = 0;
    var visible = true;
    late StateSetter setHost;

    Widget buildHost({
      required bool disableAnimations,
      required bool tickerEnabled,
    }) =>
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: disableAnimations),
            child: TickerMode(
              enabled: tickerEnabled,
              child: StatefulBuilder(
                builder: (_, setState) {
                  setHost = setState;
                  return Stack(
                    children: [
                      Scaffold(
                        body: Center(
                          child: FilledButton(
                            key: const Key('behind-overlay-btn'),
                            onPressed: () => underlyingTaps++,
                            child: const Text('Nút bên dưới'),
                          ),
                        ),
                      ),
                      Positioned.fill(
                        child: KonniOrderBlurOverlay(visible: visible),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        );

    // 1. Normal mode: frosted BackdropFilter active, zero Opacity/FadeTransition
    //    saveLayers inside the overlay over BackdropFilter, clean single Semantics
    //    announcement, and taps blocked.
    final semanticsHandle = tester.ensureSemantics();
    await tester.pumpWidget(buildHost(disableAnimations: false, tickerEnabled: true));
    await tester.pump(const Duration(milliseconds: 220));
    expect(find.byType(BackdropFilter), findsOneWidget);
    expect(find.byType(KonniRadialSpinner), findsOneWidget);
    expect(find.text('Đang xử lý…'), findsOneWidget);
    expect(find.text('Đang gửi đơn hàng của bạn'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(KonniOrderBlurOverlay),
        matching: find.byType(Opacity),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: find.byType(KonniOrderBlurOverlay),
        matching: find.byType(AnimatedOpacity),
      ),
      findsNothing,
    );
    expect(
      find.ancestor(
        of: find.byType(BackdropFilter),
        matching: find.descendant(
          of: find.byType(KonniOrderBlurOverlay),
          matching: find.byType(FadeTransition),
        ),
      ),
      findsNothing,
    );
    final overlayLabels = <String>[];
    void collectLabels(SemanticsNode node) {
      if (node.label.contains('Đang xử lý')) overlayLabels.add(node.label);
      node.visitChildren((child) {
        collectLabels(child);
        return true;
      });
    }
    collectLabels(tester.binding.pipelineOwner.semanticsOwner!.rootSemanticsNode!);
    expect(overlayLabels, ['Đang xử lý… Đang gửi đơn hàng của bạn']);
    semanticsHandle.dispose();

    await tester.tap(
      find.byKey(const Key('behind-overlay-btn')),
      warnIfMissed: false,
    );
    await tester.pump();
    expect(underlyingTaps, 0);

    // Hide overlay -> underlying button becomes interactive again.
    setHost(() => visible = false);
    await tester.pumpAndSettle();
    expect(find.byType(BackdropFilter), findsNothing);
    await tester.tap(find.byKey(const Key('behind-overlay-btn')));
    await tester.pump();
    expect(underlyingTaps, 1);

    // 2. disableAnimations: no BackdropFilter and no repeating ticker (pumpAndSettle returns).
    visible = true;
    await tester.pumpWidget(buildHost(disableAnimations: true, tickerEnabled: true));
    await tester.pumpAndSettle();
    expect(find.byType(BackdropFilter), findsNothing);
    expect(find.text('Đang xử lý…'), findsOneWidget);

    // 3. Hidden TickerMode: spinner stops cleanly and pumpAndSettle returns.
    await tester.pumpWidget(buildHost(disableAnimations: false, tickerEnabled: false));
    await tester.pumpAndSettle();
    expect(find.text('Đang xử lý…'), findsOneWidget);
  });

  testWidgets(
      'CheckoutPage uses frameless V2 AppBar, inline payment accordion with disabled-COD rule, and KonniOrderBlurOverlay while submitting',
      (tester) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final gate = Completer<http.Response>();
    String? postedMethod;
    final shop = await _makeCheckoutShop(
      paymentConfig: const {
        'codEnabled': true,
        'codDisableNationwide': false,
        'codMaxOrderVnd': 100000,
        'vietqrEnabled': true,
        'momoEnabled': true,
        'zalopayEnabled': true,
      },
      submitGate: gate,
      onOrderPosted: (m) => postedMethod = m,
    );

    await tester.pumpWidget(MaterialApp(home: CheckoutPage(shop: shop)));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();

    // Frameless AppBar check
    final appBar = tester.widget<AppBar>(find.byType(AppBar));
    expect(appBar.elevation, 0);
    expect(appBar.scrolledUnderElevation, 0);
    expect(appBar.bottom, isNull);
    expect(appBar.backgroundColor, KonniColors.canvas);

    // Disabled COD rule displays inline reason without Opacity saveLayer & falls back to VietQR
    final codCard = find.byKey(const Key('payment-option-cod'));
    await tester.ensureVisible(codCard);
    await tester.pumpAndSettle();
    expect(find.text('COD áp dụng tối đa 100.000 ₫'), findsOneWidget);
    expect(find.text('Nhanh nhất'), findsOneWidget);
    expect(
      find.descendant(of: codCard, matching: find.byType(Opacity)),
      findsNothing,
    );
    expect(tester.getSize(codCard).height, greaterThanOrEqualTo(48));

    // Switch inline to MoMo without opening any modal bottom sheet
    final momoCard = find.byKey(const Key('payment-option-momo'));
    await tester.ensureVisible(momoCard);
    await tester.pumpAndSettle();
    await tester.tap(momoCard);
    await tester.pumpAndSettle();
    expect(find.text('Thanh toán nhanh qua ứng dụng MoMo'), findsOneWidget);
    expect(find.text('Chọn phương thức thanh toán'), findsNothing);

    // Tap Đặt hàng -> frosted glass blur overlay appears while request is in-flight
    await tester.tap(find.widgetWithText(FilledButton, 'Đặt hàng'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 220));
    expect(find.byType(KonniOrderBlurOverlay), findsOneWidget);
    expect(find.byType(BackdropFilter), findsOneWidget);
    expect(find.text('Đang xử lý…'), findsOneWidget);
    expect(find.text('Đang gửi đơn hàng của bạn'), findsOneWidget);

    // Resolve submission -> overlay clears cleanly & navigates to payment screen
    gate.complete(
      _json(
        _orderFixture(id: 'KM261230-9999')..['paymentMethod'] = 'momo',
      ),
    );
    await tester.pumpAndSettle();
    expect(postedMethod, 'momo');
    expect(find.text('Đang gửi đơn hàng của bạn'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'OrderTrackingHeroCard & OrderTrackingTimeline morph status 1->2->3->4, handle counter_pickup/cancelled/delivery_failed, fix connector colors, and read shipment timestamps',
      (tester) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final clipboardCalls = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        final args = call.arguments as Map<dynamic, dynamic>;
        clipboardCalls.add(str(args['text']));
      }
      return null;
    });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
    });

    Json currentOrder = _orderFixture(
      orderState: 'pending',
      fulfillment: 'unassigned',
    );
    late StateSetter setHost;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: StatefulBuilder(
              builder: (_, setState) {
                setHost = setState;
                return OrderTrackingHeroCard(
                  orderId: 'KM261230-0001',
                  order: currentOrder,
                  deliveryMeta: 'Giao tận nơi',
                  onCopyOrderCode: () => Clipboard.setData(
                    const ClipboardData(text: 'KM261230-0001'),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Stage 0: pending (amber)
    expect(find.text('Chờ xác nhận'), findsOneWidget);
    expect(find.text('Đang chờ cửa hàng xác nhận'), findsOneWidget);
    expect(tester.getSize(find.byKey(const Key('detail-copy-order-code'))).height,
        greaterThanOrEqualTo(44));
    expect(tester.getSize(find.byKey(const Key('detail-copy-order-code'))).width,
        greaterThanOrEqualTo(44));
    await tester.tap(find.byKey(const Key('detail-copy-order-code')));
    await tester.pump();
    expect(clipboardCalls, contains('KM261230-0001'));

    // Upcoming connector 0 is neutral gray #e5e7eb
    final c0Pending = tester.widget<AnimatedContainer>(
      find.byKey(const Key('timeline-connector-0')),
    );
    expect(
      (c0Pending.decoration as BoxDecoration).color,
      const Color(0xffe5e7eb),
    );

    // Stage 1: confirmed + picking (amber "Đang xử lý")
    setHost(() {
      currentOrder = _orderFixture(
        orderState: 'confirmed',
        fulfillment: 'picking',
        history: [
          {'status': 'pending', 'at': '2026-12-30T01:00:00Z'},
          {'status': 'confirmed', 'fulfillment': 'unassigned', 'at': '2026-12-30T01:10:00Z'},
          {'status': 'confirmed', 'fulfillment': 'picking', 'at': '2026-12-30T01:20:00Z'},
        ],
      );
    });
    await tester.pump(const Duration(milliseconds: 120));
    await tester.pumpAndSettle();
    expect(find.text('Đang xử lý'), findsOneWidget);
    expect(find.text('Đang chuẩn bị hàng cho bạn'), findsOneWidget);

    // Stage 2: out_for_delivery with empty-string history `at` falling back to shipment.handedOverAt
    setHost(() {
      currentOrder = _orderFixture(
        orderState: 'confirmed',
        fulfillment: 'out_for_delivery',
        history: [
          {'status': 'pending', 'at': '2026-12-30T01:00:00Z'},
          {'status': 'confirmed', 'fulfillment': 'out_for_delivery', 'at': ''},
        ],
        shipments: [
          {
            'carrier': 'Konni Express',
            'trackingCode': 'KMEXP123',
            'handedOverAt': '2026-12-30T03:30:00Z',
          },
        ],
      );
    });
    await tester.pumpAndSettle();
    expect(find.text('Đang giao'), findsWidgets);
    expect(find.text('Shipper đang giao đến bạn'), findsOneWidget);
    expect(find.text('30/12/2026, 10:30'), findsOneWidget);

    // Completed connector 0 is active accent (NOT gray!), upcoming connector 3 is gray
    final c0Shipping = tester.widget<AnimatedContainer>(
      find.byKey(const Key('timeline-connector-0')),
    );
    final c3Shipping = tester.widget<AnimatedContainer>(
      find.byKey(const Key('timeline-connector-3')),
    );
    expect(
      (c0Shipping.decoration as BoxDecoration).color,
      isNot(const Color(0xffe5e7eb)),
    );
    expect(
      (c3Shipping.decoration as BoxDecoration).color,
      const Color(0xffe5e7eb),
    );

    // Stage 3: completed with shipment.completedAt fallback -> emerald green
    setHost(() {
      currentOrder = _orderFixture(
        orderState: 'completed',
        fulfillment: 'delivered',
        shipments: [
          {
            'handedOverAt': '2026-12-30T03:30:00Z',
            'completedAt': '2026-12-30T05:15:00Z',
          },
        ],
      );
    });
    await tester.pumpAndSettle();
    expect(find.text('Hoàn tất'), findsWidgets);
    expect(find.text('Đơn hàng đã giao thành công'), findsOneWidget);
    expect(find.text('30/12/2026, 12:15'), findsOneWidget);
    final c0Done = tester.widget<AnimatedContainer>(
      find.byKey(const Key('timeline-connector-0')),
    );
    expect(
      (c0Done.decoration as BoxDecoration).color,
      KonniColors.success,
    );

    // counter_pickup ready state
    setHost(() {
      currentOrder = _orderFixture(
        orderState: 'confirmed',
        fulfillment: 'out_for_delivery',
        fulfillmentMethod: 'counter_pickup',
      );
    });
    await tester.pumpAndSettle();
    expect(find.text('Sẵn sàng'), findsOneWidget);
    expect(find.text('Sẵn sàng tại quầy'), findsWidgets);
    expect(find.text('Đơn hàng đã sẵn sàng tại quầy'), findsOneWidget);

    // delivery_failed (crimson)
    setHost(() {
      currentOrder = _orderFixture(
        orderState: 'confirmed',
        fulfillment: 'delivery_failed',
      );
    });
    await tester.pumpAndSettle();
    expect(find.text('Giao chưa thành công'), findsWidgets);
    expect(find.text('Giao hàng chưa thành công'), findsOneWidget);
    expect(orderTrackingTone(currentOrder).accent, KonniColors.danger);

    // cancelled (crimson, stepper hidden)
    setHost(() {
      currentOrder = _orderFixture(orderState: 'cancelled');
    });
    await tester.pumpAndSettle();
    expect(find.text('Đã hủy'), findsOneWidget);
    expect(find.text('Đơn hàng đã hủy'), findsOneWidget);
    expect(find.byKey(const Key('tracking-horizontal-progress-fill')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final width in [320.0, 390.0]) {
    for (final scale in [1.5, 2.0]) {
      testWidgets(
          'CheckoutPage and OrderDetailPage have zero overflow and >=44dp targets at ${width}px with ${(scale * 100).round()}% text scaling (full scroll)',
          (tester) async {
        tester.view.physicalSize = Size(width, 740);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final order = _orderFixture(
          orderState: 'confirmed',
          fulfillment: 'out_for_delivery',
          payableVnd: 12500000,
          shipments: [
            {
              'carrier': 'GHTK',
              'trackingCode': 'GHTK8899001122',
              'handedOverAt': '2026-12-30T03:30:00Z',
            },
          ],
          history: [
            {'status': 'pending', 'at': '2026-12-30T01:00:00Z'},
            {'status': 'confirmed', 'fulfillment': 'picking', 'at': '2026-12-30T02:00:00Z'},
          ],
        );
        final shop = await _makeCheckoutShop(
          priceVnd: 12500000,
          detailOrder: order,
        );

        // 1. CheckoutPage scrolled fully through lazy ListView + high-value price check
        final errors = <FlutterErrorDetails>[];
        final origOnError = FlutterError.onError;
        FlutterError.onError = (d) => errors.add(d);
        try {
          await tester.pumpWidget(
            MaterialApp(
              builder: (c, child) => MediaQuery(
                data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: CheckoutPage(shop: shop),
            ),
          );
          await tester.pump(const Duration(milliseconds: 600));
          await tester.pumpAndSettle();
          final editBtn = find.widgetWithText(TextButton, 'Sửa');
          expect(tester.getSize(editBtn).width, greaterThanOrEqualTo(44));
          expect(tester.getSize(editBtn).height, greaterThanOrEqualTo(44));

          final checkoutScroll = find.byType(Scrollable).first;
          for (var i = 0; i < 6; i++) {
            await tester.drag(checkoutScroll, const Offset(0, -400));
            await tester.pumpAndSettle();
          }
          final promoText = find.text('Mã ưu đãi');
          if (promoText.evaluate().isNotEmpty) {
            final promoInk = find.ancestor(of: promoText, matching: find.byType(InkWell)).first;
            expect(tester.getSize(promoInk).height, greaterThanOrEqualTo(44));
          }
        } finally {
          FlutterError.onError = origOnError;
        }
        expect(errors, isEmpty, reason: errors.map((e) => e.toString()).join('\n---\n'));

        // 2. OrderDetailPage scrolled fully (tracking card hoisted at top + >=44dp copy tracking button)
        final detailErrors = <FlutterErrorDetails>[];
        final prevErrHandler = FlutterError.onError;
        FlutterError.onError = (d) => detailErrors.add(d);
        try {
          await tester.pumpWidget(
            MaterialApp(
              builder: (c, child) => MediaQuery(
                data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: OrderDetailPage(
                shop: shop,
                id: 'KM261230-0001',
                initial: order,
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.byType(OrderTrackingHeroCard), findsOneWidget);
          expect(find.byType(OrderTrackingTimeline), findsOneWidget);
          final copyTrackingBtn = find.byKey(const Key('detail-copy-tracking-code'));
          await tester.scrollUntilVisible(
            copyTrackingBtn,
            200,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.pumpAndSettle();
          expect(tester.getSize(copyTrackingBtn).width, greaterThanOrEqualTo(44));
          expect(tester.getSize(copyTrackingBtn).height, greaterThanOrEqualTo(44));
          final detailScroll = find.byType(Scrollable).first;
          for (var i = 0; i < 6; i++) {
            await tester.drag(detailScroll, const Offset(0, -400));
            await tester.pumpAndSettle();
          }
        } finally {
          FlutterError.onError = prevErrHandler;
        }
        expect(
          detailErrors,
          isEmpty,
          reason: detailErrors.map((e) => e.toString()).join('\n---\n'),
        );
      });
    }
  }
}
