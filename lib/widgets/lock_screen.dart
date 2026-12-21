import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:window_manager/window_manager.dart';
import '../l10n/app_localizations.dart';
import '../main.dart';
import '../services/auth_service.dart';
import '../theme/clavis_theme.dart';
import '../resources/clavis_vectors.dart';

class LockScreen extends StatefulWidget {
  final VoidCallback onUnlocked;

  const LockScreen({
    super.key,
    required this.onUnlocked,
  });

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen>
    with TickerProviderStateMixin, WindowListener {
  final _passwordController = TextEditingController();
  final _focusNode = FocusNode();

  bool _isObscured = true;
  bool _isMaximized = false;
  bool _isVerifying = false;
  String? _errorMessage;

  int _cooldownSecondsRemaining = 0;
  Timer? _cooldownTimer;
  Future<void>? _initLockStateFuture;

  late final AnimationController _shakeController;
  late final Animation<double> _shakeAnimation;

  @override
  void initState() {
    super.initState();
    windowManager.addListener(this);
    _initWindowState();
    _initLockStateFuture = _initLockState();

    _shakeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
    );
    _shakeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(_shakeController);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNode.requestFocus();
    });
  }

  Future<void> _initLockState() async {
    final seconds = await AuthServiceImpl.remainingCooldown();
    if (mounted && seconds > 0) _startCooldown(seconds);
  }

  @override
  void dispose() {
    windowManager.removeListener(this);
    _cooldownTimer?.cancel();
    _passwordController.clear();
    _passwordController.dispose();
    _focusNode.dispose();
    _shakeController.dispose();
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

  void _startCooldown(int seconds) {
    setState(() => _cooldownSecondsRemaining = seconds);
    _cooldownTimer?.cancel();
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {
        if (_cooldownSecondsRemaining <= 1) {
          _cooldownSecondsRemaining = 0;
          timer.cancel();
          _focusNode.requestFocus();
        } else {
          _cooldownSecondsRemaining--;
        }
      });
    });
  }

  Future<void> _submitUnlock() async {
    if (_isVerifying) return;
    setState(() {
      _isVerifying = true;
      _errorMessage = null;
    });

    try {
      if (_initLockStateFuture != null) {
        await _initLockStateFuture;
      }
      if (!mounted) return;
      if (_cooldownSecondsRemaining > 0) {
        if (mounted) setState(() => _isVerifying = false);
        return;
      }

      final pass = _passwordController.text;
      if (pass.isEmpty) {
        if (mounted) setState(() => _isVerifying = false);
        return;
      }

      final isValid = await AuthServiceImpl.instance.unlock(pass);

      if (!mounted) return;

      if (isValid) {
        _passwordController.clear();
        if (!mounted) return;
        setState(() => _isVerifying = false);
        widget.onUnlocked();
      } else {
        final cooldown = await AuthServiceImpl.remainingCooldown();
        if (!mounted) return;
        setState(() {
          _isVerifying = false;
          _errorMessage = AppLocalizations.of(context)!.errorWrongPassword;
          _passwordController.clear();
        });

        _shakeController.forward(from: 0.0);

        if (cooldown > 0) {
          _startCooldown(cooldown);
        } else {
          _focusNode.requestFocus();
        }
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isVerifying = false;
        _passwordController.clear();
        _errorMessage = Localizations.localeOf(context).languageCode == 'ru'
            ? 'Не удалось открыть хранилище. Повторите попытку.'
            : 'Could not open the vault. Please retry.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isLockedOut = _cooldownSecondsRemaining > 0;

    return PopScope(
      canPop: false,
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

          // Centered Lock Card
          Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(vertical: ClavisTheme.space24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // Logo
                  SvgPicture.string(
                    ClavisVectors.logoFullSvg,
                    width: 96,
                  ),
                  const SizedBox(height: 20),

                  SizedBox(
                    width: 352,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.lockScreenTitle,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                            color: ClavisTheme.text1,
                            letterSpacing: -0.4,
                            fontFamily: ClavisTheme.fontFamily,
                          ),
                        ),
                        const SizedBox(height: ClavisTheme.space16),

                        // Password Field with Shake Animation
                        AnimatedBuilder(
                          animation: _shakeAnimation,
                          builder: (context, child) {
                            final sineValue = sin(_shakeAnimation.value * pi * 4); // 4 full shakes
                            final dx = sineValue * 8.0;
                            return Transform.translate(
                              offset: Offset(dx, 0),
                              child: child,
                            );
                          },
                          child: Container(
                            height: ClavisTheme.controlHeight,
                            padding: const EdgeInsets.only(
                              left: ClavisTheme.space12,
                              right: ClavisTheme.space4,
                            ),
                            decoration: BoxDecoration(
                              color: ClavisTheme.surface2,
                              borderRadius: ClavisTheme.radiusSm,
                              border: Border.all(
                                color: _errorMessage != null
                                    ? ClavisTheme.mix(80)
                                    : ClavisTheme.border,
                                width: 1,
                              ),
                            ),
                            alignment: Alignment.centerLeft,
                            child: Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: _passwordController,
                                    focusNode: _focusNode,
                                    obscureText: _isObscured,
                                    autocorrect: false,
                                    enableSuggestions: false,
                                    enabled: !isLockedOut,
                                    maxLength: 256,
                                    cursorColor: ClavisTheme.fg,
                                    onSubmitted: (_) => _submitUnlock(),
                                    style: const TextStyle(
                                      color: ClavisTheme.text1,
                                      fontSize: 13,
                                      fontFamily: ClavisTheme.fontFamily,
                                    ),
                                    decoration: InputDecoration(
                                      border: InputBorder.none,
                                      isDense: true,
                                      counterText: '',
                                      hintText: '••••••••',
                                      hintStyle: TextStyle(
                                        color: ClavisTheme.text3,
                                        fontSize: 13,
                                        fontFamily: ClavisTheme.fontFamily,
                                      ),
                                    ),
                                  ),
                                ),
                                IconButton(
                                  icon: Icon(
                                    _isObscured
                                        ? Icons.visibility_outlined
                                        : Icons.visibility_off_outlined,
                                    size: 16,
                                    color: ClavisTheme.text2,
                                  ),
                                  splashRadius: 14,
                                  onPressed: isLockedOut
                                      ? null
                                      : () => setState(() => _isObscured = !_isObscured),
                                ),
                              ],
                            ),
                          ),
                        ),

                        // Error message / Cooldown notice
                        if (_errorMessage != null || isLockedOut) ...[
                          const SizedBox(height: ClavisTheme.space8),
                          Row(
                            children: [
                              const Text('▲ ', style: TextStyle(color: ClavisTheme.text1, fontSize: 12)),
                              Expanded(
                                child: Text(
                                  isLockedOut
                                      ? l10n.lockCooldownMessage(_cooldownSecondsRemaining)
                                      : _errorMessage!,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: ClavisTheme.text2,
                                    fontFamily: ClavisTheme.fontFamily,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                        const SizedBox(height: 20),

                        // Primary Unlock Button
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Opacity(
                              opacity: isLockedOut ? 0.35 : 1.0,
                              child: ClavisPrimaryButton(
                                label: _isVerifying
                                    ? '...'
                                    : l10n.btnUnlock,
                                onTap: isLockedOut ? null : _submitUnlock,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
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
}
