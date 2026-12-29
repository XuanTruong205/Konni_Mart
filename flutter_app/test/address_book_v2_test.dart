// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:konni_mart/api.dart';
import 'package:konni_mart/konni_theme.dart';
import 'package:konni_mart/member_screens.dart';
import 'package:konni_mart/shop.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _baseUrl = 'https://addressbook.example.invalid';

http.Response _jsonRes(Object? value, [int status = 200]) => http.Response(
      jsonEncode(value),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

Shop _makeShop({
  bool signedIn = true,
  List<Json>? initialAddresses,
  List<Json>? zones,
  Future<http.Response> Function(http.Request)? onRequest,
}) {
  final shop = Shop(
    StoreApi(
      base: _baseUrl,
      client: MockClient((request) async {
        if (request.url.path == '/api/v1/sessions/bootstrap') {
          return _jsonRes({'sessionToken': 'sess-addr-test'});
        }
        if (onRequest != null) return onRequest(request);
        if (request.url.path == '/api/v1/member/addresses' &&
            request.method == 'GET') {
          return _jsonRes({'addresses': initialAddresses ?? const []});
        }
        return _jsonRes({});
      }),
    ),
  );
  if (signedIn) {
    shop.memberCustomer = {
      'id': 'cust-buyer',
      'fullName': 'Mẹ Bắp Chủ TK',
      'phone': '0906500104',
    };
  }
  if (initialAddresses != null) {
    shop.memberAddresses = List<Json>.from(initialAddresses);
    shop.memberAddressesCount = initialAddresses.length;
  }
  shop.catalog = Catalog.fromJson({
    'branch': {
      'id': 'konni-main',
      'name': 'Konni Mart Cam Ranh',
      'address': '35 Đường 22/8, Phường Cam Linh, TP. Cam Ranh, Khánh Hòa',
      'acceptingNewOrders': true,
    },
    'categories': [],
    'products': [],
    'deliveryZones': zones ??
        [
          {
            'id': 'z-cam-linh',
            'name': 'Phường Cam Linh',
            'fee_vnd': 15000,
            'free_shipping_threshold_vnd': 300000,
            'eta_text': '30–45 phút',
            'active': true,
          },
          {
            'id': 'z-cam-loc',
            'name': 'Phường Cam Lộc',
            'fee_vnd': 0,
            'eta_text': '45 phút',
            'active': true,
          },
          {
            'id': 'z-inactive',
            'name': 'Khu vực tạm ngưng',
            'fee_vnd': 50000,
            'active': false,
          },
        ],
  });
  return shop;
}

Future<void> _pumpBook(
  WidgetTester tester,
  Shop shop, {
  double width = 390,
  double height = 844,
  double textScale = 1.0,
  bool disableAnimations = false,
  bool settle = true,
}) async {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    MaterialApp(
      theme: buildKonniTheme(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          disableAnimations: disableAnimations,
        ),
        child: child!,
      ),
      home: AddressBookPage(shop: shop),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  testWidgets('Guest view shows V2 hero, selectable active zones, and no bottom add bar',
      (tester) async {
    final zonesJson = [
      {
        'id': 'z-cam-linh',
        'name': 'Phường Cam Linh',
        'fee_vnd': 15000,
        'free_shipping_threshold_vnd': 300000,
        'eta_text': '30–45 phút',
        'active': true,
      },
      {
        'id': 'z-cam-loc',
        'name': 'Phường Cam Lộc',
        'fee_vnd': 0,
        'eta_text': '45 phút',
        'active': true,
      },
      {
        'id': 'z-inactive',
        'name': 'Khu vực tạm ngưng',
        'fee_vnd': 50000,
        'active': false,
      },
    ];
    final shop = _makeShop(
      signedIn: false,
      zones: zonesJson,
      onRequest: (req) async {
        if (req.url.path == '/api/v1/catalog') {
          return _jsonRes({
            'branch': {
              'id': 'konni-main',
              'name': 'Konni Mart Cam Ranh',
              'acceptingNewOrders': true,
            },
            'categories': [],
            'products': [],
            'deliveryZones': zonesJson,
          });
        }
        if (req.url.path == '/api/v1/orders') {
          return _jsonRes({'orders': []});
        }
        if (req.url.path == '/api/v1/member/me') {
          return _jsonRes({'authenticated': false});
        }
        return _jsonRes({});
      },
    );
    await shop.initialize();
    await _pumpBook(tester, shop);

    expect(find.text('Lưu nhiều địa chỉ giao hàng'), findsOneWidget);
    expect(find.byKey(const Key('address-guest-login-btn')), findsOneWidget);
    expect(find.byKey(const Key('member-add-address-btn')), findsNothing);
    expect(find.text('Phường Cam Linh'), findsOneWidget);
    expect(find.text('Phường Cam Lộc'), findsOneWidget);
    expect(find.text('Khu vực tạm ngưng'), findsNothing);
    expect(find.textContaining('Freeship từ'), findsOneWidget);
    expect(find.textContaining('Miễn phí giao'), findsOneWidget);

    final loginSize =
        tester.getSize(find.byKey(const Key('address-guest-login-btn')));
    expect(loginSize.height, greaterThanOrEqualTo(48));

    final zoneFinder = find.byKey(const Key('address-zone-z-cam-linh'));
    expect(tester.getSize(zoneFinder).height, greaterThanOrEqualTo(48));

    await tester.tap(zoneFinder);
    await tester.pumpAndSettle();
    expect(shop.deliveryPreference?['id'], 'z-cam-linh');
    expect(tester.takeException(), isNull);
  });

  testWidgets('Shows skeleton (no LinearProgressIndicator) while loading empty list',
      (tester) async {
    final completer = Completer<http.Response>();
    final shop = _makeShop(
      initialAddresses: const [],
      onRequest: (req) async {
        if (req.url.path == '/api/v1/member/addresses') {
          return completer.future;
        }
        return _jsonRes({});
      },
    );

    await _pumpBook(tester, shop, settle: false);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(find.byKey(const Key('address-empty-state')), findsNothing);

    completer.complete(_jsonRes({'addresses': []}));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('address-empty-state')), findsOneWidget);
    expect(find.text('Chưa có địa chỉ đã lưu'), findsOneWidget);
    expect(find.byKey(const Key('member-add-address-btn')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Frameless AppBar has zero scrolledUnderElevation and no hard Divider',
      (tester) async {
    final shop = _makeShop(initialAddresses: const []);
    await _pumpBook(tester, shop);

    final appBar = tester.widget<AppBar>(find.byType(AppBar));
    expect(appBar.elevation, 0);
    expect(appBar.scrolledUnderElevation, 0);
    expect(appBar.bottom, isNull);
  });

  testWidgets('Offline error on empty list shows error view (not empty state) and retry recovers',
      (tester) async {
    var shouldFail = true;
    final shop = _makeShop(
      initialAddresses: const [],
      onRequest: (req) async {
        if (req.url.path == '/api/v1/member/addresses') {
          if (shouldFail) {
            throw http.ClientException('Network down');
          }
          return _jsonRes({
            'addresses': [
              {
                'id': 'addr-1',
                'label': 'Nhà riêng',
                'recipientName': 'Mẹ Bắp',
                'recipientPhone': '+84906500104',
                'streetLine': '35 Đường 22/8',
                'wardName': 'Phường Cam Linh',
                'provinceName': 'Tỉnh Khánh Hòa',
                'isDefault': true,
              },
            ],
          });
        }
        return _jsonRes({});
      },
    );

    await _pumpBook(tester, shop);
    expect(find.byKey(const Key('address-empty-state')), findsNothing);
    expect(find.text('Không có kết nối mạng'), findsOneWidget);
    expect(find.byKey(const Key('address-retry-btn')), findsOneWidget);
    expect(
      tester.getSize(find.byKey(const Key('address-retry-btn'))).height,
      greaterThanOrEqualTo(48),
    );

    shouldFail = false;
    await tester.tap(find.byKey(const Key('address-retry-btn')));
    await tester.pumpAndSettle();

    expect(find.text('Không có kết nối mạng'), findsNothing);
    expect(find.byKey(const Key('address-card-addr-1')), findsOneWidget);
    expect(find.text('0906 500 104'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Inline error banner preserves cached addresses and retry clears it',
      (tester) async {
    var fail = true;
    final cached = <Json>[
      {
        'id': 'addr-cached',
        'label': 'Công ty',
        'recipientName': 'Anh Minh',
        'recipientPhone': '84334750241',
        'streetLine': '12 Nguyễn Trãi',
        'wardName': 'Phường Cam Phú',
        'provinceName': 'Tỉnh Khánh Hòa',
        'isDefault': true,
      },
    ];
    final shop = _makeShop(
      initialAddresses: cached,
      onRequest: (req) async {
        if (req.url.path == '/api/v1/member/addresses') {
          if (fail) {
            return _jsonRes({'message': 'Máy chủ bận tạm thời'}, 500);
          }
          return _jsonRes({'addresses': cached});
        }
        return _jsonRes({});
      },
    );

    await _pumpBook(tester, shop);
    expect(find.byKey(const Key('address-error-banner')), findsOneWidget);
    expect(find.text('Máy chủ bận tạm thời'), findsOneWidget);
    expect(find.byKey(const Key('address-card-addr-cached')), findsOneWidget);
    expect(find.text('0334 750 241'), findsOneWidget);

    fail = false;
    await tester.tap(find.byKey(const Key('address-retry-btn')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('address-error-banner')), findsNothing);
    expect(find.byKey(const Key('address-card-addr-cached')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Default address sorts first visually, formats phones, and keeps buyer vs recipient separate',
      (tester) async {
    final apiAddresses = <Json>[
      {
        'id': 'addr-other',
        'label': 'Nhà ngoại',
        'recipientName': 'Bà Ngoại',
        'recipientPhone': '0912345678',
        'streetLine': '88 Lê Lợi',
        'wardName': 'Phường Cam Lợi',
        'provinceName': 'Tỉnh Khánh Hòa',
        'deliveryNote': 'Gọi trước 10 phút',
        'isDefault': false,
      },
      {
        'id': 'addr-default',
        'label': 'Công ty',
        'recipientName': 'Chị Lan',
        'recipientPhone': '(+84) 987.654-321',
        'streetLine': '35 Đường 22/8',
        'wardName': 'Phường Cam Linh',
        'provinceName': 'Tỉnh Khánh Hòa',
        'isDefault': true,
      },
      {
        'id': 'addr-missing-phone',
        'label': 'Kho',
        'recipientName': 'Chú Tư',
        'recipientPhone': '',
        'streetLine': '10 Hùng Vương',
        'wardName': 'Phường Cam Lộc',
        'provinceName': 'Tỉnh Khánh Hòa',
        'isDefault': false,
      },
    ];
    final shop = _makeShop(initialAddresses: apiAddresses);

    await _pumpBook(tester, shop);

    // Default card appears above non-default card even though API returned it second
    final defaultDy =
        tester.getTopLeft(find.byKey(const Key('address-card-addr-default'))).dy;
    final otherDy =
        tester.getTopLeft(find.byKey(const Key('address-card-addr-other'))).dy;
    expect(defaultDy, lessThan(otherDy));

    // Underlying shop list is not mutated
    expect(shop.memberAddresses.first['id'], 'addr-other');

    // Buyer phone (0906 500 104) & name never leak into recipient cards
    expect(find.textContaining('0906 500 104'), findsNothing);
    expect(find.text('Mẹ Bắp Chủ TK'), findsNothing);

    // Phones normalized and formatted
    expect(find.text('0987 654 321'), findsOneWidget);
    expect(find.text('0912 345 678'), findsOneWidget);
    expect(find.text('Gọi trước 10 phút'), findsOneWidget);
    expect(find.byIcon(Icons.business_outlined), findsOneWidget);
    expect(find.text('3 địa chỉ đã lưu'), findsOneWidget);
    expect(find.byKey(const Key('address-default-badge-addr-default')),
        findsOneWidget);
    expect(find.text('Mặc định'), findsOneWidget);
  });

  testWidgets('Set default and Delete confirmation dialog enforce >=44dp targets and real API calls',
      (tester) async {
    final calls = <String>[];
    final store = <Json>[
      {
        'id': 'addr-1',
        'label': 'Nhà riêng',
        'recipientName': 'Mẹ Bắp',
        'recipientPhone': '0906500104',
        'streetLine': '35 Đường 22/8',
        'wardName': 'Phường Cam Linh',
        'provinceName': 'Tỉnh Khánh Hòa',
        'isDefault': true,
      },
      {
        'id': 'addr-2',
        'label': 'Công ty',
        'recipientName': 'Ba Bắp',
        'recipientPhone': '0911222333',
        'streetLine': '99 Trần Phú',
        'wardName': 'Phường Cam Lợi',
        'provinceName': 'Tỉnh Khánh Hòa',
        'isDefault': false,
      },
    ];
    final shop = _makeShop(
      initialAddresses: store,
      onRequest: (req) async {
        calls.add('${req.method} ${req.url.path}');
        if (req.url.path == '/api/v1/member/addresses' &&
            req.method == 'GET') {
          return _jsonRes({'addresses': store});
        }
        if (req.url.path == '/api/v1/member/addresses/addr-2' &&
            req.method == 'PATCH') {
          for (final a in store) {
            a['isDefault'] = a['id'] == 'addr-2';
          }
          return _jsonRes({'address': store[1]});
        }
        if (req.url.path == '/api/v1/member/addresses/addr-1' &&
            req.method == 'DELETE') {
          store.removeWhere((a) => a['id'] == 'addr-1');
          return _jsonRes({'ok': true});
        }
        return _jsonRes({});
      },
    );

    await _pumpBook(tester, shop);

    // Check interactive touch targets >= 44dp
    expect(
      tester.getSize(find.byKey(const Key('address-set-default-addr-2'))).height,
      greaterThanOrEqualTo(44),
    );
    expect(
      tester.getSize(find.byKey(const Key('address-edit-addr-2'))).height,
      greaterThanOrEqualTo(44),
    );
    expect(
      tester.getSize(find.byKey(const Key('address-delete-addr-2'))).height,
      greaterThanOrEqualTo(44),
    );
    expect(
      tester.getSize(find.byKey(const Key('member-add-address-btn'))).height,
      greaterThanOrEqualTo(48),
    );

    // Set addr-2 as default
    await tester.tap(find.byKey(const Key('address-set-default-addr-2')));
    await tester.pumpAndSettle();
    expect(calls, contains('PATCH /api/v1/member/addresses/addr-2'));
    expect(find.byKey(const Key('address-default-badge-addr-2')),
        findsOneWidget);

    // Delete addr-1: cancel first
    await tester.ensureVisible(find.byKey(const Key('address-delete-addr-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('address-delete-addr-1')));
    await tester.pumpAndSettle();
    expect(find.text('Xóa địa chỉ này?'), findsOneWidget);
    expect(find.textContaining('0906 500 104'), findsWidgets);
    await tester.tap(find.text('Hủy'));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.startsWith('DELETE')), isEmpty);

    // Delete addr-1: confirm
    await tester.ensureVisible(find.byKey(const Key('address-delete-addr-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('address-delete-addr-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('address-confirm-delete-btn')));
    await tester.pumpAndSettle();
    expect(calls, contains('DELETE /api/v1/member/addresses/addr-1'));
    expect(find.byKey(const Key('address-card-addr-1')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Zero overflow at 320px and 200% text scaling (signed-in & guest) with reduced motion',
      (tester) async {
    final longAddresses = <Json>[
      {
        'id': 'addr-long-1',
        'label': 'Văn phòng công ty chi nhánh Cam Ranh',
        'recipientName': 'Nguyễn Thị Hồng Nhung (Nhận giúp hàng mẹ bé)',
        'recipientPhone': '+84906500104',
        'streetLine':
            'Số 128B Đường Nguyễn Thị Minh Khai, Hẻm 15 Cổng số 2 đối diện siêu thị mini',
        'wardName': 'Phường Cam Linh',
        'districtName': 'TP. Cam Ranh',
        'provinceName': 'Tỉnh Khánh Hòa',
        'deliveryNote': 'Vui lòng gọi trước khi giao, hàng sữa bỉm để trong nhà tránh nắng.',
        'isDefault': true,
      },
      {
        'id': 'addr-long-2',
        'label': 'Nhà riêng',
        'recipientName': 'Trần Hoàng Minh Khôi',
        'recipientPhone': '84334750241',
        'streetLine': '45 Đường Hùng Vương',
        'wardName': 'Phường Cam Lộc',
        'provinceName': 'Tỉnh Khánh Hòa',
        'isDefault': false,
      },
    ];

    final signedInShop = _makeShop(initialAddresses: longAddresses);
    await _pumpBook(
      tester,
      signedInShop,
      width: 320,
      textScale: 2.0,
      disableAnimations: true,
    );
    expect(tester.takeException(), isNull);

    final guestShop = _makeShop(signedIn: false);
    await _pumpBook(
      tester,
      guestShop,
      width: 320,
      textScale: 2.0,
      disableAnimations: true,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Generic error during setDefault shows toast without unhandled exception',
      (tester) async {
    final shop = _makeShop(
      initialAddresses: [
        {
          'id': 'addr-x',
          'label': 'Nhà riêng',
          'recipientName': 'Minh Anh',
          'recipientPhone': '0906500104',
          'streetLine': '12 Lê Duẩn',
          'wardName': 'Phường Cam Linh',
          'provinceName': 'Tỉnh Khánh Hòa',
          'isDefault': false,
        },
      ],
      onRequest: (req) async {
        if (req.method == 'PATCH') {
          throw StateError('boom');
        }
        return _jsonRes({
          'addresses': [
            {
              'id': 'addr-x',
              'label': 'Nhà riêng',
              'recipientName': 'Minh Anh',
              'recipientPhone': '0906500104',
              'streetLine': '12 Lê Duẩn',
              'wardName': 'Phường Cam Linh',
              'provinceName': 'Tỉnh Khánh Hòa',
              'isDefault': false,
            },
          ],
        });
      },
    );

    await _pumpBook(tester, shop);
    await tester.tap(find.byKey(const Key('address-set-default-addr-x')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.textContaining('Chưa đặt được địa chỉ mặc định'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('Stale slow _load failure does not overwrite newer successful refresh',
      (tester) async {
    final firstLoad = Completer<http.Response>();
    var callCount = 0;
    final fresh = <Json>[
      {
        'id': 'addr-fresh',
        'label': 'Nhà riêng',
        'recipientName': 'Mẹ Bắp Mới',
        'recipientPhone': '0084906500104',
        'streetLine': '99 Đường 22/8',
        'wardName': 'Phường Cam Linh',
        'provinceName': 'Tỉnh Khánh Hòa',
        'isDefault': true,
      },
    ];
    final shop = _makeShop(
      initialAddresses: const [],
      onRequest: (req) async {
        if (req.url.path == '/api/v1/member/addresses') {
          callCount++;
          if (callCount == 1) return firstLoad.future;
          return _jsonRes({'addresses': fresh});
        }
        return _jsonRes({});
      },
    );

    await _pumpBook(tester, shop, settle: false);
    expect(callCount, 1);

    // Trigger a newer refresh while the first request is still pending.
    final refreshIndicator =
        tester.widget<RefreshIndicator>(find.byType(RefreshIndicator));
    await refreshIndicator.onRefresh();
    await tester.pumpAndSettle();

    expect(callCount, 2);
    expect(find.byKey(const Key('address-card-addr-fresh')), findsOneWidget);
    expect(find.text('0906 500 104'), findsOneWidget);

    // Now the stale first request fails — must be ignored cleanly.
    firstLoad.complete(_jsonRes({'message': 'Lỗi cũ từ request trước'}, 500));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('address-error-banner')), findsNothing);
    expect(find.text('Lỗi cũ từ request trước'), findsNothing);
    expect(find.byKey(const Key('address-card-addr-fresh')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('In-flight refreshMemberAddresses discarded after logout',
      (tester) async {
    final pending = Completer<http.Response>();
    final shop = _makeShop(
      initialAddresses: const [],
      onRequest: (req) async {
        if (req.url.path == '/api/v1/member/addresses') return pending.future;
        return _jsonRes({});
      },
    );

    final refreshFuture = shop.refreshMemberAddresses();
    shop.clearExpiredMemberSession();

    pending.complete(_jsonRes({
      'addresses': [
        {
          'id': 'addr-leak',
          'recipientName': 'Old User',
          'recipientPhone': '0906500104',
        },
      ],
    }));
    await refreshFuture;

    expect(shop.isMemberSignedIn, isFalse);
    expect(shop.memberAddresses, isEmpty);
  });

  testWidgets('401 SESSION_EXPIRED on load transitions cleanly to guest view',
      (tester) async {
    final shop = _makeShop(
      initialAddresses: [
        {
          'id': 'addr-stale',
          'label': 'Nhà riêng',
          'recipientName': 'Mẹ Bắp',
          'recipientPhone': '0906500104',
          'streetLine': '35 Đường 22/8',
          'wardName': 'Phường Cam Linh',
          'provinceName': 'Tỉnh Khánh Hòa',
          'isDefault': true,
        },
      ],
      onRequest: (req) async {
        if (req.url.path == '/api/v1/member/addresses') {
          return _jsonRes(
            {'code': 'SESSION_EXPIRED', 'message': 'Phiên đã hết hạn'},
            401,
          );
        }
        return _jsonRes({});
      },
    );

    await _pumpBook(tester, shop);
    expect(shop.isMemberSignedIn, isFalse);
    expect(shop.memberAddresses, isEmpty);
    expect(find.byKey(const Key('address-guest-login-btn')), findsOneWidget);
    expect(find.byKey(const Key('address-card-addr-stale')), findsNothing);
    expect(find.byKey(const Key('member-add-address-btn')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('401 SESSION_EXPIRED on setDefault transitions cleanly to guest view',
      (tester) async {
    var failPatch = false;
    final shop = _makeShop(
      initialAddresses: [
        {
          'id': 'addr-2',
          'label': 'Công ty',
          'recipientName': 'Ba Bắp',
          'recipientPhone': '0911222333',
          'streetLine': '99 Trần Phú',
          'wardName': 'Phường Cam Lợi',
          'provinceName': 'Tỉnh Khánh Hòa',
          'isDefault': false,
        },
      ],
      onRequest: (req) async {
        if (req.method == 'PATCH' && failPatch) {
          return _jsonRes(
            {'code': 'SESSION_EXPIRED', 'message': 'Phiên đã hết hạn'},
            401,
          );
        }
        return _jsonRes({
          'addresses': [
            {
              'id': 'addr-2',
              'label': 'Công ty',
              'recipientName': 'Ba Bắp',
              'recipientPhone': '0911222333',
              'streetLine': '99 Trần Phú',
              'wardName': 'Phường Cam Lợi',
              'provinceName': 'Tỉnh Khánh Hòa',
              'isDefault': false,
            },
          ],
        });
      },
    );

    await _pumpBook(tester, shop);
    failPatch = true;
    await tester.tap(find.byKey(const Key('address-set-default-addr-2')));
    await tester.pumpAndSettle();

    expect(shop.isMemberSignedIn, isFalse);
    expect(find.byKey(const Key('address-guest-login-btn')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Delete dialog scrolls cleanly on short 320x480 screen at 200% scale and guards post-dialog logout',
      (tester) async {
    final calls = <String>[];
    final longAddr = <Json>[
      {
        'id': 'addr-del',
        'label': 'Văn phòng chi nhánh Cam Ranh',
        'recipientName': 'Nguyễn Thị Hồng Nhung',
        'recipientPhone': '0906500104',
        'streetLine':
            'Số 128B Đường Nguyễn Thị Minh Khai, Hẻm 15 Cổng số 2 đối diện siêu thị mini khu đô thị mới',
        'wardName': 'Phường Cam Linh',
        'districtName': 'TP. Cam Ranh',
        'provinceName': 'Tỉnh Khánh Hòa',
        'isDefault': false,
      },
    ];
    final shop = _makeShop(
      initialAddresses: longAddr,
      onRequest: (req) async {
        calls.add('${req.method} ${req.url.path}');
        return _jsonRes({'addresses': longAddr});
      },
    );

    await _pumpBook(
      tester,
      shop,
      width: 320,
      height: 480,
      textScale: 2.0,
      disableAnimations: true,
    );

    await tester.ensureVisible(find.byKey(const Key('address-delete-addr-del')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('address-delete-addr-del')));
    await tester.pumpAndSettle();
    expect(find.text('Xóa địa chỉ này?'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Simulate logout occurring while the delete confirmation dialog is open.
    shop.clearExpiredMemberSession();
    await tester.tap(find.byKey(const Key('address-confirm-delete-btn')));
    await tester.pumpAndSettle();

    expect(calls.where((c) => c.startsWith('DELETE')), isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Inline error banner and load error view have zero overflow at 320px and 200% text scale',
      (tester) async {
    final cached = <Json>[
      {
        'id': 'addr-1',
        'label': 'Nhà riêng',
        'recipientName': 'Mẹ Bắp',
        'recipientPhone': '0906500104',
        'streetLine': '35 Đường 22/8',
        'wardName': 'Phường Cam Linh',
        'provinceName': 'Tỉnh Khánh Hòa',
        'isDefault': false,
      },
    ];
    final bannerShop = _makeShop(
      initialAddresses: cached,
      onRequest: (req) async =>
          _jsonRes({'message': 'Không kết nối được máy chủ để làm mới sổ địa chỉ.'}, 500),
    );
    await _pumpBook(
      tester,
      bannerShop,
      width: 320,
      textScale: 2.0,
      disableAnimations: true,
    );
    expect(find.byKey(const Key('address-error-banner')), findsOneWidget);
    expect(tester.takeException(), isNull);

    final emptyErrShop = _makeShop(
      initialAddresses: const [],
      onRequest: (req) async => throw http.ClientException('offline'),
    );
    await _pumpBook(
      tester,
      emptyErrShop,
      width: 320,
      textScale: 2.0,
      disableAnimations: true,
    );
    expect(find.text('Không có kết nối mạng'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Empty id record disables action buttons and skeleton has accessibility label at 320px',
      (tester) async {
    final pending = Completer<http.Response>();
    final loadingShop = _makeShop(
      initialAddresses: const [],
      onRequest: (req) async => pending.future,
    );
    await _pumpBook(
      tester,
      loadingShop,
      width: 320,
      disableAnimations: true,
      settle: false,
    );
    expect(find.bySemanticsLabel('Đang tải sổ địa chỉ'), findsOneWidget);
    expect(tester.takeException(), isNull);

    pending.complete(_jsonRes({
      'addresses': [
        {
          'id': '',
          'label': 'Kho',
          'recipientName': 'Chú Tư',
          'recipientPhone': '0912345678',
          'streetLine': '10 Hùng Vương',
          'wardName': 'Phường Cam Lộc',
          'provinceName': 'Tỉnh Khánh Hòa',
          'isDefault': false,
        },
      ],
    }));
    await tester.pumpAndSettle();

    final buttons = tester.widgetList<TextButton>(find.byType(TextButton));
    expect(buttons.length, 3);
    for (final btn in buttons) {
      expect(btn.onPressed, isNull);
    }

    // Non-default label chip has visible contrast against surfaceSubtle (#f9fafb)
    final labelBox = tester
        .widgetList<Container>(find.ancestor(
          of: find.text('Kho'),
          matching: find.byType(Container),
        ))
        .first;
    final deco = labelBox.decoration as BoxDecoration?;
    expect(deco?.color, isNotNull);
    expect(deco?.color, isNot(KonniColors.canvas));
    expect(deco?.color, isNot(KonniColors.surfaceSubtle));
    expect(tester.takeException(), isNull);
  });
}
