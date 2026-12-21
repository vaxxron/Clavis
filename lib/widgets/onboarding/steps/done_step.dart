import 'package:flutter/material.dart';
import '../../../l10n/app_localizations.dart';
import '../../../theme/clavis_theme.dart';

class DoneStepView extends StatelessWidget {
  final VoidCallback onBack;
  final VoidCallback onAddServer;
  final VoidCallback onSkip;

  const DoneStepView({
    super.key,
    required this.onBack,
    required this.onAddServer,
    required this.onSkip,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.doneStepTitle,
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
          l10n.doneStepSubtitle,
          style: TextStyle(
            fontSize: 13,
            color: ClavisTheme.text2,
            fontFamily: ClavisTheme.fontFamily,
          ),
        ),
        const SizedBox(height: 18),

        // Action Buttons: Secondary "Пропустить" and Primary "Добавить первый сервер"
        SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.end,
            spacing: ClavisTheme.space8,
            runSpacing: ClavisTheme.space8,
            children: [
              ClavisSecondaryButton(
                label: l10n.btnSkip,
                onTap: onSkip,
              ),
              ClavisPrimaryButton(
                label: l10n.btnAddFirstServer,
                icon: Icons.add,
                onTap: onAddServer,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
