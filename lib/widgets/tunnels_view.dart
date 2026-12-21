import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';
import '../models/ssh_host.dart';
import '../models/ssh_tunnel.dart';
import '../services/storage_service.dart';
import '../services/tunnel_service.dart';
import '../theme/clavis_theme.dart';
import '../l10n/app_localizations.dart';
import '../l10n_fallback.dart';
import 'workspace_components.dart';

class TunnelsView extends StatefulWidget {
  final List<SshHost> hosts;

  const TunnelsView({super.key, required this.hosts});

  @override
  State<TunnelsView> createState() => _TunnelsViewState();
}

class _TunnelsViewState extends State<TunnelsView> {
  List<SshTunnel> _tunnels = [];
  bool _isLoading = true;
  String? _copiedPortId;

  @override
  void initState() {
    super.initState();
    TunnelManager.instance.addListener(_onTunnelManagerChanged);
    StorageService.tunnelsCountNotifier.addListener(_onTunnelsCountChanged);
    _loadTunnels();
  }

  @override
  void dispose() {
    TunnelManager.instance.removeListener(_onTunnelManagerChanged);
    StorageService.tunnelsCountNotifier.removeListener(_onTunnelsCountChanged);
    super.dispose();
  }

  void _onTunnelsCountChanged() {
    if (!mounted) return;
    if (StorageService.tunnelsCountNotifier.value == 0 && _tunnels.isNotEmpty) {
      setState(() => _tunnels = []);
    } else if (StorageService.tunnelsCountNotifier.value != _tunnels.length) {
      _loadTunnels();
    }
  }

  void _onTunnelManagerChanged() {
    if (!mounted) return;
    for (final t in _tunnels) {
      t.isRunning = TunnelManager.instance.isTunnelActive(t.id);
    }
    setState(() {});
  }

  Future<void> _loadTunnels() async {
    try {
      final tunnels = await StorageService.loadTunnels();
      for (final t in tunnels) {
        t.isRunning = TunnelManager.instance.isTunnelActive(t.id);
      }
      if (mounted) {
        setState(() {
          _tunnels = tunnels;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _tunnels = [];
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _toggleTunnel(SshTunnel tunnel) async {
    final isActive = TunnelManager.instance.isTunnelActive(tunnel.id);
    if (isActive) {
      TunnelManager.instance.stopTunnel(tunnel.id);
      setState(() => tunnel.isRunning = false);
    } else {
      try {
        await TunnelManager.instance.startTunnel(tunnel);
        if (!mounted) return;
        setState(() => tunnel.isRunning = TunnelManager.instance.isTunnelActive(tunnel.id));
      } catch (e) {
        if (!mounted) return;
        debugPrint('[TunnelsView] Tunnel start error: ${e.runtimeType}');
        final loc = AppLocalizations.of(context);
        final safeMsg = (e is ArgumentError || e is StateError)
            ? e.toString()
            : '${e.runtimeType}';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: ClavisTheme.surface1,
            content: Text(
              loc?.tunnelErrorStart(safeMsg) ?? '▲ Ошибка запуска туннеля: $safeMsg',
              style: const TextStyle(color: ClavisTheme.text1, fontSize: 12),
            ),
          ),
        );
      }
    }
  }

  void _confirmDeleteTunnel(SshTunnel tunnel) {
    final confirmController = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) {
          final loc = AppLocalizations.of(context);
          final word = (loc?.wordDelete ?? 'УДАЛИТЬ').toUpperCase();
          final input = confirmController.text.trim().toUpperCase();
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
                    loc?.dialogDeleteTunnelTitle ?? 'Удаление SSH-туннеля',
                    style: const TextStyle(
                      color: ClavisTheme.text1,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      fontFamily: ClavisTheme.fontFamily,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    loc?.dialogDeleteTunnelMsg(tunnel.name, tunnel.localPort) ??
                        'Вы действительно хотите удалить туннель «${tunnel.name}» (127.0.0.1:${tunnel.localPort})? Это действие нельзя отменить.',
                    style: TextStyle(
                      color: ClavisTheme.text2,
                      fontSize: 13,
                      height: 1.4,
                      fontFamily: ClavisTheme.fontFamily,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    loc?.dialogConfirmPrompt(word) ?? 'Для подтверждения введите слово «$word»:',
                    style: TextStyle(
                      color: ClavisTheme.text3,
                      fontSize: 12,
                      fontFamily: ClavisTheme.fontFamily,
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
                      controller: confirmController,
                      autofocus: true,
                      cursorColor: ClavisTheme.fg,
                      textInputAction: TextInputAction.done,
                      style: const TextStyle(
                        color: ClavisTheme.text1,
                        fontSize: 13,
                        fontFamily: ClavisTheme.fontFamily,
                      ),
                      decoration: InputDecoration(
                        isDense: true,
                        border: InputBorder.none,
                        hintText: word,
                        hintStyle: TextStyle(
                          color: ClavisTheme.text3,
                          fontSize: 13,
                          fontFamily: ClavisTheme.fontFamily,
                        ),
                      ),
                      onChanged: (_) => setDlgState(() {}),
                      onSubmitted: (val) async {
                        final submitted = val.trim().toUpperCase();
                        if (submitted == 'УДАЛИТЬ' || submitted == 'DELETE') {
                          Navigator.of(ctx).pop();
                          if (TunnelManager.instance.isTunnelActive(tunnel.id)) {
                            TunnelManager.instance.stopTunnel(tunnel.id);
                          }
                          await StorageService.deleteTunnel(tunnel.id);
                          await _loadTunnels();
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
                        label: loc?.dialogDeleteTunnelBtn ?? 'Удалить туннель',
                        onTap: isConfirmed
                            ? () async {
                                Navigator.of(ctx).pop();
                                if (TunnelManager.instance.isTunnelActive(tunnel.id)) {
                                  TunnelManager.instance.stopTunnel(tunnel.id);
                                }
                                await StorageService.deleteTunnel(tunnel.id);
                                await _loadTunnels();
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
    ).then((_) => confirmController.dispose());
  }

  void _showAddTunnelDialog() {
    final loc = AppLocalizations.of(context);
    if (widget.hosts.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: ClavisTheme.surface1,
          content: Text(
            loc?.tunnelErrorNoServer ?? 'Сначала добавьте хотя бы один сервер в Clavis',
            style: const TextStyle(color: ClavisTheme.text1),
          ),
        ),
      );
      return;
    }

    final nameCtrl = TextEditingController(text: '${loc?.navTunnels ?? "Туннель"} ${_tunnels.length + 1}');
    final localPortCtrl = TextEditingController(text: '8080');
    final remoteHostCtrl = TextEditingController(text: '127.0.0.1');
    final remotePortCtrl = TextEditingController(text: '80');
    String selectedHostId = widget.hosts.first.id;
    String? error;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          Future<void> submitTunnel() async {
            final name = nameCtrl.text.trim();
            final localPort = int.tryParse(localPortCtrl.text.trim());
            final remotePort = int.tryParse(remotePortCtrl.text.trim());
            final remoteHost = remoteHostCtrl.text.trim().isEmpty ? '127.0.0.1' : remoteHostCtrl.text.trim();

            if (name.isEmpty) {
              setModalState(() => error = loc?.tunnelErrorName ?? 'Укажите название туннеля');
              return;
            }
            if (localPort == null || localPort < 1 || localPort > 65535) {
              setModalState(() => error = loc?.tunnelErrorLocalPort ?? 'Локальный порт должен быть от 1 до 65535');
              return;
            }
            if (remotePort == null || remotePort < 1 || remotePort > 65535) {
              setModalState(() => error = loc?.tunnelErrorRemotePort ?? 'Удалённый порт должен быть от 1 до 65535');
              return;
            }
            if (_tunnels.any((t) => t.localPort == localPort)) {
              setModalState(() => error = loc?.tunnelErrorLocalPortInUse(localPort) ?? 'Локальный порт $localPort уже используется другим туннелем');
              return;
            }

            final tunnel = SshTunnel(
              id: const Uuid().v4(),
              name: name,
              hostId: selectedHostId,
              localPort: localPort,
              remoteHost: remoteHost,
              remotePort: remotePort,
            );

            await StorageService.addTunnel(tunnel);
            if (ctx.mounted) {
              Navigator.of(ctx).pop();
            }
            _loadTunnels();
          }

          return Dialog(
            backgroundColor: ClavisTheme.surface1,
            shape: RoundedRectangleBorder(
              borderRadius: ClavisTheme.radiusLg,
              side: BorderSide(color: ClavisTheme.border, width: 1),
            ),
            child: Container(
              width: 440,
              padding: const EdgeInsets.all(20),
              child: SingleChildScrollView(child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        loc?.tunnelModalNewTitle ?? 'Новый SSH-туннель',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: ClavisTheme.text1,
                          fontFamily: ClavisTheme.fontFamily,
                        ),
                      ),
                      const Spacer(),
                      InkWell(
                        onTap: () => Navigator.of(ctx).pop(),
                        borderRadius: ClavisTheme.radiusSm,
                        hoverColor: ClavisTheme.surface3,
                        child: Container(
                          padding: const EdgeInsets.all(ClavisTheme.space4),
                          decoration: BoxDecoration(
                            color: ClavisTheme.surface2,
                            borderRadius: ClavisTheme.radiusSm,
                            border: Border.all(color: ClavisTheme.border),
                          ),
                          child: Icon(Icons.close, size: 14, color: ClavisTheme.text2),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: ClavisTheme.space16),

                  // Name
                  Text(loc?.tunnelLabelName ?? 'Название туннеля', style: ClavisTheme.smallMuted),
                  const SizedBox(height: ClavisTheme.space4),
                  Container(
                    height: ClavisTheme.controlHeight,
                    padding: const EdgeInsets.symmetric(horizontal: ClavisTheme.space12),
                    decoration: BoxDecoration(
                      color: ClavisTheme.surface2,
                      borderRadius: ClavisTheme.radiusSm,
                      border: Border.all(color: ClavisTheme.border),
                    ),
                    alignment: Alignment.centerLeft,
                    child: TextField(
                      controller: nameCtrl,
                      cursorColor: ClavisTheme.text1,
                      textInputAction: TextInputAction.next,
                      style: const TextStyle(fontSize: 13, color: ClavisTheme.text1),
                      decoration: const InputDecoration(border: InputBorder.none, isDense: true),
                      onSubmitted: (_) => submitTunnel(),
                    ),
                  ),
                  const SizedBox(height: ClavisTheme.space12),

                  // Host selection
                  Text(loc?.tunnelLabelTargetServer ?? 'Целевой сервер', style: ClavisTheme.smallMuted),
                  const SizedBox(height: ClavisTheme.space4),
                  Container(
                    height: ClavisTheme.controlHeight,
                    padding: const EdgeInsets.symmetric(horizontal: ClavisTheme.space12),
                    decoration: BoxDecoration(
                      color: ClavisTheme.surface2,
                      borderRadius: ClavisTheme.radiusSm,
                      border: Border.all(color: ClavisTheme.border),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: selectedHostId,
                        borderRadius: ClavisTheme.radiusSm,
                        dropdownColor: ClavisTheme.surface2,
                        isExpanded: true,
                        icon: Icon(Icons.keyboard_arrow_down, size: 16, color: ClavisTheme.text2),
                        items: widget.hosts
                            .map((h) => DropdownMenuItem(
                                  value: h.id,
                                  child: Text('${h.name} (${h.host})', style: const TextStyle(color: ClavisTheme.text1, fontSize: 13)),
                                ))
                            .toList(),
                        onChanged: (val) {
                          if (val != null) setModalState(() => selectedHostId = val);
                        },
                      ),
                    ),
                  ),
                  const SizedBox(height: ClavisTheme.space12),

                  // Ports row
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(loc?.tunnelLabelLocalPort ?? 'Локальный порт', style: ClavisTheme.smallMuted),
                            const SizedBox(height: ClavisTheme.space4),
                            Container(
                              height: ClavisTheme.controlHeight,
                              padding: const EdgeInsets.symmetric(horizontal: ClavisTheme.space12),
                              decoration: BoxDecoration(
                                color: ClavisTheme.surface2,
                                borderRadius: ClavisTheme.radiusSm,
                                border: Border.all(color: ClavisTheme.border),
                              ),
                              alignment: Alignment.centerLeft,
                              child: TextField(
                                controller: localPortCtrl,
                                keyboardType: TextInputType.number,
                                cursorColor: ClavisTheme.text1,
                                textInputAction: TextInputAction.next,
                                style: const TextStyle(fontSize: 13, color: ClavisTheme.text1, fontFamily: ClavisTheme.fontMono),
                                decoration: const InputDecoration(border: InputBorder.none, isDense: true, hintText: '8080'),
                                onSubmitted: (_) => submitTunnel(),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(top: 18, left: ClavisTheme.space8, right: ClavisTheme.space8),
                        child: Icon(Icons.arrow_forward, size: 14, color: ClavisTheme.text2),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(loc?.tunnelLabelRemotePort ?? 'Порт на сервере', style: ClavisTheme.smallMuted),
                            const SizedBox(height: ClavisTheme.space4),
                            Container(
                              height: ClavisTheme.controlHeight,
                              padding: const EdgeInsets.symmetric(horizontal: ClavisTheme.space12),
                              decoration: BoxDecoration(
                                color: ClavisTheme.surface2,
                                borderRadius: ClavisTheme.radiusSm,
                                border: Border.all(color: ClavisTheme.border),
                              ),
                              alignment: Alignment.centerLeft,
                              child: TextField(
                                controller: remotePortCtrl,
                                keyboardType: TextInputType.number,
                                cursorColor: ClavisTheme.text1,
                                textInputAction: TextInputAction.next,
                                style: const TextStyle(fontSize: 13, color: ClavisTheme.text1, fontFamily: ClavisTheme.fontMono),
                                decoration: const InputDecoration(border: InputBorder.none, isDense: true, hintText: '80'),
                                onSubmitted: (_) => submitTunnel(),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: ClavisTheme.space12),

                  Text(loc?.tunnelLabelRemoteHost ?? 'Удалённый адрес назначения', style: ClavisTheme.smallMuted),
                  const SizedBox(height: ClavisTheme.space4),
                  Container(
                    height: ClavisTheme.controlHeight,
                    padding: const EdgeInsets.symmetric(horizontal: ClavisTheme.space12),
                    decoration: BoxDecoration(
                      color: ClavisTheme.surface2,
                      borderRadius: ClavisTheme.radiusSm,
                      border: Border.all(color: ClavisTheme.border),
                    ),
                    alignment: Alignment.centerLeft,
                    child: TextField(
                      controller: remoteHostCtrl,
                      cursorColor: ClavisTheme.text1,
                      textInputAction: TextInputAction.done,
                      style: const TextStyle(fontSize: 13, color: ClavisTheme.text1, fontFamily: ClavisTheme.fontMono),
                      decoration: InputDecoration(
                        border: InputBorder.none,
                        isDense: true,
                        hintText: loc?.tunnelHintRemoteHost ?? '127.0.0.1 (локальный сервис)',
                        hintStyle: TextStyle(color: ClavisTheme.text3, fontSize: 12),
                      ),
                      onSubmitted: (_) => submitTunnel(),
                    ),
                  ),

                  if (error != null) ...[
                    const SizedBox(height: ClavisTheme.space8),
                    Text('▲ $error', style: const TextStyle(color: ClavisTheme.text1, fontSize: 12)),
                  ],

                  const SizedBox(height: ClavisTheme.space16),

                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      ClavisSecondaryButton(
                        label: loc?.btnCancel ?? 'Отмена',
                        onTap: () => Navigator.of(ctx).pop(),
                      ),
                      const SizedBox(width: ClavisTheme.space12),
                      ClavisPrimaryButton(
                        label: loc?.tunnelBtnCreate ?? 'Создать туннель',
                        onTap: submitTunnel,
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

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final headerTitle = loc?.tunnelsHeaderTitle ?? 'SSH-Туннели';
    final btnNew = loc?.tunnelsBtnNew ?? ClavisL10n.tunnelsBtnNew;
    final emptyTitle = loc?.tunnelsEmptyTitle ?? ClavisL10n.tunnelsEmptyTitle;
    final emptySubtitle = loc?.tunnelsEmptySubtitle ?? ClavisL10n.tunnelsEmptySubtitle;

    return Container(
      color: ClavisTheme.bg,
      padding: const EdgeInsets.fromLTRB(22, 6, 22, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          WorkspaceHeader(headerTitle, actions: [
            if (_tunnels.isNotEmpty)
              ClavisPrimaryButton(label: btnNew, icon: Icons.add, onTap: _showAddTunnelDialog),
          ]),

          // Tunnel List or Empty State
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: ClavisTheme.text1, strokeWidth: 2))
                : _tunnels.isEmpty
                    ? WorkspaceEmpty(
                        icon: Icons.alt_route_rounded,
                        title: emptyTitle,
                        description: emptySubtitle,
                        actions: [
                          ClavisPrimaryButton(label: btnNew, icon: Icons.add, onTap: _showAddTunnelDialog),
                        ],
                      )
                    : ListView.separated(
                        itemCount: _tunnels.length,
                        separatorBuilder: (_, _) => const Divider(height: 1, thickness: 0.5),
                        itemBuilder: (context, i) {
                          final tunnel = _tunnels[i];
                          final host = widget.hosts.firstWhere(
                            (h) => h.id == tunnel.hostId,
                            orElse: () => SshHost(
                              id: '',
                              name: loc?.tunnelServerDeleted ?? 'Сервер удалён',
                              host: loc?.tunnelServerUnavailable ?? 'недоступен',
                              port: 22,
                              username: '',
                            ),
                          );
                          final isCopied = _copiedPortId == tunnel.id;

                          return SizedBox(
                            height: 56,
                            child: Row(
                              children: [
                                ClavisStatusDot(
                                  status: tunnel.isRunning ? ClavisHostStatus.connected : ClavisHostStatus.disconnected,
                                ),
                                const SizedBox(width: ClavisTheme.space12),
                                Expanded(
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Flexible(child: Text(tunnel.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: ClavisTheme.text1))),
                                          const SizedBox(width: ClavisTheme.space8),
                                          Flexible(child: Text(host.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                                            style: ClavisTheme.smallMuted)),
                                        ],
                                      ),
                                      const SizedBox(height: 3),
                                      Row(
                                        children: [
                                          Text(
                                            '127.0.0.1:${tunnel.localPort}',
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: tunnel.isRunning ? ClavisTheme.text1 : ClavisTheme.text2,
                                              fontFamily: ClavisTheme.fontMono,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                          Padding(
                                            padding: const EdgeInsets.symmetric(horizontal: ClavisTheme.space4),
                                            child: Icon(Icons.arrow_forward, size: 10, color: ClavisTheme.text3),
                                          ),
                                          Expanded(child: Text('${tunnel.remoteHost}:${tunnel.remotePort}',
                                            maxLines: 1, overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(fontSize: 11, color: ClavisTheme.text2, fontFamily: ClavisTheme.fontMono))),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: ClavisTheme.space12),

                                // Copy Port
                                ClavisSecondaryButton(
                                  label: isCopied ? (loc?.tunnelCopied ?? 'Скопировано') : '127.0.0.1:${tunnel.localPort}',
                                  icon: isCopied ? Icons.check : Icons.copy,
                                  onTap: () {
                                    Clipboard.setData(ClipboardData(text: 'http://127.0.0.1:${tunnel.localPort}'));
                                    setState(() => _copiedPortId = tunnel.id);
                                    Future.delayed(const Duration(seconds: 2), () {
                                      if (mounted && _copiedPortId == tunnel.id) {
                                        setState(() => _copiedPortId = null);
                                      }
                                    });
                                  },
                                ),
                                const SizedBox(width: ClavisTheme.space8),

                                // Start / Stop Toggle
                                tunnel.isRunning
                                    ? ClavisPrimaryButton(
                                        label: loc?.tunnelBtnStop ?? 'Остановить',
                                        onTap: () => _toggleTunnel(tunnel),
                                      )
                                    : ClavisSecondaryButton(
                                        label: loc?.tunnelBtnStart ?? 'Запустить',
                                        onTap: () => _toggleTunnel(tunnel),
                                      ),
                                const SizedBox(width: ClavisTheme.space8),

                                InkWell(
                                  onTap: () => _confirmDeleteTunnel(tunnel),
                                  borderRadius: ClavisTheme.radiusSm,
                                  hoverColor: ClavisTheme.surface3,
                                  child: Padding(
                                    padding: const EdgeInsets.all(ClavisTheme.space4),
                                    child: Icon(Icons.close, size: 14, color: ClavisTheme.text2),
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
