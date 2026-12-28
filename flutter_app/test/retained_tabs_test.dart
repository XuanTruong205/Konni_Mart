// ignore_for_file: deprecated_member_use
import 'dart:ui' show SemanticsFlag;
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:konni_mart/api.dart';
import 'package:konni_mart/main.dart';
import 'package:konni_mart/retained_tabs.dart';
import 'package:konni_mart/shop.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('visits mount lazily and preserve state when returning',
      (tester) async {
    final mounts = <int>[0, 0, 0];
    final selected = ValueNotifier<int>(0);
    await tester.pumpWidget(MaterialApp(
        home: ValueListenableBuilder<int>(
      valueListenable: selected,
      builder: (_, index, __) => Scaffold(
          body: RetainedTabView(index: index, children: [
        for (var i = 0; i < 3; i++) _Counter(id: i, mounts: mounts),
      ])),
    )));
    expect(mounts, [1, 0, 0]);
    await tester.tap(find.text('tab0:0'));
    await tester.pump();
    selected.value = 1;
    await tester.pumpAndSettle();
    expect(mounts, [1, 1, 0]);
    selected.value = 0;
    await tester.pumpAndSettle();
    expect(find.text('tab0:1'), findsOneWidget);
    expect(mounts, [1, 1, 0]);
    await tester.pumpWidget(const SizedBox());
    selected.dispose();
  });

  testWidgets(
      'hidden tab does not repeat expensive layout on other tab changes',
      (tester) async {
    final layouts = <int>[0, 0, 0];
    final selected = ValueNotifier<int>(0);
    await tester.pumpWidget(MaterialApp(
        home: ValueListenableBuilder<int>(
      valueListenable: selected,
      builder: (_, index, __) => Scaffold(
          body: RetainedTabView(index: index, children: [
        for (var i = 0; i < 3; i++)
          LayoutBuilder(builder: (_, __) {
            layouts[i]++;
            return Text('page$i');
          }),
      ])),
    )));
    selected.value = 1;
    await tester.pumpAndSettle();
    final hiddenCount = layouts[0];
    for (final tab in [2, 1, 2, 1]) {
      selected.value = tab;
      await tester.pumpAndSettle();
    }
    expect(layouts[0], hiddenCount);
    await tester.pumpWidget(const SizedBox());
    selected.dispose();
  });

  testWidgets('interactive horizontal swipe glides to neighbor tab & pre-mounts lazily',
      (tester) async {
    final visited = <int>{0};
    var current = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (_, setState) => Scaffold(
            body: RetainedTabView(
              index: current,
              onPrepareIndex: (i) => setState(() => visited.add(i)),
              onIndexChanged: (i) => setState(() {
                visited.add(i);
                current = i;
              }),
              children: [
                for (var i = 0; i < 3; i++)
                  visited.contains(i)
                      ? Center(child: Text('swipe-tab-$i'))
                      : const SizedBox.shrink(),
              ],
            ),
          ),
        ),
      ),
    );

    expect(find.text('swipe-tab-0'), findsOneWidget);
    expect(find.text('swipe-tab-1'), findsNothing);

    await tester.fling(find.byType(PageView), const Offset(-320, 0), 1200);
    await tester.pumpAndSettle();

    expect(current, 1);
    expect(find.text('swipe-tab-1'), findsOneWidget);

    await tester.fling(find.byType(PageView), const Offset(320, 0), 1200);
    await tester.pumpAndSettle();

    expect(current, 0);
    expect(find.text('swipe-tab-0'), findsOneWidget);
  });

  testWidgets(
      'horizontal swipe over nested horizontal shelf at scroll boundary still switches tab',
      (tester) async {
    final visited = <int>{0, 1};
    var current = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (_, setState) => Scaffold(
            body: RetainedTabView(
              index: current,
              onPrepareIndex: (i) => setState(() => visited.add(i)),
              onIndexChanged: (i) => setState(() => current = i),
              children: [
                ListView(
                  children: [
                    SizedBox(
                      height: 220,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: const [
                          SizedBox(width: 220, child: Text('inner-shelf')),
                        ],
                      ),
                    ),
                  ],
                ),
                const Center(child: Text('catalog-tab')),
              ],
            ),
          ),
        ),
      ),
    );

    // Drag left across the nested horizontal shelf (which is already at its right edge)
    await tester.drag(find.text('inner-shelf'), const Offset(-180, 0));
    await tester.pumpAndSettle();

    expect(current, 1);
    expect(find.text('catalog-tab'), findsOneWidget);
  });

  testWidgets('pagePosition tracks continuous finger swipe progress in real time',
      (tester) async {
    final progress = ValueNotifier<double>(0);
    var current = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (_, setState) => Scaffold(
            body: RetainedTabView(
              index: current,
              pagePosition: progress,
              onIndexChanged: (i) => setState(() => current = i),
              children: const [
                Center(child: Text('p0')),
                Center(child: Text('p1')),
                Center(child: Text('p2')),
              ],
            ),
          ),
        ),
      ),
    );

    expect(progress.value, 0.0);
    final gesture =
        await tester.startGesture(tester.getCenter(find.byType(PageView)));
    await gesture.moveBy(const Offset(-160, 0));
    await tester.pump();
    expect(progress.value, greaterThan(0.1));
    expect(progress.value, lessThan(0.9));

    await gesture.moveBy(const Offset(-360, 0));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(current, 1);
    expect(progress.value, closeTo(1.0, 0.01));
    progress.dispose();
  });

  testWidgets(
      'bottom tabbar pill supports press-and-drag and long-press-drag scrubbing across tabs',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final shop = Shop(
      StoreApi(
        base: 'https://storefront.example.invalid',
        client: MockClient((_) async => http.Response(
              '{"branch":{"id":"konni-main","acceptingNewOrders":true},"products":[],"categories":[]}',
              200,
              headers: {'content-type': 'application/json; charset=utf-8'},
            )),
      ),
    );

    await tester.pumpWidget(KonniMart(shop: shop));
    await tester.pumpAndSettle();

    final nav0 = find.byKey(const ValueKey('konni-nav-0'));
    final nav4 = find.byKey(const ValueKey('konni-nav-4'));
    final nav1 = find.byKey(const ValueKey('konni-nav-1'));

    expect(
      tester.getSemantics(nav0).getSemanticsData().hasFlag(
            SemanticsFlag.isSelected,
          ),
      isTrue,
    );

    // 1. Immediate horizontal drag right across the tab bar from Trang chủ -> Tài khoản
    final start0 = tester.getCenter(nav0);
    final end4 = tester.getCenter(nav4);
    final drag = await tester.startGesture(start0);
    await tester.pump(const Duration(milliseconds: 16));
    await drag.moveTo(Offset((start0.dx + end4.dx) / 2, start0.dy));
    await tester.pump(const Duration(milliseconds: 32));
    await drag.moveTo(end4);
    await tester.pump(const Duration(milliseconds: 32));
    await drag.up();
    await tester.pumpAndSettle();

    expect(
      tester.getSemantics(nav4).getSemanticsData().hasFlag(
            SemanticsFlag.isSelected,
          ),
      isTrue,
    );

    // 2. Hold (long press > 600ms) then drag left back to Danh mục
    final holdDrag = await tester.startGesture(end4);
    await tester.pump(const Duration(milliseconds: 650));
    final target1 = tester.getCenter(nav1);
    await holdDrag.moveTo(target1);
    await tester.pump(const Duration(milliseconds: 32));
    await holdDrag.up();
    await tester.pumpAndSettle();

    expect(
      tester.getSemantics(nav1).getSemanticsData().hasFlag(
            SemanticsFlag.isSelected,
          ),
      isTrue,
    );

    // 3. Drag all the way onto the trailing Cart circle (tab 2) and back
    final nav2 = find.byKey(const ValueKey('konni-nav-2'));
    final cartCenter = tester.getCenter(nav2);
    final cartDrag = await tester.startGesture(target1);
    await tester.pump(const Duration(milliseconds: 16));
    await cartDrag.moveTo(cartCenter);
    await tester.pump(const Duration(milliseconds: 32));
    await cartDrag.up();
    await tester.pumpAndSettle();

    expect(find.text('Giỏ hàng đang trống.'), findsOneWidget);

    // 4. First select Trang chủ (tab 0), then grab near the LEFT edge of the active
    // Trang chủ pill and drag +56px right (~80% of slot width) -> relative grab-offset
    // must advance the pill past the midpoint and switch to Danh mục (tab 1)
    await tester.tap(nav0);
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(nav0).getSemanticsData().hasFlag(
            SemanticsFlag.isSelected,
          ),
      isTrue,
    );

    final nav0Rect = tester.getRect(nav0);
    final leftEdgeGrab = Offset(nav0Rect.left + 8, nav0Rect.center.dy);
    final edgeDrag = await tester.startGesture(leftEdgeGrab);
    await tester.pump(const Duration(milliseconds: 180));
    await edgeDrag.moveBy(const Offset(56, 0));
    await tester.pump(const Duration(milliseconds: 32));
    await edgeDrag.up();
    await tester.pumpAndSettle();

    expect(
      tester.getSemantics(nav1).getSemanticsData().hasFlag(
            SemanticsFlag.isSelected,
          ),
      isTrue,
    );

    // 5. Short boundary drag (17px < 18px kTouchSlop) across the Trang chủ -> Danh mục
    // divider after returning to Trang chủ must still scrub into Danh mục
    await tester.tap(nav0);
    await tester.pumpAndSettle();
    final rightEdgeOfNav0 = Offset(nav0Rect.right - 6, nav0Rect.center.dy);
    final shortBoundaryDrag = await tester.startGesture(rightEdgeOfNav0);
    await tester.pump(const Duration(milliseconds: 160));
    await shortBoundaryDrag.moveBy(const Offset(17, 0));
    await tester.pump(const Duration(milliseconds: 32));
    await shortBoundaryDrag.up();
    await tester.pumpAndSettle();

    expect(
      tester.getSemantics(nav1).getSemanticsData().hasFlag(
            SemanticsFlag.isSelected,
          ),
      isTrue,
    );

    // 6. Hold-and-drag with vertical thumb wobble (>18px dy before horizontal sweep)
    // must NOT cancel scrubbing or leak to underlying vertical scrollables
    final wobbleDrag = await tester.startGesture(tester.getCenter(nav1));
    await tester.pump(const Duration(milliseconds: 120));
    await wobbleDrag.moveBy(const Offset(4, -22));
    await tester.pump(const Duration(milliseconds: 32));
    await wobbleDrag.moveTo(Offset(end4.dx, end4.dy - 20));
    await tester.pump(const Duration(milliseconds: 32));
    await wobbleDrag.up();
    await tester.pumpAndSettle();

    expect(
      tester.getSemantics(nav4).getSemanticsData().hasFlag(
            SemanticsFlag.isSelected,
          ),
      isTrue,
    );
  });
}

class _Counter extends StatefulWidget {
  const _Counter({required this.id, required this.mounts});
  final int id;
  final List<int> mounts;
  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  int count = 0;
  @override
  void initState() {
    super.initState();
    widget.mounts[widget.id]++;
  }

  @override
  Widget build(BuildContext context) => Center(
      child: TextButton(
          onPressed: () => setState(() => count++),
          child: Text('tab${widget.id}:$count')));
}
