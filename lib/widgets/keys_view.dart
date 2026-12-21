import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';
import '../models/ssh_key.dart';
import '../services/key_service.dart';
import '../services/storage_service.dart';
import '../theme/clavis_theme.dart';
import '../l10n/app_localizations.dart';
import '../l10n_fallback.dart';
import 'workspace_components.dart';

class KeysView extends StatefulWidget {
  const KeysView({super.key});

  @override
  State<KeysView> createState() => _KeysViewState();
}

class _KeysViewState extends State<KeysView> {
  List<SshKey> _keys = [];
  List<DiscoveredKey> _unimportedLocalKeys = [];
  bool _isLoading = true;
  String? _copiedKeyId;

  @override
  void initState() {
    super.initState();
    StorageService.keysCountNotifier.addListener(_onKeysCountChanged);
    _loadKeys();
  }

  @override
  void dispose() {
    StorageService.keysCountNotifier.removeListener(_onKeysCountChanged);
    super.dispose();
  }

  void _onKeysCountChanged() {
    if (!mounted) return;
    if (StorageService.keysCountNotifier.value == 0 && _keys.isNotEmpty) {
      setState(() => _keys = []);
    } else if (StorageService.keysCountNotifier.value != _keys.length) {
      _loadKeys();
    }
  }

  Future<void> _loadKeys() async {
    try {
      final keys = await StorageService.loadKeys();
      List<DiscoveredKey> unimported = [];
      try {
        final discovered = KeyService.discoverLocalSshKeysSync();
        final savedPrivateKeys = keys.map((k) => k.privateKey.trim()).toSet();
        unimported = discovered
            .where((dk) => !savedPrivateKeys.contains(dk.privateKey.trim()))
            .toList();
      } catch (_) {}

      if (mounted) {
        setState(() {
          _keys = keys;
          _unimportedLocalKeys = unimported;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _keys = [];
          _unimportedLocalKeys = [];
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _importDiscoveredLocalKeys() async {
    if (_unimportedLocalKeys.isEmpty) {
      final discovered = KeyService.discoverLocalSshKeysSync();
      if (discovered.isEmpty) {
        if (mounted) {
          final isEn = StorageService.currentLanguage == 'en';
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(isEn
                  ? 'No private SSH keys found in ~/.ssh'
                  : 'В папке ~/.ssh не найдено приватных SSH-ключей'),
              duration: const Duration(seconds: 3),
            ),
          );
        }
        return;
      }
      _unimportedLocalKeys = discovered;
    }

    final count = await KeyService.importDiscoveredKeys(_unimportedLocalKeys);
    await _loadKeys();
    if (mounted) {
      final isEn = StorageService.currentLanguage == 'en';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            count > 0
                ? (isEn ? 'Imported SSH keys: $count' : 'Импортировано SSH-ключей: $count')
                : (isEn ? 'All detected keys are already in Clavis' : 'Все найденные ключи уже добавлены в Clavis'),
          ),
          duration: const Duration(seconds: 3),
        ),
      );
    }
  }

  void _copyPublicKey(SshKey key) {
    Clipboard.setData(ClipboardData(text: key.publicKey));
    setState(() => _copiedKeyId = key.id);
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted && _copiedKeyId == key.id) {
        setState(() => _copiedKeyId = null);
      }
    });
  }

  void _confirmDeleteKey(SshKey key) {
    final confirmCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) {
          final loc = AppLocalizations.of(context);
          final word = (loc?.wordDelete ?? 'УДАЛИТЬ').toUpperCase();
          final input = confirmCtrl.text.trim().toUpperCase();
          final isConfirmed = input == 'УДАЛИТЬ' || input == 'DELETE';
          return Dialog(
            backgroundColor: ClavisTheme.surface1,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: ClavisTheme.border),
            ),
            child: Container(
              width: 420,
              padding: const EdgeInsets.all(20),
              child: SingleChildScrollView(child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    loc?.dialogDeleteKeyTitle ?? 'Удаление SSH-ключа',
                    style: const TextStyle(
                      color: ClavisTheme.text1,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    loc?.dialogDeleteKeyMsg(key.name) ??
                        'Вы действительно хотите удалить ключ «${key.name}»? Если ключ используется серверами, доступ по нему станет невозможен.',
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
                      onSubmitted: (val) async {
                        final submitted = val.trim().toUpperCase();
                        if (submitted == 'УДАЛИТЬ' || submitted == 'DELETE') {
                          Navigator.of(ctx).pop();
                          await StorageService.deleteKey(key.id);
                          await _loadKeys();
                        }
                      },
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      ClavisSecondaryButton(
                        label: loc?.btnCancel ?? 'Отмена',
                        onTap: () => Navigator.of(ctx).pop(),
                      ),
                      const SizedBox(width: ClavisTheme.space12),
                      ClavisPrimaryButton(
                        label: loc?.dialogDeleteKeyBtn ?? 'Удалить ключ',
                        onTap: isConfirmed
                            ? () async {
                                Navigator.of(ctx).pop();
                                await StorageService.deleteKey(key.id);
                                await _loadKeys();
                              }
                            : null,
                      ),
                    ],
                  ),
                ],
              )),
            ),
          );
        },
      ),
    );
  }

  void _showAddKeyDialog() {
    final nameCtrl = TextEditingController(text: 'id_ed25519_${_keys.length + 1}');
    final passphraseCtrl = TextEditingController();
    final customPubCtrl = TextEditingController();
    final customPrivCtrl = TextEditingController();
    String keyType = 'ed25519';
    bool isImportMode = false;
    bool isGenerating = false;
    String? error;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          final loc = AppLocalizations.of(context);
          Future<void> submitKey() async {
            if (isGenerating) return;
            final name = nameCtrl.text.trim();
            if (name.isEmpty) {
              setModalState(() => error = loc?.keyErrorNameRequired ?? 'Укажите имя ключа');
              return;
            }

            setModalState(() {
              isGenerating = true;
              error = null;
            });

            try {
              SshKey key;
              if (!isImportMode) {
                key = await KeyService.generateKey(
                  name: name,
                  type: keyType,
                  passphrase: passphraseCtrl.text.isNotEmpty ? passphraseCtrl.text : null,
                );
              } else {
                if (customPrivCtrl.text.trim().isEmpty) {
                  throw Exception(loc?.keyErrorPastePrivate ?? 'Вставьте приватный ключ');
                }
                String detectedType = keyType;
                if (customPrivCtrl.text.toUpperCase().contains('RSA')) {
                  detectedType = 'rsa';
                } else if (customPrivCtrl.text.toUpperCase().contains('ED25519')) {
                  detectedType = 'ed25519';
                }

                key = SshKey(
                  id: const Uuid().v4(),
                  name: name,
                  type: detectedType,
                  publicKey: customPubCtrl.text.trim().isEmpty
                      ? (loc?.keyPublicNotSpecified ?? 'Открытая часть не указана')
                      : customPubCtrl.text.trim(),
                  privateKey: customPrivCtrl.text.trim(),
                  passphrase: passphraseCtrl.text.isNotEmpty ? passphraseCtrl.text : null,
                );
              }

              await StorageService.addKey(key);
              if (ctx.mounted) {
                Navigator.of(ctx).pop();
              }
              _loadKeys();
            } catch (e) {
              setModalState(() {
                isGenerating = false;
                error = e.toString().replaceFirst('Exception: ', '');
              });
            }
          }

          return Dialog(
            backgroundColor: ClavisTheme.surface1,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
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
                      Text(
                        loc?.keyModalNewTitle ?? 'Новый SSH-ключ',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: ClavisTheme.text1,
                        ),
                      ),
                      const Spacer(),
                      MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          onTap: () => Navigator.of(ctx).pop(),
                          child: Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              color: ClavisTheme.surface2,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: ClavisTheme.border),
                            ),
                            child: Icon(Icons.close, size: 14, color: ClavisTheme.text2),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Mode Tabs
                  Container(
                    height: 32,
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      color: ClavisTheme.surface2,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: ClavisTheme.border),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: GestureDetector(
                            onTap: () => setModalState(() => isImportMode = false),
                            child: Container(
                              decoration: BoxDecoration(
                                color: !isImportMode ? ClavisTheme.surface3 : Colors.transparent,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                loc?.keyTabGenerate ?? 'Сгенерировать',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: !isImportMode ? FontWeight.w600 : FontWeight.w400,
                                  color: !isImportMode ? ClavisTheme.text1 : ClavisTheme.text3,
                                ),
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          child: GestureDetector(
                            onTap: () => setModalState(() => isImportMode = true),
                            child: Container(
                              decoration: BoxDecoration(
                                color: isImportMode ? ClavisTheme.surface3 : Colors.transparent,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                loc?.keyTabImport ?? 'Импортировать',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: isImportMode ? FontWeight.w600 : FontWeight.w400,
                                  color: isImportMode ? ClavisTheme.text1 : ClavisTheme.text3,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Name Field
                  Text(loc?.keyLabelName ?? 'Имя ключа', style: TextStyle(fontSize: 12, color: ClavisTheme.text3)),
                  const SizedBox(height: 4),
                  Container(
                    height: 32,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: ClavisTheme.surface2,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: ClavisTheme.border),
                    ),
                    alignment: Alignment.centerLeft,
                    child: TextField(
                      controller: nameCtrl,
                      cursorColor: ClavisTheme.fg,
                      textInputAction: TextInputAction.next,
                      style: const TextStyle(fontSize: 13, color: ClavisTheme.text1),
                      decoration: const InputDecoration(border: InputBorder.none, isDense: true),
                      onSubmitted: (_) => submitKey(),
                    ),
                  ),
                  const SizedBox(height: 12),

                  if (!isImportMode) ...[
                    // Type selector
                    Text(loc?.keyLabelAlgorithm ?? 'Алгоритм шифрования', style: TextStyle(fontSize: 12, color: ClavisTheme.text3)),
                    const SizedBox(height: 4),
                    Container(
                      height: 32,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        color: ClavisTheme.surface2,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: ClavisTheme.border),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          value: keyType,
                          borderRadius: BorderRadius.circular(8),
                          dropdownColor: ClavisTheme.surface2,
                          isExpanded: true,
                          icon: Icon(Icons.keyboard_arrow_down, size: 16, color: ClavisTheme.text2),
                          items: [
                            DropdownMenuItem(
                              value: 'ed25519',
                              child: Text(loc?.keyAlgorithmEd25519 ?? 'ED25519 (Рекомендуется, надёжный)', style: const TextStyle(color: ClavisTheme.text1, fontSize: 13)),
                            ),
                            DropdownMenuItem(
                              value: 'rsa',
                              child: Text(loc?.keyAlgorithmRsa ?? 'RSA 4096 (Классический совместимый)', style: const TextStyle(color: ClavisTheme.text1, fontSize: 13)),
                            ),
                          ],
                          onChanged: (val) {
                            if (val != null) setModalState(() => keyType = val);
                          },
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    Text(loc?.keyLabelPassphrase ?? 'Парольная фраза (необязательно)', style: TextStyle(fontSize: 12, color: ClavisTheme.text3)),
                    const SizedBox(height: 4),
                    Container(
                      height: 32,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        color: ClavisTheme.surface2,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: ClavisTheme.border),
                      ),
                      alignment: Alignment.centerLeft,
                      child: TextField(
                        controller: passphraseCtrl,
                        obscureText: true,
                        cursorColor: ClavisTheme.fg,
                        textInputAction: TextInputAction.done,
                        style: const TextStyle(fontSize: 13, color: ClavisTheme.text1),
                        decoration: InputDecoration(
                          border: InputBorder.none,
                          isDense: true,
                          hintText: loc?.keyHintPassphrase ?? 'Оставьте пустым для входа без пароля',
                          hintStyle: TextStyle(fontSize: 12, color: ClavisTheme.text3),
                        ),
                        onSubmitted: (_) => submitKey(),
                      ),
                    ),
                  ] else ...[
                    Text(loc?.keyPrivatePasteLabel ?? 'Приватный ключ (OpenSSH / PEM)', style: TextStyle(fontSize: 12, color: ClavisTheme.text3)),
                    const SizedBox(height: 4),
                    Container(
                      height: 80,
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: ClavisTheme.surface2,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: ClavisTheme.border),
                      ),
                      child: TextField(
                        controller: customPrivCtrl,
                        maxLines: null,
                        expands: true,
                        cursorColor: ClavisTheme.fg,
                        style: const TextStyle(fontSize: 11, color: ClavisTheme.text1, fontFamily: 'Consolas'),
                        decoration: InputDecoration(
                          border: InputBorder.none,
                          isDense: true,
                          hintText: '-----BEGIN OPENSSH PRIVATE KEY----- ...',
                          hintStyle: TextStyle(fontSize: 11, color: ClavisTheme.text3),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(loc?.keyLabelPublicKey ?? 'Публичный ключ (.pub)', style: TextStyle(fontSize: 12, color: ClavisTheme.text3)),
                    const SizedBox(height: 4),
                    Container(
                      height: 48,
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: ClavisTheme.surface2,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: ClavisTheme.border),
                      ),
                      child: TextField(
                        controller: customPubCtrl,
                        maxLines: null,
                        expands: true,
                        cursorColor: ClavisTheme.fg,
                        style: const TextStyle(fontSize: 11, color: ClavisTheme.text1, fontFamily: 'Consolas'),
                        decoration: InputDecoration(
                          border: InputBorder.none,
                          isDense: true,
                          hintText: 'ssh-ed25519 AAAAC3N... (${loc?.addHostLabelPassphrase.contains("optional") == true ? "optional" : "необязательно"})',
                          hintStyle: TextStyle(fontSize: 11, color: ClavisTheme.text3),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(loc?.keyLabelPassphrasePrompt ?? 'Парольная фраза ключа (если он зашифрован)', style: TextStyle(fontSize: 12, color: ClavisTheme.text3)),
                    const SizedBox(height: 4),
                    Container(
                      height: 32,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        color: ClavisTheme.surface2,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: ClavisTheme.border),
                      ),
                      alignment: Alignment.centerLeft,
                      child: TextField(
                        controller: passphraseCtrl,
                        obscureText: true,
                        cursorColor: ClavisTheme.fg,
                        textInputAction: TextInputAction.done,
                        style: const TextStyle(fontSize: 13, color: ClavisTheme.text1),
                        decoration: InputDecoration(
                          border: InputBorder.none,
                          isDense: true,
                          hintText: loc?.keyHintPassphraseOptional ?? 'Оставьте пустым, если ключ без пароля',
                          hintStyle: TextStyle(fontSize: 12, color: ClavisTheme.text3),
                        ),
                        onSubmitted: (_) => submitKey(),
                      ),
                    ),
                  ],

                  if (error != null) ...[
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        const Text('▲ ', style: TextStyle(color: ClavisTheme.text1, fontSize: 12)),
                        Expanded(
                          child: Text(
                            error!,
                            style: TextStyle(color: ClavisTheme.text2, fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                  ],

                  const SizedBox(height: 16),

                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      ClavisSecondaryButton(
                        label: loc?.btnCancel ?? 'Отмена',
                        onTap: () => Navigator.of(ctx).pop(),
                      ),
                      const SizedBox(width: ClavisTheme.space12),
                      ClavisPrimaryButton(
                        label: isGenerating
                            ? (loc?.keyBtnGenerating ?? 'Создание...')
                            : (isImportMode ? (loc?.keyBtnSave ?? 'Сохранить') : (loc?.keyBtnGenerate ?? 'Сгенерировать')),
                        onTap: isGenerating ? null : submitKey,
                      ),
                    ],
                  ),
                ],
              )),
            ),
          );
        },
      ),
    ).then((_) {
      nameCtrl.clear();
      passphraseCtrl.clear();
      customPubCtrl.clear();
      customPrivCtrl.clear();
      nameCtrl.dispose();
      passphraseCtrl.dispose();
      customPubCtrl.dispose();
      customPrivCtrl.dispose();
    });
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final headerTitle = loc?.keysHeaderTitle ?? 'SSH-Ключи';
    final btnCreate = loc?.keysBtnCreate ?? ClavisL10n.keysBtnCreate;
    final emptyTitle = loc?.keysEmptyTitle ?? ClavisL10n.keysEmptyTitle;
    final emptySubtitle = loc?.keysEmptySubtitle ?? ClavisL10n.keysEmptySubtitle;

    final isEn = StorageService.currentLanguage == 'en';
    return Container(
      color: ClavisTheme.bg,
      padding: const EdgeInsets.fromLTRB(22, 6, 22, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          WorkspaceHeader(headerTitle, actions: [
            if (_keys.isNotEmpty) ...[
              if (_unimportedLocalKeys.isEmpty) ...[
                ClavisSecondaryButton(label: isEn ? 'Import from ~/.ssh' : 'Импорт из ~/.ssh',
                  icon: Icons.download_rounded, onTap: _importDiscoveredLocalKeys),
                const SizedBox(width: 8),
              ],
              ClavisPrimaryButton(label: btnCreate, icon: Icons.add, onTap: _showAddKeyDialog),
            ],
          ]),

          if (_keys.isNotEmpty && _unimportedLocalKeys.isNotEmpty) ...[
            Container(
              margin: const EdgeInsets.only(bottom: ClavisTheme.space16),
              padding: const EdgeInsets.symmetric(horizontal: ClavisTheme.space16, vertical: ClavisTheme.space12),
              decoration: BoxDecoration(
                color: ClavisTheme.surface2,
                borderRadius: ClavisTheme.radiusSm,
                border: Border.all(color: ClavisTheme.border),
              ),
              child: Row(
                children: [
                  Icon(Icons.vpn_key_rounded, size: 16, color: ClavisTheme.fg),
                  const SizedBox(width: ClavisTheme.space12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isEn
                              ? 'Found ${_unimportedLocalKeys.length} key(s) on PC (~/.ssh)'
                              : 'Найдено ключей на ПК (~/.ssh): ${_unimportedLocalKeys.length}',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: ClavisTheme.text1,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _unimportedLocalKeys.map((k) => '${k.name} (${k.type.toUpperCase()})').join(', '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: ClavisTheme.text3,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: ClavisTheme.space12),
                  ClavisPrimaryButton(
                    label: isEn ? 'Import to Clavis' : 'Импортировать в Clavis',
                    icon: Icons.download_rounded,
                    onTap: _importDiscoveredLocalKeys,
                  ),
                ],
              ),
            ),
          ],

          // Key List
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: ClavisTheme.fg, strokeWidth: 2))
                : _keys.isEmpty
                    ? WorkspaceEmpty(
                        icon: Icons.vpn_key_outlined,
                        title: _unimportedLocalKeys.isEmpty ? emptyTitle
                            : (isEn ? 'SSH keys found in ~/.ssh' : 'Обнаружены ключи в ~/.ssh'),
                        description: _unimportedLocalKeys.isEmpty ? emptySubtitle
                            : _unimportedLocalKeys.map((k) => k.name).join(', '),
                        actions: [
                          if (_unimportedLocalKeys.isNotEmpty) ...[
                            ClavisPrimaryButton(
                              label: isEn ? 'Import from ~/.ssh (${_unimportedLocalKeys.length})'
                                  : 'Импорт из ~/.ssh (${_unimportedLocalKeys.length})',
                              icon: Icons.download_rounded, onTap: _importDiscoveredLocalKeys),
                            ClavisSecondaryButton(label: btnCreate, icon: Icons.add, onTap: _showAddKeyDialog),
                          ] else ...[
                            ClavisPrimaryButton(label: btnCreate, icon: Icons.add, onTap: _showAddKeyDialog),
                            ClavisSecondaryButton(label: isEn ? 'Import from ~/.ssh' : 'Импорт из ~/.ssh',
                              icon: Icons.download_rounded, onTap: _importDiscoveredLocalKeys),
                          ],
                        ],
                      )
                    : ListView.separated(
                        itemCount: _keys.length,
                        separatorBuilder: (_, _) => const Divider(height: 1, thickness: 0.5),
                        itemBuilder: (context, i) {
                          final key = _keys[i];
                          final isCopied = _copiedKeyId == key.id;

                          return SizedBox(
                            height: 56,
                            child: Row(
                              children: [
                                const Icon(Icons.vpn_key_outlined, size: 17, color: ClavisTheme.text2),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Flexible(child: Text(key.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: ClavisTheme.text1))),
                                          const SizedBox(width: 8),
                                          ClavisBadge(text: key.type.toUpperCase()),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        key.publicKey.isNotEmpty
                                            ? key.publicKey
                                            : (loc?.keyPrivateSaved ?? 'Приватный ключ сохранён'),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(fontSize: 11, color: ClavisTheme.text3, fontFamily: 'Consolas'),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 12),
                                ClavisSecondaryButton(
                                  label: isCopied
                                      ? (loc?.tunnelCopied ?? 'Скопировано')
                                      : (loc?.keyBtnCopyPublic ?? 'Публичный ключ'),
                                  icon: isCopied ? Icons.check : Icons.copy,
                                  onTap: () => _copyPublicKey(key),
                                ),
                                const SizedBox(width: 8),
                                MouseRegion(
                                  cursor: SystemMouseCursors.click,
                                  child: GestureDetector(
                                    onTap: () => _confirmDeleteKey(key),
                                    child: Container(
                                      width: 32,
                                      height: 32,
                                      decoration: BoxDecoration(
                                        color: Colors.transparent,
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Icon(Icons.delete_outline, size: 16, color: ClavisTheme.text2),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
