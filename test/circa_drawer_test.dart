import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:circa_app/screens/common/circa_drawer.dart';
import 'package:circa_app/screens/common/components.dart';
import 'package:circa_app/services/storage_service.dart';
import 'package:circa_app/theme/colors.dart';

void main() {
  late Directory tempDir;
  late StorageService storage;

  setUp(() async {
    tempDir = Directory.systemTemp.createTempSync('circa_drawer_test_');
    Hive.init(tempDir.path);
    storage = StorageService(
      boxSuffix: '_drawer_test_${DateTime.now().microsecondsSinceEpoch}',
    );
    await storage.init();
  });

  tearDown(() async {
    Hive.resetAdapters();
    if (tempDir.existsSync()) {
      try {
        tempDir.deleteSync(recursive: true);
      } catch (_) {}
    }
  });

  testWidgets('CircaDrawer header, alignment, and nav styling match spec',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CircaDrawer(storage: storage, activeRoute: 'Home'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Subtitle removed
    expect(find.text('your cycle, gently followed'), findsNothing);

    // Drawer background is warm cream #F9F7F2
    final drawer = tester.widget<Drawer>(find.byType(Drawer));
    expect(drawer.backgroundColor, const Color(0xFFF9F7F2));

    // Header lockup: CircaLogo at 0 deg in #3B5247 + "circa" in #3B5247
    final logoFinder = find.byType(CircaLogo);
    expect(logoFinder, findsOneWidget);
    final logo = tester.widget<CircaLogo>(logoFinder);
    expect(logo.angle, 0);
    expect(logo.color, CircaColors.brandSage);
    expect(logo.size, 20);

    final circaText = tester.widget<Text>(find.text('circa'));
    expect(circaText.style?.color, CircaColors.brandSage);

    // Header C mark left edge aligns with all 5 navigation icon left edges (32px)
    final logoLeft = tester.getTopLeft(logoFinder).dx;
    expect(logoLeft, 32.0);

    const labels = [
      'Home',
      'Track',
      'Charts',
      'Medications & appointments',
      'Settings',
    ];
    for (final label in labels) {
      expect(find.text(label), findsOneWidget);
    }

    // Check every row has >= 48px height and single-line text
    for (final label in labels) {
      final textWidget = tester.widget<Text>(find.text(label));
      expect(textWidget.maxLines, 1);

      final inkWell = find.ancestor(
        of: find.text(label),
        matching: find.byType(InkWell),
      );
      expect(tester.getSize(inkWell).height, greaterThanOrEqualTo(48.0));

      final rowFinder = find.ancestor(
        of: find.text(label),
        matching: find.byType(Row),
      );
      final iconFinder = find.descendant(
        of: rowFinder,
        matching: find.byType(CustomPaint),
      );
      expect(tester.getTopLeft(iconFinder.first).dx, logoLeft);
    }

    // Active item styling (#E6ECE9 fill and #3B5247 text)
    final homeMaterial = tester.widget<Material>(
      find.ancestor(
        of: find.text('Home'),
        matching: find.byType(Material),
      ).first,
    );
    expect(homeMaterial.color, const Color(0xFFE6ECE9));
    final homeText = tester.widget<Text>(find.text('Home'));
    expect(homeText.style?.color, CircaColors.brandSage);
    expect(homeText.style?.fontWeight, FontWeight.w500);

    // Inactive item styling (#2C2C2A text)
    final chartsText = tester.widget<Text>(find.text('Charts'));
    expect(chartsText.style?.color, const Color(0xFF2C2C2A));
  });
}
