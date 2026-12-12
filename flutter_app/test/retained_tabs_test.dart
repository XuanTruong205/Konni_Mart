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
