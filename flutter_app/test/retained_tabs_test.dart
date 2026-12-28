// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:konni_mart/retained_tabs.dart';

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
