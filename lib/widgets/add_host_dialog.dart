import 'dart:async';
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import '../l10n/app_localizations.dart';
import '../models/ssh_host.dart';
import '../models/ssh_key.dart';
import '../services/host_dedup.dart';
import '../services/storage_service.dart';
import '../theme/clavis_theme.dart';

class AddHostDialog extends StatefulWidget {
  final Function(SshHost) onHostAdded;
  final Function(SshHost)? onOpenExistingHost;
  final SshHost? initialHost;

  const AddHostDialog({
    super.key,
    required this.onHostAdded,
    this.onOpenExistingHost,
    this.initialHost,
  });

  @override
  State<AddHostDialog> createState() => _AddHostDialogState();
}

class _AddHostDialogState extends State<AddHostDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _hostController = TextEditingController();
  final _portController = TextEditingController(text: '22');
  final _userController = TextEditingController(text: 'root');
  final _passwordController = TextEditingController();
  final _passphraseController = TextEditingController();
  final _groupController = TextEditingController(text: 'Default');
  final _privateKeyController = TextEditingController();

  SshAuthType _authType = SshAuthType.password;
  List<SshKey> _availableKeys = [];
  List<SshHost> _existingHosts = [];
  String? _selectedKeyId;

  Timer? _debounceTimer;
  DuplicateCheckResult _dupResult = DuplicateCheckResult.none;

  @override
  void initState() {
    super.initState();
    if (widget.initialHost != null) {
      final h = widget.initialHost!;
      _nameController.text = h.name;
      _hostController.text = h.host;
      _portController.text = h.port.toString();
      _userController.text = h.username;
      _authType = h.authType;
      if (h.password != null) _passwordController.text = h.password!;
      if (h.privateKey != null) _privateKeyController.text = h.privateKey!;
      if (h.passphrase != null) _passphraseController.text = h.passphrase!;
      _groupController.text = h.group;
    }

    _loadExistingData();

    _hostController.addListener(_onHostFieldChanged);
    _userController.addListener(_onHostFieldChanged);
    _portController.addListener(_onHostFieldChanged);
  }

  Future<void> _loadExistingData() async {
    try {
      final keys = await StorageService.loadKeys();
      final hosts = await StorageService.loadHosts();
      if (mounted) {
        setState(() {
          _existingHosts = hosts;
          _availableKeys = keys;
          if (widget.initialHost != null &&
              widget.initialHost!.privateKey != null &&
              widget.initialHost!.privateKey!.isNotEmpty) {
            final match = keys.where((k) => k.privateKey.trim() == widget.initialHost!.privateKey!.trim());
            if (match.isNotEmpty) {
              _selectedKeyId = match.first.id;
            } else {
              _selectedKeyId = 'custom';
            }
          } else if (keys.isNotEmpty && widget.initialHost == null) {
            _selectedKeyId = keys.first.id;
          }
        });
        _runDuplicateCheckImmediately();
      }
    } catch (_) {}
  }

  void _onHostFieldChanged() {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 300), () {
      if (mounted) {
        _runDuplicateCheckImmediately();
      }
    });
  }

  void _runDuplicateCheckImmediately() {
    final parsedPort = int.tryParse(_portController.text.trim()) ?? 22;
    final draft = HostDraft(
      id: widget.initialHost?.id,
      host: _hostController.text,
      username: _userController.text,
      port: parsedPort,
    );
    final result = checkDuplicate(
      _existingHosts,
      draft,
      ignoreHostId: widget.initialHost?.id,
    );
    setState(() {
      _dupResult = result;
    });
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _hostController.removeListener(_onHostFieldChanged);
    _userController.removeListener(_onHostFieldChanged);
    _portController.removeListener(_onHostFieldChanged);
    _nameController.dispose();
    _hostController.dispose();
    _portController.dispose();
    _userController.dispose();
    _passwordController.clear();
    _passwordController.dispose();
    _passphraseController.clear();
    _passphraseController.dispose();
    _groupController.dispose();
    _privateKeyController.clear();
    _privateKeyController.dispose();
    super.dispose();
  }

  void _submit() {
    _runDuplicateCheckImmediately();
    if (_dupResult.isExact) {
      return;
    }

    if (_formKey.currentState?.validate() ?? false) {
      String? keyContent;
      String? keyPassphrase;
      if (_authType == SshAuthType.privateKey) {
        if (_selectedKeyId != null && _selectedKeyId != 'custom') {
          final found = _availableKeys.firstWhere((k) => k.id == _selectedKeyId);
          keyContent = found.privateKey;
          keyPassphrase = _passphraseController.text.isNotEmpty
              ? _passphraseController.text
              : found.passphrase;
        } else {
          keyContent = _privateKeyController.text.trim();
          keyPassphrase = _passphraseController.text.isNotEmpty
              ? _passphraseController.text
              : null;
        }
      }

      final parsedPort = int.tryParse(_portController.text.trim()) ?? 22;
      final validatedPort = (parsedPort < 1 || parsedPort > 65535) ? 22 : parsedPort;

      final host = SshHost(
        id: widget.initialHost?.id ?? const Uuid().v4(),
        name: _nameController.text.trim().isEmpty
            ? _hostController.text.trim()
            : _nameController.text.trim(),
        host: _hostController.text.trim(),
        port: validatedPort,
        username: _userController.text.trim(),
        authType: _authType,
        password: _authType == SshAuthType.password && _passwordController.text.isNotEmpty
            ? _passwordController.text
            : null,
        privateKey: _authType == SshAuthType.privateKey ? keyContent : null,
        passphrase: _authType == SshAuthType.privateKey ? keyPassphrase : null,
        group: _groupController.text.trim().isEmpty ? 'Default' : _groupController.text.trim(),
      );

      widget.onHostAdded(host);
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final isEn = loc?.languageRussian != 'Русский';

    return Dialog(
      backgroundColor: ClavisTheme.surface1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: ClavisTheme.border),
      ),
      child: Container(
        width: 456,
        padding: const EdgeInsets.all(20),
        child: SingleChildScrollView(child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Row(
                children: [
                  Text(
                    widget.initialHost == null
                        ? (loc?.addHostTitleNew ?? 'Новое подключение')
                        : (loc?.addHostTitleEdit ?? 'Редактировать сервер'),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: ClavisTheme.text1,
                    ),
                  ),
                  const Spacer(),
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      onTap: () => Navigator.of(context).pop(),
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

              // Server Name & Group
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: _buildInputField(
                      controller: _nameController,
                      label: loc?.addHostLabelName ?? 'Метка сервера',
                      hint: 'My Server',
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: _buildInputField(
                      controller: _groupController,
                      label: isEn ? 'Group' : 'Группа',
                      hint: 'Production',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Host & Port
              Row(
                children: [
                  Expanded(
                    flex: 4,
                    child: _buildInputField(
                      controller: _hostController,
                      label: loc?.addHostLabelHost ?? 'IP-адрес или хост',
                      hint: '192.168.1.100',
                      isMono: true,
                      validator: (val) =>
                          (val == null || val.trim().isEmpty) ? (isEn ? 'Required field' : 'Обязательное поле') : null,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: _buildInputField(
                      controller: _portController,
                      label: loc?.addHostLabelPort ?? 'Порт',
                      hint: '22',
                      isMono: true,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Username & Auth Type Switcher
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: _buildInputField(
                      controller: _userController,
                      label: loc?.addHostLabelUser ?? 'Пользователь',
                      hint: 'root',
                      validator: (val) =>
                          (val == null || val.trim().isEmpty) ? (isEn ? 'Required field' : 'Обязательное поле') : null,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          loc?.addHostLabelAuth ?? 'Авторизация',
                          style: TextStyle(fontSize: 12, color: ClavisTheme.text3),
                        ),
                        const SizedBox(height: 4),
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
                                child: _AuthSegmentPill(
                                  label: loc?.addHostAuthPassword ?? 'Пароль',
                                  isSelected: _authType == SshAuthType.password,
                                  onTap: () => setState(() => _authType = SshAuthType.password),
                                ),
                              ),
                              Expanded(
                                child: _AuthSegmentPill(
                                  label: loc?.addHostAuthKey ?? 'SSH-ключ',
                                  isSelected: _authType == SshAuthType.privateKey,
                                  onTap: () => setState(() => _authType = SshAuthType.privateKey),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              if (_authType == SshAuthType.password)
                _buildInputField(
                  controller: _passwordController,
                  label: loc?.addHostLabelUserPassword ?? 'Пароль пользователя',
                  hint: '••••••••',
                  obscureText: true,
                )
              else ...[
                if (_availableKeys.isNotEmpty) ...[
                  Text(loc?.addHostLabelSavedKey ?? 'Сохранённый SSH-ключ', style: TextStyle(fontSize: 12, color: ClavisTheme.text3)),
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
                        value: _selectedKeyId,
                        borderRadius: BorderRadius.circular(8),
                        dropdownColor: ClavisTheme.surface2,
                        isExpanded: true,
                        icon: Icon(Icons.keyboard_arrow_down, size: 16, color: ClavisTheme.text2),
                        items: [
                          ..._availableKeys.map((k) => DropdownMenuItem(
                                value: k.id,
                                child: Text('${k.name} (${k.type.toUpperCase()})', style: const TextStyle(color: ClavisTheme.text1, fontSize: 13)),
                              )),
                          DropdownMenuItem(
                            value: 'custom',
                            child: Text(loc?.addHostCustomKey ?? 'Вставить ключ вручную...', style: TextStyle(color: ClavisTheme.text2, fontSize: 13)),
                          ),
                        ],
                        onChanged: (val) {
                          if (val != null) {
                            setState(() {
                              _selectedKeyId = val;
                              if (val != 'custom') {
                                final k = _availableKeys.firstWhere((x) => x.id == val);
                                _privateKeyController.text = k.privateKey;
                                if (k.passphrase != null && k.passphrase!.isNotEmpty) {
                                  _passphraseController.text = k.passphrase!;
                                } else {
                                  _passphraseController.clear();
                                }
                              } else {
                                _privateKeyController.clear();
                                _passphraseController.clear();
                              }
                            });
                          }
                        },
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],

                if (_availableKeys.isEmpty || _selectedKeyId == 'custom') ...[
                  _buildInputField(
                    controller: _privateKeyController,
                    label: loc?.addHostLabelPrivateKey ?? 'Приватный ключ (OpenSSH / PEM)',
                    hint: '-----BEGIN OPENSSH PRIVATE KEY----- ...',
                    isMono: true,
                  ),
                  const SizedBox(height: 12),
                ],

                _buildInputField(
                  controller: _passphraseController,
                  label: loc?.addHostLabelPassphrase ?? 'Парольная фраза ключа (необязательно)',
                  hint: '••••••••',
                  obscureText: true,
                ),
              ],

              // Duplicate Warnings / Errors
              if (_dupResult.isExact) ...[
                const SizedBox(height: ClavisTheme.space12),
                Container(
                  padding: const EdgeInsets.all(ClavisTheme.space12),
                  decoration: BoxDecoration(
                    color: ClavisTheme.surface2,
                    borderRadius: ClavisTheme.radiusSm,
                    border: Border.all(color: ClavisTheme.border),
                  ),
                  child: Row(
                    children: [
                      const Text('▲ ', style: TextStyle(color: ClavisTheme.text1, fontSize: 12)),
                      Expanded(
                        child: Text(
                          loc?.addHostDupExact(_dupResult.existingHost?.name ?? "") ??
                              'Такой хост уже есть: ${_dupResult.existingHost?.name ?? ""}',
                          style: const TextStyle(
                            color: ClavisTheme.text1,
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            fontFamily: ClavisTheme.fontFamily,
                          ),
                        ),
                      ),
                      const SizedBox(width: ClavisTheme.space12),
                      ClavisSecondaryButton(
                        label: loc?.addHostDupOpenExisting ?? 'Открыть его',
                        onTap: () {
                          Navigator.of(context).pop();
                          if (_dupResult.existingHost != null) {
                            widget.onOpenExistingHost?.call(_dupResult.existingHost!);
                          }
                        },
                      ),
                    ],
                  ),
                ),
              ] else if (_dupResult.isSameAddressOtherUser) ...[
                const SizedBox(height: ClavisTheme.space12),
                Container(
                  padding: const EdgeInsets.all(ClavisTheme.space12),
                  decoration: BoxDecoration(
                    color: ClavisTheme.surface2,
                    borderRadius: ClavisTheme.radiusSm,
                    border: Border.all(color: ClavisTheme.border),
                  ),
                  child: Row(
                    children: [
                      const Text('▲ ', style: TextStyle(color: ClavisTheme.text1, fontSize: 12)),
                      Expanded(
                        child: Text(
                          loc?.addHostDupSameAddress(_dupResult.existingHost?.username ?? "") ??
                              'На этом сервере уже есть пользователь ${_dupResult.existingHost?.username ?? ""}. Добавить ещё одного?',
                          style: TextStyle(
                            color: ClavisTheme.text2,
                            fontSize: 12,
                            height: 1.35,
                            fontFamily: ClavisTheme.fontFamily,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 18),

              // Action Buttons
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  ClavisSecondaryButton(
                    label: loc?.btnCancel ?? 'Отмена',
                    onTap: () => Navigator.of(context).pop(),
                  ),
                  const SizedBox(width: ClavisTheme.space12),
                  Opacity(
                    opacity: _dupResult.isExact ? 0.4 : 1.0,
                    child: ClavisPrimaryButton(
                      label: loc?.btnSave ?? 'Сохранить',
                      onTap: _dupResult.isExact ? null : _submit,
                    ),
                  ),
                ],
              ),
            ],
          ),
        )),
      ),
    );
  }

  Widget _buildInputField({
    required TextEditingController controller,
    required String label,
    required String hint,
    bool obscureText = false,
    bool isMono = false,
    String? Function(String?)? validator,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            color: ClavisTheme.text3,
          ),
        ),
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
          child: TextFormField(
            controller: controller,
            obscureText: obscureText,
            validator: validator,
            cursorColor: ClavisTheme.fg,
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => _submit(),
            style: TextStyle(
              fontSize: 13,
              color: ClavisTheme.text1,
              fontFamily: isMono ? 'Consolas' : 'Segoe UI',
            ),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: TextStyle(
                fontSize: 12,
                color: ClavisTheme.text3,
              ),
              border: InputBorder.none,
              isDense: true,
            ),
          ),
        ),
      ],
    );
  }
}

class _AuthSegmentPill extends StatefulWidget {
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  const _AuthSegmentPill({
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  @override
  State<_AuthSegmentPill> createState() => _AuthSegmentPillState();
}

class _AuthSegmentPillState extends State<_AuthSegmentPill> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: ClavisTheme.animDuration,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: widget.isSelected
                ? ClavisTheme.surface3
                : (_isHovered ? ClavisTheme.surface2 : Colors.transparent),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            widget.label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: widget.isSelected ? FontWeight.w600 : FontWeight.w400,
              color: widget.isSelected
                  ? ClavisTheme.text1
                  : (_isHovered ? ClavisTheme.text1 : ClavisTheme.text3),
            ),
          ),
        ),
      ),
    );
  }
}
