// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:konni_mart/home_sections.dart';

void main() {
  testWidgets(
      'carousel pauses when hidden or backgrounded and resumes without jumping',
      (tester) async {
    final active = ValueNotifier<bool>(true);
    await tester.pumpWidget(MaterialApp(
        home: ValueListenableBuilder<bool>(
      valueListenable: active,
      builder: (_, enabled, __) => Scaffold(
          body: TickerMode(
        enabled: enabled,
        child: HomeBannerCarousel(banners: const [
          {'title': 'Mẹ và bé'},
          {'title': 'Hàng Nhật'},
        ], onOpenBanner: (_) {}),
      )),
    )));
    double page() =>
        tester.widget<PageView>(find.byType(PageView)).controller!.page!;
    await tester.pump(const Duration(milliseconds: 4500));
    await tester.pump(const Duration(milliseconds: 400));
    expect(page(), closeTo(1, .01));
    active.value = false;
    await tester.pump();
    await tester.pump(const Duration(seconds: 12));
    expect(page(), closeTo(1, .01));
    active.value = true;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 4500));
    await tester.pump(const Duration(milliseconds: 400));
    expect(page(), closeTo(0, .01));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump(const Duration(seconds: 12));
    expect(page(), closeTo(0, .01));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 4500));
    await tester.pump(const Duration(milliseconds: 400));
    expect(page(), closeTo(1, .01));
    await tester.pumpWidget(const SizedBox());
    active.dispose();
  });
}
