// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:konni_mart/motion_ui.dart';

void main() {
  testWidgets('DuoPressButton wraps FilledButton and handles tap/disabled',
      (tester) async {
    var tapped = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              DuoPressButton(
                buttonKey: const Key('duo-primary'),
                onPressed: () => tapped++,
                child: const Text('Điểm danh'),
              ),
              const DuoPressButton(
                buttonKey: Key('duo-disabled'),
                onPressed: null,
                child: Text('Đang khóa'),
              ),
            ],
          ),
        ),
      ),
    );

    expect(find.widgetWithText(FilledButton, 'Điểm danh'), findsOneWidget);
    expect(find.byKey(const Key('duo-primary')), findsOneWidget);

    await tester.tap(find.byKey(const Key('duo-primary')));
    await tester.pumpAndSettle();
    expect(tapped, 1);

    await tester.tap(find.byKey(const Key('duo-disabled')));
    await tester.pumpAndSettle();
    expect(tapped, 1);
  });

  testWidgets('DuoConfettiBurst and DuoFloatingReward settle finitely',
      (tester) async {
    var seq = 0;
    late StateSetter setHostState;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (_, setState) {
              setHostState = setState;
              return Stack(
                children: [
                  DuoConfettiBurst(
                    trigger: seq,
                    child: const SizedBox(
                      width: 240,
                      height: 160,
                      child: Center(child: Text('Check-in Card')),
                    ),
                  ),
                  DuoFloatingReward(trigger: seq, label: '+5 điểm'),
                ],
              );
            },
          ),
        ),
      ),
    );

    setHostState(() => seq++);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(find.text('+5 điểm'), findsOneWidget);

    // Must complete finitely without hanging pumpAndSettle.
    await tester.pumpAndSettle();
    expect(find.text('Check-in Card'), findsOneWidget);
  });

  testWidgets('DuoXpProgressBar, DuoHeartPop, DuoBadgeBounce, DuoPriceCounter, DuoFadeSlideIn settle under normal & disableAnimations',
      (tester) async {
    for (final disableAnimations in [false, true]) {
      var fav = false;
      var count = 1;
      var price = '505.000 ₫';
      late StateSetter setHostState;

      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: disableAnimations),
            child: Scaffold(
              body: StatefulBuilder(
                builder: (_, setState) {
                  setHostState = setState;
                  return Column(
                    children: [
                      const DuoFadeSlideIn(
                        offsetY: 8,
                        child: Text('Đã gửi đơn'),
                      ),
                      const DuoXpProgressBar(value: 1.4),
                      DuoHeartPop(
                        isFavorite: fav,
                        onTap: () => setState(() => fav = !fav),
                        tooltip: 'Yêu thích',
                      ),
                      DuoBadgeBounce(
                        count: count,
                        child: Badge(
                          label: Text('$count'),
                          child: const Icon(Icons.shopping_cart_outlined),
                        ),
                      ),
                      DuoPriceCounter(text: price),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.favorite_border_rounded), findsOneWidget);

      await tester.tap(find.byTooltip('Yêu thích'));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.favorite_rounded), findsOneWidget);

      setHostState(() {
        count = 2;
        price = '450.000 ₫';
      });
      await tester.pumpAndSettle();
      expect(find.text('450.000 ₫'), findsOneWidget);
    }
  });

  testWidgets(
      'KonniStaggerIn, KonniSpringTap, KonniAnimatedCheckmark & directional DuoPriceCounter settle cleanly',
      (tester) async {
    for (final disableAnimations in [false, true]) {
      var tapped = 0;
      var amount = 100000;
      late StateSetter setHostState;

      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: disableAnimations),
            child: Scaffold(
              body: StatefulBuilder(
                builder: (_, setState) {
                  setHostState = setState;
                  return Column(
                    children: [
                      const KonniStaggerIn(
                        index: 2,
                        child: Text('Cascade Block'),
                      ),
                      KonniSpringTap(
                        child: FilledButton(
                          onPressed: () => tapped++,
                          child: const Text('Chạm lò xo'),
                        ),
                      ),
                      const KonniAnimatedCheckmark(size: 72),
                      DuoPriceCounter(
                        text: '$amount ₫',
                        numericValue: amount,
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();
      expect(find.text('Cascade Block'), findsOneWidget);
      await tester.tap(find.text('Chạm lò xo'));
      await tester.pumpAndSettle();
      expect(tapped, 1);

      setHostState(() => amount = 200000);
      await tester.pump(const Duration(milliseconds: 80));
      await tester.pumpAndSettle();
      expect(find.text('200000 ₫'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });
}
