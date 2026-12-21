import 'package:flutter/material.dart';
import '../l10n/app_localizations.dart';
import '../theme/clavis_theme.dart';

class VaultCorruptedDialog extends StatefulWidget {
  final VoidCallback onResetConfirmed;

  const VaultCorruptedDialog({
    super.key,
    required this.onResetConfirmed,
  });

  static Future<void> show(
    BuildContext context, {
    required VoidCallback onResetConfirmed,
  }) async {
    return showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => VaultCorruptedDialog(onResetConfirmed: onResetConfirmed),
    );
  }

  @override
  State<VaultCorruptedDialog> createState() => _VaultCorruptedDialogState();
}

class _VaultCorruptedDialogState extends State<VaultCorruptedDialog> {
  final _controller = TextEditingController();
  bool _canReset = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onTextChanged(String text, String expectedWord) {
    final upper = text.trim().toUpperCase();
    final allowed =
        upper == expectedWord.toUpperCase() || upper == 'СБРОСИТЬ' || upper == 'RESET';
    if (allowed != _canReset) {
      setState(() => _canReset = allowed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final word = (loc?.wordReset ?? 'СБРОСИТЬ').toUpperCase();
    return PopScope(
      canPop: false,
      child: Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      child: Center(
        child: Container(
          width: 440,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: ClavisTheme.bg,
            borderRadius: ClavisTheme.radiusLg,
            border: Border.all(color: ClavisTheme.mix(15)),
          ),
          child: SingleChildScrollView(child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.error_outline, size: 20, color: ClavisTheme.text1),
                  const SizedBox(width: ClavisTheme.space8),
                  Text(
                    loc?.vaultCorruptedTitle ?? 'Данные повреждены',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: ClavisTheme.text1,
                      fontFamily: ClavisTheme.fontFamily,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: ClavisTheme.space12),
              Text(
                loc?.vaultCorruptedDesc ?? 'Не удалось проверить подлинность зашифрованных данных (ошибка MAC). Данные могли быть повреждены или изменены посторонней программой.',
                style: TextStyle(
                  fontSize: 13,
                  color: ClavisTheme.text2,
                  height: 1.4,
                  fontFamily: ClavisTheme.fontFamily,
                ),
              ),
              const SizedBox(height: ClavisTheme.space8),
              Text(
                loc?.vaultCorruptedPrompt(word) ?? 'Чтобы продолжить работу, необходимо сбросить хранилище. Для подтверждения сброса введите слово «$word»:',
                style: TextStyle(
                  fontSize: 12,
                  color: ClavisTheme.text3,
                  height: 1.4,
                  fontFamily: ClavisTheme.fontFamily,
                ),
              ),
              const SizedBox(height: ClavisTheme.space16),
              Container(
                height: ClavisTheme.controlHeight,
                padding: const EdgeInsets.symmetric(horizontal: ClavisTheme.space12),
                decoration: BoxDecoration(
                  color: ClavisTheme.surface1,
                  borderRadius: ClavisTheme.radiusSm,
                  border: Border.all(color: ClavisTheme.mix(12)),
                ),
                child: TextField(
                  controller: _controller,
                  onChanged: (t) => _onTextChanged(t, word),
                  style: const TextStyle(
                    color: ClavisTheme.text1,
                    fontSize: 13,
                    fontFamily: ClavisTheme.fontFamily,
                  ),
                  decoration: InputDecoration(
                    hintText: word,
                    hintStyle: TextStyle(color: ClavisTheme.text3, fontSize: 13),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 8),
                  ),
                ),
              ),
              const SizedBox(height: ClavisTheme.space24),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  ClavisPrimaryButton(
                    label: loc?.vaultCorruptedBtn ?? 'Сбросить хранилище',
                    icon: Icons.delete_forever_outlined,
                    onTap: _canReset
                        ? () {
                            Navigator.of(context).pop();
                            widget.onResetConfirmed();
                          }
                        : null,
                  ),
                ],
              ),
            ],
          )),
        ),
      ),
    ),
    );
  }
}
