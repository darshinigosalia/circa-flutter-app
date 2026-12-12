import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:circa_app/models/cycle_type.dart';
import 'package:circa_app/models/user_profile.dart';
import 'package:circa_app/screens/settings/settings_screen.dart';
import 'package:circa_app/services/storage_service.dart';

void main() {
  late Directory tempDir;
  late StorageService storage;

  setUp(() async {
    tempDir = Directory.systemTemp.createTempSync('circa_settings_test_');
    Hive.init(tempDir.path);
    storage = StorageService(boxSuffix: '_settings_test_${DateTime.now().microsecondsSinceEpoch}');
    await storage.init();
    await storage.saveProfile(
      UserProfile(
        cycleType: CycleType.periods,
        lastPeriod: DateTime(2026, 8, 1),
        showFertility: true,
      ),
    );
  });

  tearDown(() async {
    Hive.resetAdapters();
    if (tempDir.existsSync()) {
      try {
        tempDir.deleteSync(recursive: true);
      } catch (_) {}
    }
  });

  testWidgets('SettingsScreen renders the 5 sections and their items', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: SettingsScreen(storage: storage),
    ));
    await tester.pumpAndSettle();

    // 1. REMINDERS
    expect(find.text('REMINDERS'), findsOneWidget);
    expect(find.text('Next period'), findsOneWidget);
    expect(find.text('Fertile window'), findsOneWidget);
    expect(find.text('Medications'), findsOneWidget);
    expect(find.text('Appointments'), findsOneWidget);

    // 2. HOME SCREEN
    expect(find.text('HOME SCREEN'), findsOneWidget);
    expect(find.text('Fertile Window'), findsOneWidget);
    expect(find.text('Pregnancy tracking'), findsOneWidget);
    expect(find.text('Peri/Postmenopause'), findsOneWidget);
    expect(find.text('Pause period tracking'), findsOneWidget);

    // 3. PRIVACY AND DISCRETION
    expect(find.text('PRIVACY AND DISCRETION'), findsOneWidget);
    expect(find.text('App lock/Passcode'), findsOneWidget);
    expect(find.text('Stealth Mode'), findsOneWidget);

    // 4. YOUR DATA
    expect(find.text('YOUR DATA'), findsOneWidget);
    expect(find.text('Download all logs'), findsOneWidget);
    expect(find.text('Restore from backup'), findsOneWidget);
    expect(find.text('Delete my data and start fresh'), findsOneWidget);

    // 5. DONATE
    expect(find.text('Help Circa grow'), findsOneWidget);
    expect(find.text('Donate'), findsOneWidget);

    // Verify section vertical order
    final remindersY = tester.getTopLeft(find.text('REMINDERS')).dy;
    final homeScreenY = tester.getTopLeft(find.text('HOME SCREEN')).dy;
    final privacyY = tester.getTopLeft(find.text('PRIVACY AND DISCRETION')).dy;
    final yourDataY = tester.getTopLeft(find.text('YOUR DATA')).dy;
    final donateY = tester.getTopLeft(find.text('Help Circa grow')).dy;

    expect(remindersY, lessThan(homeScreenY));
    expect(homeScreenY, lessThan(privacyY));
    expect(privacyY, lessThan(yourDataY));
    expect(yourDataY, lessThan(donateY));
  });

  testWidgets('Home Screen toggles persist to StorageService', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: SettingsScreen(storage: storage),
    ));
    await tester.pumpAndSettle();

    Future<void> toggleRow(String label) async {
      final row = find.ancestor(
        of: find.text(label),
        matching: find.byType(Row),
      );
      final sw = find.descendant(of: row.first, matching: find.byType(Switch));
      await tester.ensureVisible(sw);
      await tester.tap(sw);
      await tester.pumpAndSettle();
    }

    await toggleRow('Fertile Window');
    expect(storage.profile?.showFertility, isFalse);
    expect(storage.isFertilityVisible, isFalse);

    await toggleRow('Peri/Postmenopause');
    expect(storage.getSetting('periPostmenopause'), isTrue);

    await toggleRow('Pause period tracking');
    expect(storage.getSetting('pausePeriodTracking'), isTrue);
  });
}
