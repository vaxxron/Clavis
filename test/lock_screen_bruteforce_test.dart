import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:clavis/l10n/app_localizations.dart';
import 'package:clavis/services/auth_service.dart';
import 'package:clavis/services/storage_service.dart';
import 'package:clavis/services/vault_service.dart';
import 'package:clavis/widgets/lock_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    VaultService.useDirectKdfInTests = true;
    await StorageService.clearAll();
    await AuthServiceImpl.instance.createProfile(
      mode: ProfileMode.withPassword,
      password: 'CorrectPassword123!',
    );
  });

  tearDown(() async {
    VaultService.useDirectKdfInTests = false;
    await StorageService.clearAll();
  });

  testWidgets('LockScreen persists failed attempts count and cooldown across sessions', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    bool unlocked = false;

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ru'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: LockScreen(onUnlocked: () => unlocked = true),
      ),
    );
    await tester.pumpAndSettle();

    // 4 failed attempts: no cooldown
    for (int i = 1; i <= 4; i++) {
      await tester.enterText(find.byType(TextField), 'wrong_$i');
      await tester.tap(find.text('Разблокировать'));
      await tester.pump();
      await tester.pumpAndSettle();

      expect(await StorageService.loadLockFailedAttempts(), equals(i));
      expect(await StorageService.loadLockCooldownUntil(), isNull);
    }

    // 5th failed attempt: cooldown 2s
    await tester.enterText(find.byType(TextField), 'wrong_5');
    await tester.tap(find.text('Разблокировать'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(await StorageService.loadLockFailedAttempts(), equals(5));
    final cooldown5 = await StorageService.loadLockCooldownUntil();
    expect(cooldown5, isNotNull);
    expect(cooldown5!.isAfter(DateTime.now()), isTrue);

    // Verify text field is disabled during cooldown
    final textField = tester.widget<TextField>(find.byType(TextField));
    expect(textField.enabled, isFalse);

    // Now simulate app restart: rebuild LockScreen with existing storage state
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ru'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: LockScreen(onUnlocked: () => unlocked = true),
      ),
    );
    await tester.pumpAndSettle();

    // Still disabled due to persisted cooldown
    final reloadedTextField = tester.widget<TextField>(find.byType(TextField));
    expect(reloadedTextField.enabled, isFalse);

    // Advance time past cooldown
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();

    // Now field is enabled again
    final enabledTextField = tester.widget<TextField>(find.byType(TextField));
    expect(enabledTextField.enabled, isTrue);

    // Successful unlock clears failed attempts and cooldown
    await tester.enterText(find.byType(TextField), 'CorrectPassword123!');
    await tester.tap(find.text('Разблокировать'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(unlocked, isTrue);
    expect(await StorageService.loadLockFailedAttempts(), equals(0));
    expect(await StorageService.loadLockCooldownUntil(), isNull);

    expect(unlocked, isTrue);
    expect(await StorageService.loadLockFailedAttempts(), equals(0));
    expect(await StorageService.loadLockCooldownUntil(), isNull);
  });
}
