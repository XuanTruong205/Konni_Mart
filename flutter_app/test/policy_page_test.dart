// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:konni_mart/account_page.dart';
import 'package:konni_mart/api.dart';
import 'package:konni_mart/konni_theme.dart';
import 'package:konni_mart/shop.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _samplePoliciesPayload = <String, dynamic>{
  'policies': [
    {
      'policy_type': 'delivery',
      'version_number': 2,
      'title': 'Chính sách Giao hàng & Phí ship Konni Mart',
      'content_markdown': [
        '### 1. Phạm vi & Thời gian giao hàng',
        '- **Nội khu chi nhánh**: giao nhanh trong ngày theo khung giờ khách chọn.',
        '1. Đóng gói chống sốc cẩn thận.',
        '2. **Miễn phí vận chuyển** khi đạt ngưỡng Freeship.',
        'Mọi thắc mắc vui lòng liên hệ cửa hàng.',
      ].join('\n'),
      'effective_from': '2026-10-15T00:00:00.000Z',
      'is_default': false,
    },
    {
      'policy_type': 'weight_substitution',
      'version_number': 0,
      'title': 'Chính sách xử lý hết hàng & đổi món thay thế',
      'content_markdown': [
        '### 1. Cam kết đúng sản phẩm cho Mẹ & Bé',
        '- Konni Mart **không tự ý đổi** Sữa công thức hoặc Bỉm theo size.',
      ].join('\n'),
      'effective_from': null,
      'is_default': true,
    },
    {
      'policy_type': 'return_refund',
      'version_number': 3,
      'title': 'Chính sách Đổi trả & Hoàn tiền',
      'content_markdown': [
        '### 1. Điều kiện đổi trả trong 7 ngày',
        '- Sản phẩm còn **nguyên seal / chưa mở nắp**.',
      ].join('\n'),
      'effective_from': '2026-11-20T00:00:00.000Z',
      'is_default': false,
    },
    {
      'policy_type': 'privacy',
      'version_number': 1,
      'title': 'Chính sách Bảo mật thông tin khách hàng',
      'content_markdown': [
        '### 1. Nguyên tắc bảo vệ dữ liệu',
        '- Không chia sẻ thông tin khách hàng cho bên thứ ba.',
      ].join('\n'),
      'effective_from': '2026-09-01T00:00:00.000Z',
      'is_default': false,
    },
  ],
};

Future<Shop> _createShop({
  String supportPhone = '0906 50 01 04',
  String storeAddress = '35 Đường 22/8, P. Cam Linh, TP. Cam Ranh',
  String storeName = 'Konni Mart Cam Ranh',
  String oaId = '1234567890',
}) async {
  SharedPreferences.setMockInitialValues({});
  FlutterSecureStorage.setMockInitialValues({});

  final api = StoreApi(
    base: 'https://test.konni.local',
    client: MockClient((request) async {
      if (request.url.path.endsWith('/catalog')) {
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'products': [],
              'categories': [],
              'promotions': [],
              'branch': {
                'id': 'b-1',
                'name': storeName,
                'address': storeAddress,
                'supportPhone': supportPhone,
                'acceptingNewOrders': true,
              },
              'cms': {
                'content_json': {
                  'storeName': storeName,
                  'address': storeAddress,
                },
              },
              'zaloMiniApp': {
                if (oaId.isNotEmpty) 'oaId': oaId,
              },
            }),
          ),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (request.url.path.endsWith('/policies')) {
        return http.Response.bytes(
          utf8.encode(jsonEncode(_samplePoliciesPayload)),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      return http.Response('{}', 200,
          headers: {'content-type': 'application/json; charset=utf-8'});
    }),
  );

  final shop = Shop(api);
  await shop.refresh();
  return shop;
}

Widget _wrapPage(
  Widget child, {
  double width = 390,
  double height = 844,
  double textScale = 1.0,
  bool disableAnimations = false,
}) {
  return MaterialApp(
    theme: buildKonniTheme(),
    home: MediaQuery(
      data: MediaQueryData(
        size: Size(width, height),
        textScaler: TextScaler.linear(textScale),
        disableAnimations: disableAnimations,
      ),
      child: child,
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('renders loading skeleton before policies future completes',
      (tester) async {
    final completer = Completer<dynamic>();
    await tester.pumpWidget(
      _wrapPage(PolicyPage(future: completer.future)),
    );
    await tester.pump();

    expect(find.text('Chính sách cửa hàng'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('Cam kết minh bạch tại Konni Mart'), findsNothing);

    completer.complete(_samplePoliciesPayload);
    await tester.pumpAndSettle();

    expect(find.text('Cam kết minh bạch tại Konni Mart'), findsOneWidget);
  });

  testWidgets(
      'renders frameless V2 AppBar, editorial metadata, markdown & first policy expanded',
      (tester) async {
    final shop = await _createShop();
    await tester.pumpWidget(
      _wrapPage(
        PolicyPage(
          future: Future.value(_samplePoliciesPayload),
          shop: shop,
          onRetry: () => Future.value(_samplePoliciesPayload),
        ),
        disableAnimations: true,
      ),
    );
    await tester.pumpAndSettle();

    final appBar = tester.widget<AppBar>(find.byType(AppBar));
    expect(appBar.elevation, 0);
    expect(appBar.scrolledUnderElevation, 0);
    expect(appBar.bottom, isNull);
    expect(appBar.backgroundColor, KonniColors.canvas);

    expect(find.text('Cam kết minh bạch tại Konni Mart Cam Ranh'),
        findsOneWidget);
    expect(find.textContaining('4 chính sách đang áp dụng'), findsOneWidget);
    expect(find.textContaining('Cập nhật 20/11/2026'), findsOneWidget);

    // Quick-navigation pills from actual backend data.
    expect(find.byKey(const Key('policy-filter-all')), findsOneWidget);
    expect(find.byKey(const Key('policy-filter-delivery')), findsOneWidget);
    expect(find.byKey(const Key('policy-filter-weight_substitution')),
        findsOneWidget);
    expect(find.byKey(const Key('policy-filter-return_refund')), findsOneWidget);
    expect(find.byKey(const Key('policy-filter-privacy')), findsOneWidget);

    // Version / effective date chips.
    expect(find.text('Phiên bản v2'), findsOneWidget);
    expect(find.text('Hiệu lực 15/10/2026'), findsOneWidget);
    expect(find.text('Tiêu chuẩn cửa hàng'), findsOneWidget);

    // First policy expanded with markdown content.
    expect(find.text('1. Phạm vi & Thời gian giao hàng'), findsOneWidget);
    expect(
      find.textContaining('Nội khu chi nhánh', findRichText: true),
      findsOneWidget,
    );
    expect(find.text('1.'), findsOneWidget);
    expect(
      find.textContaining('Miễn phí vận chuyển', findRichText: true),
      findsOneWidget,
    );
    // Second policy collapsed initially.
    expect(find.text('1. Cam kết đúng sản phẩm cho Mẹ & Bé'), findsNothing);
  });

  testWidgets('backwards compatible PolicyPage(future:) without shop or retry',
      (tester) async {
    await tester.pumpWidget(
      _wrapPage(
        PolicyPage(future: Future.value(_samplePoliciesPayload)),
        disableAnimations: true,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Chính sách Giao hàng & Phí ship Konni Mart'),
        findsOneWidget);
    expect(find.byType(RefreshIndicator), findsNothing);
    await tester.scrollUntilVisible(
      find.byKey(const Key('policy-support-card')),
      280,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('policy-support-chat')), findsNothing);
    expect(find.byKey(const Key('policy-support-zalo')), findsNothing);
    expect(find.byKey(const Key('policy-support-hotline')), findsOneWidget);
  });

  testWidgets(
      'filter pills isolate policy category, auto-expand it, and return to all',
      (tester) async {
    await tester.pumpWidget(
      _wrapPage(
        PolicyPage(future: Future.value(_samplePoliciesPayload)),
        disableAnimations: true,
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const Key('policy-filter-return_refund')));
    await tester.tap(find.byKey(const Key('policy-filter-return_refund')));
    await tester.pumpAndSettle();

    expect(find.text('Chính sách Đổi trả & Hoàn tiền'), findsOneWidget);
    expect(find.text('1. Điều kiện đổi trả trong 7 ngày'), findsOneWidget);
    expect(find.text('Chính sách Giao hàng & Phí ship Konni Mart'), findsNothing);

    await tester.ensureVisible(find.byKey(const Key('policy-filter-all')));
    await tester.tap(find.byKey(const Key('policy-filter-all')));
    await tester.pumpAndSettle();

    expect(find.text('Chính sách Giao hàng & Phí ship Konni Mart'),
        findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Chính sách Bảo mật thông tin khách hàng'),
      260,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Chính sách Bảo mật thông tin khách hàng'), findsOneWidget);
  });

  testWidgets('toggling a policy section expands and collapses smoothly',
      (tester) async {
    await tester.pumpWidget(
      _wrapPage(
        PolicyPage(future: Future.value(_samplePoliciesPayload)),
        disableAnimations: true,
      ),
    );
    await tester.pumpAndSettle();

    final toggleSecond =
        find.byKey(const Key('policy-section-toggle-weight_substitution#1'));
    await tester.ensureVisible(toggleSecond);
    await tester.tap(toggleSecond);
    await tester.pumpAndSettle();

    expect(find.text('1. Cam kết đúng sản phẩm cho Mẹ & Bé'), findsOneWidget);

    await tester.tap(toggleSecond);
    await tester.pumpAndSettle();

    expect(find.text('1. Cam kết đúng sản phẩm cho Mẹ & Bé'), findsNothing);
  });

  testWidgets(
      'supports custom backend types, camelCase fields, and grouped duplicate counts',
      (tester) async {
    const payload = {
      'policies': [
        {
          'policyType': 'inspection',
          'versionNumber': 1,
          'title': 'Chính sách Kiểm hàng trước khi nhận',
          'contentMarkdown': '- Kiểm tra **đúng số lượng** trước khi thanh toán.',
          'effectiveFrom': '2026-12-01T00:00:00.000Z',
          'isDefault': false,
        },
        {
          'policyType': 'inspection',
          'versionNumber': 2,
          'title': 'Chính sách Kiểm hàng đông lạnh',
          'contentMarkdown': '',
          'effectiveFrom': null,
          'isDefault': false,
        },
        {
          'policyType': 'cold_chain_extra',
          'versionNumber': 0,
          'title': 'Chính sách Bảo quản lạnh',
          'contentMarkdown': 'Bảo quản 2-6 độ C.',
          'isDefault': true,
        },
      ],
    };

    await tester.pumpWidget(
      _wrapPage(
        PolicyPage(future: Future.value(payload)),
        disableAnimations: true,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('policy-filter-inspection')), findsOneWidget);
    expect(find.text('Kiểm hàng'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('Bảo quản lạnh'), findsOneWidget);
    expect(find.text('Chính sách Bảo quản lạnh'), findsOneWidget);

    await tester
        .tap(find.byKey(const Key('policy-section-toggle-inspection#1')));
    await tester.pumpAndSettle();
    expect(find.text('Chưa có nội dung chi tiết cho chính sách này.'),
        findsOneWidget);
  });

  testWidgets('error state shows friendly copy and retries successfully',
      (tester) async {
    var attempts = 0;
    final initialCompleter = Completer<dynamic>();
    Future<dynamic> load() {
      attempts += 1;
      if (attempts == 1) return initialCompleter.future;
      return Future<dynamic>.value(_samplePoliciesPayload);
    }

    await tester.pumpWidget(
      _wrapPage(
        PolicyPage(future: load(), onRetry: load),
        disableAnimations: true,
      ),
    );
    await tester.pump();
    initialCompleter.completeError(
      const ApiError('Không kết nối được với cửa hàng.',
          code: 'NETWORK_ERROR'),
    );
    await tester.pumpAndSettle();

    expect(find.text('Chưa tải được chính sách'), findsOneWidget);
    expect(find.text('Không kết nối được với cửa hàng.'), findsOneWidget);

    await tester.tap(find.byKey(const Key('policy-retry-load')));
    await tester.pumpAndSettle();

    expect(attempts, 2);
    expect(find.text('Chính sách Giao hàng & Phí ship Konni Mart'),
        findsOneWidget);
  });

  testWidgets('empty state shows clean message and reload CTA', (tester) async {
    var reloads = 0;
    await tester.pumpWidget(
      _wrapPage(
        PolicyPage(
          future: Future.value(const {'policies': []}),
          onRetry: () {
            reloads += 1;
            return Future.value(_samplePoliciesPayload);
          },
        ),
        disableAnimations: true,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Chưa có chính sách công bố'), findsOneWidget);
    await tester.tap(find.byKey(const Key('policy-empty-refresh')));
    await tester.pumpAndSettle();

    expect(reloads, 1);
    expect(find.text('Chính sách Giao hàng & Phí ship Konni Mart'),
        findsOneWidget);
  });

  testWidgets(
      'silent refresh failure preserves loaded policies and shows snackbar',
      (tester) async {
    var failNext = true;
    await tester.pumpWidget(
      _wrapPage(
        PolicyPage(
          future: Future.value(_samplePoliciesPayload),
          onRetry: () {
            if (failNext) {
              failNext = false;
              return Future<dynamic>.error(
                const ApiError('Mất kết nối tạm thời.'),
              );
            }
            return Future.value(_samplePoliciesPayload);
          },
        ),
        disableAnimations: true,
      ),
    );
    await tester.pumpAndSettle();

    await tester.drag(find.byType(ListView), const Offset(0, 320));
    await tester.pumpAndSettle();

    expect(find.text('Chính sách Giao hàng & Phí ship Konni Mart'),
        findsOneWidget);
    expect(find.text('Mất kết nối tạm thời.'), findsOneWidget);
  });

  testWidgets('support card uses real catalog store info and copies hotline',
      (tester) async {
    final clipboardCalls = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          final args = call.arguments as Map<dynamic, dynamic>;
          clipboardCalls.add(args['text']?.toString() ?? '');
        }
        return null;
      },
    );
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));

    final shop = await _createShop(
      supportPhone: '0909 11 22 33',
      storeAddress: '35 Đường 22/8, Cam Ranh',
      oaId: '987654321',
    );
    await tester.pumpWidget(
      _wrapPage(
        PolicyPage(
          future: Future.value(_samplePoliciesPayload),
          shop: shop,
          onRetry: () => Future.value(_samplePoliciesPayload),
        ),
        disableAnimations: true,
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.byKey(const Key('policy-support-card')),
      280,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('35 Đường 22/8, Cam Ranh'), findsOneWidget);
    expect(find.byKey(const Key('policy-support-chat')), findsOneWidget);
    expect(find.byKey(const Key('policy-support-zalo')), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('policy-support-hotline')));
    await tester.tap(find.byKey(const Key('policy-support-hotline')));
    await tester.pumpAndSettle();

    expect(clipboardCalls, ['0909 11 22 33']);
    expect(find.text('Đã sao chép Hotline 0909 11 22 33'), findsOneWidget);
  });

  testWidgets(
      'responsive 320px, 390px, and 200% text scaling have zero overflow and >=44dp touch targets',
      (tester) async {
    final shop = await _createShop();
    final cases = [
      (width: 320.0, height: 640.0, scale: 1.0),
      (width: 390.0, height: 844.0, scale: 1.0),
      (width: 320.0, height: 640.0, scale: 2.0),
    ];

    addTearDown(tester.view.reset);

    for (final c in cases) {
      tester.view.physicalSize = Size(c.width, c.height);
      tester.view.devicePixelRatio = 1.0;

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      await tester.pumpWidget(
        _wrapPage(
          PolicyPage(
            key: ValueKey('policy-resp-${c.width}-${c.scale}'),
            future: Future.value(_samplePoliciesPayload),
            shop: shop,
            onRetry: () => Future.value(_samplePoliciesPayload),
          ),
          width: c.width,
          height: c.height,
          textScale: c.scale,
          disableAnimations: true,
        ),
      );
      await tester.pumpAndSettle();

      expect(
        tester.takeException(),
        isNull,
        reason: 'Unexpected exception at ${c.width}x${c.height} @${c.scale}x',
      );

      await tester.scrollUntilVisible(
        find.byKey(const Key('policy-filter-all')),
        120,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      final pillSize =
          tester.getSize(find.byKey(const Key('policy-filter-all')));
      expect(pillSize.height, greaterThanOrEqualTo(44));

      await tester.scrollUntilVisible(
        find.byKey(const Key('policy-section-toggle-delivery#0')),
        160,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      final toggleSize = tester.getSize(
          find.byKey(const Key('policy-section-toggle-delivery#0')));
      expect(toggleSize.height, greaterThanOrEqualTo(44));

      await tester.scrollUntilVisible(
        find.byKey(const Key('policy-support-card')),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(
        tester.takeException(),
        isNull,
        reason:
            'Unexpected exception at support card ${c.width}x${c.height} @${c.scale}x',
      );
      final chatSize =
          tester.getSize(find.byKey(const Key('policy-support-chat')));
      final hotlineSize =
          tester.getSize(find.byKey(const Key('policy-support-hotline')));
      final zaloSize =
          tester.getSize(find.byKey(const Key('policy-support-zalo')));
      expect(chatSize.height, greaterThanOrEqualTo(44));
      expect(hotlineSize.height, greaterThanOrEqualTo(44));
      expect(zaloSize.height, greaterThanOrEqualTo(44));
    }
  });

  testWidgets('animates expand/collapse cleanly with motion enabled',
      (tester) async {
    await tester.pumpWidget(
      _wrapPage(
        PolicyPage(future: Future.value(_samplePoliciesPayload)),
        disableAnimations: false,
      ),
    );
    await tester.pumpAndSettle();

    final toggle =
        find.byKey(const Key('policy-section-toggle-weight_substitution#1'));
    await tester.ensureVisible(toggle);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('1. Cam kết đúng sản phẩm cho Mẹ & Bé'), findsOneWidget);

    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('1. Cam kết đúng sản phẩm cho Mẹ & Bé'), findsNothing);
  });

  testWidgets(
      'multiple untyped policies group cleanly under Khác without mislabeling',
      (tester) async {
    const payload = {
      'policies': [
        {
          'policy_type': '',
          'title': 'Chính sách Thanh toán',
          'content_markdown': 'Thanh toán COD.',
        },
        {
          'policy_type': '',
          'title': 'Chính sách Bảo hành',
          'content_markdown': 'Bảo hành chính hãng.',
        },
        {
          'policy_type': 'delivery',
          'title': 'Chính sách Giao hàng',
          'content_markdown': 'Giao nhanh trong ngày.',
        },
      ],
    };

    await tester.pumpWidget(
      _wrapPage(
        PolicyPage(future: Future.value(payload)),
        disableAnimations: true,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('policy-filter-other')), findsOneWidget);
    expect(find.text('Khác'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('Thanh toán'), findsNothing);

    await tester.tap(find.byKey(const Key('policy-filter-other')));
    await tester.pumpAndSettle();

    expect(find.text('Chính sách Thanh toán'), findsOneWidget);
    expect(find.text('Chính sách Bảo hành'), findsOneWidget);
    expect(find.text('Chính sách Giao hàng'), findsNothing);
  });

  testWidgets('synchronous throw in onRetry is caught safely on retry & refresh',
      (tester) async {
    final initial = Completer<dynamic>();
    var mode = 'sync_error';
    await tester.pumpWidget(
      _wrapPage(
        PolicyPage(
          future: initial.future,
          onRetry: () {
            if (mode == 'sync_error') {
              throw const ApiError('Lỗi đồng bộ.');
            }
            if (mode == 'sync_refresh_error') {
              throw StateError('NetworkException');
            }
            return Future.value(_samplePoliciesPayload);
          },
        ),
        disableAnimations: true,
      ),
    );
    await tester.pump();
    initial.completeError(const ApiError('Lỗi ban đầu.'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('policy-retry-load')));
    await tester.pumpAndSettle();
    expect(find.text('Lỗi đồng bộ.'), findsOneWidget);

    mode = 'ok';
    await tester.tap(find.byKey(const Key('policy-retry-load')));
    await tester.pumpAndSettle();
    expect(find.text('Chính sách Giao hàng & Phí ship Konni Mart'),
        findsOneWidget);

    mode = 'sync_refresh_error';
    await tester.drag(find.byType(ListView), const Offset(0, 320));
    await tester.pumpAndSettle();
    expect(find.text('Chính sách Giao hàng & Phí ship Konni Mart'),
        findsOneWidget);
    expect(find.textContaining('NetworkException'), findsOneWidget);
  });

  testWidgets('updates store metadata live when shop catalog finishes loading',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    final api = StoreApi(
      base: 'https://test.konni.local',
      client: MockClient((request) async {
        if (request.url.path.endsWith('/catalog')) {
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'products': [],
                'categories': [],
                'promotions': [],
                'branch': {
                  'id': 'b-1',
                  'name': 'Konni Mart Cam Ranh Live',
                  'address': '35 Đường 22/8 Live',
                  'supportPhone': '0911 22 33 44',
                  'acceptingNewOrders': true,
                },
                'cms': {
                  'content_json': {
                    'storeName': 'Konni Mart Cam Ranh Live',
                    'address': '35 Đường 22/8 Live',
                  },
                },
                'zaloMiniApp': {'oaId': '555666777'},
              }),
            ),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        return http.Response('{}', 200,
            headers: {'content-type': 'application/json; charset=utf-8'});
      }),
    );
    final shop = Shop(api);

    await tester.pumpWidget(
      _wrapPage(
        PolicyPage(
          future: Future.value(_samplePoliciesPayload),
          shop: shop,
          onRetry: () => Future.value(_samplePoliciesPayload),
        ),
        disableAnimations: true,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Cam kết minh bạch tại Konni Mart'), findsOneWidget);
    expect(find.byKey(const Key('policy-support-zalo')), findsNothing);

    await shop.refresh();
    await tester.pumpAndSettle();

    expect(find.text('Cam kết minh bạch tại Konni Mart Cam Ranh Live'),
        findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const Key('policy-support-card')),
      280,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('35 Đường 22/8 Live'), findsOneWidget);
    expect(find.textContaining('0911 22 33 44'), findsOneWidget);
    expect(find.byKey(const Key('policy-support-zalo')), findsOneWidget);
  });

  testWidgets(
      'Zalo OA fallback reports copy-only when external URL cannot open',
      (tester) async {
    final clipboardCalls = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          final args = call.arguments as Map<dynamic, dynamic>;
          clipboardCalls.add(args['text']?.toString() ?? '');
        }
        return null;
      },
    );
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));

    final shop = await _createShop(
      supportPhone: '0909 11 22 33',
      oaId: '987654321',
    );
    await tester.pumpWidget(
      _wrapPage(
        PolicyPage(
          future: Future.value(_samplePoliciesPayload),
          shop: shop,
          onRetry: () => Future.value(_samplePoliciesPayload),
        ),
        disableAnimations: true,
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.byKey(const Key('policy-support-zalo')),
      280,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('policy-support-zalo')));
    await tester.pumpAndSettle();

    expect(clipboardCalls, ['0909112233']);
    expect(
      find.text('Đã sao chép Zalo 0909112233 — tìm Konni Mart trên Zalo'),
      findsOneWidget,
    );
  });

  testWidgets(
      'pull-to-refresh from error state stays mounted and recovers cleanly',
      (tester) async {
    final initial = Completer<dynamic>();
    await tester.pumpWidget(
      _wrapPage(
        PolicyPage(
          future: initial.future,
          onRetry: () => Future.value(_samplePoliciesPayload),
        ),
        disableAnimations: true,
      ),
    );
    await tester.pump();
    initial.completeError(const ApiError('Tạm mất mạng.'));
    await tester.pumpAndSettle();

    expect(find.text('Chưa tải được chính sách'), findsOneWidget);
    expect(find.byType(RefreshIndicator), findsOneWidget);

    await tester.drag(find.byType(ListView), const Offset(0, 320));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Chính sách Giao hàng & Phí ship Konni Mart'),
        findsOneWidget);
  });

  testWidgets(
      'ignores stale slow response after a newer retry succeeds and parses #### headings',
      (tester) async {
    final slowFirst = Completer<dynamic>();
    final freshPayload = {
      'policies': [
        {
          'policy_type': 'delivery',
          'version_number': 4,
          'title': 'Giao hàng mới nhất',
          'content_markdown': '#### Mục cấp bốn\n- Mục **quan trọng**',
          'effective_from': '2026-12-20T00:00:00.000Z',
        },
      ],
    };

    final initial = Completer<dynamic>();
    var attempt = 0;
    await tester.pumpWidget(
      _wrapPage(
        PolicyPage(
          future: initial.future,
          onRetry: () {
            attempt += 1;
            if (attempt == 1) return slowFirst.future;
            return Future.value(freshPayload);
          },
        ),
        disableAnimations: true,
      ),
    );
    await tester.pump();
    initial.completeError(const ApiError('Lỗi đầu.'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('policy-retry-load')));
    await tester.pump();
    // Trigger a newer pull-to-refresh while attempt 1 is still pending.
    await tester.drag(find.byType(ListView), const Offset(0, 320));
    await tester.pumpAndSettle();

    expect(find.text('Giao hàng mới nhất'), findsOneWidget);
    expect(find.text('Mục cấp bốn'), findsOneWidget);
    expect(find.textContaining('####'), findsNothing);

    // Older response resolves late and must be ignored.
    slowFirst.complete(_samplePoliciesPayload);
    await tester.pumpAndSettle();
    expect(find.text('Giao hàng mới nhất'), findsOneWidget);
    expect(find.text('Chính sách Giao hàng & Phí ship Konni Mart'), findsNothing);
  });

  testWidgets('filter pills and section toggles expose clean semantics labels',
      (tester) async {
    final handle = tester.ensureSemantics();
    try {
      await tester.pumpWidget(
        _wrapPage(
          PolicyPage(future: Future.value(_samplePoliciesPayload)),
          disableAnimations: true,
        ),
      );
      await tester.pumpAndSettle();

      final pillNode = tester.getSemantics(
        find.byKey(const Key('policy-filter-all')),
      );
      expect(pillNode.label, 'Tất cả, 4 chính sách');
      expect(pillNode.hasFlag(SemanticsFlag.isButton), isTrue);
      expect(pillNode.hasFlag(SemanticsFlag.isSelected), isTrue);

      final toggleNode = tester.getSemantics(
        find.byKey(const Key('policy-section-toggle-delivery#0')),
      );
      expect(
        toggleNode.label,
        'Chính sách Giao hàng & Phí ship Konni Mart, Phiên bản v2, Hiệu lực 15/10/2026',
      );
      expect(toggleNode.hasFlag(SemanticsFlag.isButton), isTrue);
      expect(toggleNode.hasFlag(SemanticsFlag.isExpanded), isTrue);
    } finally {
      handle.dispose();
    }
  });
}
