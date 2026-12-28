// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:konni_mart/konni_icons.dart';

void main() {
  testWidgets('All KonniIconKind PNG assets load and Konni3dBadge renders cleanly at 100% and 200%',
      (tester) async {
    const assetPaths = [
      'assets/icons/loyalty_medal.png',
      'assets/icons/coin.png',
      'assets/icons/gift.png',
      'assets/icons/ticket.png',
      'assets/icons/megaphone.png',
      'assets/icons/package_box.png',
      'assets/icons/truck.png',
      'assets/icons/shopping_bags.png',
      'assets/icons/receipt.png',
      'assets/icons/check_badge.png',
      'assets/icons/support_headset.png',
      'assets/icons/location_pin.png',
      'assets/icons/heart_red.png',
      'assets/icons/warning_alert.png',
    ];

    for (final path in assetPaths) {
      final data = await rootBundle.load(path);
      expect(data.lengthInBytes, greaterThan(1024), reason: 'Missing or tiny asset: $path');
    }

    for (final scale in [1.0, 2.0]) {
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(scale)),
            child: Scaffold(
              body: SingleChildScrollView(
                child: Column(
                  children: [
                    for (final kind in KonniIconKind.values)
                      Padding(
                        padding: const EdgeInsets.all(6),
                        child: Row(
                          children: [
                            Konni3dBadge(kind: kind, size: 44),
                            const SizedBox(width: 10),
                            Konni3dGlyph(kind: kind, size: 18),
                            const SizedBox(width: 10),
                            Expanded(child: Text(kind.name)),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(Konni3dBadge), findsNWidgets(KonniIconKind.values.length));
      expect(find.byType(Konni3dGlyph), findsNWidgets(KonniIconKind.values.length));
    }
  });
}
