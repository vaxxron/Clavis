import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../l10n/app_localizations.dart';
import '../models/ssh_host.dart';
import '../services/host_dedup.dart';
import '../services/quick_connect_service.dart';
import '../services/ssh_service.dart';
import '../theme/clavis_theme.dart';

class QuickConnectDialog extends StatefulWidget {
  final List<SshHost> savedHosts;
  final ValueChanged<SshHost> onConnect;
  final ValueChanged<HostDraft> onOpenAddHostWithDraft;

  const QuickConnectDialog({
    super.key,
    required this.savedHosts,
    required this.onConnect,
    required this.onOpenAddHostWithDraft,
  });

  static Future<void> show({
    required BuildContext context,
    required List<SshHost> savedHosts,
    required ValueChanged<SshHost> onConnect,
    required ValueChanged<HostDraft> onOpenAddHostWithDraft,
  }) {
    return showDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (ctx) => QuickConnectDialog(
        savedHosts: savedHosts,
        onConnect: onConnect,
        onOpenAddHostWithDraft: onOpenAddHostWithDraft,
      ),
    );
  }

  @override
  State<QuickConnectDialog> createState() => _QuickConnectDialogState();
}

class _QuickConnectDialogState extends State<QuickConnectDialog> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();

  List<QuickConnectItem> _allCandidates = [];
  List<ScoredQuickConnectItem> _results = [];
  int _selectedIndex = 0;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadCandidates();
    _controller.addListener(_onSearchChanged);
  }

  Future<void> _loadCandidates() async {
    final list = await QuickConnectService.loadAllCandidates(
      cachedHosts: widget.savedHosts,
    );
    if (!mounted) return;
    setState(() {
      _allCandidates = list;
      _isLoading = false;
      _updateResults();
    });
  }

  void _onSearchChanged() {
    _updateResults();
  }

  void _updateResults() {
    final results = QuickConnectService.search(
      candidates: _allCandidates,
      rawQuery: _controller.text,
    );
    setState(() {
      _results = results;
      if (_selectedIndex >= _results.length) {
        _selectedIndex = _results.isNotEmpty ? 0 : 0;
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _selectCurrent() {
    if (_results.isEmpty) {
      final draft = QuickConnectService.parseManualInput(_controller.text);
      if (draft != null) {
        Navigator.of(context).pop();
        widget.onOpenAddHostWithDraft(draft);
      }
      return;
    }

    final selected = _results[_selectedIndex.clamp(0, _results.length - 1)];
    Navigator.of(context).pop();

    if (selected.isManualAction) {
      final draft = QuickConnectService.parseManualInput(selected.manualRawInput ?? _controller.text);
      if (draft != null) {
        widget.onOpenAddHostWithDraft(draft);
      }
    } else if (selected.item.savedHost != null) {
      widget.onConnect(selected.item.savedHost!);
    } else {
      // From history or ssh_config without saved credentials: open Add Host dialog with prefilled draft
      final hasKey = selected.item.privateKey != null && selected.item.privateKey!.isNotEmpty;
      final draft = HostDraft(
        id: selected.item.id,
        name: selected.item.name,
        host: selected.item.host,
        username: selected.item.username,
        port: selected.item.port,
        authType: hasKey ? SshAuthType.privateKey : SshAuthType.password,
        privateKey: selected.item.privateKey,
      );
      widget.onOpenAddHostWithDraft(draft);
    }
  }

  void _applyTabCompletion() {
    if (_results.isEmpty) return;
    final selected = _results[_selectedIndex.clamp(0, _results.length - 1)];
    final target = selected.isManualAction
        ? (selected.manualRawInput ?? '')
        : selected.item.targetString;

    _controller.value = TextEditingValue(
      text: target,
      selection: TextSelection.collapsed(offset: target.length),
    );
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;

    if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
      if (_results.isNotEmpty) {
        setState(() {
          _selectedIndex = (_selectedIndex + 1) % _results.length;
        });
      }
      return KeyEventResult.handled;
    }

    if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
      if (_results.isNotEmpty) {
        setState(() {
          _selectedIndex = (_selectedIndex - 1 + _results.length) % _results.length;
        });
      }
      return KeyEventResult.handled;
    }

    if (event.logicalKey == LogicalKeyboardKey.enter) {
      _selectCurrent();
      return KeyEventResult.handled;
    }

    if (event.logicalKey == LogicalKeyboardKey.tab) {
      _applyTabCompletion();
      return KeyEventResult.handled;
    }

    if (event.logicalKey == LogicalKeyboardKey.escape) {
      Navigator.of(context).pop();
      return KeyEventResult.handled;
    }

    return KeyEventResult.ignored;
  }

  Widget _buildHighlightedText({
    required String text,
    required Set<int> matchedIndices,
    required bool isSelected,
    Color? normalColor,
  }) {
    if (matchedIndices.isEmpty) {
      return Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w400,
          color: normalColor ?? (isSelected ? ClavisTheme.text1 : ClavisTheme.text2),
          fontFamily: ClavisTheme.fontFamily,
        ),
      );
    }

    final spans = <TextSpan>[];
    for (int i = 0; i < text.length; i++) {
      final isBold = matchedIndices.contains(i);
      spans.add(
        TextSpan(
          text: text[i],
          style: TextStyle(
            fontWeight: isBold ? FontWeight.w700 : FontWeight.w400,
            color: isBold
                ? ClavisTheme.text1
                : (normalColor ?? (isSelected ? ClavisTheme.text1 : ClavisTheme.text2)),
            fontFamily: ClavisTheme.fontFamily,
          ),
        ),
      );
    }

    return RichText(
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      text: TextSpan(children: spans),
    );
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    return Dialog(
      backgroundColor: ClavisTheme.surface1,
      elevation: 12,
      shape: RoundedRectangleBorder(
        borderRadius: ClavisTheme.radiusLg,
        side: BorderSide(color: ClavisTheme.border, width: 1),
      ),
      insetPadding: const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
      child: Container(
        width: 512,
        decoration: BoxDecoration(
          color: ClavisTheme.surface1,
          borderRadius: ClavisTheme.radiusLg,
        ),
        child: Focus(
          onKeyEvent: _handleKeyEvent,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Prompt Bar
              Container(
                height: 48,
                padding: const EdgeInsets.symmetric(horizontal: ClavisTheme.space16),
                decoration: BoxDecoration(
                  color: ClavisTheme.surface1,
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(12),
                    topRight: Radius.circular(12),
                  ),
                ),
                child: Row(
                  children: [
                    Text(
                      '> ssh ',
                      style: TextStyle(
                        fontFamily: ClavisTheme.fontMono,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: ClavisTheme.text2,
                      ),
                    ),
                    Expanded(
                      child: TextField(
                        controller: _controller,
                        focusNode: _focusNode,
                        autofocus: true,
                        cursorColor: ClavisTheme.fg,
                        style: const TextStyle(
                          fontSize: 13,
                          color: ClavisTheme.text1,
                          fontFamily: ClavisTheme.fontMono,
                        ),
                        decoration: InputDecoration(
                          border: InputBorder.none,
                          isDense: true,
                          hintText: loc?.quickConnectPlaceholder ?? 'user@host:port или имя сервера...',
                          hintStyle: TextStyle(
                            fontSize: 13,
                            color: ClavisTheme.text3,
                            fontFamily: ClavisTheme.fontFamily,
                          ),
                        ),
                      ),
                    ),
                    if (_controller.text.isNotEmpty)
                      InkWell(
                        onTap: () => _controller.clear(),
                        borderRadius: BorderRadius.circular(4),
                        child: Padding(
                          padding: const EdgeInsets.all(4.0),
                          child: Icon(Icons.close, size: 14, color: ClavisTheme.text3),
                        ),
                      ),
                  ],
                ),
              ),

              Divider(height: 1, thickness: 1, color: ClavisTheme.border),

              // Suggestions
              if (_isLoading)
                const Padding(
                  padding: EdgeInsets.all(ClavisTheme.space16),
                  child: Center(
                    child: SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: ClavisTheme.fg),
                    ),
                  ),
                )
              else if (_results.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: ClavisTheme.space16,
                    vertical: ClavisTheme.space24,
                  ),
                  child: Center(
                    child: Text(
                      loc?.quickConnectNoMatches ?? 'Нет совпадений. Введите user@host для подключения.',
                      style: TextStyle(color: ClavisTheme.text3, fontSize: 12),
                    ),
                  ),
                )
              else
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (int i = 0; i < _results.length; i++) ...[
                        _buildSuggestionTile(i),
                      ],
                    ],
                  ),
                ),

              // Bottom subtle hint bar
              Container(
                height: 32,
                padding: const EdgeInsets.symmetric(horizontal: ClavisTheme.space12),
                decoration: BoxDecoration(
                  color: ClavisTheme.surface1,
                  borderRadius: const BorderRadius.only(
                    bottomLeft: Radius.circular(12),
                    bottomRight: Radius.circular(12),
                  ),
                  border: Border(
                    top: BorderSide(color: ClavisTheme.border.withValues(alpha: 0.5)),
                  ),
                ),
                child: Row(
                  children: [
                    Text(loc?.quickConnectHintSelect ?? '↑↓ Выбрать', style: TextStyle(color: ClavisTheme.text3, fontSize: 11)),
                    const SizedBox(width: ClavisTheme.space12),
                    Text(loc?.quickConnectHintConnect ?? 'Enter Подключиться', style: TextStyle(color: ClavisTheme.text3, fontSize: 11)),
                    const SizedBox(width: ClavisTheme.space12),
                    Text(loc?.quickConnectHintComplete ?? 'Tab Подставить', style: TextStyle(color: ClavisTheme.text3, fontSize: 11)),
                    const Spacer(),
                    Text(loc?.quickConnectHintClose ?? 'Esc Закрыть', style: TextStyle(color: ClavisTheme.text3, fontSize: 11)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSuggestionTile(int index) {
    final scored = _results[index];
    final isSelected = index == _selectedIndex;

    if (scored.isManualAction) {
      return InkWell(
        onTap: () {
          setState(() => _selectedIndex = index);
          _selectCurrent();
        },
        child: Container(
          height: 36,
          margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
          padding: const EdgeInsets.symmetric(horizontal: ClavisTheme.space12),
          decoration: BoxDecoration(
            color: isSelected ? ClavisTheme.mix(13) : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Row(
            children: [
              Icon(Icons.add_link_rounded, size: 15, color: isSelected ? ClavisTheme.text1 : ClavisTheme.text2),
              const SizedBox(width: ClavisTheme.space8),
              Expanded(
                child: Text(
                  scored.item.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: isSelected ? ClavisTheme.text1 : ClavisTheme.text2,
                  ),
                ),
              ),
              Text(
                AppLocalizations.of(context)?.quickConnectNewConnection ?? 'новое подключение',
                style: TextStyle(color: ClavisTheme.text3, fontSize: 11),
              ),
            ],
          ),
        ),
      );
    }

    final item = scored.item;
    final isConnected = item.savedHost != null &&
        HostStatusRegistry.getStatus(item.savedHost!.id) == ClavisHostStatus.connected;

    return InkWell(
      onTap: () {
        setState(() => _selectedIndex = index);
        _selectCurrent();
      },
      child: Container(
        height: 36,
        margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
        padding: const EdgeInsets.symmetric(horizontal: ClavisTheme.space12),
        decoration: BoxDecoration(
          color: isSelected ? ClavisTheme.mix(13) : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          children: [
            // Status dot
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isConnected ? ClavisTheme.fg : ClavisTheme.surface3,
                border: Border.all(
                  color: isConnected ? ClavisTheme.fg : ClavisTheme.border,
                  width: 1,
                ),
              ),
            ),
            const SizedBox(width: ClavisTheme.space8),

            // Server Icon
            Icon(
              Icons.dns_outlined,
              size: 14,
              color: isSelected ? ClavisTheme.text1 : ClavisTheme.text2,
            ),
            const SizedBox(width: ClavisTheme.space8),

            // Server Name (with highlighted letters)
            Flexible(
              flex: 3,
              child: _buildHighlightedText(
                text: item.name,
                matchedIndices: scored.match.nameMatchedIndices,
                isSelected: isSelected,
              ),
            ),

            const SizedBox(width: ClavisTheme.space8),

            // Target (user@host:port with highlighted letters)
            Flexible(
              flex: 4,
              child: _buildHighlightedText(
                text: item.targetString,
                matchedIndices: scored.match.targetMatchedIndices,
                isSelected: isSelected,
                normalColor: ClavisTheme.text3,
              ),
            ),

            const Spacer(),

            // Source Badge & Port
            Text(
              item.source.displayLabel(Localizations.localeOf(context).languageCode),
              style: TextStyle(
                color: ClavisTheme.text3,
                fontSize: 11,
                fontFamily: ClavisTheme.fontFamily,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
