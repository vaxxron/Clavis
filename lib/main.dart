import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:uuid/uuid.dart';
import 'package:window_manager/window_manager.dart';
import 'l10n/app_localizations.dart';
import 'models/ssh_host.dart';
import 'services/auth_service.dart';
import 'services/credential_clipboard.dart';
import 'services/known_hosts_service.dart';
import 'services/ssh_config_service.dart';
import 'services/ssh_service.dart';
import 'services/storage_service.dart';
import 'services/tunnel_service.dart';
import 'services/vault_service.dart';
import 'widgets/add_host_dialog.dart';
import 'widgets/host_key_dialog.dart';
import 'widgets/keys_view.dart';
import 'widgets/legacy_migration_screen.dart';
import 'widgets/lock_screen.dart';
import 'widgets/onboarding/onboarding_container.dart';
import 'widgets/panel_view.dart';
import 'widgets/quick_connect_dialog.dart';
import 'widgets/settings_dialog.dart';
import 'widgets/storage_view.dart';
import 'widgets/terminal_session_view.dart';
import 'widgets/tunnels_view.dart';
import 'widgets/vault_corrupted_dialog.dart';
import 'services/update_service.dart';
import 'theme/clavis_theme.dart';
import 'resources/clavis_vectors.dart';

void main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  await windowManager.ensureInitialized();

  final windowOptions = WindowOptions(
    size: const Size(1280, 780),
    minimumSize: const Size(960, 560),
    center: true,
    backgroundColor: ClavisTheme.bg,
    skipTaskbar: false,
    titleBarStyle: TitleBarStyle.hidden,
    title: 'Clavis',
  );

  windowManager.waitUntilReadyToShow(windowOptions, () async {
    await windowManager.show();
    await windowManager.focus();
  });

  final savedLang = await StorageService.loadLanguage();
  final isRu = Platform.localeName.toLowerCase().startsWith('ru');
  final initialLang = savedLang ?? (isRu ? 'ru' : 'en');
  StorageService.currentLanguage = initialLang;

  final autoCheckUpdates = await StorageService.loadAutoCheckUpdates();
  final updateServerUrl = await StorageService.loadUpdateServerUrl();
  UpdateService().initialize(
    serverUrl: updateServerUrl,
    checkOnStartup: autoCheckUpdates,
  );
  if (autoCheckUpdates) {
    UpdateService().checkForUpdate();
  }

  runApp(ClavisApp(initialArgs: args, initialLocale: Locale(initialLang)));
}

class ClavisApp extends StatefulWidget {
  static final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
  final List<String> initialArgs;
  final Locale? initialLocale;

  const ClavisApp({super.key, this.initialArgs = const [], this.initialLocale});

  @override
  State<ClavisApp> createState() => _ClavisAppState();
}

class _ClavisAppState extends State<ClavisApp> {
  Locale? _currentLocale;

  @override
  void initState() {
    super.initState();
    StorageService.initializeVaultHooks();
    _currentLocale = widget.initialLocale ?? Locale(StorageService.currentLanguage);
    _loadLocale();
    KnownHostsService.promptHandler = (data) async {
      if (!VaultService.isUnlocked) return false;
      final target = ClavisApp.navigatorKey.currentContext;
      if (target == null) return false;
      return await HostKeyDialog.show(target, data);
    };
  }

  Future<void> _loadLocale() async {
    final savedLang = await StorageService.loadLanguage();
    if (!mounted) return;
    if (savedLang != null) {
      StorageService.currentLanguage = savedLang;
      setState(() => _currentLocale = Locale(savedLang));
    } else {
      final isRu = Platform.localeName.toLowerCase().startsWith('ru');
      final lang = isRu ? 'ru' : 'en';
      StorageService.currentLanguage = lang;
      setState(() => _currentLocale = Locale(lang));
    }
  }

  void _setLocale(String langCode) {
    StorageService.currentLanguage = langCode;
    setState(() => _currentLocale = Locale(langCode));
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: ClavisApp.navigatorKey,
      title: 'Clavis',
      debugShowCheckedModeBanner: false,
      locale: _currentLocale,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: ClavisTheme.bg,
        canvasColor: ClavisTheme.bg,
        cardColor: ClavisTheme.surface1,
        dividerColor: ClavisTheme.border,
        fontFamily: ClavisTheme.fontFamily,
        colorScheme: const ColorScheme.dark(
          primary: ClavisTheme.fg, onPrimary: ClavisTheme.bg,
          secondary: ClavisTheme.text2, onSecondary: ClavisTheme.sidebar,
          surface: ClavisTheme.bg, onSurface: ClavisTheme.fg,
          surfaceContainer: ClavisTheme.surface1,
          outline: ClavisTheme.border, outlineVariant: ClavisTheme.border,
          surfaceTint: Colors.transparent,
        ),
        dialogTheme: const DialogThemeData(
          backgroundColor: ClavisTheme.surface1,
          shape: RoundedRectangleBorder(borderRadius: ClavisTheme.radiusLg),
          titleTextStyle: TextStyle(fontSize: 16, fontWeight: FontWeight.w600,
            fontFamily: ClavisTheme.fontFamily, color: ClavisTheme.text1),
        ),
        popupMenuTheme: const PopupMenuThemeData(
          color: ClavisTheme.surface2,
          shape: RoundedRectangleBorder(borderRadius: ClavisTheme.radiusLg),
          textStyle: ClavisTheme.body,
        ),
        snackBarTheme: const SnackBarThemeData(
          behavior: SnackBarBehavior.floating,
          backgroundColor: ClavisTheme.surface3,
          contentTextStyle: ClavisTheme.body,
          actionTextColor: ClavisTheme.text1,
          shape: RoundedRectangleBorder(borderRadius: ClavisTheme.radiusSm),
        ),
        tooltipTheme: const TooltipThemeData(
          waitDuration: Duration(milliseconds: 450),
          decoration: BoxDecoration(color: ClavisTheme.surface3, borderRadius: ClavisTheme.radiusSm),
          textStyle: ClavisTheme.body,
        ),
        textSelectionTheme: TextSelectionThemeData(
          cursorColor: ClavisTheme.text1,
          selectionColor: ClavisTheme.mix(25),
          selectionHandleColor: ClavisTheme.text1,
        ),
        textTheme: TextTheme(
          bodyLarge: const TextStyle(color: ClavisTheme.text1),
          bodyMedium: const TextStyle(color: ClavisTheme.text1),
          bodySmall: TextStyle(color: ClavisTheme.text2),
        ),
      ),
      home: RootAuthGate(
        onLocaleChanged: _setLocale,
        initialArgs: widget.initialArgs,
      ),
    );
  }
}

enum AppAuthState { loading, unavailable, onboarding, locked, unlocked, migration }

class RootAuthGate extends StatefulWidget {
  final ValueChanged<String> onLocaleChanged;
  final List<String> initialArgs;

  const RootAuthGate({
    super.key,
    required this.onLocaleChanged,
    this.initialArgs = const [],
  });

  @override
  State<RootAuthGate> createState() => _RootAuthGateState();
}

class _RootAuthGateState extends State<RootAuthGate> {
  AppAuthState _state = AppAuthState.loading;
  bool _openAddHostOnUnlock = false;
  bool _isCorruptedDialogOpen = false;

  @override
  void initState() {
    super.initState();
    StorageService.onVaultCorrupted = _showVaultCorruptedDialog;
    _checkAuthState();
  }

  void _showVaultCorruptedDialog() {
    final ctx = ClavisApp.navigatorKey.currentContext;
    if (ctx == null || !mounted || _isCorruptedDialogOpen) return;
    _isCorruptedDialogOpen = true;
    VaultCorruptedDialog.show(
      ctx,
      onResetConfirmed: () async {
        try {
          await StorageService.clearAll();
          if (mounted) setState(() => _state = AppAuthState.onboarding);
        } catch (e) {
          debugPrint('[RootAuthGate] Vault reset failed: ${e.runtimeType}');
        }
      },
    ).whenComplete(() {
      _isCorruptedDialogOpen = false;
    });
  }

  @override
  void dispose() {
    StorageService.onVaultCorrupted = null;
    super.dispose();
  }

  Future<void> _checkAuthState() async {
    try {
      await _loadAuthState();
    } catch (_) {
      VaultService.lock();
      if (mounted) setState(() => _state = AppAuthState.unavailable);
    }
  }

  Future<void> _loadAuthState() async {
    final sw = Stopwatch()..start();
    AppAuthState targetState = AppAuthState.loading;

    if (kDebugMode) {
      if (widget.initialArgs.contains('--reset-auth')) {
        await StorageService.resetAuth();
        targetState = AppAuthState.onboarding;
      } else if (widget.initialArgs.contains('--onboarding')) {
        targetState = AppAuthState.onboarding;
      } else if (widget.initialArgs.contains('--lock')) {
        final hasPass = await AuthServiceImpl.instance.hasMasterPassword();
        if (hasPass) {
          VaultService.lock();
          targetState = AppAuthState.locked;
        }
      }
    }

    if (targetState == AppAuthState.loading) {
      final hasProfile = await AuthServiceImpl.instance.hasProfile();
      if (!hasProfile) {
        targetState = AppAuthState.onboarding;
      } else {
        final mode = await AuthServiceImpl.instance.getProfileMode();
        if (mode == ProfileMode.noPassword) {
          final initialized = await AuthServiceImpl.instance.initNoPassword();
          targetState = initialized ? AppAuthState.unlocked : AppAuthState.unavailable;
        } else {
          final isLegacy = await AuthServiceImpl.instance.hasLegacyPasswordHash();
          targetState = isLegacy ? AppAuthState.migration : AppAuthState.locked;
        }
      }
    }

    final elapsed = sw.elapsedMilliseconds;
    if (elapsed < 650) {
      await Future.delayed(Duration(milliseconds: 650 - elapsed));
    }

    if (mounted) {
      setState(() => _state = targetState);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 250),
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeIn,
      child: _buildStateWidget(),
    );
  }

  Widget _buildStateWidget() {
    switch (_state) {
      case AppAuthState.unavailable:
        final ru = Localizations.localeOf(context).languageCode == 'ru';
        return Scaffold(
          body: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(ru ? 'Хранилище недоступно' : 'Vault unavailable'),
                TextButton(
                  onPressed: () {
                    if (_state != AppAuthState.unavailable) return;
                    setState(() => _state = AppAuthState.loading);
                    _checkAuthState();
                  },
                  child: Text(ru ? 'Повторить' : 'Retry'),
                ),
              ],
            ),
          ),
        );
      case AppAuthState.loading:
        return const _ClavisAppSplash(key: ValueKey('splash'));
      case AppAuthState.onboarding:
        final currentLang = Localizations.localeOf(context).languageCode;
        return OnboardingContainer(
          key: const ValueKey('onboarding'),
          initialLocale: currentLang,
          onLocaleChanged: widget.onLocaleChanged,
          onComplete: (openAddHost) {
            setState(() {
              _openAddHostOnUnlock = openAddHost;
              _state = AppAuthState.unlocked;
            });
          },
        );
      case AppAuthState.migration:
        return LegacyMigrationScreen(
          key: const ValueKey('migration'),
          onMigrated: () {
            setState(() => _state = AppAuthState.unlocked);
          },
        );
      case AppAuthState.locked:
        return LockScreen(
          key: const ValueKey('locked'),
          onUnlocked: () {
            setState(() => _state = AppAuthState.unlocked);
          },
        );
      case AppAuthState.unlocked:
        return MainLayoutScreen(
          key: const ValueKey('unlocked'),
          autoOpenAddHost: _openAddHostOnUnlock,
          onLock: () {
            ClavisApp.navigatorKey.currentState?.popUntil((route) => route.isFirst);
            VaultService.lock();
            TunnelManager.instance.stopAll();
            setState(() => _state = AppAuthState.locked);
          },
          onLocaleChanged: widget.onLocaleChanged,
        );
    }
  }
}

class _ClavisAppSplash extends StatefulWidget {
  const _ClavisAppSplash({super.key});

  @override
  State<_ClavisAppSplash> createState() => _ClavisAppSplashState();
}

class _ClavisAppSplashState extends State<_ClavisAppSplash> with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;
  late Animation<double> _opacityAnimation;
  late Animation<double> _shimmerAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    )..forward();

    _scaleAnimation = Tween<double>(begin: 0.90, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic),
    );
    _opacityAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 0.65, curve: Curves.easeOut),
      ),
    );
    _shimmerAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.25, 1.0, curve: Curves.easeInOut),
      ),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ClavisTheme.bg,
      body: Center(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            return Opacity(
              opacity: _opacityAnimation.value,
              child: Transform.scale(
                scale: _scaleAnimation.value,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 160,
                      height: 30,
                      child: SvgPicture.string(
                        ClavisVectors.logoFullSvg,
                        fit: BoxFit.contain,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Container(
                      width: 44,
                      height: 2,
                      decoration: BoxDecoration(
                        color: ClavisTheme.surface3,
                        borderRadius: BorderRadius.circular(1),
                      ),
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                        widthFactor: _shimmerAnimation.value,
                        child: Container(
                          decoration: BoxDecoration(
                            color: ClavisTheme.fg,
                            borderRadius: BorderRadius.circular(1),
                            boxShadow: [
                              BoxShadow(
                                color: ClavisTheme.fg.withValues(alpha: 0.55),
                                blurRadius: 4,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class MainLayoutScreen extends StatefulWidget {
  final bool autoOpenAddHost;
  final VoidCallback? onLock;
  final ValueChanged<String>? onLocaleChanged;

  const MainLayoutScreen({
    super.key,
    this.autoOpenAddHost = false,
    this.onLock,
    this.onLocaleChanged,
  });

  @override
  State<MainLayoutScreen> createState() => _MainLayoutScreenState();
}

class _MainLayoutScreenState extends State<MainLayoutScreen>
    with WindowListener, SingleTickerProviderStateMixin {
  int _selectedNavIndex = 0; // 0: Servers, 1: Tunnels, 2: Keys, 3: Storage, 4: Panel, 5: Settings
  final _storageKey = GlobalKey<StorageViewState>();
  List<SshHost> _hosts = [];
  List<SshConfigEntry> _discoveredConfigEntries = [];
  int _keysCount = 0;
  int _tunnelsCount = 0;
  int _panelsCount = 0;
  String _searchQuery = '';
  final List<SshSession> _activeSessions = [];
  int _activeSessionIndex = -1;

  double _terminalFontSize = 13.0;
  String _terminalFontFamily = 'Consolas';
  bool _isAddHostDialogOpen = false;
  bool _isMaximized = false;
  bool _isSidebarCollapsed = false;

  late AnimationController _quickNavController;
  late Animation<double> _quickNavAnimation;
  late List<Animation<double>> _quickNavItemAnimations;
  late Animation<double> _quickNavSettingsAnimation;
  Timer? _quickNavCloseTimer;
  Timer? _suppressQuickNavTimer;
  bool _isQuickNavHovered = false;
  bool _suppressQuickNav = false;

  @override
  void initState() {
    super.initState();
    _quickNavController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
      reverseDuration: const Duration(milliseconds: 140),
    );
    _quickNavAnimation = CurvedAnimation(
      parent: _quickNavController,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    _quickNavItemAnimations = List.generate(5, (i) {
      final start = (i * 0.08).clamp(0.0, 0.4);
      final end = (start + 0.6).clamp(0.0, 1.0);
      return CurvedAnimation(
        parent: _quickNavController,
        curve: Interval(start, end, curve: Curves.easeOutCubic),
      );
    });
    _quickNavSettingsAnimation = CurvedAnimation(
      parent: _quickNavController,
      curve: const Interval(0.4, 1.0, curve: Curves.easeOutCubic),
    );
    windowManager.addListener(this);
    _initWindowState();
    _loadHosts();
    _loadCounts();
    _loadTerminalSettings();
    _loadSidebarState();
    StorageService.hostsNotifier.addListener(_onStorageHostsChanged);
    StorageService.keysCountNotifier.addListener(_onStorageKeysCountChanged);
    StorageService.tunnelsCountNotifier.addListener(_onStorageTunnelsCountChanged);
    StorageService.panelsCountNotifier.addListener(_onStoragePanelsCountChanged);
    HardwareKeyboard.instance.addHandler(_handleGlobalKeyEvent);

    if (widget.autoOpenAddHost) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _showAddHostDialog();
      });
    }
  }

  void _onStorageHostsChanged() {
    if (mounted) {
      setState(() {
        _hosts = List.of(StorageService.hostsNotifier.value);
      });
    }
  }

  void _onStorageKeysCountChanged() {
    if (mounted) {
      setState(() {
        _keysCount = StorageService.keysCountNotifier.value;
      });
    }
  }

  void _onStorageTunnelsCountChanged() {
    if (mounted) {
      setState(() {
        _tunnelsCount = StorageService.tunnelsCountNotifier.value;
      });
    }
  }

  void _onStoragePanelsCountChanged() {
    if (mounted) {
      setState(() {
        _panelsCount = StorageService.panelsCountNotifier.value;
      });
    }
  }

  Future<void> _loadTerminalSettings() async {
    final size = await StorageService.loadTerminalFontSize();
    final family = await StorageService.loadTerminalFontFamily();
    if (mounted) {
      setState(() {
        _terminalFontSize = size;
        _terminalFontFamily = family;
      });
    }
  }

  Future<void> _loadSidebarState() async {
    try {
      final collapsed = await StorageService.loadSidebarCollapsed();
      if (mounted) setState(() => _isSidebarCollapsed = collapsed);
    } catch (_) {}
  }

  void _toggleSidebar() {
    _closeQuickNavImmediate();
    final newState = !_isSidebarCollapsed;
    _suppressQuickNav = true;
    _suppressQuickNavTimer?.cancel();
    _suppressQuickNavTimer = Timer(const Duration(milliseconds: 350), () {
      if (mounted) setState(() => _suppressQuickNav = false);
    });
    setState(() => _isSidebarCollapsed = newState);
    StorageService.saveSidebarCollapsed(newState);
  }

  void _openQuickNav() {
    if (!_isSidebarCollapsed || _suppressQuickNav) return;
    _quickNavCloseTimer?.cancel();
    if (!_quickNavController.isCompleted && !_quickNavController.isAnimating) {
      _quickNavController.forward();
    } else if (_quickNavController.status == AnimationStatus.reverse) {
      _quickNavController.forward();
    }
  }

  void _scheduleCloseQuickNav() {
    _quickNavCloseTimer?.cancel();
    _quickNavCloseTimer = Timer(const Duration(milliseconds: 100), () {
      if (mounted && !_isQuickNavHovered) {
        _quickNavController.reverse();
      }
    });
  }

  void _closeQuickNavImmediate() {
    _quickNavCloseTimer?.cancel();
    _isQuickNavHovered = false;
    if (mounted && _quickNavController.value > 0) {
      _quickNavController.reverse();
    }
  }

  @override
  void dispose() {
    for (final s in _activeSessions) {
      s.disconnect();
    }
    TunnelManager.instance.stopAll();
    _suppressQuickNavTimer?.cancel();
    _quickNavCloseTimer?.cancel();
    _quickNavController.dispose();
    StorageService.hostsNotifier.removeListener(_onStorageHostsChanged);
    StorageService.keysCountNotifier.removeListener(_onStorageKeysCountChanged);
    StorageService.tunnelsCountNotifier.removeListener(_onStorageTunnelsCountChanged);
    StorageService.panelsCountNotifier.removeListener(_onStoragePanelsCountChanged);
    windowManager.removeListener(this);
    HardwareKeyboard.instance.removeHandler(_handleGlobalKeyEvent);
    super.dispose();
  }

  Future<void> _initWindowState() async {
    final max = await windowManager.isMaximized();
    if (mounted) setState(() => _isMaximized = max);
  }

  @override
  void onWindowClose() async {
    for (final s in _activeSessions) {
      s.disconnect();
    }
    TunnelManager.instance.stopAll();
    await CredentialClipboard.onLock().timeout(const Duration(milliseconds: 500), onTimeout: () {});
    await windowManager.destroy();
  }

  @override
  void onWindowMaximize() {
    setState(() => _isMaximized = true);
  }

  @override
  void onWindowUnmaximize() {
    setState(() => _isMaximized = false);
  }

  bool _handleGlobalKeyEvent(KeyEvent event) {
    if (!VaultService.isUnlocked) return false;
    final hasOpenDialog = ClavisApp.navigatorKey.currentState?.canPop() == true;

    if (event is KeyDownEvent) {
      if (HardwareKeyboard.instance.isControlPressed &&
          event.logicalKey == LogicalKeyboardKey.keyN) {
        if (hasOpenDialog) return false;
        // Do not open dialog if terminal session is currently active
        if (_selectedNavIndex == 0 && _activeSessionIndex >= 0) {
          return false;
        }
        _showQuickConnectDialog();
        return true;
      }

      if (HardwareKeyboard.instance.isControlPressed &&
          event.logicalKey == LogicalKeyboardKey.keyL) {
        _attemptLock();
        return true;
      }

      if (HardwareKeyboard.instance.isControlPressed &&
          event.logicalKey == LogicalKeyboardKey.keyB) {
        if (hasOpenDialog) return false;
        _toggleSidebar();
        return true;
      }
    }
    return false;
  }

  Future<void> _attemptLock() async {
    final hasPass = await AuthServiceImpl.instance.hasMasterPassword();
    if (!mounted) return;

    if (!hasPass) {
      if (ClavisApp.navigatorKey.currentState?.canPop() != true) {
        _showNoPasswordModal();
      }
    } else {
      for (final s in _activeSessions) {
        s.disconnect();
      }
      _activeSessions.clear();
      _activeSessionIndex = -1;
      widget.onLock?.call();
    }
  }

  void _showNoPasswordModal() {
    showDialog(
      context: context,
      builder: (ctx) {
        final loc = AppLocalizations.of(ctx);
        return Dialog(
          backgroundColor: ClavisTheme.surface1,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: ClavisTheme.border),
          ),
          child: Container(
            width: 420,
            padding: const EdgeInsets.all(ClavisTheme.space24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  loc?.lockPromptNoPasswordTitle ?? 'Мастер-пароль не установлен',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: ClavisTheme.text1,
                    fontFamily: ClavisTheme.fontFamily,
                  ),
                ),
                const SizedBox(height: ClavisTheme.space8),
                Text(
                  loc?.lockPromptNoPasswordMsg ??
                      'Вы используете режим без пароля. Чтобы заблокировать приложение и защитить данные серверов от посторонних, сначала установите мастер-пароль.',
                  style: TextStyle(
                    fontSize: 13,
                    color: ClavisTheme.text2,
                    height: 1.4,
                    fontFamily: ClavisTheme.fontFamily,
                  ),
                ),
                const SizedBox(height: ClavisTheme.space24),
                SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    alignment: WrapAlignment.end,
                    spacing: ClavisTheme.space12,
                    runSpacing: ClavisTheme.space8,
                    children: [
                      ClavisSecondaryButton(
                        label: loc?.btnCancel ?? 'Отмена',
                        onTap: () => Navigator.of(ctx).pop(),
                      ),
                      ClavisPrimaryButton(
                        label: loc?.lockPromptSetPasswordBtn ?? 'Установить пароль',
                        icon: Icons.lock_outline,
                        onTap: () async {
                          Navigator.of(ctx).pop();
                          final wasSet = await SettingsView.showSetMasterPasswordModal(context);
                          if (wasSet && mounted) {
                            TunnelManager.instance.stopAll();
                            for (final s in List.of(_activeSessions)) {
                              s.disconnect(reason: 'Приложение заблокировано');
                            }
                            _activeSessions.clear();
                            _activeSessionIndex = -1;
                            widget.onLock?.call();
                          }
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _loadHosts() async {
    List<SshHost> hosts = [];
    try {
      hosts = await StorageService.loadHosts();
    } catch (_) {
      return;
    }
    List<SshConfigEntry> configEntries = [];
    try {
      configEntries = await SshConfigService.loadConfigEntries();
      final existingNorm = hosts
          .map((h) =>
              '${h.username.trim()}@${h.host.trim().toLowerCase()}:${h.port <= 0 ? 22 : h.port}')
          .toSet();
      configEntries = configEntries.where((c) {
        final key =
            '${c.username.trim()}@${c.hostName.trim().toLowerCase()}:${c.port <= 0 ? 22 : c.port}';
        return !existingNorm.contains(key);
      }).toList();
    } catch (_) {}

    if (mounted) {
      setState(() {
        _hosts = hosts;
        _discoveredConfigEntries = configEntries;
      });
    }
  }

  Future<void> _importSshConfigEntries() async {
    final count = await SshConfigService.importEntriesAsHosts(_discoveredConfigEntries);
    await _loadHosts();
    await _loadCounts();
    if (mounted) {
      final isEn = StorageService.currentLanguage == 'en';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            count > 0
                ? (isEn
                    ? 'Imported $count server(s) from ~/.ssh/config'
                    : 'Импортировано $count серверов из ~/.ssh/config')
                : (isEn
                    ? 'All servers from ~/.ssh/config are already saved'
                    : 'Все серверы из ~/.ssh/config уже сохранены'),
          ),
          duration: const Duration(seconds: 3),
        ),
      );
    }
  }

  Future<void> _loadCounts() async {
    final keys = await StorageService.loadKeys();
    final tunnels = await StorageService.loadTunnels();
    final panels = await StorageService.refreshPanelsCount(_hosts);
    if (mounted) {
      setState(() {
        _keysCount = keys.length;
        _tunnelsCount = tunnels.length;
        _panelsCount = panels;
      });
    }
  }


  void _openSession(SshHost host) {
    StorageService.recordConnection(host);
    setState(() => _selectedNavIndex = 0);
    final existingIndex = _activeSessions.indexWhere((s) => s.host.id == host.id);
    if (existingIndex >= 0) {
      setState(() => _activeSessionIndex = existingIndex);
      return;
    }

    final session = SshSession(host: host, scheduler: SchedulerBinding.instance);
    session.addListener((_) {
      if (mounted) setState(() {});
    });
    setState(() {
      _activeSessions.add(session);
      _activeSessionIndex = _activeSessions.length - 1;
    });
  }

  void _closeSession(int index) {
    if (index >= 0 && index < _activeSessions.length) {
      final session = _activeSessions.removeAt(index);
      session.disconnect();
      setState(() {
        if (_activeSessions.isEmpty) {
          _activeSessionIndex = -1;
        } else if (_activeSessionIndex >= _activeSessions.length) {
          _activeSessionIndex = _activeSessions.length - 1;
        }
      });
    }
  }

  void _showQuickConnectDialog() {
    QuickConnectDialog.show(
      context: context,
      savedHosts: _hosts,
      onConnect: (host) => _openSession(host),
      onOpenAddHostWithDraft: (draft) {
        _showAddHostDialog(
          initialHost: SshHost(
            id: draft.id ?? const Uuid().v4(),
            name: (draft.name != null && draft.name!.isNotEmpty) ? draft.name! : draft.host,
            host: draft.host,
            port: draft.port,
            username: draft.username,
            authType: draft.authType,
            privateKey: draft.privateKey,
          ),
        );
      },
    );
  }

  void _showAddHostDialog({SshHost? initialHost}) {
    if (_isAddHostDialogOpen) return;
    _isAddHostDialogOpen = true;
    showDialog(
      context: context,
      builder: (ctx) => AddHostDialog(
        initialHost: initialHost,
        onOpenExistingHost: (existingHost) => _openSession(existingHost),
        onHostAdded: (newHost) async {
          await StorageService.addHost(newHost);
          await _loadHosts();
          _openSession(newHost);
        },
      ),
    ).then((_) {
      _isAddHostDialogOpen = false;
    });
  }

  void _confirmDeleteHost(SshHost host) {
    final confirmController = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) {
          final loc = AppLocalizations.of(context);
          final word = (loc?.wordDelete ?? 'УДАЛИТЬ').toUpperCase();
          final input = confirmController.text.trim().toUpperCase();
          final isConfirmed = input == 'УДАЛИТЬ' || input == 'DELETE';
          return Dialog(
            backgroundColor: ClavisTheme.surface1,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: ClavisTheme.border),
            ),
            child: Container(
              width: 420,
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    loc?.dialogDeleteServerTitle ?? 'Удаление сервера',
                    style: const TextStyle(
                      color: ClavisTheme.text1,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      fontFamily: ClavisTheme.fontFamily,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    loc?.dialogDeleteServerMsg(host.name, host.host, host.port) ??
                        'Вы действительно хотите удалить сервер «${host.name}» (${host.host}:${host.port})? Это действие нельзя отменить.',
                    style: TextStyle(
                      color: ClavisTheme.text2,
                      fontSize: 13,
                      height: 1.4,
                      fontFamily: ClavisTheme.fontFamily,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    loc?.dialogConfirmPrompt(word) ?? 'Для подтверждения введите слово «$word»:',
                    style: TextStyle(
                      color: ClavisTheme.text3,
                      fontSize: 12,
                      fontFamily: ClavisTheme.fontFamily,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    height: 32,
                    decoration: BoxDecoration(
                      color: ClavisTheme.surface2,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: ClavisTheme.border),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    alignment: Alignment.centerLeft,
                    child: TextField(
                      controller: confirmController,
                      autofocus: true,
                      cursorColor: ClavisTheme.fg,
                      textInputAction: TextInputAction.done,
                      style: const TextStyle(
                        color: ClavisTheme.text1,
                        fontSize: 13,
                        fontFamily: ClavisTheme.fontFamily,
                      ),
                      decoration: InputDecoration(
                        isDense: true,
                        border: InputBorder.none,
                        hintText: word,
                        hintStyle: TextStyle(
                          color: ClavisTheme.text3,
                          fontSize: 13,
                          fontFamily: ClavisTheme.fontFamily,
                        ),
                      ),
                      onChanged: (_) => setDlgState(() {}),
                      onSubmitted: (val) async {
                        final submitted = val.trim().toUpperCase();
                        if (submitted == 'УДАЛИТЬ' || submitted == 'DELETE') {
                          Navigator.of(ctx).pop();
                          TunnelManager.instance.stopTunnelsForHost(host.id);
                          for (int i = _activeSessions.length - 1; i >= 0; i--) {
                            if (_activeSessions[i].host.id == host.id) {
                              _closeSession(i);
                            }
                          }
                          await StorageService.deleteHost(host.id);
                          await _loadHosts();
                          await _loadCounts();
                        }
                      },
                    ),
                  ),
                  const SizedBox(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      ClavisSecondaryButton(
                        label: loc?.btnCancel ?? 'Отмена',
                        onTap: () => Navigator.of(ctx).pop(),
                      ),
                      const SizedBox(width: ClavisTheme.space12),
                      ClavisPrimaryButton(
                        label: loc?.dialogDeleteServerBtn ?? 'Удалить сервер',
                        onTap: isConfirmed
                            ? () async {
                                Navigator.of(ctx).pop();
                                TunnelManager.instance.stopTunnelsForHost(host.id);
                                for (int i = _activeSessions.length - 1; i >= 0; i--) {
                                  if (_activeSessions[i].host.id == host.id) {
                                    _closeSession(i);
                                  }
                                }
                                await StorageService.deleteHost(host.id);
                                await _loadHosts();
                                await _loadCounts();
                              }
                            : null,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    ).then((_) => confirmController.dispose());
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final activeHost = _activeSessionIndex >= 0 && _activeSessionIndex < _activeSessions.length
        ? _activeSessions[_activeSessionIndex].host
        : null;
    final textScale = MediaQuery.textScalerOf(context).scale(13) / 13;
    final sidebarWidth = ClavisTheme.sidebarWidth + ((textScale - 1) * 70).clamp(0.0, 40.0);
    final filteredHosts = _hosts.where((h) {
      if (_searchQuery.isEmpty) return true;
      final q = _searchQuery.toLowerCase();
      return h.name.toLowerCase().contains(q) ||
          h.host.toLowerCase().contains(q) ||
          h.group.toLowerCase().contains(q);
    }).toList();

    return Shortcuts(
      shortcuts: <ShortcutActivator, Intent>{
        const SingleActivator(LogicalKeyboardKey.keyN, control: true):
            const _NewHostIntent(),
        const SingleActivator(LogicalKeyboardKey.keyL, control: true):
            const _LockIntent(),
        const SingleActivator(LogicalKeyboardKey.keyB, control: true):
            const _ToggleSidebarIntent(),
      },
      child: Actions(
        actions: <Type, Action<Intent>>{
          _NewHostIntent: CallbackAction<_NewHostIntent>(
            onInvoke: (_) => _showQuickConnectDialog(),
          ),
          _LockIntent: CallbackAction<_LockIntent>(
            onInvoke: (_) => _attemptLock(),
          ),
          _ToggleSidebarIntent: CallbackAction<_ToggleSidebarIntent>(
            onInvoke: (_) => _toggleSidebar(),
          ),
        },
        child: Scaffold(
          backgroundColor: ClavisTheme.bg,
          body: Stack(
            clipBehavior: Clip.none,
            children: [
              Row(
            children: [
              // Collapsible Sidebar
              ClipRect(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeInOut,
                  width: _isSidebarCollapsed ? 0 : sidebarWidth,
                  child: OverflowBox(
                    minWidth: sidebarWidth,
                    maxWidth: sidebarWidth,
                    alignment: Alignment.topLeft,
                    child: Container(
                      width: sidebarWidth,
                      color: ClavisTheme.sidebar,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Top Logo area with Window Dragging & Collapse Button
                        GestureDetector(
                          behavior: HitTestBehavior.translucent,
                          onDoubleTap: () async {
                            if (await windowManager.isMaximized()) {
                              windowManager.unmaximize();
                            } else {
                              windowManager.maximize();
                            }
                          },
                          child: DragToMoveArea(
                            child: Container(
                              height: ClavisTheme.titleBarHeight,
                              padding: const EdgeInsets.only(left: 20, right: 12),
                              alignment: Alignment.centerLeft,
                              child: Row(
                                children: [
                                  SizedBox(
                                    width: 87,
                                    height: 16,
                                    child: SvgPicture.string(
                                      ClavisVectors.logoFullSvg,
                                      fit: BoxFit.contain,
                                    ),
                                  ),
                                  const Spacer(),
                                  _SidebarToggleButton(
                                    icon: Icons.view_sidebar_outlined,
                                    onTap: _toggleSidebar,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),

                    const SizedBox(height: 8),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: _SidebarItem(
                        icon: Icons.edit_square,
                        title: loc?.navConnect ?? 'Подключиться',
                        trailing: textScale <= 1.15 ? 'Ctrl N' : null,
                        onTap: _showQuickConnectDialog,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 2,
                      ),
                      child: _SearchField(
                        hintText: loc?.searchPlaceholder ?? 'Поиск серверов...',
                        onChanged: (val) => setState(() => _searchQuery = val),
                      ),
                    ),

                    const SizedBox(height: ClavisTheme.space12),

                    // Nav Items with Micro-animations
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        children: [
                          _SidebarItem(
                            icon: Icons.dns_outlined,
                            title: loc?.navServers ?? 'Серверы',
                            trailing: '${_hosts.length}',
                            isSelected: _selectedNavIndex == 0 && activeHost == null,
                            onTap: () {
                              setState(() => _selectedNavIndex = 0);
                              _loadCounts();
                            },
                          ),
                          _SidebarItem(
                            icon: Icons.folder_outlined,
                            title: loc?.navStorage ?? 'Хранилище',
                            isSelected: _selectedNavIndex == 3,
                            onTap: () {
                              setState(() => _selectedNavIndex = 3);
                              _loadCounts();
                            },
                          ),
                          _SidebarItem(
                            icon: Icons.vpn_key_outlined,
                            title: loc?.navKeys ?? 'Ключи',
                            trailing: '$_keysCount',
                            isSelected: _selectedNavIndex == 2,
                            onTap: () {
                              setState(() => _selectedNavIndex = 2);
                              _loadCounts();
                            },
                          ),
                          _SidebarItem(
                            icon: Icons.alt_route_rounded,
                            title: loc?.navTunnels ?? 'Туннели',
                            trailing: '$_tunnelsCount',
                            isSelected: _selectedNavIndex == 1,
                            onTap: () {
                              setState(() => _selectedNavIndex = 1);
                              _loadCounts();
                            },
                          ),
                          _SidebarItem(
                            icon: Icons.dashboard_outlined,
                            title: loc?.navPanel ?? 'Панель',
                            trailing: '$_panelsCount',
                            isSelected: _selectedNavIndex == 4,
                            onTap: () {
                              setState(() => _selectedNavIndex = 4);
                              _loadCounts();
                            },
                          ),

                          Padding(
                            padding: const EdgeInsets.only(
                              left: ClavisTheme.space12,
                              top: ClavisTheme.space24,
                              bottom: ClavisTheme.space8,
                            ),
                            child: Text(
                              loc?.sectionHosts ?? 'Хосты',
                              style: ClavisTheme.captionCaps,
                            ),
                          ),

                          if (filteredHosts.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: ClavisTheme.space12,
                                vertical: ClavisTheme.space12,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _searchQuery.isEmpty
                                        ? (loc?.noSavedHosts ?? 'Нет сохранённых серверов')
                                        : (loc?.searchNoResults ?? 'Ничего не найдено'),
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: ClavisTheme.text3,
                                      fontFamily: ClavisTheme.fontFamily,
                                    ),
                                  ),
                                  if (_searchQuery.isEmpty && _discoveredConfigEntries.isNotEmpty) ...[
                                    const SizedBox(height: 8),
                                    MouseRegion(
                                      cursor: SystemMouseCursors.click,
                                      child: GestureDetector(
                                        onTap: _importSshConfigEntries,
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                                          decoration: BoxDecoration(
                                            color: ClavisTheme.surface2,
                                            borderRadius: ClavisTheme.radiusSm,
                                            border: Border.all(color: ClavisTheme.border, width: 1),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(Icons.download_rounded, size: 13, color: ClavisTheme.text2),
                                              const SizedBox(width: 6),
                                              Flexible(
                                                child: Text(
                                                  (StorageService.currentLanguage == 'en')
                                                      ? 'Import ~/.ssh/config (${_discoveredConfigEntries.length})'
                                                      : 'Импорт из ~/.ssh (${_discoveredConfigEntries.length})',
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    color: ClavisTheme.text2,
                                                    fontFamily: ClavisTheme.fontFamily,
                                                  ),
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            )
                          else
                            ...filteredHosts.map((h) => _AnimatedServerRow(
                                  host: h,
                                  isActive: _selectedNavIndex == 0 && activeHost?.id == h.id,
                                  onTap: () => _openSession(h),
                                  onDelete: () => _confirmDeleteHost(h),
                                )),
                        ],
                      ),
                    ),

                    // Minimal Footer with Settings Action and Quick Lock
                    Padding(
                      padding: const EdgeInsets.all(10),
                      child: Row(
                        children: [
                          Expanded(
                            child: _SidebarItem(
                              icon: Icons.tune_rounded,
                              title: loc?.navSettings ?? 'Настройки',
                              isSelected: _selectedNavIndex == 5,
                              onTap: () => setState(() => _selectedNavIndex = 5),
                            ),
                          ),
                          if (widget.onLock != null) ...[
                            const SizedBox(width: ClavisTheme.space4),
                            _AnimatedLockButton(
                              onTap: _attemptLock,
                              tooltip: loc?.btnLock ?? 'Заблокировать',
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),

              // Central Workspace Area
              Expanded(
                child: Column(
                  children: [
                    // Unified Custom Window Titlebar & Tab Bar
                    SizedBox(
                      height: ClavisTheme.titleBarHeight,
                      child: Row(
                        children: [
                          if (_isSidebarCollapsed) ...[
                            const SizedBox(width: _quickNavInset),
                            MouseRegion(
                              onEnter: (_) => _openQuickNav(),
                              onExit: (_) => _scheduleCloseQuickNav(),
                              child: _SidebarToggleButton(
                                icon: Icons.menu_rounded,
                                size: _quickNavWidth,
                                onTap: () {
                                  _closeQuickNavImmediate();
                                  _toggleSidebar();
                                },
                              ),
                            ),
                            const SizedBox(width: 4),
                          ],
                          Expanded(
                            child: Stack(
                              alignment: Alignment.centerLeft,
                              children: [
                                Positioned.fill(
                                  child: GestureDetector(
                                    behavior: HitTestBehavior.translucent,
                                    onDoubleTap: () async {
                                      if (await windowManager.isMaximized()) {
                                        windowManager.unmaximize();
                                      } else {
                                        windowManager.maximize();
                                      }
                                    },
                                    child: const DragToMoveArea(child: SizedBox.expand()),
                                  ),
                                ),
                                if (_selectedNavIndex == 0 && _activeSessions.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(left: 10, right: 48),
                                    child: SingleChildScrollView(
                                      scrollDirection: Axis.horizontal,
                                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                                        for (final entry in _activeSessions.asMap().entries)
                                          _SessionTab(
                                            session: entry.value,
                                            isSelected: entry.key == _activeSessionIndex,
                                            onTap: () => setState(() => _activeSessionIndex = entry.key),
                                            onClose: () => _closeSession(entry.key),
                                          ),
                                        _AddTabButton(onTap: _showQuickConnectDialog),
                                      ]),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          if (_selectedNavIndex == 0 && activeHost != null &&
                              _hosts.any((h) => h.id == activeHost.id &&
                                  h.host == activeHost.host && h.port == activeHost.port &&
                                  h.username == activeHost.username)) ...[
                            Tooltip(
                              message: 'SFTP · ${activeHost.name}',
                              child: ClavisTertiaryButton(
                                icon: Icons.folder_open_outlined,
                                label: 'SFTP',
                                onTap: () {
                                  if (_storageKey.currentState?.openHost(activeHost.id) == true) {
                                    setState(() => _selectedNavIndex = 3);
                                  }
                                },
                              ),
                            ),
                            const SizedBox(width: 8),
                          ],
                          // Custom Window Controls (Minimize, Maximize/Restore, Close)
                          CustomWindowButtons(isMaximized: _isMaximized),
                        ],
                      ),
                    ),

                    // Central Workspace Content (Preserves background SFTP transfers & states across tabs)
                    Expanded(
                      child: IndexedStack(
                        index: _selectedNavIndex.clamp(0, 5),
                        children: [
                          // 0: Servers / Terminal View
                          (_activeSessionIndex >= 0 &&
                                  _activeSessionIndex < _activeSessions.length
                              ? TerminalSessionView(
                                  key: ValueKey(identityHashCode(_activeSessions[_activeSessionIndex])),
                                  session: _activeSessions[_activeSessionIndex],
                                  onClose: () => _closeSession(_activeSessionIndex),
                                  fontSize: _terminalFontSize,
                                  fontFamily: _terminalFontFamily,
                                  onOpenPanel: () => setState(() => _selectedNavIndex = 4),
                                )
                              : _buildCleanHeroView()),
                          // 1: Tunnels View
                          TunnelsView(hosts: _hosts),
                          // 2: Keys View
                          const KeysView(),
                          // 3: Storage View (keeps ongoing file transfers alive in background)
                          TickerMode(
                            enabled: _selectedNavIndex == 3,
                            child: StorageView(key: _storageKey, hosts: _hosts, onAddHost: _showAddHostDialog),
                          ),
                          // 4: aaPanel View
                          PanelView(hosts: _hosts, activeSessions: _activeSessions, onAddHost: _showAddHostDialog),
                          // 5: Full-Screen Settings View
                          SettingsView(
                            fontSize: _terminalFontSize,
                            fontFamily: _terminalFontFamily,
                            onLocaleChanged: widget.onLocaleChanged,
                            onFontSizeChanged: (newSize) {
                              StorageService.saveTerminalFontSize(newSize);
                              setState(() => _terminalFontSize = newSize);
                            },
                            onFontFamilyChanged: (newFam) {
                              StorageService.saveTerminalFontFamily(newFam);
                              setState(() => _terminalFontFamily = newFam);
                            },
                            onClearAllData: () async {
                              TunnelManager.instance.stopAll();
                              for (final s in _activeSessions) {
                                s.disconnect();
                              }
                              await StorageService.clearUserData();
                              setState(() {
                                _hosts.clear();
                                _activeSessions.clear();
                                _activeSessionIndex = -1;
                                _keysCount = 0;
                                _tunnelsCount = 0;
                                _selectedNavIndex = 0;
                              });
                            },
                            onClose: () => setState(() => _selectedNavIndex = 0),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (_isSidebarCollapsed)
            _buildQuickNavDock(),
        ],
      ),
    ),
  ),
);
  }

  Widget _buildQuickNavDock() {
    final loc = AppLocalizations.of(context);
    final items = [
      _QuickNavItemData(
        icon: Icons.dns_outlined,
        title: loc?.navServers ?? 'Серверы',
        index: 0,
      ),
      _QuickNavItemData(
        icon: Icons.folder_outlined,
        title: loc?.navStorage ?? 'Хранилище',
        index: 3,
      ),
      _QuickNavItemData(
        icon: Icons.vpn_key_outlined,
        title: loc?.navKeys ?? 'Ключи',
        index: 2,
      ),
      _QuickNavItemData(
        icon: Icons.alt_route_rounded,
        title: loc?.navTunnels ?? 'Туннели',
        index: 1,
      ),
      _QuickNavItemData(
        icon: Icons.dashboard_outlined,
        title: loc?.navPanel ?? 'Панель',
        index: 4,
      ),
    ];

    return AnimatedBuilder(
      animation: _quickNavAnimation,
      builder: (context, _) {
        final val = _quickNavAnimation.value;
        if (val <= 0.001) return const SizedBox.shrink();

        return Positioned(
          top: ClavisTheme.titleBarHeight,
          left: _quickNavInset,
          child: MouseRegion(
            onEnter: (_) {
              _isQuickNavHovered = true;
              _openQuickNav();
            },
            onExit: (_) {
              _isQuickNavHovered = false;
              _scheduleCloseQuickNav();
            },
            child: Opacity(
              opacity: val.clamp(0.0, 1.0),
              child: Transform.translate(
                offset: Offset(0, -10 * (1.0 - val)),
                child: Container(
                  width: _quickNavWidth,
                  padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 4),
                  decoration: BoxDecoration(
                    color: ClavisTheme.surface1,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: ClavisTheme.border, width: 1),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.55),
                        blurRadius: 20,
                        spreadRadius: 1,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ...items.asMap().entries.map((entry) {
                        final i = entry.key;
                        final item = entry.value;
                        final itemAnim = (i < _quickNavItemAnimations.length)
                            ? _quickNavItemAnimations[i]
                            : _quickNavAnimation;
                        return ScaleTransition(
                          scale: itemAnim,
                          child: FadeTransition(
                            opacity: itemAnim,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 2.0),
                              child: _QuickNavIconTile(
                                icon: item.icon,
                                title: item.title,
                                isSelected: _selectedNavIndex == item.index,
                                onTap: () {
                                  _closeQuickNavImmediate();
                                  setState(() => _selectedNavIndex = item.index);
                                  _loadCounts();
                                },
                              ),
                            ),
                          ),
                        );
                      }),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Container(
                          width: 24,
                          height: 1,
                          color: ClavisTheme.border,
                        ),
                      ),
                      ScaleTransition(
                        scale: _quickNavSettingsAnimation,
                        child: FadeTransition(
                          opacity: _quickNavSettingsAnimation,
                          child: _QuickNavIconTile(
                            icon: Icons.settings_outlined,
                            title: loc?.navSettings ?? 'Настройки',
                            isSelected: _selectedNavIndex == 5,
                            onTap: () {
                              _closeQuickNavImmediate();
                              setState(() => _selectedNavIndex = 5);
                            },
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  // Hero View: Logo + Primary Button + Recent Servers list
  Widget _buildCleanHeroView() {
    final loc = AppLocalizations.of(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: ClavisTheme.space24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Centered Clean Logo
              SizedBox(
                width: 220,
                height: 40,
                child: SvgPicture.string(
                  ClavisVectors.logoFullSvg,
                  fit: BoxFit.contain,
                ),
              ),

              const SizedBox(height: ClavisTheme.space24),

              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 240),
                child: ClavisPrimaryButton(
                  label: loc?.btnNewConnection ?? 'Новое подключение',
                  icon: Icons.add,
                  shortcutHint: 'Ctrl+N',
                  onTap: _showQuickConnectDialog,
                ),
              ),

              if (_hosts.isNotEmpty) ...[
                const SizedBox(height: ClavisTheme.space24),

                // Section header
                Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: ClavisTheme.space4,
                      vertical: ClavisTheme.space8,
                    ),
                    child: Text(
                      loc?.sectionRecentServers ?? 'НЕДАВНИЕ СЕРВЕРЫ',
                      style: ClavisTheme.captionCaps,
                    ),
                  ),
                ),

                // Recent servers card list
                Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: ClavisTheme.surface1,
                    borderRadius: ClavisTheme.radiusLg,
                    border: Border.all(color: ClavisTheme.border, width: 1),
                  ),
                  child: ClipRRect(
                    borderRadius: ClavisTheme.radiusLg,
                    child: ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      padding: EdgeInsets.zero,
                      itemCount: _hosts.take(5).length,
                      separatorBuilder: (context, index) => Divider(
                        height: 1,
                        thickness: 1,
                        color: ClavisTheme.border,
                      ),
                      itemBuilder: (context, index) {
                        final host = _hosts[index];
                        return _RecentServerTile(
                          host: host,
                          status: HostStatusRegistry.getStatus(host.id),
                          onTap: () => _openSession(host),
                        );
                      },
                    ),
                  ),
                ),
              ],

              if (_discoveredConfigEntries.isNotEmpty) ...[
                const SizedBox(height: ClavisTheme.space24),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        (StorageService.currentLanguage == 'en')
                            ? 'OPENSSH CONFIG (${_discoveredConfigEntries.length})'
                            : 'ИЗ ~/.SSH/CONFIG (${_discoveredConfigEntries.length})',
                        style: ClavisTheme.captionCaps,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    ClavisSecondaryButton(
                      label: (StorageService.currentLanguage == 'en')
                          ? 'Import all'
                          : 'Импортировать',
                      icon: Icons.download_rounded,
                      onTap: _importSshConfigEntries,
                    ),
                  ],
                ),
                const SizedBox(height: ClavisTheme.space8),
                Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: ClavisTheme.surface1,
                    borderRadius: ClavisTheme.radiusLg,
                    border: Border.all(color: ClavisTheme.border, width: 1),
                  ),
                  child: ClipRRect(
                    borderRadius: ClavisTheme.radiusLg,
                    child: ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      padding: EdgeInsets.zero,
                      itemCount: _discoveredConfigEntries.take(5).length,
                      separatorBuilder: (context, index) => Divider(
                        height: 1,
                        thickness: 1,
                        color: ClavisTheme.border,
                      ),
                      itemBuilder: (context, index) {
                        final entry = _discoveredConfigEntries[index];
                        final draftHost = entry.toDraftHost();
                        return _RecentServerTile(
                          host: draftHost,
                          status: ClavisHostStatus.disconnected,
                          onTap: () => _openSession(draftHost),
                        );
                      },
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}



// Session Tab with 2px bottom indicator, status dot, and hover close cross
class _SessionTab extends StatefulWidget {
  final SshSession session;
  final bool isSelected;
  final VoidCallback onTap;
  final VoidCallback onClose;

  const _SessionTab({
    required this.session,
    required this.isSelected,
    required this.onTap,
    required this.onClose,
  });

  @override
  State<_SessionTab> createState() => _SessionTabState();
}

class _SessionTabState extends State<_SessionTab> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: ClavisTheme.animDuration,
          curve: ClavisTheme.animCurve,
          height: 32,
          margin: const EdgeInsets.only(right: 4),
          padding: const EdgeInsets.only(left: 12, right: 6),
          decoration: BoxDecoration(
            color: widget.isSelected ? ClavisTheme.surface3
                : (_isHovered ? ClavisTheme.surface1 : Colors.transparent),
            borderRadius: ClavisTheme.radiusSm,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ValueListenableBuilder<ClavisHostStatus>(
                valueListenable: HostStatusRegistry.notifierFor(widget.session.host.id),
                builder: (context, status, _) => ClavisStatusDot(status: status),
              ),
              const SizedBox(width: ClavisTheme.space8),
              Tooltip(
                message: widget.session.host.name,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 180),
                  child: Text(
                    widget.session.host.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: widget.isSelected || _isHovered ? ClavisTheme.text1 : ClavisTheme.text2,
                      fontSize: 13,
                      fontWeight: widget.isSelected ? FontWeight.w600 : FontWeight.w400,
                      fontFamily: ClavisTheme.fontFamily,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: ClavisTheme.space8),
              Opacity(
                opacity: (_isHovered || widget.isSelected) ? 1.0 : 0.0,
                child: _TabCloseButton(
                  onTap: widget.onClose,
                  isSelected: widget.isSelected,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}



// Recent Server Row Tile for Main Screen
class _RecentServerTile extends StatefulWidget {
  final SshHost host;
  final ClavisHostStatus status;
  final VoidCallback onTap;

  const _RecentServerTile({
    required this.host,
    required this.status,
    required this.onTap,
  });

  @override
  State<_RecentServerTile> createState() => _RecentServerTileState();
}

class _RecentServerTileState extends State<_RecentServerTile> {
  bool _isHovered = false;
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() {
        _isHovered = false;
        _isPressed = false;
      }),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTapDown: (_) => setState(() => _isPressed = true),
        onTapUp: (_) => setState(() => _isPressed = false),
        onTapCancel: () => setState(() => _isPressed = false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _isPressed ? 0.98 : 1.0,
          duration: const Duration(milliseconds: 100),
          curve: Curves.easeOutCubic,
          child: AnimatedContainer(
            duration: ClavisTheme.animDuration,
            curve: ClavisTheme.animCurve,
            height: ClavisTheme.controlHeight,
            padding: const EdgeInsets.symmetric(horizontal: ClavisTheme.space12),
            color: _isHovered ? ClavisTheme.surface2 : Colors.transparent,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                SizedBox(
                  width: 16,
                  height: 16,
                  child: Center(
                    child: ValueListenableBuilder<ClavisHostStatus>(
                      valueListenable: HostStatusRegistry.notifierFor(widget.host.id),
                      builder: (context, status, _) => ClavisStatusDot(status: status),
                    ),
                  ),
                ),
                const SizedBox(width: ClavisTheme.space8),
                Expanded(
                  child: Text(
                    widget.host.name,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: _isHovered ? ClavisTheme.text1 : ClavisTheme.text2,
                      fontFamily: ClavisTheme.fontFamily,
                      height: 1.2,
                    ),
                  ),
                ),
                Text(
                  '${widget.host.username}@${widget.host.host}:${widget.host.port}',
                  style: TextStyle(
                    fontSize: 12,
                    color: ClavisTheme.text2,
                    fontFamily: ClavisTheme.fontMono,
                    height: 1.2,
                  ),
                ),
                const SizedBox(width: ClavisTheme.space8),
                Icon(
                  Icons.arrow_forward_rounded,
                  size: 14,
                  color: _isHovered ? ClavisTheme.text1 : Colors.transparent,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}



// Custom Native-style Windows Caption Buttons
class CustomWindowButtons extends StatelessWidget {
  final bool isMaximized;

  const CustomWindowButtons({super.key, required this.isMaximized});

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 2,
        children: [
          _WindowCaptionButton(
            icon: const Icon(Icons.remove, size: 14),
            onTap: () => windowManager.minimize(),
            tooltip: loc?.windowBtnMinimize ?? 'Свернуть',
          ),
          _WindowCaptionButton(
            icon: Icon(
              isMaximized ? Icons.filter_none_outlined : Icons.crop_square_rounded,
              size: 13,
            ),
            onTap: () async {
              if (await windowManager.isMaximized()) {
                await windowManager.unmaximize();
              } else {
                await windowManager.maximize();
              }
            },
            tooltip: isMaximized
                ? (loc?.windowBtnRestore ?? 'Восстановить')
                : (loc?.windowBtnMaximize ?? 'Развернуть'),
          ),
          _WindowCaptionButton(
            icon: const Icon(Icons.close, size: 14),
            onTap: () {
              TunnelManager.instance.stopAll();
              windowManager.close();
            },
            isClose: true,
            tooltip: loc?.windowBtnClose ?? 'Закрыть',
          ),
        ],
      ),
    );
  }
}

class _WindowCaptionButton extends StatelessWidget {
  final Widget icon;
  final VoidCallback onTap;
  final bool isClose;
  final String tooltip;

  const _WindowCaptionButton({
    required this.icon,
    required this.onTap,
    this.isClose = false,
    required this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onTap,
      style: ButtonStyle(
        padding: const WidgetStatePropertyAll(EdgeInsets.zero),
        fixedSize: const WidgetStatePropertyAll(Size(40, 34)),
        minimumSize: const WidgetStatePropertyAll(Size.zero),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: const WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: ClavisTheme.radiusSm),
        ),
        mouseCursor: const WidgetStatePropertyAll(SystemMouseCursors.basic),
        foregroundColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.hovered) || states.contains(WidgetState.focused)
                ? ClavisTheme.text1
                : ClavisTheme.text2),
        overlayColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.pressed)) {
            return isClose ? const Color(0xFF694044) : ClavisTheme.border;
          }
          return isClose ? const Color(0xFF4A3033) : ClavisTheme.surface3;
        }),
      ),
      icon: icon,
    );
  }
}

const double _quickNavInset = 6;
const double _quickNavTileSize = 36;
// The dock adds four pixels of padding and a one-pixel border on each side.
const double _quickNavWidth = _quickNavTileSize + 10;

class _SidebarToggleButton extends StatefulWidget {
  final IconData icon;
  final VoidCallback onTap;
  final double? size;

  const _SidebarToggleButton({
    required this.icon,
    required this.onTap,
    this.size,
  });

  @override
  State<_SidebarToggleButton> createState() => _SidebarToggleButtonState();
}

class _SidebarToggleButtonState extends State<_SidebarToggleButton> {
  bool _isHovered = false;
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() {
        _isHovered = false;
        _isPressed = false;
      }),
      child: GestureDetector(
        onTapDown: (_) => setState(() => _isPressed = true),
        onTapUp: (_) => setState(() => _isPressed = false),
        onTapCancel: () => setState(() => _isPressed = false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _isPressed ? 0.93 : 1.0,
          duration: const Duration(milliseconds: 100),
          curve: Curves.easeOutCubic,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            curve: Curves.easeInOut,
            width: widget.size ?? 28,
            height: widget.size == null ? 28 : _quickNavTileSize,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: _isHovered
                  ? ClavisTheme.surface3
                  : (widget.size == null ? Colors.transparent : ClavisTheme.surface1),
              borderRadius: BorderRadius.circular(widget.size == null ? 6 : 10),
              border: widget.size == null ? null : Border.all(color: ClavisTheme.border),
            ),
            child: Icon(
              widget.icon,
              size: 16,
              color: _isHovered ? ClavisTheme.text1 : ClavisTheme.text3,
            ),
          ),
        ),
      ),
    );
  }
}

class _AddTabButton extends StatefulWidget {
  final VoidCallback onTap;
  const _AddTabButton({required this.onTap});

  @override
  State<_AddTabButton> createState() => _AddTabButtonState();
}

class _AddTabButtonState extends State<_AddTabButton> {
  bool _isHovered = false;
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() {
        _isHovered = false;
        _isPressed = false;
      }),
      child: GestureDetector(
        onTapDown: (_) => setState(() => _isPressed = true),
        onTapUp: (_) => setState(() => _isPressed = false),
        onTapCancel: () => setState(() => _isPressed = false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _isPressed ? 0.88 : (_isHovered ? 1.08 : 1.0),
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOutCubic,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            curve: Curves.easeInOut,
            width: 26,
            height: 26,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: _isPressed
                  ? ClavisTheme.surface3
                  : (_isHovered ? ClavisTheme.surface3 : Colors.transparent),
                  borderRadius: ClavisTheme.radiusSm,
                  ),
            child: Icon(
              Icons.add,
              size: 18,
              color: _isHovered ? ClavisTheme.text1 : ClavisTheme.text2,
            ),
          ),
        ),
      ),
    );
  }
}

class _TabCloseButton extends StatefulWidget {
  final VoidCallback onTap;
  final bool isSelected;
  const _TabCloseButton({required this.onTap, required this.isSelected});

  @override
  State<_TabCloseButton> createState() => _TabCloseButtonState();
}

class _TabCloseButtonState extends State<_TabCloseButton> {
  bool _isHovered = false;
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() {
        _isHovered = false;
        _isPressed = false;
      }),
      child: GestureDetector(
        onTapDown: (_) => setState(() => _isPressed = true),
        onTapUp: (_) => setState(() => _isPressed = false),
        onTapCancel: () => setState(() => _isPressed = false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _isPressed ? 0.85 : (_isHovered ? 1.15 : 1.0),
          duration: const Duration(milliseconds: 100),
          curve: Curves.easeOutCubic,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: const EdgeInsets.all(3.0),
            decoration: BoxDecoration(
              color: _isHovered ? ClavisTheme.surface3 : Colors.transparent,
              borderRadius: BorderRadius.circular(4),
            ),
            child: Icon(
              Icons.close,
              size: 13,
              color: _isHovered
                  ? ClavisTheme.text1
                  : (widget.isSelected ? ClavisTheme.text2 : ClavisTheme.text3),
            ),
          ),
        ),
      ),
    );
  }
}

class _QuickNavItemData {
  final IconData icon;
  final String title;
  final int index;

  const _QuickNavItemData({
    required this.icon,
    required this.title,
    required this.index,
  });
}

class _QuickNavIconTile extends StatefulWidget {
  final IconData icon;
  final String title;
  final bool isSelected;
  final VoidCallback onTap;

  const _QuickNavIconTile({
    required this.icon,
    required this.title,
    required this.isSelected,
    required this.onTap,
  });

  @override
  State<_QuickNavIconTile> createState() => _QuickNavIconTileState();
}

class _QuickNavIconTileState extends State<_QuickNavIconTile> {
  bool _isHovered = false;
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() {
        _isHovered = false;
        _isPressed = false;
      }),
      child: GestureDetector(
        onTapDown: (_) => setState(() => _isPressed = true),
        onTapUp: (_) => setState(() => _isPressed = false),
        onTapCancel: () => setState(() => _isPressed = false),
        onTap: widget.onTap,
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.centerLeft,
          children: [
            AnimatedScale(
              scale: _isPressed ? 0.88 : (_isHovered ? 1.08 : 1.0),
              duration: const Duration(milliseconds: 100),
              curve: Curves.easeOutCubic,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: _quickNavTileSize,
                height: _quickNavTileSize,
                decoration: BoxDecoration(
                  color: widget.isSelected
                      ? ClavisTheme.surface2
                      : (_isHovered ? ClavisTheme.surface3 : Colors.transparent),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: widget.isSelected
                        ? ClavisTheme.border
                        : (_isHovered ? ClavisTheme.border : Colors.transparent),
                    width: 1,
                  ),
                ),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    if (widget.isSelected)
                      Positioned(
                        left: 2,
                        top: 10,
                        bottom: 10,
                        child: Container(
                          width: 2.5,
                          decoration: BoxDecoration(
                            color: ClavisTheme.text1,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                    Icon(
                      widget.icon,
                      size: 17,
                      color: widget.isSelected
                          ? ClavisTheme.text1
                          : (_isHovered ? ClavisTheme.text1 : ClavisTheme.text3),
                    ),
                  ],
                ),
              ),
            ),
            if (_isHovered)
              Positioned(
                left: 44,
                child: TweenAnimationBuilder<double>(
                  tween: Tween<double>(begin: 0.0, end: 1.0),
                  duration: const Duration(milliseconds: 140),
                  curve: Curves.easeOutCubic,
                  builder: (context, val, child) {
                    return Opacity(
                      opacity: val,
                      child: Transform.translate(
                        offset: Offset(-6 * (1.0 - val), 0),
                        child: child,
                      ),
                    );
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: ClavisTheme.surface2,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: ClavisTheme.border, width: 1),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.40),
                          blurRadius: 10,
                          offset: const Offset(2, 4),
                        ),
                      ],
                    ),
                    child: Text(
                      widget.title,
                      style: const TextStyle(
                        color: ClavisTheme.text1,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        fontFamily: ClavisTheme.fontFamily,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _NewHostIntent extends Intent {
  const _NewHostIntent();
}

class _LockIntent extends Intent {
  const _LockIntent();
}

class _ToggleSidebarIntent extends Intent {
  const _ToggleSidebarIntent();
}

class _SidebarItem extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? trailing;
  final bool isSelected;
  final VoidCallback onTap;

  const _SidebarItem({
    required this.icon,
    required this.title,
    this.trailing,
    this.isSelected = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: isSelected,
      button: true,
      child: Material(
        color: isSelected ? ClavisTheme.surface2 : Colors.transparent,
        borderRadius: ClavisTheme.radiusSm,
        animationDuration: ClavisTheme.animDuration,
        child: InkWell(
          onTap: onTap,
          hoverColor: ClavisTheme.surface1,
          borderRadius: ClavisTheme.radiusSm,
          child: Container(
            constraints: const BoxConstraints(minHeight: 36),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Row(children: [
              Icon(icon, size: 17, color: isSelected ? ClavisTheme.fg : ClavisTheme.text2),
              const SizedBox(width: 11),
              Expanded(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: ClavisTheme.body.copyWith(fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400))),
              if (trailing != null && trailing != '0')
                Text(trailing!, style: const TextStyle(fontSize: 11, color: ClavisTheme.text3)),
            ]),
          ),
        ),
      ),
    );
  }
}
// Micro-animated Server Row with safe delete action
class _AnimatedServerRow extends StatefulWidget {
  final SshHost host;
  final bool isActive;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  const _AnimatedServerRow({
    required this.host,
    required this.isActive,
    required this.onTap,
    required this.onDelete,
  });

  @override
  State<_AnimatedServerRow> createState() => _AnimatedServerRowState();
}

class _AnimatedServerRowState extends State<_AnimatedServerRow> {
  bool _isHovered = false;
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() {
        _isHovered = false;
        _isPressed = false;
      }),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTapDown: (_) => setState(() => _isPressed = true),
        onTapUp: (_) => setState(() => _isPressed = false),
        onTapCancel: () => setState(() => _isPressed = false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _isPressed ? 0.98 : 1.0,
          duration: const Duration(milliseconds: 100),
          curve: Curves.easeOutCubic,
          child: AnimatedContainer(
            duration: ClavisTheme.animDuration,
            curve: ClavisTheme.animCurve,
            height: 35,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: widget.isActive ? ClavisTheme.surface2 :
                  (_isHovered ? ClavisTheme.surface1 : Colors.transparent),
              borderRadius: ClavisTheme.radiusSm,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                SizedBox(
                  width: 16,
                  height: 16,
                  child: Center(
                    child: ValueListenableBuilder<ClavisHostStatus>(
                      valueListenable: HostStatusRegistry.notifierFor(widget.host.id),
                      builder: (context, status, _) => status == ClavisHostStatus.disconnected
                          ? const Icon(Icons.terminal_rounded, size: 16, color: ClavisTheme.text2)
                          : ClavisStatusDot(status: status),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    widget.host.name,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      color: widget.isActive || _isHovered ? ClavisTheme.text1 : ClavisTheme.text2,
                      fontWeight: widget.isActive ? FontWeight.w600 : FontWeight.w400,
                      fontFamily: ClavisTheme.fontFamily,
                      height: 1.2,
                    ),
                  ),
                ),
                const SizedBox(width: ClavisTheme.space4),
                if (_isHovered)
                  _TabCloseButton(
                    onTap: widget.onDelete,
                    isSelected: false,
                  )
                else if (widget.host.port != 22)
                  Text(
                    ':${widget.host.port}',
                    style: TextStyle(
                      fontSize: 12,
                      color: ClavisTheme.text3,
                      fontFamily: ClavisTheme.fontMono,
                      height: 1.2,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}



// Clean Pill Button with Hover
class _CleanActionPill extends StatefulWidget {
  final String label;
  final String shortcut;
  final VoidCallback onTap;

  const _CleanActionPill({
    required this.label,
    required this.shortcut,
    required this.onTap,
  });

  @override
  State<_CleanActionPill> createState() => _CleanActionPillState();
}

class _CleanActionPillState extends State<_CleanActionPill> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: ClavisTheme.animDuration,
          curve: ClavisTheme.animCurve,
          height: ClavisTheme.controlHeight,
          padding: const EdgeInsets.symmetric(horizontal: ClavisTheme.space16),
          decoration: BoxDecoration(
            color: _isHovered ? ClavisTheme.surface3 : ClavisTheme.surface2,
            borderRadius: ClavisTheme.radiusSm,
            border: Border.all(
              color: _isHovered ? ClavisTheme.text2 : ClavisTheme.border,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.label,
                style: TextStyle(
                  color: _isHovered ? ClavisTheme.text1 : ClavisTheme.text2,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  fontFamily: ClavisTheme.fontFamily,
                ),
              ),
              const SizedBox(width: ClavisTheme.space8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                decoration: BoxDecoration(
                  color: ClavisTheme.surface1,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: ClavisTheme.border, width: 0.8),
                ),
                child: Text(
                  widget.shortcut,
                  style: TextStyle(
                    color: ClavisTheme.text3,
                    fontSize: 10,
                    fontFamily: ClavisTheme.fontMono,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}



// Search Field with Focus-visible and Hover
class _SearchField extends StatefulWidget {
  final ValueChanged<String> onChanged;
  final String? hintText;

  const _SearchField({
    required this.onChanged,
    this.hintText,
  });

  @override
  State<_SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<_SearchField> {
  bool _isHovered = false;
  final FocusNode _focusNode = FocusNode();
  bool _hasFocus = false;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(() {
      if (mounted) setState(() => _hasFocus = _focusNode.hasFocus);
    });
  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: AnimatedContainer(
        duration: ClavisTheme.animDuration,
        curve: ClavisTheme.animCurve,
        height: ClavisTheme.controlHeight,
        padding: const EdgeInsets.symmetric(horizontal: ClavisTheme.space12),
        decoration: BoxDecoration(
          color: _hasFocus ? ClavisTheme.surface2 :
              (_isHovered ? ClavisTheme.surface1 : Colors.transparent),
          borderRadius: ClavisTheme.radiusSm,
          border: Border.all(
            color: _hasFocus ? ClavisTheme.text2 : Colors.transparent,
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            SizedBox(
              width: 16,
              height: 16,
              child: Center(
                child: Icon(
                  Icons.search,
                  size: 17,
                  color: _hasFocus ? ClavisTheme.text1 : ClavisTheme.text2,
                ),
              ),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: TextField(
                focusNode: _focusNode,
                onChanged: widget.onChanged,
                cursorColor: ClavisTheme.text1,
                style: const TextStyle(
                  color: ClavisTheme.text1,
                  fontSize: 13,
                  fontFamily: ClavisTheme.fontFamily,
                ),
                decoration: InputDecoration(
                  isDense: true,
                  hintText: widget.hintText ?? 'Поиск серверов...',
                  hintStyle: TextStyle(
                    color: ClavisTheme.text3,
                    fontSize: 13,
                    fontFamily: ClavisTheme.fontFamily,
                  ),
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 6),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AnimatedLockButton extends StatefulWidget {
  final VoidCallback onTap;
  final String? tooltip;

  const _AnimatedLockButton({required this.onTap, this.tooltip});

  @override
  State<_AnimatedLockButton> createState() => _AnimatedLockButtonState();
}

class _AnimatedLockButtonState extends State<_AnimatedLockButton> {
  bool _hasPassword = false;

  @override
  void initState() {
    super.initState();
    _checkStatus();
  }

  Future<void> _checkStatus() async {
    final hasPass = await AuthServiceImpl.instance.hasMasterPassword();
    if (mounted) setState(() => _hasPassword = hasPass);
  }

  @override
  Widget build(BuildContext context) {
    final iconData = _hasPassword ? Icons.lock_outline : Icons.lock_open_outlined;

    return MouseRegion(
      onEnter: (_) => _checkStatus(),
      child: IconButton(
        tooltip: widget.tooltip,
        onPressed: widget.onTap,
        constraints: const BoxConstraints.tightFor(width: 32, height: 32),
        padding: EdgeInsets.zero,
        icon: Icon(iconData, size: 16, color: ClavisTheme.text2),
      ),
    );
  }
}
