import 'package:flutter/material.dart';
import '../l10n/app_localizations.dart';
import '../services/auth_service.dart';
import '../theme/clavis_theme.dart';

class LegacyMigrationScreen extends StatefulWidget {
  final VoidCallback onMigrated;

  const LegacyMigrationScreen({
    super.key,
    required this.onMigrated,
  });

  @override
  State<LegacyMigrationScreen> createState() => _LegacyMigrationScreenState();
}

class _LegacyMigrationScreenState extends State<LegacyMigrationScreen> {
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();

  bool _isObscured = true;
  bool _isSaving = false;
  String? _errorMessage;

  @override
  void dispose() {
    _passwordController.clear();
    _confirmController.clear();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _submitWithPassword() async {
    final loc = AppLocalizations.of(context);
    final pass = _passwordController.text;
    final confirm = _confirmController.text;

    if (pass.length < 8) {
      setState(() => _errorMessage = loc?.migrationErrLength ?? 'Пароль должен содержать не менее 8 символов');
      return;
    }
    if (pass != confirm) {
      setState(() => _errorMessage = loc?.migrationErrMismatch ?? 'Пароли не совпадают');
      return;
    }

    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    try {
      await AuthServiceImpl.instance.migrateLegacyProfile(
        mode: ProfileMode.withPassword,
        password: pass,
      );
      _passwordController.clear();
      _confirmController.clear();
      widget.onMigrated();
    } catch (e) {
      if (mounted) {
        setState(() {
          _isSaving = false;
          _errorMessage = loc?.migrationErrUpdate ?? 'Ошибка обновления профиля';
        });
      }
    }
  }

  Future<void> _submitNoPassword() async {
    final loc = AppLocalizations.of(context);
    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    try {
      _passwordController.clear();
      _confirmController.clear();
      await AuthServiceImpl.instance.migrateLegacyProfile(
        mode: ProfileMode.noPassword,
      );
      widget.onMigrated();
    } catch (e) {
      if (mounted) {
        setState(() {
          _isSaving = false;
          _errorMessage = loc?.migrationErrUpdate ?? 'Ошибка обновления профиля';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    return Scaffold(
      backgroundColor: ClavisTheme.bg,
      body: Center(
        child: Container(
          width: 480,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: ClavisTheme.surface1,
            borderRadius: ClavisTheme.radiusLg,
            border: Border.all(color: ClavisTheme.mix(12)),
          ),
          child: SingleChildScrollView(child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.security, size: 22, color: ClavisTheme.text1),
                  const SizedBox(width: ClavisTheme.space12),
                  Expanded(
                    child: Text(
                      loc?.migrationTitle ?? 'Нужно задать мастер-пароль заново',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: ClavisTheme.text1,
                        fontFamily: ClavisTheme.fontFamily,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: ClavisTheme.space12),
              Text(
                loc?.migrationDesc ?? 'В новой версии CLAVIS реализовано настоящее сквозное шифрование хранилища (Argon2id + AES-256-GCM). Ваши серверы, ключи и история сохранены, но мастер-пароль необходимо установить заново.',
                style: TextStyle(
                  fontSize: 13,
                  color: ClavisTheme.text2,
                  height: 1.4,
                  fontFamily: ClavisTheme.fontFamily,
                ),
              ),
              const SizedBox(height: ClavisTheme.space16),

              // Password field
              Container(
                height: ClavisTheme.controlHeight,
                padding: const EdgeInsets.symmetric(horizontal: ClavisTheme.space12),
                decoration: BoxDecoration(
                  color: ClavisTheme.surface2,
                  borderRadius: ClavisTheme.radiusSm,
                  border: Border.all(color: ClavisTheme.mix(15)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _passwordController,
                        obscureText: _isObscured,
                        autocorrect: false,
                        enableSuggestions: false,
                        maxLength: 256,
                        style: const TextStyle(
                          color: ClavisTheme.text1,
                          fontSize: 13,
                          fontFamily: ClavisTheme.fontFamily,
                        ),
                        decoration: InputDecoration(
                          hintText: loc?.migrationNewPasswordHint ?? 'Новый мастер-пароль (от 8 символов)',
                          hintStyle: TextStyle(color: ClavisTheme.text3, fontSize: 13),
                          border: InputBorder.none,
                          isDense: true,
                          counterText: '',
                        ),
                      ),
                    ),
                    IconButton(
                      icon: Icon(
                        _isObscured ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                        size: 16,
                        color: ClavisTheme.text2,
                      ),
                      splashRadius: 14,
                      onPressed: () => setState(() => _isObscured = !_isObscured),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: ClavisTheme.space8),

              // Confirm password field
              Container(
                height: ClavisTheme.controlHeight,
                padding: const EdgeInsets.symmetric(horizontal: ClavisTheme.space12),
                decoration: BoxDecoration(
                  color: ClavisTheme.surface2,
                  borderRadius: ClavisTheme.radiusSm,
                  border: Border.all(color: ClavisTheme.mix(15)),
                ),
                child: TextField(
                  controller: _confirmController,
                  obscureText: _isObscured,
                  autocorrect: false,
                  enableSuggestions: false,
                  maxLength: 256,
                  style: const TextStyle(
                    color: ClavisTheme.text1,
                    fontSize: 13,
                    fontFamily: ClavisTheme.fontFamily,
                  ),
                  decoration: InputDecoration(
                    hintText: loc?.migrationConfirmPasswordHint ?? 'Повторите мастер-пароль',
                    hintStyle: TextStyle(color: ClavisTheme.text3, fontSize: 13),
                    border: InputBorder.none,
                    isDense: true,
                    counterText: '',
                  ),
                ),
              ),

              if (_errorMessage != null) ...[
                const SizedBox(height: ClavisTheme.space8),
                Text(
                  _errorMessage!,
                  style: TextStyle(
                    fontSize: 12,
                    color: ClavisTheme.text2,
                    fontFamily: ClavisTheme.fontFamily,
                  ),
                ),
              ],

              const SizedBox(height: ClavisTheme.space24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  ClavisSecondaryButton(
                    label: loc?.migrationBtnNoPassword ?? 'Использовать без пароля',
                    onTap: _isSaving ? null : _submitNoPassword,
                  ),
                  ClavisPrimaryButton(
                    label: _isSaving ? '...' : (loc?.migrationBtnSave ?? 'Сохранить и войти'),
                    icon: Icons.check,
                    onTap: _isSaving ? null : _submitWithPassword,
                  ),
                ],
              ),
            ],
          )),
        ),
      ),
    );
  }
}
