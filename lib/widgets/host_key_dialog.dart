import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../l10n/app_localizations.dart';
import '../services/known_hosts_service.dart';
import '../theme/clavis_theme.dart';

class HostKeyDialog extends StatefulWidget {
  final HostKeyPromptData data;

  const HostKeyDialog({super.key, required this.data});

  static Future<bool> show(BuildContext context, HostKeyPromptData data) async {
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => HostKeyDialog(data: data),
    );
    return result ?? false;
  }

  @override
  State<HostKeyDialog> createState() => _HostKeyDialogState();
}

class _HostKeyDialogState extends State<HostKeyDialog> {
  final TextEditingController _confirmController = TextEditingController();
  bool _copied = false;

  @override
  void dispose() {
    _confirmController.dispose();
    super.dispose();
  }

  void _copy(String text) {
    Clipboard.setData(ClipboardData(text: text));
    setState(() => _copied = true);
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final data = widget.data;

    if (data.isMismatch) {
      return _buildMismatchDialog(context, loc);
    }
    return _buildNewHostDialog(context, loc);
  }

  Widget _buildNewHostDialog(BuildContext context, AppLocalizations? loc) {
    final data = widget.data;
    final safeType = data.type
        .replaceAll(RegExp(r'[^a-zA-Z0-9._@-]'), '')
        .toUpperCase();
    final safeDisplayType = safeType.length > 24 ? safeType.substring(0, 24) : safeType;

    return Dialog(
      backgroundColor: ClavisTheme.surface1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(ClavisTheme.radiusCard),
        side: BorderSide(color: ClavisTheme.border),
      ),
      child: Container(
        width: 480,
        padding: const EdgeInsets.all(20),
        child: SingleChildScrollView(child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.security, size: 20, color: ClavisTheme.text1),
                const SizedBox(width: ClavisTheme.space8),
                Expanded(
                  child: Text(
                    loc?.hostKeyNewTitle ?? 'Новый сервер',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: ClavisTheme.text1,
                      fontFamily: ClavisTheme.fontFamily,
                    ),
                  ),
                ),
                const SizedBox(width: ClavisTheme.space8),
                ClavisBadge(text: safeDisplayType.isEmpty ? 'SSH' : safeDisplayType),
              ],
            ),
            const SizedBox(height: ClavisTheme.space12),

            Text(
              '${data.host}:${data.port}',
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: ClavisTheme.text1,
                fontFamily: ClavisTheme.fontMono,
              ),
            ),
            const SizedBox(height: ClavisTheme.space8),

            Text(
              loc?.hostKeyNewSubtitle ??
                  'Вы подключаетесь к этому серверу впервые. Проверьте отпечаток ключа перед продолжением:',
              style: TextStyle(
                fontSize: 13,
                color: ClavisTheme.text2,
                height: 1.4,
                fontFamily: ClavisTheme.fontFamily,
              ),
            ),
            const SizedBox(height: ClavisTheme.space12),

            // Fingerprint Box (large, monospace, selectable)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(ClavisTheme.space12),
              decoration: BoxDecoration(
                color: ClavisTheme.bg,
                borderRadius: BorderRadius.circular(ClavisTheme.radiusInput),
                border: Border.all(color: ClavisTheme.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'SHA256 (HEX):',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: ClavisTheme.text3,
                        ),
                      ),
                      InkWell(
                        onTap: () => _copy(data.fingerprintHex),
                        borderRadius: BorderRadius.circular(4),
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                _copied ? Icons.check : Icons.copy,
                                size: 12,
                                color: ClavisTheme.text2,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                _copied ? (loc?.tunnelCopied ?? 'Скопировано') : (loc?.btnCopy ?? 'Копировать'),
                                style: TextStyle(
                                  fontSize: 11,
                                  color: ClavisTheme.text2,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  SelectableText(
                    data.fingerprintHex,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: ClavisTheme.text1,
                      fontFamily: ClavisTheme.fontMono,
                      letterSpacing: 0.5,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: ClavisTheme.space24),

            // Actions: Primary "Доверять и подключиться", Tertiary "Отмена"
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                ClavisSecondaryButton(
                  label: loc?.btnCancel ?? 'Отмена',
                  onTap: () => Navigator.of(context).pop(false),
                ),
                const SizedBox(width: ClavisTheme.space12),
                ClavisPrimaryButton(
                  label: loc?.hostKeyBtnTrust ?? 'Доверять и подключиться',
                  icon: Icons.check,
                  onTap: () => Navigator.of(context).pop(true),
                ),
              ],
            ),
          ],
        )),
      ),
    );
  }

  Widget _buildMismatchDialog(BuildContext context, AppLocalizations? loc) {
    final data = widget.data;
    final acceptWord = (loc?.wordAccept ?? 'ПРИНЯТЬ').toUpperCase();
    final inputWord = _confirmController.text.trim().toUpperCase();
    final canAccept = inputWord == 'ПРИНЯТЬ' || inputWord == 'ACCEPT';

    return Dialog(
      backgroundColor: ClavisTheme.surface1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(ClavisTheme.radiusCard),
        side: BorderSide(color: ClavisTheme.mix(80)),
      ),
      child: Container(
        width: 520,
        padding: const EdgeInsets.all(20),
        child: SingleChildScrollView(child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.warning_amber_rounded, size: 22, color: ClavisTheme.text1),
                const SizedBox(width: ClavisTheme.space8),
                Expanded(
                  child: Text(
                    loc?.hostKeyMismatchTitle ?? 'ВНИМАНИЕ: отпечаток сервера изменился',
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
              '${data.host}:${data.port}',
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: ClavisTheme.text1,
                fontFamily: ClavisTheme.fontMono,
              ),
            ),
            const SizedBox(height: ClavisTheme.space8),

            Text(
              loc?.hostKeyMismatchWarning ??
                  'Возможна подмена сервера (Man-in-the-Middle атака). Если вы не переустанавливали сервер и не меняли ключи сами, не продолжайте.',
              style: TextStyle(
                fontSize: 13,
                color: ClavisTheme.text2,
                height: 1.4,
                fontFamily: ClavisTheme.fontFamily,
              ),
            ),
            const SizedBox(height: ClavisTheme.space16),

            // Old Fingerprint
            Text(
              loc?.hostKeyOldFingerprint ?? 'Предыдущий отпечаток:',
              style: TextStyle(fontSize: 11, color: ClavisTheme.text3, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 4),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: ClavisTheme.bg,
                borderRadius: BorderRadius.circular(ClavisTheme.radiusInput),
                border: Border.all(color: ClavisTheme.border),
              ),
              child: SelectableText(
                data.existingRecord ?? '—',
                style: TextStyle(
                  fontSize: 12,
                  color: ClavisTheme.text2,
                  fontFamily: ClavisTheme.fontMono,
                ),
              ),
            ),
            const SizedBox(height: ClavisTheme.space12),

            // New Fingerprint
            Text(
              loc?.hostKeyNewFingerprint ?? 'Новый полученный отпечаток:',
              style: TextStyle(fontSize: 11, color: ClavisTheme.text1, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 4),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: ClavisTheme.surface2,
                borderRadius: BorderRadius.circular(ClavisTheme.radiusInput),
                border: Border.all(color: ClavisTheme.border),
              ),
              child: SelectableText(
                '${data.type.replaceAll(RegExp(r'[\x00-\x1F\x7F-\x9F\u200E\u200F\u061C\u202A-\u202E\u2066-\u2069]'), '')} ${data.fingerprintHex}',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: ClavisTheme.text1,
                  fontFamily: ClavisTheme.fontMono,
                ),
              ),
            ),
            const SizedBox(height: ClavisTheme.space16),

            // Confirmation Word Input
            Text(
              loc?.hostKeyConfirmAcceptPrompt(acceptWord) ?? 'Для подтверждения введите слово «$acceptWord»:',
              style: TextStyle(fontSize: 12, color: ClavisTheme.text3),
            ),
            const SizedBox(height: 6),
            Container(
              height: ClavisTheme.controlHeight,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: ClavisTheme.surface2,
                borderRadius: BorderRadius.circular(ClavisTheme.radiusInput),
                border: Border.all(color: ClavisTheme.border),
              ),
              alignment: Alignment.centerLeft,
              child: TextField(
                controller: _confirmController,
                cursorColor: ClavisTheme.fg,
                style: const TextStyle(fontSize: 13, color: ClavisTheme.text1),
                decoration: InputDecoration(
                  border: InputBorder.none,
                  isDense: true,
                  hintText: acceptWord,
                  hintStyle: TextStyle(fontSize: 13, color: ClavisTheme.text3),
                ),
                onChanged: (_) => setState(() {}),
                onSubmitted: (val) {
                  final s = val.trim().toUpperCase();
                  if (s == 'ПРИНЯТЬ' || s == 'ACCEPT') {
                    Navigator.of(context).pop(true);
                  }
                },
              ),
            ),

            const SizedBox(height: ClavisTheme.space24),

            // Actions: Primary "Отмена", Secondary "Принять новый ключ"
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                ClavisPrimaryButton(
                  label: loc?.btnCancel ?? 'Отмена',
                  onTap: () => Navigator.of(context).pop(false),
                ),
                const SizedBox(width: ClavisTheme.space12),
                Opacity(
                  opacity: canAccept ? 1.0 : 0.4,
                  child: ClavisSecondaryButton(
                    label: loc?.hostKeyBtnAcceptNew ?? 'Принять новый ключ',
                    icon: Icons.check,
                    onTap: canAccept ? () => Navigator.of(context).pop(true) : null,
                  ),
                ),
              ],
            ),
          ],
        )),
      ),
    );
  }
}
