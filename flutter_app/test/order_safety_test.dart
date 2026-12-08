import 'package:flutter/services.dart';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:konni_mart/orders.dart';
import 'dart:async';
import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:konni_mart/api.dart';
import 'package:konni_mart/shop.dart';

class FailingDeleteStorage extends FlutterSecureStorage {
  bool fail = true;
  @override
  Future<void> delete(
      {required String key,
      AppleOptions? iOptions,
      AndroidOptions? aOptions,
      LinuxOptions? lOptions,
      WebOptions? webOptions,
      AppleOptions? mOptions,
      WindowsOptions? wOptions}) async {
    if (fail && key.startsWith('konni.pending-order.'))
      throw Exception('storage unavailable');
    return super.delete(
        key: key,
        iOptions: iOptions,
        aOptions: aOptions,
        lOptions: lOptions,
        webOptions: webOptions,
        mOptions: mOptions,
        wOptions: wOptions);
  }
}

http.Response reply(Object value) => http.Response(jsonEncode(value), 200,
    headers: {'content-type': 'application/json'});

class FailingIntentStorage extends FlutterSecureStorage {
  @override
  Future<void> write(
      {required String key,
      required String? value,
      AppleOptions? iOptions,
      AndroidOptions? aOptions,
      LinuxOptions? lOptions,
      WebOptions? webOptions,
      AppleOptions? mOptions,
      WindowsOptions? wOptions}) async {
    if (key.startsWith('konni.pending-order.'))
      throw Exception('cannot persist intent');
    return super.write(
        key: key,
        value: value,
        iOptions: iOptions,
        aOptions: aOptions,
        lOptions: lOptions,
        webOptions: webOptions,
        mOptions: mOptions,
        wOptions: wOptions);
  }
}

class FailingCartPreferences extends InMemorySharedPreferencesStore {
  FailingCartPreferences() : super.withData({});
  bool fail = false;
  @override
  Future<bool> setValue(String type, String key, Object value) async {
    if (fail && key == 'flutter.konni.cart') return false;
    return super.setValue(type, key, value);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    const font = String.fromEnvironment('KONNI_TEST_FONT');
    const icons = String.fromEnvironment('KONNI_TEST_ICON_FONT');
    for (final pair in [('Roboto', font), ('MaterialIcons', icons)]) {
      if (pair.$2.isEmpty) continue;
      final loader = FontLoader(pair.$1);
      loader.addFont(Future.value(
          ByteData.sublistView(await File(pair.$2).readAsBytes())));
      await loader.load();
    }
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });
  test(
      'A committed order remains successful when pending cleanup fails; recovery never resubmits',
      () async {
    var posts = 0;
    final storage = FailingDeleteStorage();
    final shop = Shop(StoreApi(
        base: 'https://safety.invalid',
        storage: storage,
        client: MockClient((r) async {
          if (r.url.path.endsWith('/catalog'))
            return reply({
              'branch': {'id': 'konni-main'},
              'products': [
                {'id': 'milk', 'stock': 3, 'price_vnd': 30000}
              ]
            });
          if (r.url.path.endsWith('/bootstrap'))
            return reply({'sessionToken': 'safety-buyer-token'});
          if (r.url.path.endsWith('/orders')) {
            posts++;
            return reply({'id': 'KM261207-1'});
          }
          return reply({
            'status': 'completed',
            'order': {'id': 'KM261207-1'}
          });
        })));
    await shop.initialize();
    await shop.setQuantity('milk', 1);
    final result = await shop.place({'items': shop.items});
    expect(result['id'], 'KM261207-1');
    expect(shop.lastOrder?['id'], 'KM261207-1');
    expect(shop.pending, isNotNull);
    expect(shop.checkoutLocked, isTrue);
    storage.fail = false;
    await shop.recover(resend: true);
    expect(shop.pending, isNull);
    expect(posts, 1);
    expect(shop.cart, isEmpty);
  });

  test('Strict capability rejects a success response with another request key',
      () async {
    final shop = Shop(StoreApi(
        base: 'https://safety.invalid',
        client: MockClient((r) async {
          if (r.url.path.endsWith('/catalog'))
            return reply({
              'orderRequestContractVersion': 1,
              'branch': {'id': 'konni-main'},
              'products': [
                {'id': 'milk', 'stock': 3}
              ]
            });
          if (r.url.path.endsWith('/bootstrap'))
            return reply({'sessionToken': 'safety-buyer-token'});
          return reply({
            'id': 'KM261207-2',
            'branchId': 'konni-main',
            'requestContext': {
              'version': 1,
              'idempotencyKey': 'wrong-key',
              'branchId': 'konni-main'
            }
          });
        })));
    await shop.initialize();
    await shop.setQuantity('milk', 1);
    await expectLater(
        shop.place({'items': shop.items, 'branchId': 'konni-main'}),
        throwsA(isA<ApiError>()));
    expect(shop.pending, isNotNull);
    expect(shop.lastOrder, isNull);
    expect(shop.cart['milk'], 1);
  });

  test('Purchase payload is frozen before session bootstrap yields', () async {
    final gate = Completer<void>();
    Json? received;
    final shop = Shop(StoreApi(
        base: 'https://safety.invalid',
        client: MockClient((r) async {
          if (r.url.path.endsWith('/catalog'))
            return reply({
              'branch': {'id': 'konni-main'},
              'products': [
                {'id': 'milk', 'stock': 3}
              ]
            });
          if (r.url.path.endsWith('/bootstrap')) {
            await gate.future;
            return reply({'sessionToken': 'safety-buyer-token'});
          }
          received = object(jsonDecode(r.body));
          return reply({'id': 'KM261207-3'});
        })));
    await shop.initialize();
    await shop.setQuantity('milk', 1);
    final body = {
      'items': shop.items,
      'recipient': {'name': 'Original recipient'}
    };
    final future = shop.place(body);
    object(body['recipient']);
    (body['recipient'] as Map)['name'] = 'Mutated';
    gate.complete();
    await future;
    expect(object(received?['recipient'])['name'], 'Original recipient');
  });

  for (final invalid in ['KM-invalid', 'LOCAL-261207-1', 'KM261207-1-extra']) {
    test('An invalid success ID keeps the intent: $invalid', () async {
      final shop = Shop(StoreApi(
          base: 'https://safety.invalid',
          client: MockClient((r) async {
            if (r.url.path.endsWith('/catalog'))
              return reply({
                'branch': {'id': 'konni-main'},
                'products': [
                  {'id': 'milk', 'stock': 3}
                ]
              });
            if (r.url.path.endsWith('/bootstrap'))
              return reply({'sessionToken': 'safety-buyer-token'});
            return reply({'id': invalid});
          })));
      await shop.initialize();
      await shop.setQuantity('milk', 1);
      await expectLater(
          shop.place({'items': shop.items}), throwsA(isA<ApiError>()));
      expect(shop.lastOrder, isNull);
      expect(shop.pending, isNotNull);
    });
  }

  for (final code in [
    'TIMEOUT',
    'INTERNAL_ERROR',
    'SESSION_EXPIRED',
    'IDEMPOTENCY_CONFLICT',
    'UNRECOGNIZED'
  ]) {
    test(
        'Ambiguous server result retains the intent and prevents new purchases: $code',
        () async {
      final shop = Shop(StoreApi(
          base: 'https://safety.invalid',
          client: MockClient((r) async {
            if (r.url.path.endsWith('/catalog'))
              return reply({
                'branch': {'id': 'konni-main'},
                'products': [
                  {'id': 'milk', 'stock': 3}
                ]
              });
            if (r.url.path.endsWith('/bootstrap'))
              return reply({'sessionToken': 'safety-buyer-token'});
            return http.Response(
                jsonEncode({
                  'error': {'code': code, 'message': 'Test response'}
                }),
                code == 'INTERNAL_ERROR' ? 500 : 409);
          })));
      await shop.initialize();
      await shop.setQuantity('milk', 1);
      await expectLater(
          shop.place({'items': shop.items}), throwsA(isA<ApiError>()));
      expect(shop.pending, isNotNull);
      expect(shop.cart['milk'], 1);
      await expectLater(shop.clearDevice(), throwsA(isA<ApiError>()));
      await expectLater(
          shop.place({'items': shop.items}), throwsA(isA<ApiError>()));
    });
  }

  test(
      'Strict context is persisted across restart and recovery returns the same order',
      () async {
    String? key;
    var posts = 0;
    final client = MockClient((r) async {
      if (r.url.path.endsWith('/catalog'))
        return reply({
          'orderRequestContractVersion': 1,
          'branch': {'id': 'konni-main'},
          'products': [
            {'id': 'milk', 'stock': 3}
          ]
        });
      if (r.url.path.endsWith('/bootstrap'))
        return reply({'sessionToken': 'safety-buyer-token'});
      if (r.url.path.endsWith('/orders')) {
        posts++;
        key = r.headers['idempotency-key'];
        throw http.ClientException('lost response');
      }
      return reply({
        'status': 'completed',
        'order': {
          'id': 'KM261207-7',
          'version': 1,
          'statuses': {'order': 'pending'},
          'amounts': {
            'agreed': {'payableVnd': 30000}
          },
          'branchId': 'konni-main',
          'requestContext': {
            'version': 1,
            'branchId': 'konni-main',
            'idempotencyKey': key
          }
        }
      });
    });
    final shop = Shop(StoreApi(base: 'https://safety.invalid', client: client));
    await shop.initialize();
    await shop.setQuantity('milk', 1);
    await expectLater(
        shop.place({'items': shop.items, 'branchId': 'konni-main'}),
        throwsA(isA<ApiError>()));
    final restored =
        Shop(StoreApi(base: 'https://safety.invalid', client: client));
    await restored.initialize();
    expect(restored.lastOrder?['id'], 'KM261207-7');
    expect(restored.pending, isNull);
    expect(posts, 1);
  });

  testWidgets(
      'Cleanup failure is presented as a received order, with a retry and no resend button',
      (tester) async {
    final storage = FailingDeleteStorage();
    final shop = Shop(StoreApi(
        base: 'https://safety.invalid',
        storage: storage,
        client: MockClient((r) async {
          if (r.url.path.endsWith('/catalog'))
            return reply({
              'branch': {'id': 'konni-main'},
              'products': [
                {'id': 'milk', 'stock': 3}
              ]
            });
          if (r.url.path.endsWith('/bootstrap'))
            return reply({'sessionToken': 'safety-buyer-token'});
          return reply({'id': 'KM261207-8'});
        })));
    await shop.initialize();
    await shop.setQuantity('milk', 1);
    await shop.place({'items': shop.items});
    await tester.pumpWidget(
        MaterialApp(home: Scaffold(body: PendingOrderCard(shop: shop))));
    await tester.pumpAndSettle();
    expect(find.text('Đơn đã được ghi nhận'), findsOneWidget);
    expect(find.text('Kiểm tra trạng thái'), findsOneWidget);
    expect(find.text('Gửi lại cùng mã'), findsNothing);
  });

  test('Intent cannot be persisted: no order is sent and the cart remains',
      () async {
    var posts = 0;
    final shop = Shop(StoreApi(
        base: 'https://safety.invalid',
        storage: FailingIntentStorage(),
        client: MockClient((r) async {
          if (r.url.path.endsWith('/catalog'))
            return reply({
              'branch': {'id': 'konni-main'},
              'products': [
                {'id': 'milk', 'stock': 3}
              ]
            });
          if (r.url.path.endsWith('/bootstrap'))
            return reply({'sessionToken': 'safety-buyer-token'});
          posts++;
          return reply({'id': 'KM261207-9'});
        })));
    await shop.initialize();
    await shop.setQuantity('milk', 1);
    await expectLater(
        shop.place({'items': shop.items}),
        throwsA(isA<ApiError>()
            .having((e) => e.code, 'code', 'INTENT_STORAGE_UNAVAILABLE')));
    expect(posts, 0);
    expect(shop.pending, isNull);
    expect(shop.cart['milk'], 1);
    expect(shop.ordering, isFalse);
  });

  test(
      'Cart persistence returning false after commit keeps the order successful and recoverable',
      () async {
    final preferences = FailingCartPreferences();
    SharedPreferencesStorePlatform.instance = preferences;
    final shop = Shop(StoreApi(
        base: 'https://safety.invalid',
        client: MockClient((r) async {
          if (r.url.path.endsWith('/catalog'))
            return reply({
              'branch': {'id': 'konni-main'},
              'products': [
                {'id': 'milk', 'stock': 3}
              ]
            });
          if (r.url.path.endsWith('/bootstrap'))
            return reply({'sessionToken': 'safety-buyer-token'});
          if (r.url.path.endsWith('/orders'))
            return reply({'id': 'KM261207-10'});
          return reply({
            'status': 'completed',
            'order': {'id': 'KM261207-10'}
          });
        })));
    await shop.initialize();
    await shop.setQuantity('milk', 1);
    preferences.fail = true;
    expect((await shop.place({'items': shop.items}))['id'], 'KM261207-10');
    expect(shop.cleanupWarning, isNotNull);
    expect(shop.pending, isNotNull);
    preferences.fail = false;
    await shop.recover();
    expect(shop.pending, isNull);
    expect(shop.cleanupWarning, isNull);
  });

  for (final mode in ['missing-context', 'wrong-branch', 'invalid-amount']) {
    test('Strict receipt never accepts $mode', () async {
      final shop = Shop(StoreApi(
          base: 'https://safety.invalid',
          client: MockClient((r) async {
            if (r.url.path.endsWith('/catalog'))
              return reply({
                'orderRequestContractVersion': 1,
                'branch': {'id': 'konni-main'},
                'products': [
                  {'id': 'milk', 'stock': 3}
                ]
              });
            if (r.url.path.endsWith('/bootstrap'))
              return reply({'sessionToken': 'safety-buyer-token'});
            return reply({
              'id': 'KM261207-11',
              'version': 1,
              'branchId': mode == 'wrong-branch' ? 'other' : 'konni-main',
              'statuses': {'order': 'pending'},
              'amounts': {
                'agreed': {'payableVnd': mode == 'invalid-amount' ? -1 : 30000}
              },
              if (mode != 'missing-context')
                'requestContext': {
                  'version': 1,
                  'idempotencyKey': r.headers['idempotency-key'],
                  'branchId': 'konni-main'
                }
            });
          })));
      await shop.initialize();
      await shop.setQuantity('milk', 1);
      await expectLater(
          shop.place({'items': shop.items, 'branchId': 'konni-main'}),
          throwsA(isA<ApiError>()));
      expect(shop.lastOrder, isNull);
      expect(shop.pending, isNotNull);
    });
  }

  testWidgets(
      'Receipt keeps the committed code and cleanup warning at 320px with 200% text',
      (tester) async {
    tester.view.physicalSize = const Size(320, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final shop = Shop(StoreApi(
        base: 'https://safety.invalid',
        storage: FailingDeleteStorage(),
        client: MockClient((r) async {
          if (r.url.path.endsWith('/catalog'))
            return reply({
              'branch': {'id': 'konni-main'},
              'products': [
                {'id': 'milk', 'stock': 3}
              ]
            });
          if (r.url.path.endsWith('/bootstrap'))
            return reply({'sessionToken': 'safety-buyer-token'});
          return reply({
            'id': 'KM261207-12',
            'statuses': {'order': 'pending'},
            'amounts': {
              'agreed': {'payableVnd': 30000}
            }
          });
        })));
    await shop.initialize();
    await shop.setQuantity('milk', 1);
    final order = await shop.place({'items': shop.items});
    final capture = GlobalKey();
    await tester.pumpWidget(MaterialApp(
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: child!),
        home: RepaintBoundary(
            key: capture, child: OrderReceiptPage(shop: shop, order: order))));
    await tester.pumpAndSettle();
    expect(find.text('Đơn đã được ghi nhận'), findsOneWidget);
    expect(find.text('Gửi lại cùng mã'), findsNothing);
    expect(shop.lastOrder?['id'], 'KM261207-12');
    expect(tester.takeException(), isNull);
    const artifacts = String.fromEnvironment('KONNI_TEST_ARTIFACTS');
    if (artifacts.isNotEmpty) {
      final boundary =
          capture.currentContext!.findRenderObject() as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 1);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        await Directory(artifacts).create(recursive: true);
        await File('$artifacts/receipt-cleanup-320-200.png')
            .writeAsBytes(bytes!.buffer.asUint8List());
        image.dispose();
      });
    }
  });
}
