import 'package:flutter/services.dart';
import 'package:clavis/widgets/storage_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:clavis/l10n/app_localizations.dart';
import 'package:clavis/main.dart';
import 'package:clavis/models/ssh_key.dart';
import 'package:clavis/models/ssh_tunnel.dart';
import 'package:clavis/services/auth_service.dart';
import 'package:clavis/services/storage_service.dart';
import 'package:clavis/services/update_service.dart';
import 'package:clavis/services/vault_service.dart';
import 'package:clavis/theme/clavis_theme.dart';
import 'package:clavis/widgets/lock_screen.dart';
import 'package:clavis/widgets/onboarding/onboarding_container.dart';

class _LocaleTestWrapper extends StatefulWidget {
  final Widget Function(BuildContext context, String currentLocale, ValueChanged<String> onLocaleChanged) builder;
  final String initialLocale;

  const _LocaleTestWrapper({
    required this.initialLocale,
    required this.builder,
  });

  @override
  State<_LocaleTestWrapper> createState() => _LocaleTestWrapperState();
}

class _LocaleTestWrapperState extends State<_LocaleTestWrapper> {
  late String _currentLocale;

  @override
  void initState() {
    super.initState();
    _currentLocale = widget.initialLocale;
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      locale: Locale(_currentLocale),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: widget.builder(
        context,
        _currentLocale,
        (newLang) => setState(() => _currentLocale = newLang),
      ),
    );
  }
}

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    VaultService.useDirectKdfInTests = true;
    VaultService.setActiveDek(VaultService.generateRandomBytes(32));
  });

  tearDown(() {
    VaultService.useDirectKdfInTests = false;
    VaultService.lock();
  });

  testWidgets('Clavis app onboarding launch smoke test', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(const ClavisApp());
    await tester.pumpAndSettle();

    // Initially with no profile, onboarding Step 1 is rendered
    expect(find.text('Русский'), findsOneWidget);
    expect(find.text('English'), findsOneWidget);
    expect(find.byType(ClavisPrimaryButton), findsOneWidget);
  });

  testWidgets('Onboarding Step 1 language selection & step navigation', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(
      _LocaleTestWrapper(
        initialLocale: 'ru',
        builder: (context, currentLocale, onLocaleChanged) {
          return OnboardingContainer(
            initialLocale: currentLocale,
            onLocaleChanged: onLocaleChanged,
            onComplete: (bool openAddHost) {},
          );
        },
      ),
    );
    await tester.pumpAndSettle();

    // Verify Step 1 is visible in Russian
    expect(find.text('Выберите язык / Choose language'), findsOneWidget);
    expect(find.text('Продолжить'), findsOneWidget);

    // Switch to English
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();

    // Verify UI dynamically updated to English
    expect(find.text('Continue'), findsOneWidget);

    // Tap Continue
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    // Now on Step 2 (English)
    expect(find.text('Create master password'), findsOneWidget);
    expect(find.text('No password'), findsOneWidget);
  });

  testWidgets('Onboarding Step 2 password validation and without password flow', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    bool completed = false;

    await tester.pumpWidget(
      _LocaleTestWrapper(
        initialLocale: 'ru',
        builder: (context, currentLocale, onLocaleChanged) {
          return OnboardingContainer(
            initialLocale: currentLocale,
            onLocaleChanged: onLocaleChanged,
            onComplete: (bool openAddHost) {
              completed = true;
            },
          );
        },
      ),
    );
    await tester.pumpAndSettle();

    // Navigate to Step 2
    await tester.tap(find.text('Продолжить'));
    await tester.pumpAndSettle();

    // Tap "Без пароля"
    await tester.tap(find.text('Без пароля'));
    await tester.pumpAndSettle();

    // Warning dialog should appear
    expect(find.text('Продолжить без пароля?'), findsOneWidget);

    // Cancel warning
    await tester.tap(find.text('Отмена'));
    await tester.pumpAndSettle();
    expect(find.text('Продолжить без пароля?'), findsNothing);

    // Open warning dialog again and proceed
    await tester.tap(find.text('Без пароля'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Всё равно продолжить'));
    await tester.pumpAndSettle();

    // Now on Step 3 (Done)
    expect(find.text('Всё готово'), findsOneWidget);
    expect(find.text('Добавить первый сервер'), findsOneWidget);
    expect(find.text('Пропустить'), findsOneWidget);

    // Tap Skip
    await tester.tap(find.text('Пропустить'));
    await tester.pumpAndSettle();
    expect(completed, isTrue);
  });

  testWidgets('LockScreen unlocks with correct password and rejects wrong password', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    // Set a known master password in AuthServiceImpl
    await AuthServiceImpl.instance.createProfile(
      mode: ProfileMode.withPassword,
      password: 'Secret123!',
    );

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
        home: LockScreen(
          onUnlocked: () => unlocked = true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Введите мастер-пароль'), findsOneWidget);

    // Try wrong password
    await tester.enterText(find.byType(TextField), 'WrongPass');
    await tester.tap(find.text('Разблокировать'));
    for (int step = 0; step < 20; step++) {
      await tester.pump(const Duration(milliseconds: 100));
      if (find.text('Неверный пароль').evaluate().isNotEmpty) break;
    }

    expect(unlocked, isFalse);
    expect(find.text('Неверный пароль'), findsOneWidget);

    // Try correct password
    await tester.enterText(find.byType(TextField), 'Secret123!');
    await tester.tap(find.text('Разблокировать'));
    for (int step = 0; step < 50; step++) {
      await tester.pump(const Duration(milliseconds: 100));
      if (unlocked) break;
    }

    expect(unlocked, isTrue);
    await tester.pumpWidget(const SizedBox());
  });


  for (final language in ['ru', 'en']) {
    testWidgets('Compact desktop navigation and settings in $language', (tester) async {
      tester.view.physicalSize = const Size(960, 560);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const channel = MethodChannel('window_manager');
      final messenger = tester.binding.defaultBinaryMessenger;
      final windowCalls = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        windowCalls.add(call.method);
        return false;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      await tester.pumpWidget(_LocaleTestWrapper(
        initialLocale: language,
        builder: (_, _, onLocaleChanged) => MainLayoutScreen(onLocaleChanged: onLocaleChanged),
      ));
      await tester.pump();
      final loc = AppLocalizations.of(tester.element(find.byType(MainLayoutScreen)))!;
      for (final (label, action) in [
        (loc.windowBtnMinimize, 'minimize'),
        (loc.windowBtnMaximize, 'maximize'),
        (loc.windowBtnClose, 'close'),
      ]) {
        final button = find.byTooltip(label);
        expect(tester.getSize(button), const Size(40, 34));
        await tester.tap(button);
        await tester.pump();
        expect(windowCalls, contains(action));
      }

      Future<void> tap(String label) async {
        await tester.tap(find.text(label).first);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
      }

      await tap(loc.navStorage);
      final storage = tester.state<StorageViewState>(find.byType(StorageView));
      expect(storage.openHost('missing'), isFalse);
      expect(find.text(loc.storageNoHostsTitle), findsOneWidget);
      await tap(loc.navSettings);
      expect(find.text(loc.settingLanguageTitle), findsOneWidget);
      await tap(loc.sectionTerminal);
      expect(find.text(loc.settingCursorTitle), findsOneWidget);
      await tap(loc.settingsSecurityTitle);
      expect(find.text(loc.settingsMasterPassword), findsOneWidget);

      tester.view.physicalSize = const Size(1280, 780);
      await tester.pump();
      expect(find.text(loc.settingsMasterPassword), findsOneWidget);
      await tap(loc.sectionAbout);
      expect(find.text(loc.aboutTagline), findsOneWidget);
      final updates = UpdateService().availableUpdateNotifier;
      updates.value = UpdateInfo(
        version: '2.0.0',
        downloadUrl: 'https://updates.example.test/installer.exe',
        changelog: '',
        isForceUpdate: false,
        releaseDate: DateTime(2026),
      );
      await tester.pump();
      expect(find.text('Доступно обновление v2.0.0'), findsOneWidget);
      updates.value = null;
      await tester.pump();
      await tap(loc.sectionAppearance);
      expect(find.text(loc.settingLanguageTitle), findsOneWidget);
      await tap(loc.navTunnels);
      expect(find.text(loc.tunnelsBtnNew), findsOneWidget);
      await tap(loc.navStorage);
      expect(tester.state<StorageViewState>(find.byType(StorageView)), same(storage));
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('Clavis main layout navigation smoke test', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          brightness: Brightness.dark,
          scaffoldBackgroundColor: ClavisTheme.bg,
        ),
        home: const MainLayoutScreen(),
      ),
    );
    await tester.pump();

    // Verify primary navigation items
    expect(find.text('Серверы'), findsWidgets);
    expect(find.text('Туннели'), findsWidgets);
    expect(find.text('Ключи'), findsWidgets);
    expect(find.text('Хранилище'), findsWidgets);

    // Unmount widget to dispose listeners
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Locking without password detects no password and shows prompt', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    // Profile in noPassword mode
    await AuthServiceImpl.instance.createProfile(mode: ProfileMode.noPassword);

    // Verify unlock returns false for arbitrary string
    final randomUnlock = await AuthServiceImpl.instance.unlock('any_random_string');
    expect(randomUnlock, isFalse);

    bool lockedCalled = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          brightness: Brightness.dark,
          scaffoldBackgroundColor: ClavisTheme.bg,
        ),
        home: MainLayoutScreen(
          onLock: () => lockedCalled = true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Click lock button
    await tester.tap(find.byIcon(Icons.lock_open_outlined));
    await tester.pumpAndSettle();

    // Should detect that no master password is set and open prompt
    expect(find.text('Мастер-пароль не установлен'), findsOneWidget);
    expect(lockedCalled, isFalse);

    // Dismiss dialog
    await tester.tap(find.text('Отмена'));
    await tester.pumpAndSettle();

    // Unmount widget to dispose listeners
    await tester.pumpWidget(const SizedBox());
  });

  test('StorageService reactive notifiers update counts in real time', () async {
    final initialKeysCount = StorageService.keysCountNotifier.value;
    final initialTunnelsCount = StorageService.tunnelsCountNotifier.value;

    final dummyKey = SshKey(
      id: 'test_key_reactive',
      name: 'Test Reactive Key',
      type: 'ed25519',
      publicKey: 'ssh-ed25519 test',
      privateKey: 'dummy_private',
    );

    await StorageService.addKey(dummyKey);
    expect(StorageService.keysCountNotifier.value, initialKeysCount + 1);

    await StorageService.deleteKey('test_key_reactive');
    expect(StorageService.keysCountNotifier.value, initialKeysCount);

    final dummyTunnel = SshTunnel(
      id: 'test_tunnel_reactive',
      name: 'Test Reactive Tunnel',
      hostId: 'h1',
      localPort: 9999,
      remoteHost: '127.0.0.1',
      remotePort: 80,
    );

    await StorageService.addTunnel(dummyTunnel);
    expect(StorageService.tunnelsCountNotifier.value, initialTunnelsCount + 1);

    await StorageService.deleteTunnel('test_tunnel_reactive');
    expect(StorageService.tunnelsCountNotifier.value, initialTunnelsCount);
  });
}
