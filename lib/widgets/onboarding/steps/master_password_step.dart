import 'package:flutter/material.dart';
import '../../../l10n/app_localizations.dart';
import '../../../services/auth_service.dart';
import '../../../theme/clavis_theme.dart';

class MasterPasswordStepView extends StatefulWidget {
  final VoidCallback onBack;
  final void Function(ProfileMode mode, String? password) onComplete;

  const MasterPasswordStepView({
    super.key,
    required this.onBack,
    required this.onComplete,
  });

  @override
  State<MasterPasswordStepView> createState() => _MasterPasswordStepViewState();
}

class _MasterPasswordStepViewState extends State<MasterPasswordStepView> {
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  final _passwordFocusNode = FocusNode();

  bool _obscurePassword = true;
  bool _obscureConfirm = true;
  bool _lossAcknowledged = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _passwordFocusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    _passwordController.clear();
    _confirmController.clear();
    _passwordController.dispose();
    _confirmController.dispose();
    _passwordFocusNode.dispose();
    super.dispose();
  }

  int _calculateStrength(String pass) {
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

    // Multi-word passphrase (Diceware style: 4+ words separated by spaces or hyphens)
    final words = pass.split(RegExp(r'[\s\-]+')).where((w) => w.length >= 3).toList();
    if (words.length >= 4 && pass.length >= 16) {
      if (score < 3) score = 3;
    }
    return score;
  }

  String? _getValidationReason(AppLocalizations l10n) {
    final pass = _passwordController.text;
    final confirm = _confirmController.text;

    if (pass.isEmpty) return null;
    if (pass.length < 8) return l10n.errorPasswordTooShort;
    if (_calculateStrength(pass) < 2) return l10n.errorPasswordTooWeak;
    if (confirm.isNotEmpty && pass != confirm) return l10n.errorPasswordsMismatch;
    if (confirm.isEmpty) return null;
    if (!_lossAcknowledged) return l10n.errorAcknowledgeRequired;
    return null;
  }

  bool _canSubmit() {
    final pass = _passwordController.text;
    final confirm = _confirmController.text;
    return pass.length >= 8 &&
        _calculateStrength(pass) >= 2 &&
        pass == confirm &&
        _lossAcknowledged;
  }

  void _showWithoutPasswordModal() {
    final l10n = AppLocalizations.of(context)!;
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: ClavisTheme.surface1,
        shape: RoundedRectangleBorder(
          borderRadius: ClavisTheme.radiusLg,
          side: BorderSide(color: ClavisTheme.border, width: 1),
        ),
        child: Container(
          width: 420,
          padding: const EdgeInsets.all(ClavisTheme.space24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.withoutPasswordDialogTitle,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: ClavisTheme.text1,
                  fontFamily: ClavisTheme.fontFamily,
                ),
              ),
              const SizedBox(height: ClavisTheme.space12),
              Text(
                l10n.withoutPasswordDialogBody,
                style: TextStyle(
                  fontSize: 13,
                  color: ClavisTheme.text2,
                  height: 1.4,
                  fontFamily: ClavisTheme.fontFamily,
                ),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: Wrap(
                  alignment: WrapAlignment.end,
                  spacing: ClavisTheme.space8,
                  runSpacing: ClavisTheme.space8,
                  children: [
                    ClavisSecondaryButton(
                      label: l10n.btnCancel,
                      onTap: () => Navigator.of(ctx).pop(),
                    ),
                    ClavisPrimaryButton(
                      label: l10n.btnConfirmWithoutPassword,
                      onTap: () {
                        Navigator.of(ctx).pop();
                        widget.onComplete(ProfileMode.noPassword, null);
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final strength = _calculateStrength(_passwordController.text);
    final reason = _getValidationReason(l10n);
    final canSubmit = _canSubmit();

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.masterPasswordStepTitle,
          style: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w600,
            color: ClavisTheme.text1,
            letterSpacing: -0.4,
            fontFamily: ClavisTheme.fontFamily,
          ),
        ),
        const SizedBox(height: ClavisTheme.space4),
        Text(
          l10n.masterPasswordStepSubtitle,
          style: TextStyle(
            fontSize: 13,
            color: ClavisTheme.text2,
            fontFamily: ClavisTheme.fontFamily,
          ),
        ),
        const SizedBox(height: ClavisTheme.space16),

        // Password field
        Text(l10n.passwordLabel, style: TextStyle(fontSize: 12, color: ClavisTheme.text3)),
        const SizedBox(height: ClavisTheme.space4),
        _buildPasswordField(
          controller: _passwordController,
          focusNode: _passwordFocusNode,
          hint: l10n.passwordHint,
          isObscured: _obscurePassword,
          onToggleObscure: () => setState(() => _obscurePassword = !_obscurePassword),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: ClavisTheme.space8),

        // Password strength meter
        _buildStrengthMeter(l10n, strength),
        const SizedBox(height: ClavisTheme.space12),

        // Confirm Password field
        Text(l10n.passwordRepeatLabel, style: TextStyle(fontSize: 12, color: ClavisTheme.text3)),
        const SizedBox(height: ClavisTheme.space4),
        _buildPasswordField(
          controller: _confirmController,
          hint: l10n.passwordHint,
          isObscured: _obscureConfirm,
          onToggleObscure: () => setState(() => _obscureConfirm = !_obscureConfirm),
          onChanged: (_) => setState(() {}),
        ),

        // Validation reason text if any
        if (reason != null) ...[
          const SizedBox(height: ClavisTheme.space8),
          Text(
            reason,
            style: TextStyle(
              fontSize: 12,
              color: ClavisTheme.mix(80),
              fontFamily: ClavisTheme.fontFamily,
            ),
          ),
        ],
        const SizedBox(height: ClavisTheme.space16),

        // Warning box
        Container(
          padding: const EdgeInsets.all(ClavisTheme.space12),
          decoration: BoxDecoration(
            color: ClavisTheme.surface2,
            borderRadius: ClavisTheme.radiusSm,
            border: Border.all(color: ClavisTheme.border),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('▲ ', style: TextStyle(color: ClavisTheme.text1, fontSize: 12)),
              Expanded(
                child: Text(
                  l10n.warningLossHeader,
                  style: TextStyle(
                    fontSize: 12,
                    color: ClavisTheme.text2,
                    height: 1.35,
                    fontFamily: ClavisTheme.fontFamily,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: ClavisTheme.space12),

        // Acknowledgment Checkbox
        MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: () => setState(() => _lossAcknowledged = !_lossAcknowledged),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  width: 16,
                  height: 16,
                  decoration: BoxDecoration(
                    color: _lossAcknowledged ? ClavisTheme.fg : ClavisTheme.surface2,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(
                      color: _lossAcknowledged ? ClavisTheme.fg : ClavisTheme.border,
                      width: 1,
                    ),
                  ),
                  child: _lossAcknowledged
                      ? const Icon(Icons.check, size: 12, color: ClavisTheme.bg)
                      : null,
                ),
                const SizedBox(width: ClavisTheme.space8),
                Expanded(
                  child: Text(
                    l10n.checkboxLossAcknowledge,
                    style: TextStyle(
                      fontSize: 12,
                      color: ClavisTheme.text1,
                      fontFamily: ClavisTheme.fontFamily,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),

        // Action Buttons Row
        SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: ClavisTheme.space8,
            runSpacing: ClavisTheme.space8,
            children: [
              // Left Tertiary: Назад
              ClavisTertiaryButton(
                label: l10n.btnBack,
                icon: Icons.arrow_back,
                onTap: widget.onBack,
              ),
              // Right group: Secondary "Без пароля" & Primary "Создать"
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ClavisSecondaryButton(
                    label: l10n.btnWithoutPassword,
                    onTap: _showWithoutPasswordModal,
                  ),
                  const SizedBox(width: ClavisTheme.space8),
                  Opacity(
                    opacity: canSubmit ? 1.0 : 0.4,
                    child: ClavisPrimaryButton(
                      label: l10n.btnCreate,
                      onTap: canSubmit
                          ? () => widget.onComplete(
                                ProfileMode.withPassword,
                                _passwordController.text,
                              )
                          : null,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPasswordField({
    required TextEditingController controller,
    FocusNode? focusNode,
    required String hint,
    required bool isObscured,
    required VoidCallback onToggleObscure,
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
              focusNode: focusNode,
              obscureText: isObscured,
              maxLength: 256,
              cursorColor: ClavisTheme.fg,
              textInputAction: textInputAction,
              onChanged: onChanged,
              onSubmitted: (_) {
                if (_canSubmit()) {
                  widget.onComplete(ProfileMode.withPassword, _passwordController.text);
                }
              },
              style: const TextStyle(
                color: ClavisTheme.text1,
                fontSize: 13,
                fontFamily: ClavisTheme.fontFamily,
              ),
              decoration: InputDecoration(
                border: InputBorder.none,
                isDense: true,
                counterText: '',
                hintText: hint,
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
              isObscured ? Icons.visibility_outlined : Icons.visibility_off_outlined,
              size: 16,
              color: ClavisTheme.text2,
            ),
            splashRadius: 14,
            onPressed: onToggleObscure,
          ),
        ],
      ),
    );
  }

  Widget _buildStrengthMeter(AppLocalizations l10n, int score) {
    String label = l10n.strengthTooShort;
    if (_passwordController.text.length >= 8) {
      switch (score) {
        case 1:
          label = l10n.strengthWeak;
          break;
        case 2:
          label = l10n.strengthFair;
          break;
        case 3:
          label = l10n.strengthGood;
          break;
        case 4:
          label = l10n.strengthStrong;
          break;
      }
    }

    return Row(
      children: [
        for (int i = 0; i < 4; i++) ...[
          Expanded(
            child: Container(
              height: 4,
              decoration: BoxDecoration(
                color: (i < score && _passwordController.text.length >= 8)
                    ? ClavisTheme.fg
                    : ClavisTheme.surface3,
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
            label,
            textAlign: TextAlign.right,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: ClavisTheme.text2,
              fontFamily: ClavisTheme.fontFamily,
            ),
          ),
        ),
      ],
    );
  }
}
