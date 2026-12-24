import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../l10n/app_localizations.dart';
import '../services/auth_service.dart';
import '../services/known_hosts_service.dart';
import '../services/ssh_config_service.dart';
import '../services/storage_service.dart';
import '../services/update_service.dart';
import '../theme/clavis_theme.dart';
import '../resources/clavis_vectors.dart';
import 'workspace_components.dart';

class SettingsView extends StatefulWidget {
  final double fontSize;
  final String fontFamily;
  final ValueChanged<double> onFontSizeChanged;
  final ValueChanged<String> onFontFamilyChanged;
  final VoidCallback onClearAllData;
  final ValueChanged<String>? onLocaleChanged;
  final VoidCallback? onClose;

  const SettingsView({
    super.key,
    required this.fontSize,
    required this.fontFamily,
    required this.onFontSizeChanged,
    required this.onFontFamilyChanged,
    required this.onClearAllData,
    this.onLocaleChanged,
    this.onClose,
  });

  static int calculatePasswordStrength(String pass) {
    if (pass.length < 8) return 0;
    int score = 1;
    final hasLetters = pass.contains(RegExp(r'[a-zA-Zа-яА-ЯёЁіІїЇєЄґҐўЎ]'));
    final hasDigits = pass.contains(RegExp(r'[0-9]'));
    final hasSpecial = pass.contains(RegExp(r'[!@#$%^&*(),.?":{}|<>_\-=+~/\\\[\] ]'));
    final hasMixedCase = pass.contains(RegExp(r'[a-zа-яёієїґў]')) &&
        pass.contains(RegExp(r'[A-ZА-ЯЁІЄЇҐЎ]'));

    if (hasLetters && hasDigits) score++;
    if (score >= 2 && (hasSpecial || hasMixedCase)) score++;
    if (score >= 3 && pass.length >= 12 && hasSpecial && hasMixedCase) score++;

    final words = pass.split(RegExp(r'[\s\-]+')).where((w) => w.length >= 3).toList();
    if (words.length >= 4 && pass.length >= 16) {
      if (score < 3) score = 3;
    }
    return score;
  }

  static Future<bool> showSetMasterPasswordModal(BuildContext context) async {
    final passCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    bool obscurePass = true;
    bool obscureConfirm = true;
    bool lossAck = false;

    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) {
          final loc = AppLocalizations.of(context);
          final pass = passCtrl.text;
          final confirm = confirmCtrl.text;
          final score = calculatePasswordStrength(pass);
          final canSubmit = pass.length >= 8 && score >= 2 && pass == confirm && lossAck;

          String strengthLabel = loc?.strengthTooShort ?? 'Слишком короткий';
          if (pass.length >= 8) {
            switch (score) {
              case 1: strengthLabel = loc?.strengthWeak ?? 'Слабый'; break;
              case 2: strengthLabel = loc?.strengthFair ?? 'Средний'; break;
              case 3: strengthLabel = loc?.strengthGood ?? 'Хороший'; break;
              case 4: strengthLabel = loc?.strengthStrong ?? 'Отличный'; break;
            }
          }

          Future<void> executeSave() async {
            if (!canSubmit) return;
            await AuthServiceImpl.instance.setPassword(pass);
            if (ctx.mounted) {
              Navigator.of(ctx).pop(true);
            }
          }

          Widget buildModalField({
            required TextEditingController controller,
            required bool isObscured,
            required VoidCallback onToggle,
            required ValueChanged<String> onChanged,
            TextInputAction textInputAction = TextInputAction.next,
          }) {
            return Container(
              height: ClavisTheme.controlHeight,
              padding: const EdgeInsets.only(left: ClavisTheme.space12, right: ClavisTheme.space4),
              decoration: BoxDecoration(
                color: ClavisTheme.surface2,
                borderRadius: ClavisTheme.radiusSm,
                border: Border.all(color: ClavisTheme.border),
              ),
              alignment: Alignment.centerLeft,
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: controller,
                      obscureText: isObscured,
                      cursorColor: ClavisTheme.text1,
                      textInputAction: textInputAction,
                      style: const TextStyle(fontSize: 13, color: ClavisTheme.text1, fontFamily: ClavisTheme.fontFamily),
                      decoration: const InputDecoration(
                        isDense: true,
                        border: InputBorder.none,
                        contentPadding: EdgeInsets.zero,
                      ),
                      onChanged: onChanged,
                      onSubmitted: (_) {
                        if (canSubmit) executeSave();
                      },
                    ),
                  ),
                  IconButton(
                    icon: Icon(
                      isObscured ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                      size: 15,
                      color: ClavisTheme.text2,
                    ),
                    splashRadius: 12,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                    onPressed: onToggle,
                  ),
                ],
              ),
            );
          }

          return Dialog(
            backgroundColor: ClavisTheme.surface1,
            shape: RoundedRectangleBorder(
              borderRadius: ClavisTheme.radiusLg,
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
                    loc?.modalSetPasswordTitle ?? 'Установить мастер-пароль',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: ClavisTheme.text1),
                  ),
                  const SizedBox(height: ClavisTheme.space4),
                  Text(
                    loc?.modalSetPasswordDesc ?? 'Пароль будет запрашиваться при каждом запуске приложения.',
                    style: TextStyle(fontSize: 12, color: ClavisTheme.text2),
                  ),
                  const SizedBox(height: ClavisTheme.space16),

                  // Password
                  Text(loc?.newPasswordLabel ?? 'Новый пароль', style: TextStyle(fontSize: 12, color: ClavisTheme.text3)),
                  const SizedBox(height: 4),
                  buildModalField(
                    controller: passCtrl,
                    isObscured: obscurePass,
                    onToggle: () => setDlgState(() => obscurePass = !obscurePass),
                    onChanged: (_) => setDlgState(() {}),
                  ),
                  const SizedBox(height: ClavisTheme.space8),

                  // Strength bars
                  Row(
                    children: [
                      for (int i = 0; i < 4; i++) ...[
                        Expanded(
                          child: Container(
                            height: 4,
                            decoration: BoxDecoration(
                              color: (i < score && pass.length >= 8) ? ClavisTheme.fg : ClavisTheme.surface3,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                        if (i < 3) const SizedBox(width: 4),
                      ],
                      const SizedBox(width: ClavisTheme.space12),
                      SizedBox(
                        width: 90,
                        child: Text(
                          strengthLabel,
                          textAlign: TextAlign.right,
                          style: TextStyle(fontSize: 12, color: ClavisTheme.text2),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: ClavisTheme.space12),

                  // Confirm Password
                  Text(loc?.confirmNewPasswordLabel ?? 'Повторите пароль', style: TextStyle(fontSize: 12, color: ClavisTheme.text3)),
                  const SizedBox(height: 4),
                  buildModalField(
                    controller: confirmCtrl,
                    isObscured: obscureConfirm,
                    onToggle: () => setDlgState(() => obscureConfirm = !obscureConfirm),
                    onChanged: (_) => setDlgState(() {}),
                  ),
                  const SizedBox(height: ClavisTheme.space16),

                  // Checkbox
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      onTap: () => setDlgState(() => lossAck = !lossAck),
                      child: Row(
                        children: [
                          Container(
                            width: 16,
                            height: 16,
                            decoration: BoxDecoration(
                              color: lossAck ? ClavisTheme.fg : ClavisTheme.surface2,
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(color: lossAck ? ClavisTheme.fg : ClavisTheme.border),
                            ),
                            child: lossAck ? const Icon(Icons.check, size: 12, color: ClavisTheme.bg) : null,
                          ),
                          const SizedBox(width: ClavisTheme.space8),
                          Expanded(
                            child: Text(
                              loc?.checkboxLossAcknowledge ?? 'Я понимаю, что пароль нельзя восстановить',
                              style: const TextStyle(fontSize: 12, color: ClavisTheme.text1),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: ClavisTheme.space24),

                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      ClavisSecondaryButton(
                        label: loc?.btnCancel ?? 'Отмена',
                        onTap: () => Navigator.of(ctx).pop(false),
                      ),
                      const SizedBox(width: ClavisTheme.space12),
                      Opacity(
                        opacity: canSubmit ? 1.0 : 0.4,
                        child: ClavisPrimaryButton(
                          label: loc?.btnSave ?? 'Сохранить',
                          onTap: canSubmit ? executeSave : null,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );

    passCtrl.clear();
    confirmCtrl.clear();
    passCtrl.dispose();
    confirmCtrl.dispose();
    return result == true;
  }

  @override
  State<SettingsView> createState() => _SettingsViewState();
}

class _SettingsViewState extends State<SettingsView> {
  late double _currentFontSize;
  late String _currentFontFamily;
  String _cursorType = 'block'; // 'block' or 'bar'
  int _scrollbackLines = 5000; // 1000, 5000, 10000
  ProfileMode _profileMode = ProfileMode.noPassword;
  int _section = 0;
  String _currentLanguage = 'ru';
  Map<String, String> _knownHosts = {};
  bool _sshConfigIntegrationEnabled = true;
  bool _autoCheckUpdates = true;
  bool _isCheckingUpdates = false;
  String? _updateStatusMessage;
  UpdateInfo? _availableUpdate;

  // Stepped font sizes for the slider marks: 10, 13, 16, 20
  static const List<double> _fontSteps = [10.0, 13.0, 16.0, 20.0];

  @override
  void initState() {
    super.initState();
    _currentFontSize = widget.fontSize;
    _currentFontFamily = widget.fontFamily;
    _loadProfileMode();
    _loadLanguage();
    _loadKnownHosts();
    _loadSshConfigIntegration();
    _loadUpdateSettings();
    final updates = UpdateService().availableUpdateNotifier;
    _availableUpdate = updates.value;
    updates.addListener(_onAvailableUpdateChanged);
  }

  void _onAvailableUpdateChanged() {
    setState(() => _availableUpdate = UpdateService().availableUpdateNotifier.value);
  }

  @override
  void dispose() {
    UpdateService().availableUpdateNotifier.removeListener(_onAvailableUpdateChanged);
    super.dispose();
  }

  Future<void> _loadUpdateSettings() async {
    try {
      final enabled = await StorageService.loadAutoCheckUpdates();
      if (mounted) {
        setState(() {
          _autoCheckUpdates = enabled;
        });
      }
    } catch (_) {}
  }

  Future<void> _checkUpdateNow() async {
    setState(() {
      _isCheckingUpdates = true;
      _updateStatusMessage = null;
    });
    try {
      final update = await UpdateService().checkForUpdate(force: true);
      if (!mounted) return;
      final checkError = UpdateService().lastCheckError;
      setState(() {
        _isCheckingUpdates = false;
        _availableUpdate = update;
        if (update != null) {
          _updateStatusMessage = 'Доступна новая версия: v${update.version}';
        } else if (checkError != null && checkError.isNotEmpty) {
          _updateStatusMessage = 'Ошибка проверки: $checkError';
        } else {
          _updateStatusMessage =
              'У вас установлена последняя версия (v${UpdateService.currentDisplayVersion})';
        }
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _isCheckingUpdates = false;
          _updateStatusMessage = 'Не удалось проверить обновления';
        });
      }
    }
  }

  Future<void> _loadSshConfigIntegration() async {
    try {
      final enabled = await StorageService.loadSshConfigIntegrationEnabled();
      if (mounted) setState(() => _sshConfigIntegrationEnabled = enabled);
    } catch (_) {}
  }

  Future<void> _loadKnownHosts() async {
    try {
      final hosts = await KnownHostsService.loadKnownHosts();
      if (mounted) setState(() => _knownHosts = hosts);
    } catch (_) {}
  }

  void _confirmClearAllKnownHosts() {
    final loc = AppLocalizations.of(context);
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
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
                loc?.dialogForgetAllTitle ?? 'Очистить список доверенных серверов?',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: ClavisTheme.text1,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                loc?.dialogForgetAllMsg ??
                    'При следующем подключении к каждому серверу потребуется подтвердить отпечаток ключа заново.',
                style: TextStyle(
                  fontSize: 13,
                  color: ClavisTheme.text2,
                  height: 1.4,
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
                    label: loc?.btnForgetAll ?? 'Очистить список',
                    onTap: () async {
                      Navigator.of(ctx).pop();
                      await KnownHostsService.clearAll();
                      await _loadKnownHosts();
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final loc = Localizations.maybeLocaleOf(context)?.languageCode;
    if (loc != null) {
      _currentLanguage = loc;
    }
  }

  Future<void> _loadLanguage() async {
    final lang = await StorageService.loadLanguage();
    if (mounted) {
      if (lang != null && lang.isNotEmpty) {
        setState(() => _currentLanguage = lang);
      } else {
        final loc = Localizations.maybeLocaleOf(context)?.languageCode ?? 'ru';
        setState(() => _currentLanguage = loc);
      }
    }
  }

  Future<void> _changeLanguage(String langCode) async {
    setState(() => _currentLanguage = langCode);
    await StorageService.saveLanguage(langCode);
    widget.onLocaleChanged?.call(langCode);
  }

  Future<void> _loadProfileMode() async {
    final mode = await AuthServiceImpl.instance.getProfileMode();
    if (mounted) setState(() => _profileMode = mode);
  }

  int _calculateStrength(String pass) {
    if (pass.length < 8) return 0;
    int score = 1;
    final hasLetters = pass.contains(RegExp(r'[a-zA-Zа-яА-ЯёЁ]'));
    final hasDigits = pass.contains(RegExp(r'[0-9]'));
    final hasSpecial = pass.contains(RegExp(r'[!@#$%^&*(),.?":{}|<>_\-=+~/\\\[\]]'));
    final hasMixedCase = pass.contains(RegExp(r'[a-zа-яё]')) && pass.contains(RegExp(r'[A-ZА-ЯЁ]'));

    if (hasLetters && hasDigits) score++;
    if (score >= 2 && (hasSpecial || hasMixedCase)) score++;
    if (score >= 3 && pass.length >= 12 && hasSpecial && hasMixedCase) score++;
    return score;
  }

  void _showSetPasswordModal() async {
    final wasSet = await SettingsView.showSetMasterPasswordModal(context);
    if (wasSet && mounted) {
      await _loadProfileMode();
    }
  }

  void _showChangePasswordModal() {
    final oldCtrl = TextEditingController();
    final newCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    bool obscureOld = true;
    bool obscureNew = true;
    bool obscureConfirm = true;
    String? error;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) {
          final loc = AppLocalizations.of(context);
          final pass = newCtrl.text;
          final confirm = confirmCtrl.text;
          final score = _calculateStrength(pass);
          final canSubmit = oldCtrl.text.isNotEmpty && pass.length >= 8 && score >= 2 && pass == confirm;

          Future<void> executeChange() async {
            if (!canSubmit) return;
            final success = await AuthServiceImpl.instance.changePassword(
              oldCtrl.text,
              newCtrl.text,
            );
            if (success) {
              if (ctx.mounted) Navigator.of(ctx).pop();
            } else {
              setDlgState(() => error = loc?.errorWrongCurrentPassword ?? 'Неверный текущий пароль');
            }
          }

          return Dialog(
            backgroundColor: ClavisTheme.surface1,
            shape: RoundedRectangleBorder(
              borderRadius: ClavisTheme.radiusLg,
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
                    loc?.modalChangePasswordTitle ?? 'Сменить мастер-пароль',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: ClavisTheme.text1),
                  ),
                  const SizedBox(height: ClavisTheme.space16),

                  Text(loc?.currentPasswordLabel ?? 'Текущий пароль', style: TextStyle(fontSize: 12, color: ClavisTheme.text3)),
                  const SizedBox(height: 4),
                  _buildModalPasswordField(
                    controller: oldCtrl,
                    isObscured: obscureOld,
                    onToggle: () => setDlgState(() => obscureOld = !obscureOld),
                    onChanged: (_) => setDlgState(() => error = null),
                    onSubmitted: (_) { if (canSubmit) executeChange(); },
                  ),
                  const SizedBox(height: ClavisTheme.space12),

                  Text(loc?.newPasswordLabel ?? 'Новый пароль', style: TextStyle(fontSize: 12, color: ClavisTheme.text3)),
                  const SizedBox(height: 4),
                  _buildModalPasswordField(
                    controller: newCtrl,
                    isObscured: obscureNew,
                    onToggle: () => setDlgState(() => obscureNew = !obscureNew),
                    onChanged: (_) => setDlgState(() {}),
                    onSubmitted: (_) { if (canSubmit) executeChange(); },
                  ),
                  const SizedBox(height: ClavisTheme.space12),

                  Text(loc?.confirmNewPasswordLabel ?? 'Повторите новый пароль', style: TextStyle(fontSize: 12, color: ClavisTheme.text3)),
                  const SizedBox(height: 4),
                  _buildModalPasswordField(
                    controller: confirmCtrl,
                    isObscured: obscureConfirm,
                    onToggle: () => setDlgState(() => obscureConfirm = !obscureConfirm),
                    onChanged: (_) => setDlgState(() {}),
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) { if (canSubmit) executeChange(); },
                  ),

                  if (error != null) ...[
                    const SizedBox(height: ClavisTheme.space8),
                    Text(error!, style: TextStyle(color: ClavisTheme.mix(85), fontSize: 12)),
                  ],
                  const SizedBox(height: ClavisTheme.space24),

                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      ClavisSecondaryButton(
                        label: loc?.btnCancel ?? 'Отмена',
                        onTap: () => Navigator.of(ctx).pop(),
                      ),
                      const SizedBox(width: ClavisTheme.space12),
                      Opacity(
                        opacity: canSubmit ? 1.0 : 0.4,
                        child: ClavisPrimaryButton(
                          label: loc?.btnChange ?? 'Сменить',
                          onTap: canSubmit ? executeChange : null,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    ).then((_) {
      oldCtrl.clear();
      newCtrl.clear();
      confirmCtrl.clear();
      oldCtrl.dispose();
      newCtrl.dispose();
      confirmCtrl.dispose();
    });
  }

  void _showDisablePasswordModal() {
    final oldCtrl = TextEditingController();
    bool obscureOld = true;
    String? error;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) {
          final loc = AppLocalizations.of(context);
          final canSubmit = oldCtrl.text.isNotEmpty;

          Future<void> executeDisable() async {
            if (!canSubmit) return;
            final success = await AuthServiceImpl.instance.removePassword(oldCtrl.text);
            if (success) {
              if (ctx.mounted) Navigator.of(ctx).pop();
              await _loadProfileMode();
            } else {
              setDlgState(() => error = loc?.errorWrongCurrentPassword ?? 'Неверный текущий пароль');
            }
          }

          return Dialog(
            backgroundColor: ClavisTheme.surface1,
            shape: RoundedRectangleBorder(
              borderRadius: ClavisTheme.radiusLg,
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
                    loc?.modalDisablePasswordTitle ?? 'Отключить мастер-пароль?',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: ClavisTheme.text1),
                  ),
                  const SizedBox(height: ClavisTheme.space12),
                  Text(
                    loc?.modalDisablePasswordDesc ??
                        'Приложение будет открываться без запроса пароля. Данные будут защищены только вашей учётной записью Windows.',
                    style: TextStyle(fontSize: 13, color: ClavisTheme.text2, height: 1.4),
                  ),
                  const SizedBox(height: ClavisTheme.space16),

                  Text(loc?.currentPasswordLabel ?? 'Текущий пароль', style: TextStyle(fontSize: 12, color: ClavisTheme.text3)),
                  const SizedBox(height: 4),
                  _buildModalPasswordField(
                    controller: oldCtrl,
                    isObscured: obscureOld,
                    onToggle: () => setDlgState(() => obscureOld = !obscureOld),
                    onChanged: (_) => setDlgState(() => error = null),
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) { if (canSubmit) executeDisable(); },
                  ),

                  if (error != null) ...[
                    const SizedBox(height: ClavisTheme.space8),
                    Text(error!, style: TextStyle(color: ClavisTheme.mix(85), fontSize: 12)),
                  ],
                  const SizedBox(height: ClavisTheme.space24),

                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      ClavisSecondaryButton(
                        label: loc?.btnCancel ?? 'Отмена',
                        onTap: () => Navigator.of(ctx).pop(),
                      ),
                      const SizedBox(width: ClavisTheme.space12),
                      Opacity(
                        opacity: canSubmit ? 1.0 : 0.4,
                        child: ClavisPrimaryButton(
                          label: loc?.btnDisable ?? 'Отключить',
                          onTap: canSubmit ? executeDisable : null,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    ).then((_) {
      oldCtrl.clear();
      oldCtrl.dispose();
    });
  }

  Widget _buildModalPasswordField({
    required TextEditingController controller,
    required bool isObscured,
    required VoidCallback onToggle,
    required ValueChanged<String> onChanged,
    ValueChanged<String>? onSubmitted,
    TextInputAction textInputAction = TextInputAction.next,
  }) {
    return Container(
      height: ClavisTheme.controlHeight,
      padding: const EdgeInsets.only(left: ClavisTheme.space12, right: ClavisTheme.space4),
      decoration: BoxDecoration(
        color: ClavisTheme.surface2,
        borderRadius: ClavisTheme.radiusSm,
        border: Border.all(color: ClavisTheme.border),
      ),
      alignment: Alignment.centerLeft,
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: controller,
              obscureText: isObscured,
              autocorrect: false,
              enableSuggestions: false,
              maxLength: 256,
              cursorColor: ClavisTheme.fg,
              textInputAction: textInputAction,
              onChanged: onChanged,
              onSubmitted: onSubmitted,
              style: const TextStyle(color: ClavisTheme.text1, fontSize: 13),
              decoration: InputDecoration(
                border: InputBorder.none,
                isDense: true,
                counterText: '',
                hintText: '••••••••',
                hintStyle: TextStyle(color: ClavisTheme.text3, fontSize: 13),
              ),
            ),
          ),
          IconButton(
            icon: Icon(
              isObscured ? Icons.visibility_outlined : Icons.visibility_off_outlined,
              size: 16,
              color: ClavisTheme.text2,
            ),
            splashRadius: 14,
            onPressed: onToggle,
          ),
        ],
      ),
    );
  }

  int _findClosestStepIndex(double val) {
    int closestIndex = 0;
    double minDiff = (val - _fontSteps[0]).abs();
    for (int i = 1; i < _fontSteps.length; i++) {
      final diff = (val - _fontSteps[i]).abs();
      if (diff < minDiff) {
        minDiff = diff;
        closestIndex = i;
      }
    }
    return closestIndex;
  }

  void _confirmClearAllData() {
    final confirmCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) {
          final loc = AppLocalizations.of(context);
          final word = (loc?.wordClear ?? 'ОЧИСТИТЬ').toUpperCase();
          final input = confirmCtrl.text.trim().toUpperCase();
          final isConfirmed = input == 'ОЧИСТИТЬ' || input == 'CLEAR';

          void executeClear() {
            Navigator.of(ctx).pop();
            widget.onClearAllData();
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                backgroundColor: ClavisTheme.surface2,
                content: Text(
                  loc?.snackbarDataCleared ?? 'Все локальные данные успешно стёрты',
                  style: const TextStyle(color: ClavisTheme.text1),
                ),
              ),
            );
          }

          return Dialog(
            backgroundColor: ClavisTheme.surface1,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: ClavisTheme.border),
            ),
            child: Container(
              width: 440,
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    loc?.dialogClearAllTitle ?? 'Очистить все локальные данные?',
                    style: const TextStyle(
                      color: ClavisTheme.text1,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    loc?.dialogClearAllMsg ??
                        'Все сохранённые хосты, SSH-ключи, туннели и настройки будут безвозвратно удалены.',
                    style: TextStyle(
                      color: ClavisTheme.text2,
                      fontSize: 13,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    loc?.dialogConfirmPrompt(word) ?? 'Для подтверждения введите слово «$word»:',
                    style: TextStyle(
                      color: ClavisTheme.text3,
                      fontSize: 12,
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
                      controller: confirmCtrl,
                      autofocus: true,
                      cursorColor: ClavisTheme.fg,
                      textInputAction: TextInputAction.done,
                      style: const TextStyle(color: ClavisTheme.text1, fontSize: 13),
                      decoration: InputDecoration(
                        isDense: true,
                        border: InputBorder.none,
                        hintText: word,
                        hintStyle: TextStyle(color: ClavisTheme.text3, fontSize: 13),
                      ),
                      onChanged: (_) => setDlgState(() {}),
                      onSubmitted: (val) {
                        final submitted = val.trim().toUpperCase();
                        if (submitted == 'ОЧИСТИТЬ' || submitted == 'CLEAR') {
                          executeClear();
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
                        label: loc?.dialogClearAllBtn ?? 'Стереть всё',
                        onTap: isConfirmed ? executeClear : null,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final stepIndex = _findClosestStepIndex(_currentFontSize);

    final sections = [
      (Icons.tune_rounded, loc?.sectionAppearance ?? 'Внешний вид'),
      (Icons.terminal_rounded, loc?.sectionTerminal ?? 'Терминал'),
      (Icons.lock_outline_rounded, loc?.settingsSecurityTitle ?? 'Безопасность'),
      (Icons.info_outline_rounded, loc?.sectionAbout ?? 'О программе'),
    ];

    return LayoutBuilder(builder: (context, constraints) {
      final wide = constraints.maxWidth >= 820;
      final navigation = Flex(
        direction: wide ? Axis.vertical : Axis.horizontal,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < sections.length; i++)
            Padding(
              padding: const EdgeInsets.all(2),
              child: Semantics(
                selected: _section == i,
                child: TextButton.icon(
                  style: TextButton.styleFrom(
                    alignment: Alignment.centerLeft,
                    foregroundColor: _section == i ? ClavisTheme.text1 : ClavisTheme.text2,
                    backgroundColor: _section == i ? ClavisTheme.surface3 : Colors.transparent,
                    minimumSize: Size(wide ? 164 : 0, 34),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    shape: const RoundedRectangleBorder(borderRadius: ClavisTheme.radiusSm),
                    textStyle: ClavisTheme.body,
                  ),
                  onPressed: () => setState(() => _section = i),
                  icon: Icon(sections[i].$1, size: 16),
                  label: Text(sections[i].$2),
                ),
              ),
            ),
        ],
      );

      return Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 6, 22, 0),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              WorkspaceHeader(loc?.settingsTitle ?? 'Настройки'),
              if (!wide) ...[
                SingleChildScrollView(scrollDirection: Axis.horizontal, child: navigation),
                const SizedBox(height: 10),
              ],
              Expanded(child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (wide) ...[
                  SingleChildScrollView(child: navigation),
                  const SizedBox(width: 20),
                ],
                Expanded(child: SingleChildScrollView(
                  key: ValueKey(_section),
                  primary: false,
                  padding: const EdgeInsets.only(bottom: 20),
                  child: _buildSection(loc, stepIndex),
                )),
              ])),
            ]),
          ),
        ),
      );
    });
  }

  Widget _buildSection(AppLocalizations? loc, int stepIndex) {
    switch (_section) {
      case 0:
        return _buildCard([
          // Language setting
          _buildRowItem(
            title: loc?.settingLanguageTitle ?? 'Язык интерфейса',
            subtitle: loc?.settingLanguageSubtitle ?? 'Русский или English',
            action: Container(
              height: 32,
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                color: ClavisTheme.surface2,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: ClavisTheme.border),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildSegmentButton(
                    label: loc?.languageRussian ?? 'Русский',
                    isActive: _currentLanguage == 'ru',
                    onTap: () => _changeLanguage('ru'),
                  ),
                  _buildSegmentButton(
                    label: loc?.languageEnglish ?? 'English',
                    isActive: _currentLanguage == 'en',
                    onTap: () => _changeLanguage('en'),
                  ),
                ],
              ),
            ),
          ),
          _buildDivider(),

          // Theme setting
          _buildRowItem(
            title: loc?.settingThemeTitle ?? 'Тема оформления',
            subtitle: loc?.settingThemeDark ?? 'Тёмная',
            action: Text(
              loc?.settingThemeMonochrome ?? 'Монохромная',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: ClavisTheme.text2,
                fontFamily: ClavisTheme.fontFamily,
              ),
            ),
          ),
          _buildDivider(),

          // Font family setting
          _buildRowItem(
            title: loc?.settingFontTitle ?? 'Шрифт терминала',
            subtitle: loc?.settingFontSubtitle ?? 'Моноширинная гарнитура для вывода консоли',
            action: Container(
              height: 32,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: ClavisTheme.surface2,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: ClavisTheme.border),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: _currentFontFamily,
                  borderRadius: BorderRadius.circular(8),
                  dropdownColor: ClavisTheme.surface2,
                  icon: Icon(Icons.keyboard_arrow_down, size: 14, color: ClavisTheme.text2),
                  items: const [
                    DropdownMenuItem(
                      value: 'Consolas',
                      child: Text('Consolas', style: TextStyle(color: ClavisTheme.text1, fontSize: 13, fontFamily: 'Consolas')),
                    ),
                    DropdownMenuItem(
                      value: 'Cascadia Code',
                      child: Text('Cascadia Code', style: TextStyle(color: ClavisTheme.text1, fontSize: 13)),
                    ),
                    DropdownMenuItem(
                      value: 'Courier New',
                      child: Text('Courier New', style: TextStyle(color: ClavisTheme.text1, fontSize: 13)),
                    ),
                  ],
                  onChanged: (val) {
                    if (val != null) {
                      setState(() => _currentFontFamily = val);
                      widget.onFontFamilyChanged(val);
                    }
                  },
                ),
              ),
            ),
          ),
          _buildDivider(),

          // Stepped Font Size Slider (10 / 13 / 16 / 20 px)
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(loc?.settingFontSizeTitle ?? 'Размер шрифта терминала', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: ClavisTheme.text1)),
                      const SizedBox(height: 2),
                      Text(loc?.settingFontSizeSubtitle ?? 'Размер текста в консоли', style: TextStyle(fontSize: 12, color: ClavisTheme.text3)),
                    ],
                  ),
                  ClavisBadge(text: '${_currentFontSize.toInt()} px'),
                ],
              ),
              const SizedBox(height: 12),
              SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  activeTrackColor: ClavisTheme.fg,
                  inactiveTrackColor: ClavisTheme.surface3,
                  thumbColor: ClavisTheme.fg,
                  tickMarkShape: const RoundSliderTickMarkShape(tickMarkRadius: 3.0),
                  activeTickMarkColor: ClavisTheme.bg,
                  inactiveTickMarkColor: ClavisTheme.text3,
                  overlayColor: Colors.transparent,
                  trackHeight: 2.0,
                  thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6.0),
                ),
                child: Slider(
                  value: stepIndex.toDouble(),
                  min: 0,
                  max: 3,
                  divisions: 3,
                  onChanged: (val) {
                    final newSize = _fontSteps[val.round()];
                    setState(() => _currentFontSize = newSize);
                    widget.onFontSizeChanged(newSize);
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: _fontSteps.map((s) {
                    final isCur = _currentFontSize == s;
                    return Text(
                      '${s.toInt()}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: isCur ? FontWeight.w600 : FontWeight.w400,
                        color: isCur ? ClavisTheme.text1 : ClavisTheme.text3,
                        fontFamily: ClavisTheme.fontMono,
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 10),
              // Live Preview Line
              Text(loc?.previewConsole ?? 'Предпросмотр консоли:', style: TextStyle(fontSize: 11, color: ClavisTheme.text3)),
              const SizedBox(height: 6),
              Container(
                width: double.infinity,
                height: 38,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: ClavisTheme.bg,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: ClavisTheme.border),
                ),
                alignment: Alignment.centerLeft,
                child: Text(
                  'user@server:~\$ ls -la /var/log',
                  style: TextStyle(
                    color: ClavisTheme.text1,
                    fontSize: _currentFontSize,
                    fontFamily: _currentFontFamily,
                  ),
                ),
              ),
            ],
          ),
        ]);
      case 1:
        return _buildCard([
          _buildRowItem(
            title: loc?.settingCursorTitle ?? 'Форма курсора',
            subtitle: loc?.settingCursorSubtitle ?? 'Стиль отображения активной позиции в консоли',
            action: Container(
              height: 32,
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                color: ClavisTheme.surface2,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: ClavisTheme.border),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildSegmentButton(
                    label: loc?.cursorBlock ?? 'Блок',
                    isActive: _cursorType == 'block',
                    onTap: () => setState(() => _cursorType = 'block'),
                  ),
                  _buildSegmentButton(
                    label: loc?.cursorBar ?? 'Полоска',
                    isActive: _cursorType == 'bar',
                    onTap: () => setState(() => _cursorType = 'bar'),
                  ),
                ],
              ),
            ),
          ),
          _buildDivider(),
          _buildRowItem(
            title: loc?.settingScrollbackTitle ?? 'Буфер строк истории',
            subtitle: loc?.settingScrollbackSubtitle ?? 'Количество строк прокрутки в активной сессии',
            action: Container(
              height: 32,
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                color: ClavisTheme.surface2,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: ClavisTheme.border),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildSegmentButton(
                    label: '1 000',
                    isActive: _scrollbackLines == 1000,
                    onTap: () => setState(() => _scrollbackLines = 1000),
                  ),
                  _buildSegmentButton(
                    label: '5 000',
                    isActive: _scrollbackLines == 5000,
                    onTap: () => setState(() => _scrollbackLines = 5000),
                  ),
                  _buildSegmentButton(
                    label: '10 000',
                    isActive: _scrollbackLines == 10000,
                    onTap: () => setState(() => _scrollbackLines = 10000),
                  ),
                ],
              ),
            ),
          ),
        ]);
      case 2:
        return _buildCard([
          _buildRowItem(
            title: loc?.settingsMasterPassword ?? 'Мастер-пароль',
            subtitle: _profileMode == ProfileMode.withPassword
                ? (loc?.settingsWithPasswordDesc ?? 'Запрашивается при запуске')
                : (loc?.settingsNoPasswordDesc ?? 'Не задан. Приложение открывается без пароля'),
            action: _profileMode == ProfileMode.withPassword
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ClavisSecondaryButton(
                        label: loc?.btnChangePassword ?? 'Сменить пароль',
                        icon: Icons.key_outlined,
                        onTap: _showChangePasswordModal,
                      ),
                      const SizedBox(width: ClavisTheme.space12),
                      ClavisSecondaryButton(
                        label: loc?.btnDisablePassword ?? 'Отключить пароль',
                        icon: Icons.lock_open_outlined,
                        onTap: _showDisablePasswordModal,
                      ),
                    ],
                  )
                : ClavisSecondaryButton(
                    label: loc?.btnSetPassword ?? 'Установить пароль',
                    icon: Icons.lock_outline,
                    onTap: _showSetPasswordModal,
                  ),
          ),
          _buildDivider(),
          _buildRowItem(
            title: loc?.settingSshConfigIntegrationTitle ?? 'Интеграция с OpenSSH config',
            subtitle: loc?.settingSshConfigIntegrationSubtitle ??
                'Подсказывать серверы из системного файла ~/.ssh/config в окне быстрого подключения',
            action: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ClavisSecondaryButton(
                  label: (StorageService.currentLanguage == 'en')
                      ? 'Import servers'
                      : 'Импортировать серверы',
                  icon: Icons.download_rounded,
                  onTap: () async {
                    int count;
                    try {
                      count = await SshConfigService.importEntriesAsHosts();
                    } catch (_) {
                      if (!mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                        content: Text(StorageService.currentLanguage == 'en'
                            ? 'Import interrupted. Check saved servers and retry.'
                            : 'Импорт прерван. Проверьте сохранённые серверы и повторите.'),
                      ));
                      return;
                    }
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
                  },
                ),
                const SizedBox(width: ClavisTheme.space12),
                Switch(
                  value: _sshConfigIntegrationEnabled,
                  activeThumbColor: ClavisTheme.fg,
                  onChanged: (val) async {
                    setState(() => _sshConfigIntegrationEnabled = val);
                    await StorageService.saveSshConfigIntegrationEnabled(val);
                  },
                ),
              ],
            ),
          ),
          _buildDivider(),
          _buildRowItem(
            title: loc?.settingClearDataTitle ?? 'Очистить все данные',
            subtitle: loc?.settingClearDataSubtitle ?? 'Безвозвратно стереть все сохранённые хосты, ключи и настройки',
            action: ClavisSecondaryButton(
              label: loc?.btnClearData ?? 'Очистить данные',
              icon: Icons.delete_forever_outlined,
              onTap: _confirmClearAllData,
            ),
          ),
          _buildDivider(),
          // Trusted Servers (Known Hosts)
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        loc?.settingsTrustedHostsTitle ?? 'Доверенные серверы',
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: ClavisTheme.text1),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        loc?.settingsTrustedHostsSubtitle ?? 'Сохранённые отпечатки ключей серверов (Known Hosts)',
                        style: TextStyle(fontSize: 12, color: ClavisTheme.text3),
                      ),
                    ],
                  )),
                  if (_knownHosts.isNotEmpty)
                    ClavisSecondaryButton(
                      label: loc?.btnForgetAll ?? 'Очистить список',
                      icon: Icons.delete_sweep_outlined,
                      onTap: _confirmClearAllKnownHosts,
                    ),
                ],
              ),
              const SizedBox(height: 12),
              if (_knownHosts.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  alignment: Alignment.centerLeft,
                  child: Text(
                    loc?.settingsTrustedHostsEmpty ?? 'Список доверенных серверов пуст',
                    style: TextStyle(fontSize: 12, color: ClavisTheme.text3),
                  ),
                )
              else
                ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: _knownHosts.length,
                  separatorBuilder: (_, index) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final entry = _knownHosts.entries.elementAt(index);
                    final parts = entry.value.trim().split(RegExp(r'\s+'));
                    final keyType = parts.isNotEmpty ? parts[0] : 'ssh';
                    final fp = parts.length > 1 ? parts.sublist(1).join(' ') : entry.value;

                    return Container(
                      padding: const EdgeInsets.all(ClavisTheme.space12),
                      decoration: BoxDecoration(
                        color: ClavisTheme.surface2,
                        borderRadius: ClavisTheme.radiusSm,
                        border: Border.all(color: ClavisTheme.border),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.dns_outlined, size: 16, color: ClavisTheme.text2),
                          const SizedBox(width: ClavisTheme.space8),
                          Text(
                            entry.key,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: ClavisTheme.text1,
                              fontFamily: ClavisTheme.fontMono,
                            ),
                          ),
                          const SizedBox(width: ClavisTheme.space8),
                          ClavisBadge(text: keyType.toUpperCase()),
                          const SizedBox(width: ClavisTheme.space12),
                          Expanded(
                            child: Text(
                              fp,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                color: ClavisTheme.text3,
                                fontFamily: ClavisTheme.fontMono,
                              ),
                            ),
                          ),
                          const SizedBox(width: ClavisTheme.space12),
                          ClavisSecondaryButton(
                            label: loc?.btnForget ?? 'Забыть',
                            icon: Icons.delete_outline,
                            onTap: () async {
                              await KnownHostsService.forgetHost(entry.key);
                              await _loadKnownHosts();
                            },
                          ),
                        ],
                      ),
                    );
                  },
                ),
            ],
          ),
        ]);
      default:
        return _buildCard([
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: ClavisTheme.surface2,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: ClavisTheme.border),
                ),
                clipBehavior: Clip.antiAlias,
                child: SvgPicture.string(
                  ClavisVectors.iconSvg,
                  fit: BoxFit.contain,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Text('CLAVIS', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: ClavisTheme.text1, letterSpacing: 0.5)),
                        const SizedBox(width: 8),
                        ClavisBadge(text: 'v${UpdateService.currentDisplayVersion}'),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(loc?.aboutTagline ?? 'Бесплатный, локальный, твой.', style: TextStyle(fontSize: 12, color: ClavisTheme.text2)),
                  ],
                ),
              ),
            ],
          ),
          _buildDivider(),
          _buildRowItem(
            title: 'Автоматически проверять обновления',
            subtitle: 'Анонимный запрос манифеста версий. Данные серверов и ключи никогда не отправляются.',
            action: Switch(
              value: _autoCheckUpdates,
              activeThumbColor: ClavisTheme.fg,
              onChanged: (val) async {
                setState(() => _autoCheckUpdates = val);
                await StorageService.saveAutoCheckUpdates(val);
              },
            ),
          ),
          _buildDivider(),
          _buildRowItem(
            title: 'Проверка обновлений',
            subtitle: _updateStatusMessage ?? 'Нажмите, чтобы проверить наличие новых версий Clavis',
            action: _isCheckingUpdates
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: ClavisTheme.fg),
                  )
                : ClavisSecondaryButton(
                    label: 'Проверить',
                    icon: Icons.refresh_rounded,
                    onTap: _checkUpdateNow,
                  ),
          ),
          if (_availableUpdate != null) ...[
            _buildDivider(),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: ClavisTheme.surface2,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: ClavisTheme.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.system_update_rounded, size: 16, color: ClavisTheme.fg),
                      const SizedBox(width: 8),
                      Text(
                        'Доступно обновление v${_availableUpdate!.version}',
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: ClavisTheme.text1),
                      ),
                    ],
                  ),
                  if (_availableUpdate!.changelog.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      _availableUpdate!.changelog,
                      style: TextStyle(fontSize: 12, color: ClavisTheme.text2),
                    ),
                  ],
                  const SizedBox(height: 12),
                  ValueListenableBuilder<bool>(
                    valueListenable: UpdateService().isDownloadingNotifier,
                    builder: (context, isDownloading, _) {
                      if (isDownloading) {
                        return ValueListenableBuilder<double>(
                          valueListenable: UpdateService().downloadProgressNotifier,
                          builder: (context, progress, _) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                LinearProgressIndicator(
                                  value: progress > 0 ? progress : null,
                                  backgroundColor: ClavisTheme.surface3,
                                  color: ClavisTheme.fg,
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Загрузка обновления... ${(progress * 100).toInt()}%',
                                  style: TextStyle(fontSize: 11, color: ClavisTheme.text3),
                                ),
                              ],
                            );
                          },
                        );
                      }
                      return ClavisPrimaryButton(
                        label: 'Загрузить и установить',
                        icon: Icons.download_rounded,
                        onTap: () async {
                          final success = await UpdateService().downloadUpdate(_availableUpdate!);
                          if (!mounted) return;
                          if (success) {
                            await UpdateService().installUpdate();
                            if (!mounted) return;
                            final error = UpdateService().downloadErrorNotifier.value;
                            if (error != null) setState(() => _updateStatusMessage = error);
                          } else {
                            final err = UpdateService().downloadErrorNotifier.value;
                            setState(() {
                              _updateStatusMessage = err != null && err.isNotEmpty
                                  ? 'Ошибка загрузки: $err'
                                  : 'Не удалось загрузить обновление';
                            });
                          }
                        },
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        ]);
    }
  }

  Widget _buildCard(List<Widget> children) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: const BoxDecoration(
        color: ClavisTheme.surface1,
        borderRadius: ClavisTheme.radiusLg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
    );
  }

  Widget _buildRowItem({
    required String title,
    required String subtitle,
    required Widget action,
  }) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: ClavisTheme.text1)),
              const SizedBox(height: 2),
              Text(subtitle, style: TextStyle(fontSize: 12, color: ClavisTheme.text3)),
            ],
          ),
        ),
        const SizedBox(width: 16),
        action,
      ],
    );
  }

  Widget _buildDivider() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Container(
        height: 1,
        color: ClavisTheme.border.withValues(alpha: 0.5),
      ),
    );
  }

  Widget _buildSegmentButton({
    required String label,
    required bool isActive,
    required VoidCallback onTap,
  }) {
    return _SettingsSegmentButton(
      label: label,
      isActive: isActive,
      onTap: onTap,
    );
  }
}

class _SettingsSegmentButton extends StatefulWidget {
  final String label;
  final bool isActive;
  final VoidCallback onTap;

  const _SettingsSegmentButton({
    required this.label,
    required this.isActive,
    required this.onTap,
  });

  @override
  State<_SettingsSegmentButton> createState() => _SettingsSegmentButtonState();
}

class _SettingsSegmentButtonState extends State<_SettingsSegmentButton> {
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
          scale: _isPressed ? 0.98 : 1.0,
          duration: const Duration(milliseconds: 100),
          curve: Curves.easeOutCubic,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            curve: Curves.easeInOut,
            height: 28,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: widget.isActive
                  ? ClavisTheme.mix(19)
                  : (_isHovered ? ClavisTheme.surface2 : Colors.transparent),
              borderRadius: BorderRadius.circular(6),
            ),
            alignment: Alignment.center,
            child: Text(
              widget.label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: widget.isActive ? FontWeight.w600 : FontWeight.w400,
                color: widget.isActive
                    ? ClavisTheme.text1
                    : (_isHovered ? ClavisTheme.text1 : ClavisTheme.text3),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Backward compatibility dialog wrapper
class SettingsDialog extends StatelessWidget {
  final double fontSize;
  final String fontFamily;
  final ValueChanged<double> onFontSizeChanged;
  final ValueChanged<String> onFontFamilyChanged;
  final VoidCallback onClearAllData;

  const SettingsDialog({
    super.key,
    required this.fontSize,
    required this.fontFamily,
    required this.onFontSizeChanged,
    required this.onFontFamilyChanged,
    required this.onClearAllData,
  });

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: ClavisTheme.bg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: ClavisTheme.border),
      ),
      child: SizedBox(
        width: 640,
        height: 600,
        child: SettingsView(
          fontSize: fontSize,
          fontFamily: fontFamily,
          onFontSizeChanged: onFontSizeChanged,
          onFontFamilyChanged: onFontFamilyChanged,
          onClearAllData: onClearAllData,
          onClose: () => Navigator.of(context).pop(),
        ),
      ),
    );
  }
}
