import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:xterm/xterm.dart';
import '../l10n/app_localizations.dart';
import '../models/panel_config.dart';
import '../services/aapanel_parser.dart';
import '../services/ssh_service.dart';
import '../services/storage_service.dart';
import '../theme/clavis_theme.dart';

class TerminalSessionView extends StatefulWidget {
  final SshSession session;
  final VoidCallback onClose;
  final double fontSize;
  final String fontFamily;
  final VoidCallback? onOpenPanel;

  const TerminalSessionView({
    super.key,
    required this.session,
    required this.onClose,
    this.fontSize = 14.0,
    this.fontFamily = 'Consolas',
    this.onOpenPanel,
  });

  @override
  State<TerminalSessionView> createState() => _TerminalSessionViewState();
}

class _TerminalSessionViewState extends State<TerminalSessionView> {
  late final FocusNode _focusNode;
  late final TerminalController _terminalController;

  // In-memory rolling buffer for sniffing aaPanel output (max 4000 chars, never logged/written to disk)
  String _outputBuffer = '';
  final Set<String> _dismissedSignatures = {};
  ParsedPanel? _detectedPanel;
  bool _isBannerSuccess = false;
  Timer? _bannerTimer;

  static final _clavisTerminalTheme = TerminalTheme(
    cursor: ClavisTheme.fg,
    selection: ClavisTheme.fg.withValues(alpha: 0.28),
    foreground: ClavisTheme.fg,
    background: ClavisTheme.bg,
    black: ClavisTheme.bg,
    white: ClavisTheme.fg,
    red: ClavisTheme.mix(85),
    green: ClavisTheme.mix(75),
    yellow: ClavisTheme.mix(70),
    blue: ClavisTheme.mix(60),
    magenta: ClavisTheme.mix(65),
    cyan: ClavisTheme.mix(80),
    brightBlack: ClavisTheme.mix(50), // --text-3 / muted
    brightRed: ClavisTheme.mix(90),
    brightGreen: ClavisTheme.mix(80),
    brightYellow: ClavisTheme.mix(75),
    brightBlue: ClavisTheme.mix(65),
    brightMagenta: ClavisTheme.mix(70),
    brightCyan: ClavisTheme.mix(85),
    brightWhite: ClavisTheme.fg,
    searchHitBackground: ClavisTheme.fg.withValues(alpha: 0.22),
    searchHitBackgroundCurrent: ClavisTheme.fg.withValues(alpha: 0.45),
    searchHitForeground: ClavisTheme.fg,
  );

  @override
  void initState() {
    super.initState();
    _focusNode = FocusNode(debugLabel: 'TerminalFocusNode');
    _terminalController = TerminalController();

    widget.session.addListener(_onStateChanged);
    widget.session.addOutputListener(_onSessionOutput);

    if (widget.session.state == SshSessionState.disconnected) {
      widget.session.connect();
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _focusNode.requestFocus();
      }
    });
  }

  void _onStateChanged(SshSessionState _) {
    if (mounted) setState(() {});
  }

  Timer? _panelScan;

  void _onSessionOutput(String chunk) {
    const limit = 4000;
    if (chunk.length >= limit) {
      _outputBuffer = chunk.substring(chunk.length - limit);
    } else {
      final overflow = _outputBuffer.length + chunk.length - limit;
      if (overflow > 0) _outputBuffer = _outputBuffer.substring(overflow);
      _outputBuffer += chunk;
    }
    // Scan a bounded window once per burst, including the final packet.
    _panelScan ??= Timer(const Duration(milliseconds: 120), _scanPanelOutput);
  }

  void _scanPanelOutput() {
    _panelScan = null;
    if (!mounted) return;
    // Fast pre-check before regex parsing
    final lowerBuf = _outputBuffer.toLowerCase();
    if (!lowerBuf.contains('http') ||
        (!lowerBuf.contains('username') &&
            !lowerBuf.contains('password') &&
            !lowerBuf.contains('логин') &&
            !lowerBuf.contains('пароль') &&
            !lowerBuf.contains('aapanel') &&
            !lowerBuf.contains('bt-panel') &&
            !lowerBuf.contains('用户名') &&
            !lowerBuf.contains('密码'))) {
      return;
    }

    // Try parsing aaPanel output
    final parsed = parseAaPanelOutput(_outputBuffer);
    // Sniff triggers ONLY if both panel address AND (username OR password) are found
    if (parsed != null && (parsed.username != null || parsed.password != null)) {
      final sig = '${parsed.scheme}_${parsed.port}_${parsed.entryPath}';
      if (!_dismissedSignatures.contains(sig)) {
        // Clear buffer immediately upon detection
        _outputBuffer = '';
        _bannerTimer?.cancel();
        _bannerTimer = Timer(const Duration(seconds: 15), () {
          if (mounted) {
            setState(() {
              _detectedPanel = null;
              _isBannerSuccess = false;
            });
          }
        });

        if (mounted) {
          setState(() {
            _detectedPanel = parsed;
            _isBannerSuccess = false;
          });
        }
      }
    }
  }

  static String _sanitizePasteText(String raw) {
    return raw
        .replaceAll('\x1b[200~', '')
        .replaceAll('\x1b[201~', '')
        .replaceAll('\x9b200~', '')
        .replaceAll('\x9b201~', '')
        .replaceAll(
          RegExp(
            r'[\x00-\x08\x0B\x0C\x0E-\x1F\x7F-\x9F\u200E\u200F\u061C\u2028\u2029\u202A-\u202E\u2066-\u2069]',
          ),
          '',
        );
  }

  Future<void> _handleSafePaste() async {
    final data = await Clipboard.getData('text/plain');
    final raw = data?.text;
    if (raw == null || raw.isEmpty || !mounted) return;

    final sanitized = _sanitizePasteText(raw);
    if (sanitized.isEmpty) return;

    if (sanitized.contains('\n') || sanitized.contains('\r')) {
      final lineCount = sanitized.split(RegExp(r'\r\n|\r|\n')).length;
      final isEn = StorageService.currentLanguage == 'en';
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: ClavisTheme.surface1,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(ClavisTheme.radiusCard),
            side: BorderSide(color: ClavisTheme.border),
          ),
          title: Text(
            isEn ? 'Confirm multi-line paste' : 'Подтвердите многострочную вставку',
            style: const TextStyle(color: ClavisTheme.text1, fontSize: 15, fontWeight: FontWeight.w600),
          ),
          content: Text(
            isEn
                ? 'Clipboard contains $lineCount lines. Pasting may execute commands immediately in the remote shell.'
                : 'Буфер обмена содержит $lineCount строк. Вставка может немедленно выполнить команды в удалённой консоли.',
            style: TextStyle(color: ClavisTheme.text2, fontSize: 13),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(isEn ? 'Cancel' : 'Отмена', style: TextStyle(color: ClavisTheme.text2)),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(isEn ? 'Paste' : 'Вставить', style: const TextStyle(color: ClavisTheme.fg, fontWeight: FontWeight.w600)),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }

    widget.session.terminal.paste(sanitized);
  }

  void _dismissBanner() {
    final detected = _detectedPanel;
    if (detected != null) {
      _dismissedSignatures.add(
        '${detected.scheme}_${detected.port}_${detected.entryPath}',
      );
    }
    _bannerTimer?.cancel();
    if (mounted) {
      setState(() {
        _detectedPanel = null;
        _isBannerSuccess = false;
      });
    }
  }

  Future<void> _confirmAddPanel() async {
    final detected = _detectedPanel;
    if (detected == null) return;

    final host = widget.session.host;
    final existing = await StorageService.loadPanelConfig(host.id);

    if (!mounted) return;

    if (existing != null) {
      final shouldUpdate = await showDialog<bool>(
        context: context,
        builder: (ctx) {
          final loc = AppLocalizations.of(ctx);
          return Dialog(
            backgroundColor: ClavisTheme.surface1,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(ClavisTheme.radiusCard),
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
                    loc?.terminalSniffUpdateTitle ?? 'Обновить данные панели?',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: ClavisTheme.text1,
                      fontFamily: ClavisTheme.fontFamily,
                    ),
                  ),
                  const SizedBox(height: ClavisTheme.space12),
                  Text(
                    loc?.terminalSniffUpdateMsg(host.name, existing.scheme, existing.remotePort) ??
                        'Для сервера «${host.name}» уже настроена aaPanel (${existing.scheme}://:${existing.remotePort}). Обновить параметры на найденные?',
                    style: TextStyle(
                      fontSize: 13,
                      color: ClavisTheme.text2,
                      fontFamily: ClavisTheme.fontFamily,
                      height: 1.4,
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
                      ClavisPrimaryButton(
                        label: loc?.btnChange ?? 'Обновить',
                        onTap: () => Navigator.of(ctx).pop(true),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      );

      if (shouldUpdate != true || !mounted) return;
    }

    final newConfig = PanelConfig(
      hostId: host.id,
      scheme: detected.scheme,
      remotePort: detected.port,
      entryPath: detected.entryPath,
      username: detected.username,
      password: detected.password,
    );

    await StorageService.savePanelConfig(newConfig);

    if (mounted) {
      setState(() {
        _isBannerSuccess = true;
      });
      _bannerTimer?.cancel();
      _bannerTimer = Timer(const Duration(seconds: 15), () {
        if (mounted) {
          setState(() {
            _detectedPanel = null;
            _isBannerSuccess = false;
          });
        }
      });
    }
  }

  @override
  void didUpdateWidget(TerminalSessionView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.session != oldWidget.session) {
      _panelScan?.cancel();
      _panelScan = null;
      oldWidget.session.removeListener(_onStateChanged);
      oldWidget.session.removeOutputListener(_onSessionOutput);
      widget.session.addListener(_onStateChanged);
      widget.session.addOutputListener(_onSessionOutput);
      _outputBuffer = '';
      _detectedPanel = null;
      _isBannerSuccess = false;
      _bannerTimer?.cancel();

      if (widget.session.state == SshSessionState.disconnected) {
        widget.session.connect();
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _focusNode.requestFocus();
        }
      });
    }
  }

  @override
  void dispose() {
    _panelScan?.cancel();
    _bannerTimer?.cancel();
    widget.session.removeListener(_onStateChanged);
    widget.session.removeOutputListener(_onSessionOutput);
    _focusNode.dispose();
    _terminalController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    final endpoint = '${session.host.username}@${session.host.host}:${session.host.port}';
    return Container(
      color: ClavisTheme.bg,
      child: Column(
        children: [
          // Real Terminal Widget (clean full height, direct hardware keyboard events)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 8, 12, 4),
              child: Actions(
                actions: <Type, Action<Intent>>{
                  PasteTextIntent: CallbackAction<PasteTextIntent>(
                    onInvoke: (intent) {
                      _handleSafePaste();
                      return null;
                    },
                  ),
                },
                child: TerminalView(
                  session.terminal,
                  controller: _terminalController,
                  focusNode: _focusNode,
                  hardwareKeyboardOnly: true,
                  autofocus: true,
                  alwaysShowCursor: true,
                  cursorType: TerminalCursorType.block,
                  theme: _clavisTerminalTheme,
                  shortcuts: {
                    const SingleActivator(LogicalKeyboardKey.keyC, control: true, shift: true):
                        CopySelectionTextIntent.copy,
                    const SingleActivator(LogicalKeyboardKey.keyV, control: true, shift: true):
                        const PasteTextIntent(SelectionChangedCause.keyboard),
                    const SingleActivator(LogicalKeyboardKey.keyV, control: true):
                        const PasteTextIntent(SelectionChangedCause.keyboard),
                    const SingleActivator(LogicalKeyboardKey.insert, shift: true):
                        const PasteTextIntent(SelectionChangedCause.keyboard),
                  },
                  onKeyEvent: (node, event) {
                    if (event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.escape) {
                      if (_terminalController.selection != null) {
                        _terminalController.clearSelection();
                        return KeyEventResult.handled;
                      }
                    }
                    return KeyEventResult.ignored;
                  },
                  textStyle: TerminalStyle(
                    fontSize: widget.fontSize,
                    fontFamily: widget.fontFamily,
                  ),
                  onSecondaryTapDown: (details, offset) async {
                    final selection = _terminalController.selection;
                    if (selection != null) {
                      final text = session.terminal.buffer.getText(selection);
                      _terminalController.clearSelection();
                      await Clipboard.setData(ClipboardData(text: text));
                    } else {
                      await _handleSafePaste();
                    }
                  },
                ),
              ),
            ),
          ),

          // Non-intrusive floating banner for detected aaPanel output (Step 6)
          if (_detectedPanel != null) _buildDetectedPanelBanner(),
          SizedBox(
            height: 36,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: ValueListenableBuilder<ClavisHostStatus>(
                valueListenable: HostStatusRegistry.notifierFor(session.host.id),
                builder: (context, status, _) {
                  final loc = AppLocalizations.of(context);
                  return Row(
                    children: [
                      SizedBox(
                        width: 16,
                        height: 16,
                        child: Center(
                          child: ClavisStatusDot(status: status),
                        ),
                      ),
                      const SizedBox(width: ClavisTheme.space12),
                      Expanded(
                        child: Tooltip(
                          message: endpoint,
                          child: Text(
                            endpoint,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: ClavisTheme.text2,
                              fontSize: 12,
                              fontFamily: ClavisTheme.fontMono,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      if (status == ClavisHostStatus.connecting)
                        Text(
                          loc?.sessionConnecting ?? 'Подключение...',
                          style: TextStyle(
                            color: ClavisTheme.text3,
                            fontSize: 12,
                            fontFamily: ClavisTheme.fontFamily,
                          ),
                        )
                      else if (status == ClavisHostStatus.connected)
                        ClavisTertiaryButton(
                          label: loc?.sessionDisconnect ?? 'Отключить',
                          onTap: session.disconnect,
                        )
                      else
                        ClavisPrimaryButton(
                          label: loc?.sessionReconnect ?? 'Переподключить',
                          onTap: session.connect,
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDetectedPanelBanner() {
    final loc = AppLocalizations.of(context);
    return Container(
      height: 40,
      margin: const EdgeInsets.fromLTRB(8, 0, 8, 8),
      padding: const EdgeInsets.symmetric(horizontal: ClavisTheme.space16),
      decoration: BoxDecoration(
        color: ClavisTheme.surface2,
        borderRadius: BorderRadius.circular(ClavisTheme.radiusInput),
        border: Border.all(color: ClavisTheme.border),
      ),
      child: Row(
        children: [
          Icon(
            _isBannerSuccess
                ? Icons.check_circle_outline
                : Icons.dashboard_outlined,
            size: 16,
            color: ClavisTheme.text1,
          ),
          const SizedBox(width: ClavisTheme.space8),
          Expanded(
            child: Text(
              _isBannerSuccess
                  ? (loc?.terminalSniffSavedTitle ?? 'Готово. Данные aaPanel сохранены.')
                  : (loc?.terminalSniffFoundTitle ?? 'Найдена aaPanel. Добавить во вкладку Панель?'),
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: ClavisTheme.text1,
                fontFamily: ClavisTheme.fontFamily,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: ClavisTheme.space12),

          if (_isBannerSuccess) ...[
            ClavisPrimaryButton(
              label: loc?.terminalSniffBtnOpenPanel ?? 'Открыть панель',
              onTap: () {
                _dismissBanner();
                widget.onOpenPanel?.call();
              },
            ),
            const SizedBox(width: ClavisTheme.space12),
            InkWell(
              onTap: _dismissBanner,
              borderRadius: BorderRadius.circular(4),
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Icon(Icons.close, size: 16, color: ClavisTheme.text2),
              ),
            ),
          ] else ...[
            ClavisTertiaryButton(
              label: loc?.terminalSniffBtnNo ?? 'Нет',
              onTap: _dismissBanner,
            ),
            const SizedBox(width: ClavisTheme.space12),
            ClavisPrimaryButton(
              label: loc?.terminalSniffBtnAdd ?? 'Добавить',
              onTap: _confirmAddPanel,
            ),
          ],
        ],
      ),
    );
  }
}
