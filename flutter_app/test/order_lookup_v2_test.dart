import 'dart:convert';

// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:konni_mart/api.dart';
import 'package:konni_mart/konni_theme.dart';
import 'package:konni_mart/order_lookup_page.dart';
import 'package:konni_mart/orders.dart' show OrderDetailPage;
import 'package:konni_mart/shop.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _baseUrl = 'https://storefront.example.invalid';
const _historyPrefKey = 'konni_order_lookup_history_v1';

http.Response _jsonRes(Object? value, [int status = 200]) => http.Response(
      jsonEncode(value),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

Map<String, dynamic> _sampleOrder({
  String id = 'KM261215-0009',
  String orderStatus = 'confirmed',
  String fulfillmentStatus = 'out_for_delivery',
  String fulfillmentMethod = 'delivery',
  String paymentMethod = 'vietqr',
  String paymentStatus = 'paid',
  String trackingCode = 'GHTK88990011',
  String carrier = 'ghtk',
  int agreedVnd = 385000,
  int fulfilledVnd = 349000,
  List<Map<String, dynamic>>? lines,
}) =>
    {
      'id': id,
      'fulfillmentMethod': fulfillmentMethod,
      'paymentMethod': paymentMethod,
      'statuses': {
        'order': orderStatus,
        'fulfillment': fulfillmentStatus,
        'payment': paymentStatus,
      },
      'amounts': {
        'agreed': {'payableVnd': agreedVnd},
        'fulfilled': {'payableVnd': fulfilledVnd},
      },
      'shipment': {
        'id': 'SHP-1',
        'externalCarrier': carrier,
        'externalTrackingCode': trackingCode,
        'shipperName': 'Giao Hàng Tiết Kiệm',
        'status': fulfillmentStatus,
      },
      'lines': lines ??
          [
            {
              'lineId': 'line-1',
              'name': 'Sữa Meiji số 0 nội địa Nhật lon 800g',
              'image': '',
              'unit': 'Lon',
              'agreed': {'qty': 2, 'lineTotalVnd': 1040000},
              'fulfilled': {'qty': 1, 'lineTotalVnd': 520000},
            },
            {
              'lineId': 'line-2',
              'name': 'Bỉm Merries nội địa size S 82 miếng',
              'image': '',
              'unit': 'Bịch',
              'agreed': {'qty': 1, 'lineTotalVnd': 380000},
              'fulfilled': {'qty': 1, 'lineTotalVnd': 380000},
            },
            {
              'lineId': 'line-3',
              'name': 'Khăn ướt không mùi Pigeon 70 tờ',
              'image': '',
              'unit': 'Gói',
              'agreed': {'qty': 2, 'lineTotalVnd': 90000},
              'fulfilled': {'qty': 2, 'lineTotalVnd': 90000},
            },
          ],
      'history': [
        {'status': 'pending', 'at': '2026-12-15T05:00:00Z'},
        {'status': 'confirmed', 'at': '2026-12-15T05:05:00Z'},
        {
          'status': 'confirmed',
          'fulfillment': 'picking',
          'at': '2026-12-15T05:20:00Z',
        },
        {
          'status': 'confirmed',
          'fulfillment': 'out_for_delivery',
          'at': '2026-12-15T07:00:00Z',
        },
      ],
      'createdAt': '2026-12-15T05:00:00Z',
    };

Widget _wrapApp(
  Widget child, {
  double textScale = 1.0,
  bool disableAnimations = false,
}) =>
    MaterialApp(
      theme: buildKonniTheme(),
      home: MediaQuery(
        data: MediaQueryData(
          textScaler: TextScaler.linear(textScale),
          disableAnimations: disableAnimations,
        ),
        child: child,
      ),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  String? clipboardText;

  setUp(() {
    clipboardText = null;
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        clipboardText =
            (call.arguments as Map<dynamic, dynamic>)['text'] as String?;
        return null;
      }
      if (call.method == 'Clipboard.getData') {
        return <String, dynamic>{'text': clipboardText};
      }
      return null;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  testWidgets('Frameless AppBar, soft borderless inputs, and >=44dp targets',
      (tester) async {
    final shop = Shop(StoreApi(
      base: _baseUrl,
      client: MockClient((_) async => _jsonRes({})),
    ));

    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_wrapApp(OrderLookupPage(shop: shop)));
    await tester.pumpAndSettle();

    final appBar = tester.widget<AppBar>(find.byType(AppBar));
    expect(appBar.elevation, 0);
    expect(appBar.scrolledUnderElevation, 0);
    expect(appBar.bottom, isNull);

    // Content must be top-aligned directly below AppBar (not vertically centered)
    final appBarBottom = tester.getBottomLeft(find.byType(AppBar)).dy;
    final leadTop = tester.getTopLeft(find.text('Kiểm tra hành trình đơn hàng')).dy;
    expect(leadTop - appBarBottom, lessThanOrEqualTo(24));

    // Submit button Semantics must not duplicate label text
    final semHandle = tester.ensureSemantics();
    try {
      final submitSemantics =
          tester.getSemantics(find.byKey(const Key('lookup-submit-btn')));
      expect(submitSemantics.label, 'Tra cứu đơn hàng');
    } finally {
      semHandle.dispose();
    }

    final codeField = tester.widget<TextField>(
      find.byKey(const Key('lookup-code-input')),
    );
    final enabledBorder = codeField.decoration?.enabledBorder;
    expect(enabledBorder, isA<OutlineInputBorder>());
    expect((enabledBorder as OutlineInputBorder).borderSide, BorderSide.none);
    expect(codeField.decoration?.fillColor, KonniColors.surfaceMuted);

    for (final key in const [
      Key('lookup-mode-order-id'),
      Key('lookup-mode-tracking'),
      Key('lookup-paste-btn'),
      Key('lookup-submit-btn'),
    ]) {
      final size = tester.getSize(find.byKey(key));
      expect(size.height, greaterThanOrEqualTo(44),
          reason: '$key height ${size.height} < 44');
    }
  });

  testWidgets('Clipboard paste auto-detects mode and blocks LOCAL- codes',
      (tester) async {
    var apiCalls = 0;
    final shop = Shop(StoreApi(
      base: _baseUrl,
      client: MockClient((_) async {
        apiCalls++;
        return _jsonRes({});
      }),
    ));

    await tester.pumpWidget(_wrapApp(OrderLookupPage(shop: shop)));
    await tester.pumpAndSettle();

    // Tracking code paste switches mode
    clipboardText = '  ghn12345678  ';
    await tester.tap(find.byKey(const Key('lookup-paste-btn')));
    await tester.pumpAndSettle();

    var codeField = tester.widget<TextField>(
      find.byKey(const Key('lookup-code-input')),
    );
    expect(codeField.controller?.text, 'GHN12345678');
    expect(find.text('Mã vận đơn đối tác'), findsOneWidget);

    // Order code paste switches back
    clipboardText = 'km261215-0009';
    await tester.tap(find.byKey(const Key('lookup-paste-btn')));
    await tester.pumpAndSettle();

    codeField = tester.widget<TextField>(
      find.byKey(const Key('lookup-code-input')),
    );
    expect(codeField.controller?.text, 'KM261215-0009');
    expect(find.text('Mã đơn hàng'), findsOneWidget);

    // LOCAL- paste stays blocked with 0 API calls
    clipboardText = 'local-test-01';
    await tester.tap(find.byKey(const Key('lookup-paste-btn')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('lookup-phone-input')),
      '+84 334 750 241',
    );
    await tester.pumpAndSettle();

    // Normalized hint is shown for valid +84 phone
    expect(
      find.text('Sẽ xác minh bằng số 0334 750 241.'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('lookup-submit-btn')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('lookup-error-banner')), findsOneWidget);
    expect(apiCalls, 0);
  });

  testWidgets('Result card shows qty diff, expand/collapse, copy, and masked history',
      (tester) async {
    final shop = Shop(StoreApi(
      base: _baseUrl,
      client: MockClient((request) async {
        if (request.url.path == '/api/v1/sessions/bootstrap') {
          return _jsonRes({'sessionToken': 'sess-token-v2'});
        }
        return _jsonRes({'order': _sampleOrder()});
      }),
    ));

    await tester.pumpWidget(_wrapApp(OrderLookupPage(shop: shop)));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('lookup-code-input')),
      'KM261215-0009',
    );
    await tester.enterText(
      find.byKey(const Key('lookup-phone-input')),
      '0906500104',
    );
    await tester.tap(find.byKey(const Key('lookup-submit-btn')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('lookup-result-card')), findsOneWidget);
    expect(find.text('Đặt 2 · Thực giao 1 Lon'), findsOneWidget);
    expect(find.text('Đã thanh toán'), findsOneWidget);
    expect(find.text('Chuyển khoản VietQR'), findsOneWidget);

    // Strikethrough agreed total + fulfilled total
    expect(find.text('Đặt ${vnd(385000)}'), findsOneWidget);
    expect(find.text(vnd(349000)), findsOneWidget);

    // Expand/collapse 3rd item
    expect(find.text('Khăn ướt không mùi Pigeon 70 tờ'), findsNothing);
    await tester.ensureVisible(find.byKey(const Key('lookup-toggle-items')));
    await tester.tap(find.byKey(const Key('lookup-toggle-items')));
    await tester.pumpAndSettle();
    expect(find.text('Khăn ướt không mùi Pigeon 70 tờ'), findsOneWidget);

    await tester.tap(find.byKey(const Key('lookup-toggle-items')));
    await tester.pumpAndSettle();
    expect(find.text('Khăn ướt không mùi Pigeon 70 tờ'), findsNothing);

    // Copy buttons have >=44dp target and copy cleanly
    final copyIdSize =
        tester.getSize(find.byKey(const Key('lookup-copy-order-id')));
    final copyTrackSize =
        tester.getSize(find.byKey(const Key('lookup-copy-tracking-code')));
    expect(copyIdSize.width, greaterThanOrEqualTo(44));
    expect(copyIdSize.height, greaterThanOrEqualTo(44));
    expect(copyTrackSize.width, greaterThanOrEqualTo(44));
    expect(copyTrackSize.height, greaterThanOrEqualTo(44));

    await tester.ensureVisible(find.byKey(const Key('lookup-copy-tracking-code')));
    await tester.tap(find.byKey(const Key('lookup-copy-tracking-code')));
    await tester.pumpAndSettle();
    expect(clipboardText, 'GHTK88990011');
    expect(find.text('Đã sao chép vận đơn GHTK88990011'), findsOneWidget);

    // Stored history masks raw phone number
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getStringList(_historyPrefKey) ?? const [];
    expect(stored, hasLength(1));
    expect(stored.first.contains('0906500104'), isFalse);
    expect(stored.first.contains('090***0104'), isTrue);

    // Scroll to history and clear it
    await tester.scrollUntilVisible(
      find.byKey(const Key('lookup-clear-history-btn')),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.textContaining('090***0104'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (w) => w is Text && (w.data?.contains('0906500104') ?? false),
      ),
      findsNothing,
    );

    await tester.tap(find.byKey(const Key('lookup-clear-history-btn')));
    await tester.pumpAndSettle();
    expect(find.text('Lịch sử tra cứu trên máy'), findsNothing);
    expect(prefs.getStringList(_historyPrefKey), isNull);
  });

  testWidgets(
      'Sanitizes legacy unmasked, single-star, and +84 phones and rewrites disk',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      _historyPrefKey: [
        jsonEncode({
          'code': 'LOCAL-777',
          'orderId': 'LOCAL-777',
          'statusLabel': 'Chờ xác nhận',
          'maskedPhone': '0906500104',
          'savedAt': '2026-12-10T00:00:00Z',
        }),
        jsonEncode({
          'code': 'KM261210-0002',
          'orderId': 'KM261210-0002',
          'statusLabel': 'Đã giao',
          'maskedPhone': '0906500104',
          'savedAt': '2026-12-10T00:00:00Z',
        }),
        jsonEncode({
          'code': 'KM261211-0001',
          'orderId': 'KM261211-0001',
          'statusLabel': 'Đã giao',
          'maskedPhone': '090*500104',
          'savedAt': '2026-12-11T00:00:00Z',
        }),
        jsonEncode({
          'code': 'KM261211-0002',
          'orderId': 'KM261211-0002',
          'statusLabel': 'Đã giao',
          'maskedPhone': '+84906500104',
          'savedAt': '2026-12-11T00:00:00Z',
        }),
      ],
    });
    final shop = Shop(StoreApi(
      base: _baseUrl,
      client: MockClient((_) async => _jsonRes({})),
    ));

    await tester.pumpWidget(_wrapApp(OrderLookupPage(shop: shop)));
    await tester.pumpAndSettle();

    expect(find.textContaining('LOCAL-777'), findsNothing);
    expect(find.textContaining('0906500104'), findsNothing);
    expect(find.textContaining('090*500104'), findsNothing);
    expect(find.textContaining('+84906500104'), findsNothing);
    expect(find.text('KM261210-0002'), findsOneWidget);
    expect(find.textContaining('090***0104'), findsNWidgets(3));

    final prefs = await SharedPreferences.getInstance();
    final rewritten = prefs.getStringList(_historyPrefKey) ?? const [];
    expect(rewritten, hasLength(3));
    for (final raw in rewritten) {
      expect(raw.contains('LOCAL-777'), isFalse);
      expect(raw.contains('0906500104'), isFalse);
      expect(raw.contains('090*500104'), isFalse);
      expect(raw.contains('+84906500104'), isFalse);
      expect(raw.contains('090***0104'), isTrue);
    }
  });

  testWidgets(
      'Real backend shipment timestamps, carrier fallback, distinct shipper & issue labels',
      (tester) async {
    var scenario = 'carrier_fallback';
    final shop = Shop(StoreApi(
      base: _baseUrl,
      client: MockClient((request) async {
        if (request.url.path == '/api/v1/sessions/bootstrap') {
          return _jsonRes({'sessionToken': 'sess-token-v2'});
        }
        if (scenario == 'carrier_fallback') {
          final order = _sampleOrder(
            orderStatus: 'completed',
            fulfillmentStatus: 'delivered',
            carrier: '',
            trackingCode: 'VN12345678',
          );
          order['shipment'] = {
            'id': 'SHP-2',
            'externalCarrier': '',
            'externalTrackingCode': 'VN12345678',
            'shipperName': '',
            'status': 'delivered',
            'handedOverAt': '2026-12-15T08:15:00Z',
            'completedAt': '2026-12-15T10:30:00Z',
          };
          // Real backend history omits 'fulfillment'
          order['history'] = [
            {'status': 'pending', 'at': '2026-12-15T05:00:00Z'},
            {'status': 'confirmed', 'at': '2026-12-15T05:05:00Z'},
          ];
          return _jsonRes({'order': order});
        }
        final order = _sampleOrder(
          orderStatus: 'confirmed',
          fulfillmentStatus: 'returned_to_branch',
          carrier: 'ghn',
          trackingCode: 'GHN99887766',
        );
        order['shipment'] = {
          'id': 'SHP-3',
          'externalCarrier': 'ghn',
          'externalTrackingCode': 'GHN99887766',
          'shipperName': 'Nguyễn Văn A',
          'status': 'returned_to_branch',
          'handedOverAt': '2026-12-16T03:00:00Z',
        };
        order['history'] = [
          {'status': 'pending', 'at': '2026-12-16T01:00:00Z'},
        ];
        return _jsonRes({'order': order});
      }),
    ));

    // Also ensure LOCAL- and empty recentOrders are filtered out
    shop.recentOrders = [
      _sampleOrder(id: 'LOCAL-999'),
      {'id': ''},
      _sampleOrder(id: 'KM261220-0088'),
    ];

    await tester.pumpWidget(_wrapApp(OrderLookupPage(shop: shop)));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('lookup-recent-LOCAL-999')), findsNothing);
    expect(find.byKey(const Key('lookup-recent-KM261220-0088')), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('lookup-code-input')),
      'KM261215-0009',
    );
    await tester.enterText(
      find.byKey(const Key('lookup-phone-input')),
      '0906500104',
    );
    await tester.tap(find.byKey(const Key('lookup-submit-btn')));
    await tester.pumpAndSettle();

    // Carrier fallback & real shipment timestamps (+7h ICT)
    expect(find.text('Đối tác vận chuyển'), findsOneWidget);
    expect(find.textContaining('15/12/2026, 15:15'), findsOneWidget);
    expect(find.textContaining('15/12/2026, 17:30'), findsOneWidget);

    // Distinct shipper name & returned_to_branch timeline label
    scenario = 'distinct_shipper';
    await tester.tap(find.byKey(const Key('lookup-submit-btn')));
    await tester.pumpAndSettle();

    expect(find.text('Người giao: Nguyễn Văn A'), findsOneWidget);
    expect(find.text('Đang hoàn về cửa hàng'), findsWidgets);
    expect(find.textContaining('16/12/2026, 10:00'), findsOneWidget);
  });

  testWidgets('Paste button lives outside code input suffixIcon and handles copy errors',
      (tester) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        throw PlatformException(code: 'CLIPBOARD_DENIED');
      }
      return null;
    });

    final shop = Shop(StoreApi(
      base: _baseUrl,
      client: MockClient((request) async {
        if (request.url.path == '/api/v1/sessions/bootstrap') {
          return _jsonRes({'sessionToken': 'sess-token-v2'});
        }
        return _jsonRes({'order': _sampleOrder()});
      }),
    ));

    await tester.pumpWidget(_wrapApp(OrderLookupPage(shop: shop)));
    await tester.pumpAndSettle();

    final codeField = tester.widget<TextField>(
      find.byKey(const Key('lookup-code-input')),
    );
    expect(codeField.decoration?.suffixIcon, isNull);
    expect(
      tester.getSize(find.byKey(const Key('lookup-paste-btn'))).height,
      greaterThanOrEqualTo(44),
    );

    await tester.enterText(
      find.byKey(const Key('lookup-code-input')),
      'KM261215-0009',
    );
    await tester.enterText(
      find.byKey(const Key('lookup-phone-input')),
      '0906500104',
    );
    await tester.tap(find.byKey(const Key('lookup-submit-btn')));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const Key('lookup-copy-order-id')));
    await tester.tap(find.byKey(const Key('lookup-copy-order-id')));
    await tester.pumpAndSettle();

    expect(find.text('Không sao chép được vào bộ nhớ tạm.'), findsOneWidget);
  });

  testWidgets('Handles offline error with retry, delivery issue, pickup, and cancelled',
      (tester) async {
    var mode = 'offline';
    final shop = Shop(StoreApi(
      base: _baseUrl,
      client: MockClient((request) async {
        if (request.url.path == '/api/v1/sessions/bootstrap') {
          return _jsonRes({'sessionToken': 'sess-token-v2'});
        }
        if (mode == 'offline') {
          throw Exception('SocketException: Failed host lookup');
        }
        if (mode == 'delivery_failed') {
          return _jsonRes({
            'order': _sampleOrder(
              fulfillmentStatus: 'delivery_failed',
            ),
          });
        }
        if (mode == 'pickup') {
          return _jsonRes({
            'order': _sampleOrder(
              fulfillmentMethod: 'counter_pickup',
              fulfillmentStatus: 'packed',
              trackingCode: '',
              carrier: '',
            ),
          });
        }
        return _jsonRes({
          'order': _sampleOrder(
            orderStatus: 'cancelled',
            fulfillmentStatus: 'cancelled',
            trackingCode: '',
            carrier: '',
          ),
        });
      }),
    ));

    await tester.pumpWidget(_wrapApp(OrderLookupPage(shop: shop)));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('lookup-code-input')),
      'KM261215-0009',
    );
    await tester.enterText(
      find.byKey(const Key('lookup-phone-input')),
      '0906500104',
    );
    await tester.tap(find.byKey(const Key('lookup-submit-btn')));
    await tester.pumpAndSettle();

    expect(find.text('Không thể kết nối'), findsOneWidget);
    expect(find.byKey(const Key('lookup-retry-btn')), findsOneWidget);

    // Retry succeeds with delivery_failed warning & explicit timeline step label
    mode = 'delivery_failed';
    await tester.tap(find.byKey(const Key('lookup-retry-btn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('lookup-delivery-issue-banner')), findsOneWidget);
    expect(find.text('Giao chưa thành công'), findsWidgets);

    // Counter pickup labels
    mode = 'pickup';
    await tester.tap(find.byKey(const Key('lookup-submit-btn')));
    await tester.pumpAndSettle();
    expect(find.text('Sẵn sàng tại quầy'), findsOneWidget);
    expect(find.text('Đã nhận tại quầy'), findsOneWidget);

    // Cancelled order callout
    mode = 'cancelled';
    await tester.tap(find.byKey(const Key('lookup-submit-btn')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Đơn hàng này đã hủy'), findsOneWidget);
  });

  testWidgets('Recent orders shortcut opens OrderDetailPage', (tester) async {
    final shop = Shop(StoreApi(
      base: _baseUrl,
      client: MockClient((request) async {
        if (request.url.path == '/api/v1/sessions/bootstrap') {
          return _jsonRes({'sessionToken': 'sess-token-v2'});
        }
        return _jsonRes({'order': _sampleOrder(id: 'KM261220-0088')});
      }),
    ));
    shop.recentOrders = [_sampleOrder(id: 'KM261220-0088')];

    await tester.pumpWidget(_wrapApp(OrderLookupPage(shop: shop)));
    await tester.pumpAndSettle();

    final recentChip = find.byKey(const Key('lookup-recent-KM261220-0088'));
    await tester.ensureVisible(recentChip);
    await tester.tap(recentChip);
    await tester.pumpAndSettle();

    expect(find.byType(OrderDetailPage), findsOneWidget);
  });

  for (final spec in const [
    (size: Size(320, 640), scale: 1.0, label: '320px 1.0x'),
    (size: Size(390, 844), scale: 1.0, label: '390px 1.0x'),
    (size: Size(320, 640), scale: 2.0, label: '320px 2.0x'),
  ]) {
    testWidgets('No overflow at ${spec.label} with result, recent & history',
        (tester) async {
      tester.view.physicalSize = spec.size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      SharedPreferences.setMockInitialValues({
        _historyPrefKey: [
          jsonEncode({
            'code': 'GHTK88990011223344',
            'orderId': 'KM261215-0009',
            'statusLabel': 'Đang vận chuyển',
            'maskedPhone': '090***0104',
            'savedAt': '2026-12-15T05:00:00Z',
          }),
        ],
      });

      final shop = Shop(StoreApi(
        base: _baseUrl,
        client: MockClient((request) async {
          if (request.url.path == '/api/v1/sessions/bootstrap') {
            return _jsonRes({'sessionToken': 'sess-token-v2'});
          }
          return _jsonRes({
            'order': _sampleOrder(
              id: 'KM261215-0009',
              trackingCode: 'GHTK88990011223344',
              agreedVnd: 12345000,
              fulfilledVnd: 11890000,
            ),
          });
        }),
      ));
      shop.recentOrders = [
        _sampleOrder(
          id: 'KM261220-008899',
          fulfillmentStatus: 'out_for_delivery',
        ),
      ];

      final overflowDetails = <String>[];
      final prevOnError = FlutterError.onError;
      FlutterError.onError = (details) {
        overflowDetails.add(details.toString());
        prevOnError?.call(details);
      };
      addTearDown(() => FlutterError.onError = prevOnError);

      await tester.pumpWidget(
        _wrapApp(
          OrderLookupPage(shop: shop),
          textScale: spec.scale,
          disableAnimations: spec.scale > 1.0,
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const Key('lookup-code-input')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('lookup-code-input')),
        'KM261215-0009',
      );
      await tester.ensureVisible(find.byKey(const Key('lookup-phone-input')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('lookup-phone-input')),
        '0906500104',
      );
      await tester.ensureVisible(find.byKey(const Key('lookup-submit-btn')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('lookup-submit-btn')));
      await tester.pumpAndSettle();

      // Scroll through the entire page to ensure all children build cleanly
      await tester.scrollUntilVisible(
        find.text('Số điện thoại được ẩn một phần khi lưu trên thiết bị.'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(overflowDetails, isEmpty, reason: overflowDetails.join('\n---\n'));
      expect(tester.takeException(), isNull);
    });
  }
}
