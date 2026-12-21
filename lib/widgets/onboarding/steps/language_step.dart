import 'package:flutter/material.dart';
import '../../../l10n/app_localizations.dart';
import '../../../theme/clavis_theme.dart';

class LanguageStepView extends StatelessWidget {
  final String currentLocale;
  final ValueChanged<String> onLocaleSelected;
  final VoidCallback onContinue;

  const LanguageStepView({
    super.key,
    required this.currentLocale,
    required this.onLocaleSelected,
    required this.onContinue,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isRu = currentLocale.startsWith('ru');

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.languageStepTitle,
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
          l10n.languageStepSubtitle,
          style: TextStyle(
            fontSize: 13,
            color: ClavisTheme.text2,
            fontFamily: ClavisTheme.fontFamily,
          ),
        ),
        const SizedBox(height: 18),

        // Language Option 1: Русский
        _LanguageCard(
          title: l10n.languageRussian,
          subtitle: 'Русский интерфейс',
          isSelected: isRu,
          onTap: () => onLocaleSelected('ru'),
        ),
        const SizedBox(height: ClavisTheme.space12),

        // Language Option 2: English
        _LanguageCard(
          title: l10n.languageEnglish,
          subtitle: 'English interface',
          isSelected: !isRu,
          onTap: () => onLocaleSelected('en'),
        ),
        const SizedBox(height: 18),

        // Action Row
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            ClavisPrimaryButton(
              label: l10n.btnContinue,
              onTap: onContinue,
            ),
          ],
        ),
      ],
    );
  }
}

class _LanguageCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool isSelected;
  final VoidCallback onTap;

  const _LanguageCard({
    required this.title,
    required this.subtitle,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: ClavisTheme.animDuration,
          curve: ClavisTheme.animCurve,
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(horizontal: ClavisTheme.space16, vertical: 8),
          decoration: BoxDecoration(
            color: isSelected ? ClavisTheme.surface3 : ClavisTheme.surface2,
            borderRadius: ClavisTheme.radiusSm,
            border: Border.all(
              color: isSelected ? ClavisTheme.fg : ClavisTheme.border,
              width: 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isSelected ? ClavisTheme.fg : ClavisTheme.border,
                    width: isSelected ? 2 : 1.5,
                  ),
                  color: Colors.transparent,
                ),
                child: isSelected
                    ? Center(
                        child: Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: ClavisTheme.fg,
                          ),
                        ),
                      )
                    : null,
              ),
              const SizedBox(width: ClavisTheme.space16),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: ClavisTheme.text1,
                        fontFamily: ClavisTheme.fontFamily,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 12,
                        color: ClavisTheme.text2,
                        fontFamily: ClavisTheme.fontFamily,
                      ),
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
}
