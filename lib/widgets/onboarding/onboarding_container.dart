import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:window_manager/window_manager.dart';
import '../../main.dart';
import '../../services/auth_service.dart';
import '../../services/storage_service.dart';
import '../../theme/clavis_theme.dart';
import '../../resources/clavis_vectors.dart';
import 'steps/done_step.dart';
import 'steps/language_step.dart';
import 'steps/master_password_step.dart';

class OnboardingContainer extends StatefulWidget {
  final String initialLocale;
  final ValueChanged<String> onLocaleChanged;
  final void Function(bool openAddHost) onComplete;

  const OnboardingContainer({
    super.key,
    required this.initialLocale,
    required this.onLocaleChanged,
    required this.onComplete,
  });

  @override
  State<OnboardingContainer> createState() => _OnboardingContainerState();
}

class _OnboardingContainerState extends State<OnboardingContainer>
    with SingleTickerProviderStateMixin, WindowListener {
  int _currentStep = 0; // 0: Language, 1: Master Password, 2: Done
  bool _isMaximized = false;
  late final AnimationController _logoFadeController;
  late final Animation<double> _logoFadeAnimation;

  ProfileMode _chosenMode = ProfileMode.noPassword;
  String? _chosenPassword;
  bool _saving = false;

  final FocusNode _keyboardFocusNode = FocusNode(debugLabel: 'OnboardingKeyboardFocus');

  @override
  void initState() {
    super.initState();
    windowManager.addListener(this);
    _initWindowState();

    _logoFadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );
    _logoFadeAnimation = CurvedAnimation(
      parent: _logoFadeController,
      curve: Curves.easeOut,
    );
    _logoFadeController.forward();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _keyboardFocusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    windowManager.removeListener(this);
    _logoFadeController.dispose();
    _keyboardFocusNode.dispose();
    super.dispose();
  }

  Future<void> _initWindowState() async {
    try {
      final max = await windowManager.isMaximized();
      if (mounted) setState(() => _isMaximized = max);
    } catch (_) {}
  }

  @override
  void onWindowMaximize() {
    setState(() => _isMaximized = true);
  }

  @override
  void onWindowUnmaximize() {
    setState(() => _isMaximized = false);
  }

  void _handleKeyEvent(KeyEvent event) {
    if (event is! KeyDownEvent) return;

    if (event.logicalKey == LogicalKeyboardKey.escape && _currentStep > 0 && _currentStep < 2) {
      setState(() => _currentStep--);
    } else if (event.logicalKey == LogicalKeyboardKey.enter && _currentStep == 0) {
      setState(() => _currentStep = 1);
    } else if (event.logicalKey == LogicalKeyboardKey.enter && _currentStep == 2) {
      _finishOnboarding(true);
    }
  }

  Future<void> _finishOnboarding(bool openAddHost) async {
    if (_saving) return;
    _saving = true;
    try {
      await AuthServiceImpl.instance.createProfile(
        mode: _chosenMode,
        password: _chosenPassword,
      );
      _chosenPassword = null;
      if (mounted) widget.onComplete(openAddHost);
    } catch (_) {
      _saving = false;
      if (!mounted) return;
      final ru = Localizations.localeOf(context).languageCode == 'ru';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(ru
            ? 'Не удалось завершить настройку хранилища. Перезапустите Clavis.'
            : 'Could not finish setting up the vault. Restart Clavis.'),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    return KeyboardListener(
      focusNode: _keyboardFocusNode,
      autofocus: false,
      onKeyEvent: _handleKeyEvent,
      child: Scaffold(
        backgroundColor: ClavisTheme.bg,
        body: Stack(
          children: [
            // Top Window Drag Region & Caption Controls
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: 40,
              child: Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onPanStart: (_) => windowManager.startDragging(),
                      child: Container(color: Colors.transparent),
                    ),
                  ),
                  CustomWindowButtons(isMaximized: _isMaximized),
                ],
              ),
            ),

            // Centered Onboarding Flow
            Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(vertical: ClavisTheme.space24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    // CLAVIS Logo (Animates opacity 0->1 only on initial launch, stays completely static across steps)
                    FadeTransition(
                      opacity: _logoFadeAnimation,
                      child: SvgPicture.string(
                        ClavisVectors.logoFullSvg,
                        width: 96,
                      ),
                    ),
                    const SizedBox(height: 20),

                    SizedBox(
                      width: 376,
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 140),
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeInCubic,
                        transitionBuilder: (child, animation) {
                          final offsetAnimation = Tween<Offset>(
                            begin: const Offset(0.0, 0.02), // 8px visual shift relative to height
                            end: Offset.zero,
                          ).animate(animation);
                          return FadeTransition(
                            opacity: animation,
                            child: SlideTransition(
                              position: offsetAnimation,
                              child: child,
                            ),
                          );
                        },
                        child: KeyedSubtree(
                          key: ValueKey<int>(_currentStep),
                          child: _buildCurrentStepView(),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Step Indicator Dots (3 dots)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (int i = 0; i < 3; i++) ...[
                          AnimatedContainer(
                            duration: ClavisTheme.animDuration,
                            curve: ClavisTheme.animCurve,
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: i == _currentStep
                                  ? ClavisTheme.fg
                                  : ClavisTheme.surface3,
                              border: Border.all(
                                color: i == _currentStep
                                    ? ClavisTheme.fg
                                    : ClavisTheme.border,
                                width: 1,
                              ),
                            ),
                          ),
                          if (i < 2) const SizedBox(width: ClavisTheme.space8),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCurrentStepView() {
    switch (_currentStep) {
      case 0:
        return LanguageStepView(
          currentLocale: widget.initialLocale,
          onLocaleSelected: (lang) {
            StorageService.saveLanguage(lang);
            widget.onLocaleChanged(lang);
          },
          onContinue: () => setState(() => _currentStep = 1),
        );
      case 1:
        return MasterPasswordStepView(
          onBack: () => setState(() => _currentStep = 0),
          onComplete: (mode, password) {
            _chosenMode = mode;
            _chosenPassword = password;
            setState(() => _currentStep = 2);
          },
        );
      case 2:
      default:
        return DoneStepView(
          onBack: () => setState(() => _currentStep = 1),
          onAddServer: () => _finishOnboarding(true),
          onSkip: () => _finishOnboarding(false),
        );
    }
  }
}
