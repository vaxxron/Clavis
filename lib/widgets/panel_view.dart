import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:dartssh2/dartssh2.dart';
import 'package:webview_windows/webview_windows.dart';

import '../l10n/app_localizations.dart';
import '../l10n_fallback.dart';
import '../models/panel_config.dart';
import '../models/ssh_host.dart';
import '../services/aapanel_parser.dart';
import '../services/credential_clipboard.dart';
import '../services/panel_tunnel_service.dart';
import '../services/ssh_service.dart';
import '../services/storage_service.dart';
import '../theme/clavis_theme.dart';
import 'workspace_components.dart';

class PanelView extends StatefulWidget {
  final List<SshHost> hosts;
  final List<SshSession> activeSessions;
  final VoidCallback? onAddHost;

  const PanelView({
    super.key,
    required this.hosts,
    this.activeSessions = const [],
    this.onAddHost,
  });

  @override
  State<PanelView> createState() => _PanelViewState();
}

class _PanelViewState extends State<PanelView> {
  static bool _envInitialized = false;

  String? _selectedHostId;
  PanelConfig? _panelConfig;
  bool _isLoadingConfig = false;

  // Auto-search state
  bool _isSearching = false;
  String? _searchError;
  ParsedPanel? _foundPanel;

  // Manual configuration form state
  bool _isManualEdit = false;
  String _formScheme = 'http';
  final _portController = TextEditingController(text: '8888');
  final _pathController = TextEditingController();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isPasswordVisible = false;

  // Tunnel & WebView state
  final PanelTunnelService _tunnelService = PanelTunnelService();
  WebviewController? _webviewController;
  StreamSubscription<String>? _urlSub;
  StreamSubscription<LoadingState>? _loadingSub;
  StreamSubscription<dynamic>? _loadErrorSub;
  String? _currentWebviewUrl;
  int _requestGen = 0;
  bool _isPanelOpen = false;
  bool _isWebviewReady = false;
  bool _webviewFailed = false;
  int? _activeTunnelPort;
  String? _tunnelError;
  String? _loadErrorHint;
  String? _copiedNotification;
  Timer? _notificationTimer;

  @override
  void initState() {
    super.initState();
    _tunnelService.onTunnelError = _handleTunnelError;
    _tunnelService.onTunnelClosed = _handleTunnelClosed;
    _tunnelService.onForwardError = _handleForwardError;

    if (widget.hosts.isNotEmpty) {
      _selectedHostId = widget.hosts.first.id;
      _loadConfigForHost(_selectedHostId!);
    }
  }

  @override
  void didUpdateWidget(covariant PanelView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.hosts.isEmpty) {
      _requestGen++;
      _selectedHostId = null;
      _panelConfig = null;
      _foundPanel = null;
      _isPasswordVisible = false;
      _usernameController.clear();
      _passwordController.clear();
      _pathController.clear();
      _closePanel();
    } else if (_selectedHostId == null ||
        !widget.hosts.any((h) => h.id == _selectedHostId)) {
      _selectedHostId = widget.hosts.first.id;
      _loadConfigForHost(_selectedHostId!);
    }
  }

  @override
  void dispose() {
    _notificationTimer?.cancel();
    _portController.clear();
    _pathController.clear();
    _usernameController.clear();
    _passwordController.clear();
    _portController.dispose();
    _pathController.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    _tunnelService.stop();
    _disposeWebview();
    super.dispose();
  }

  void _handleTunnelError() {
    if (mounted) {
      setState(() {
        final isEn = StorageService.currentLanguage == 'en';
        _tunnelError = isEn ? 'Tunnel connection broken' : ClavisL10n.panelTunnelBroken;
      });
    }
  }

  void _handleTunnelClosed() {
    if (mounted && _isPanelOpen) {
      setState(() {
        _isPanelOpen = false;
        _activeTunnelPort = null;
      });
    }
  }

  void _handleForwardError(int port, String details) {
    if (mounted) {
      setState(() {
        final isEn = StorageService.currentLanguage == 'en';
        final scheme = _panelConfig?.scheme == 'http' ? 'HTTPS' : 'HTTP';
        _loadErrorHint = isEn
            ? "Connection to port $port on server was refused or reset. aaPanel may be on a different port or requires $scheme."
            : "Соединение с портом $port на сервере отклонено или сброшено. Возможно, aaPanel настроена на другом порту или требует $scheme.";
      });
    }
  }

  Future<void> _disposeWebview() async {
    await _urlSub?.cancel();
    _urlSub = null;
    await _loadingSub?.cancel();
    _loadingSub = null;
    await _loadErrorSub?.cancel();
    _loadErrorSub = null;
    final c = _webviewController;
    _webviewController = null;
    _isWebviewReady = false;
    _currentWebviewUrl = null;
    if (c != null) {
      try {
        await c.executeScript(
          'try { localStorage.clear(); sessionStorage.clear(); } catch (_) {}',
        );
      } catch (_) {}
      try {
        await c.clearCookies();
      } catch (_) {}
      try {
        await c.clearCache();
      } catch (_) {}
      try {
        await c.dispose();
      } catch (_) {}
    }
  }

  SshHost? get _currentHost {
    if (_selectedHostId == null) return null;
    return widget.hosts.where((h) => h.id == _selectedHostId).firstOrNull;
  }

  SSHClient? get _activeHostClient {
    final session = widget.activeSessions
        .where((s) => s.host.id == _selectedHostId && s.state == SshSessionState.connected)
        .firstOrNull;
    return session?.client;
  }

  Future<void> _loadConfigForHost(String hostId) async {
    final gen = ++_requestGen;
    setState(() {
      _isLoadingConfig = true;
      _isSearching = false;
      _searchError = null;
      _foundPanel = null;
      _isManualEdit = false;
      _isPasswordVisible = false;
      _tunnelError = null;
      _loadErrorHint = null;
    });

    final cfg = await StorageService.loadPanelConfig(hostId);
    if (!mounted || gen != _requestGen || _selectedHostId != hostId) return;
    setState(() {
      _panelConfig = cfg;
      _isLoadingConfig = false;
      if (cfg != null) {
        _formScheme = cfg.scheme;
        _portController.text = cfg.remotePort.toString();
        _pathController.text = cfg.entryPath;
        _usernameController.text = cfg.username ?? '';
        _passwordController.text = cfg.password ?? '';
      } else {
        _formScheme = 'http';
        _portController.text = '8888';
        _pathController.clear();
        _usernameController.clear();
        _passwordController.clear();
      }
    });
  }

  Future<void> _selectHost(String hostId) async {
    if (_selectedHostId == hostId) return;
    await _closePanel();
    setState(() => _selectedHostId = hostId);
    await _loadConfigForHost(hostId);
  }

  // --- Auto-Search ---
  Future<void> _startAutoSearch() async {
    final host = _currentHost;
    if (host == null) return;
    final gen = ++_requestGen;
    final requestedHostId = host.id;

    setState(() {
      _isSearching = true;
      _searchError = null;
      _foundPanel = null;
      _isManualEdit = false;
      _loadErrorHint = null;
    });

    try {
      final rawOutput = await PanelTunnelService.executeBtDefault(
        host,
        existingClient: _activeHostClient,
      );
      final parsed = parseAaPanelOutput(rawOutput);

      if (!mounted || gen != _requestGen || _selectedHostId != requestedHostId) return;

      if (parsed != null) {
        setState(() {
          _isSearching = false;
          _foundPanel = parsed;
        });
      } else {
        setState(() {
          _isSearching = false;
          _searchError = ClavisL10n.panelNotFound;
        });
      }
    } catch (_) {
      if (!mounted || gen != _requestGen || _selectedHostId != requestedHostId) return;
      setState(() {
        _isSearching = false;
        final isEn = StorageService.currentLanguage == 'en';
        _searchError = isEn ? 'Failed to connect to server to search for aaPanel' : 'Не удалось подключиться к серверу для поиска aaPanel';
      });
    }
  }

  Future<void> _saveFoundAndOpen() async {
    final host = _currentHost;
    final found = _foundPanel;
    if (host == null || found == null) return;

    final config = PanelConfig(
      hostId: host.id,
      scheme: found.scheme,
      remotePort: found.port,
      entryPath: found.entryPath,
      username: found.username,
      password: found.password,
    );

    await StorageService.savePanelConfig(config);
    if (!mounted) return;

    setState(() {
      _panelConfig = config;
      _foundPanel = null;
      _isSearching = false;
      _loadErrorHint = null;
    });

    await _openPanel(config);
  }

  // --- Manual Edit Form ---
  void _openManualEdit() {
    final cfg = _panelConfig;
    if (cfg != null) {
      _formScheme = cfg.scheme;
      _portController.text = cfg.remotePort.toString();
      _pathController.text = cfg.entryPath;
      _usernameController.text = cfg.username ?? '';
      _passwordController.text = cfg.password ?? '';
    } else {
      _formScheme = 'http';
      _portController.text = '8888';
      _pathController.clear();
      _usernameController.clear();
      _passwordController.clear();
    }

    setState(() {
      _isManualEdit = true;
      _isSearching = false;
      _searchError = null;
      _foundPanel = null;
      _loadErrorHint = null;
    });
  }

  Future<void> _saveManualConfig() async {
    final host = _currentHost;
    if (host == null) return;

    final port = int.tryParse(_portController.text.trim()) ?? 8888;
    if (port < 1 || port > 65535) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Порт должен быть в диапазоне от 1 до 65535'),
          ),
        );
      }
      return;
    }
    String entryPath = _pathController.text.trim();
    if (entryPath.isNotEmpty && !entryPath.startsWith('/')) {
      entryPath = '/$entryPath';
    }

    final config = PanelConfig(
      hostId: host.id,
      scheme: _formScheme,
      remotePort: port,
      entryPath: entryPath,
      username: _usernameController.text.trim().isEmpty
          ? null
          : _usernameController.text.trim(),
      password: _passwordController.text.isEmpty
          ? null
          : _passwordController.text,
    );

    await StorageService.savePanelConfig(config);
    if (!mounted) return;

    setState(() {
      _panelConfig = config;
      _isManualEdit = false;
      _loadErrorHint = null;
    });

    await _openPanel(config);
  }

  Future<void> _deleteConfig() async {
    final host = _currentHost;
    if (host == null) return;

    await _closePanel();
    await StorageService.deletePanelConfig(host.id);
    if (!mounted) return;

    setState(() {
      _panelConfig = null;
      _isManualEdit = false;
      _loadErrorHint = null;
    });
  }

  Future<void> _toggleSchemeAndReload() async {
    final cfg = _panelConfig;
    if (cfg == null) return;
    final newScheme = cfg.scheme == 'http' ? 'https' : 'http';
    final updated = PanelConfig(
      hostId: cfg.hostId,
      scheme: newScheme,
      remotePort: cfg.remotePort,
      entryPath: cfg.entryPath,
      username: cfg.username,
      password: cfg.password,
    );
    await StorageService.savePanelConfig(updated);
    if (!mounted) return;
    setState(() {
      _panelConfig = updated;
      _formScheme = newScheme;
      _loadErrorHint = null;
    });
    await _openPanel(updated);
  }

  // --- Tunnel & WebView Management ---
  Future<void> _openPanel(PanelConfig config) async {
    final host = _currentHost;
    if (host == null) return;

    await _closePanel();

    setState(() {
      _isPanelOpen = true;
      _tunnelError = null;
      _loadErrorHint = null;
      _webviewFailed = false;
      _isWebviewReady = false;
    });

    try {
      final port = await _tunnelService.startTunnel(
        host: host,
        remotePort: config.remotePort,
        existingClient: _activeHostClient,
      );

      if (!mounted) return;

      setState(() {
        _activeTunnelPort = port;
      });

      await _initWebview(config, port);
    } catch (e) {
      if (!mounted) return;
      debugPrint('[PanelView] Tunnel start error: ${e.runtimeType}');
      setState(() {
        final isEn = StorageService.currentLanguage == 'en';
        _tunnelError = isEn ? 'Failed to start aaPanel tunnel' : 'Ошибка запуска туннеля aaPanel';
      });
    }
  }

  Future<void> _initWebview(PanelConfig config, int port) async {
    final targetUrl = '${config.scheme}://127.0.0.1:$port${config.entryPath}';

    if (!Platform.isWindows) {
      if (mounted) {
        setState(() {
          _webviewFailed = true;
          _currentWebviewUrl = targetUrl;
        });
      }
      return;
    }

    try {
      if (!_envInitialized) {
        try {
          await WebviewController.initializeEnvironment();
          _envInitialized = true;
        } catch (_) {
          _envInitialized = true;
        }
      }

      final controller = WebviewController();
      try {
        await controller.initialize();
        await controller.setBackgroundColor(ClavisTheme.bg);

        _urlSub = controller.url.listen((url) {
          _currentWebviewUrl = url;
          if (url != 'about:blank' && !_isExpectedPanelUrl(url, port)) {
            // Block unexpected outbound navigation outside the tunneled local panel origin
            controller.loadUrl(targetUrl);
          }
        });

        _loadingSub = controller.loadingState.listen((state) {
          if (state == LoadingState.navigationCompleted) {
            _attemptAutologin(config, port);
          }
        });

        _loadErrorSub = controller.onLoadError.listen((error) {
          if (mounted) {
            setState(() {
              final isEn = StorageService.currentLanguage == 'en';
              final scheme = config.scheme == 'http' ? 'HTTPS' : 'HTTP';
              _loadErrorHint = isEn
                  ? "Failed to open aaPanel page ($error). The server may be running via $scheme or an incorrect port was specified (${config.remotePort})."
                  : "Не удалось открыть страницу aaPanel ($error). Возможно, сервер работает через $scheme или указан неверный порт (${config.remotePort}).";
            });
          }
        });

        await controller.loadUrl(targetUrl);
      } catch (_) {
        try {
          await controller.dispose();
        } catch (_) {}
        rethrow;
      }

      if (mounted) {
        setState(() {
          _webviewController = controller;
          _isWebviewReady = true;
        });
      } else {
        try {
          await controller.dispose();
        } catch (_) {}
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _webviewFailed = true;
          _isWebviewReady = true;
        });
      }
    }
  }

  bool _isExpectedPanelUrl(String rawUrl, int port) {
    final uri = Uri.tryParse(rawUrl);
    return uri != null &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        (uri.host == '127.0.0.1' || uri.host == 'localhost' || uri.host == '::1') &&
        uri.port == port;
  }

  Future<void> _attemptAutologin(PanelConfig config, int port) async {
    final controller = _webviewController;
    final currentUrl = _currentWebviewUrl;
    if (controller == null || currentUrl == null) return;
    if (!_isExpectedPanelUrl(currentUrl, port)) return;
    final u = config.username;
    final p = config.password;
    if (u == null || u.isEmpty) return;

    // Strictly match the configured entryPath or explicit /login route (never dashboard '/')
    final uri = Uri.tryParse(currentUrl);
    final path = uri?.path.toLowerCase() ?? '';
    final entryPath = config.entryPath.toLowerCase();
    final isLoginPage = (entryPath.isNotEmpty && path == entryPath) ||
        path == '/login' ||
        path.endsWith('/login');
    if (!isLoginPage) return;

    final expectedOrigin = '${uri!.scheme}://${uri.host}:${uri.port}';
    final expectedPath = uri.path;
    final js = '''
    (function() {
      const expectedOrigin = ${jsonEncode(expectedOrigin)};
      const expectedPath = ${jsonEncode(expectedPath)};
      function isSafeTarget() {
        return window.location.origin === expectedOrigin &&
               window.location.pathname === expectedPath;
      }
      function fill() {
        if (!isSafeTarget()) return true;
        const p = document.querySelector('input[type="password"]');
        if (!p) return false;
        const u = document.querySelector('input[name="username"], input[autocomplete="username"]') ||
                  (p.form && p.form.querySelector('input[type="text"]'));
        if (u) {
          u.value = ${jsonEncode(u)};
          u.dispatchEvent(new Event('input', { bubbles: true }));
          ${p != null && p.isNotEmpty ? 'p.value = ${jsonEncode(p)}; p.dispatchEvent(new Event("input", { bubbles: true }));' : ''}
          return true;
        }
        return false;
      }
      if (!fill()) {
        setTimeout(fill, 800);
      }
    })();
    ''';

    try {
      await controller.executeScript(js);
    } catch (_) {}
  }

  Future<void> _closePanel() async {
    await _tunnelService.stop();
    await _disposeWebview();
    if (mounted) {
      setState(() {
        _isPanelOpen = false;
        _activeTunnelPort = null;
        _tunnelError = null;
        _loadErrorHint = null;
      });
    }
  }

  Future<void> _copyCredential(String text, {bool isPassword = false}) async {
    final loc = AppLocalizations.of(context);
    if (isPassword) {
      try {
        await CredentialClipboard.copyPassword(text);
      } catch (_) {
        if (!mounted) return;
        _showNotification(StorageService.currentLanguage == 'ru'
            ? 'Не удалось безопасно скопировать пароль'
            : 'Could not copy the password securely');
        return;
      }
    } else {
      await Clipboard.setData(ClipboardData(text: text));
    }
    if (!mounted) return;
    _showNotification(isPassword
        ? (loc?.panelPasswordCopied ?? 'Пароль скопирован (очистится через 30 сек)')
        : (loc?.panelLoginCopied ?? 'Логин скопирован'));
  }

  void _showNotification(String msg) {
    _notificationTimer?.cancel();
    setState(() => _copiedNotification = msg);
    _notificationTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _copiedNotification = null);
    });
  }

  void _openInExternalBrowser() {
    if (_activeTunnelPort == null || _panelConfig == null) return;
    final scheme = _panelConfig!.scheme.toLowerCase().trim();
    if (scheme != 'http' && scheme != 'https') return;
    final port = _activeTunnelPort!;
    if (port < 1 || port > 65535) return;

    var entryPath = _panelConfig!.entryPath.trim();
    if (entryPath.isNotEmpty && !entryPath.startsWith('/')) {
      entryPath = '/$entryPath';
    }
    if (entryPath.contains('..') ||
        (entryPath.isNotEmpty && !RegExp(r'^/[a-zA-Z0-9_\-\./]*$').hasMatch(entryPath))) {
      return;
    }

    final uri = Uri.tryParse('$scheme://127.0.0.1:$port$entryPath');
    if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) return;
    if (uri.host != '127.0.0.1' && uri.host != 'localhost') return;

    final sanitizedUrl = uri.toString();
    try {
      if (Platform.isWindows) {
        final sysRoot = Platform.environment['SystemRoot'] ?? r'C:\Windows';
        final psExe = '$sysRoot\\System32\\WindowsPowerShell\\v1.0\\powershell.exe';
        Process.run(
          File(psExe).existsSync() ? psExe : 'powershell.exe',
          ['-NoProfile', '-NonInteractive', '-Command', r'Start-Process $env:CLAVIS_PANEL_URL'],
          environment: {'CLAVIS_PANEL_URL': sanitizedUrl},
        );
      } else if (Platform.isMacOS) {
        Process.run('/usr/bin/open', [sanitizedUrl]);
      } else {
        Process.run('xdg-open', [sanitizedUrl]);
      }
    } catch (e) {
      debugPrint('[PanelView] Failed to open external browser: ${e.runtimeType}');
    }
  }

  // --- UI Build Methods ---
  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    if (widget.hosts.isEmpty) {
      return WorkspaceEmpty(
        icon: Icons.dashboard_outlined,
        title: loc?.panelNoHosts ?? ClavisL10n.panelNoHosts,
        description: loc?.panelNoHostsSubtitle ?? 'Добавьте SSH-сервер для работы с панелью.',
        actions: [
          if (widget.onAddHost != null)
            ClavisPrimaryButton(label: loc?.addHostTitleNew ?? 'Новый SSH-сервер',
              icon: Icons.add, onTap: widget.onAddHost),
        ],
      );
    }

    return Column(
      children: [
        _buildTopBar(),
        if (_copiedNotification != null) _buildNotificationPill(),
        Expanded(child: _buildBody()),
      ],
    );
  }

  Widget _buildNotificationPill() {
    return Container(
      width: double.infinity,
      color: ClavisTheme.surface2,
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 16),
      child: Text(
        _copiedNotification!,
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: ClavisTheme.text1,
          fontFamily: ClavisTheme.fontFamily,
        ),
      ),
    );
  }

  Widget _buildTopBar() {
    final loc = AppLocalizations.of(context);
    final activeText = loc?.panelTunnelActive ?? ClavisL10n.panelTunnelActive;
    final openBrowserText = loc?.panelBtnOpenBrowser ?? ClavisL10n.panelBtnOpenBrowser;
    final refreshText = loc?.panelBtnRefresh ?? ClavisL10n.panelBtnRefresh;
    final closeText = loc?.panelBtnClose ?? ClavisL10n.panelBtnClose;
    final openPanelText = loc?.panelBtnOpen ?? 'Открыть панель';

    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: ClavisTheme.space16),
      child: Row(
        children: [
          // Host Selector dropdown
          Container(
            width: 168,
            height: ClavisTheme.controlHeight,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: ClavisTheme.surface2,
              borderRadius: BorderRadius.circular(ClavisTheme.radiusInput),
              border: Border.all(color: ClavisTheme.border),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                isExpanded: true,
                value: _selectedHostId,
                borderRadius: BorderRadius.circular(ClavisTheme.radiusInput),
                dropdownColor: ClavisTheme.surface2,
                icon: Icon(
                  Icons.keyboard_arrow_down,
                  size: 16,
                  color: ClavisTheme.text2,
                ),
                items: widget.hosts
                    .map((h) => DropdownMenuItem(
                          value: h.id,
                          child: Text(
                            h.name,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: ClavisTheme.text1,
                              fontSize: 13,
                              fontFamily: ClavisTheme.fontFamily,
                            ),
                          ),
                        ))
                    .toList(),
                onChanged: (val) {
                  if (val != null) _selectHost(val);
                },
              ),
            ),
          ),

          const Spacer(),

          if (_isPanelOpen) ...[
            // Status of tunnel: (● активен :порт)
            Container(
              height: 24,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              decoration: BoxDecoration(
                color: ClavisTheme.surface2,
                borderRadius: ClavisTheme.radiusSm,
                border: Border.all(color: ClavisTheme.border),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const ClavisStatusDot(status: ClavisHostStatus.connected),
                  const SizedBox(width: 6),
                  Text(
                    '$activeText :$_activeTunnelPort',
                    style: const TextStyle(
                      fontSize: 11,
                      fontFamily: ClavisTheme.fontMono,
                      fontWeight: FontWeight.w600,
                      color: ClavisTheme.text1,
                    ),
                  ),
                ],
              ),
            ),

            if (_panelConfig?.username != null && _panelConfig!.username!.isNotEmpty) ...[
              const SizedBox(width: ClavisTheme.space12),
              ClavisTertiaryButton(
                icon: Icons.person_outline,
                onTap: () => _copyCredential(_panelConfig!.username!),
              ),
            ],

            if (_panelConfig?.password != null && _panelConfig!.password!.isNotEmpty) ...[
              const SizedBox(width: ClavisTheme.space8),
              ClavisTertiaryButton(
                icon: Icons.lock_outline,
                onTap: () => _copyCredential(_panelConfig!.password!, isPassword: true),
              ),
            ],

            const SizedBox(width: ClavisTheme.space12),
            WorkspaceTool(
              label: openBrowserText,
              icon: Icons.open_in_browser,
              onTap: _openInExternalBrowser,
            ),

            const SizedBox(width: ClavisTheme.space12),
            WorkspaceTool(
              label: refreshText,
              icon: Icons.refresh,
              onTap: () {
                setState(() => _loadErrorHint = null);
                _webviewController?.reload();
              },
            ),

            const SizedBox(width: ClavisTheme.space12),
            WorkspaceTool(
              label: closeText,
              icon: Icons.close,
              onTap: _closePanel,
            ),
          ] else ...[
            if (_panelConfig != null && !_isManualEdit && !_isSearching) ...[
              ClavisPrimaryButton(
                label: openPanelText,
                icon: Icons.launch,
                onTap: () => _openPanel(_panelConfig!),
              ),
              const SizedBox(width: ClavisTheme.space12),
            ],
          ],

          const SizedBox(width: ClavisTheme.space8),
          _buildMoreMenu(),
        ],
      ),
    );
  }

  Widget _buildMoreMenu() {
    final loc = AppLocalizations.of(context);
    final configureText = loc?.panelBtnConfigure ?? ClavisL10n.panelBtnConfigure;
    final deleteText = loc?.panelDeleteSettings ?? 'Удалить настройки';

    return PopupMenuButton<String>(
      tooltip: '',
      icon: Icon(Icons.more_horiz, size: 18, color: ClavisTheme.text2),
      color: ClavisTheme.surface2,
      shape: RoundedRectangleBorder(
        borderRadius: ClavisTheme.radiusSm,
        side: BorderSide(color: ClavisTheme.border),
      ),
      itemBuilder: (context) => [
        PopupMenuItem<String>(
          value: 'configure',
          height: 32,
          child: Row(
            children: [
              Icon(Icons.tune, size: 14, color: ClavisTheme.text2),
              const SizedBox(width: ClavisTheme.space8),
              Text(
                configureText,
                style: const TextStyle(
                  fontSize: 13,
                  color: ClavisTheme.text1,
                  fontFamily: ClavisTheme.fontFamily,
                ),
              ),
            ],
          ),
        ),
        if (_panelConfig != null)
          PopupMenuItem<String>(
            value: 'delete',
            height: 32,
            child: Row(
              children: [
                Icon(Icons.delete_outline, size: 14, color: ClavisTheme.text2),
                const SizedBox(width: ClavisTheme.space8),
                Text(
                  deleteText,
                  style: const TextStyle(
                    fontSize: 13,
                    color: ClavisTheme.text1,
                    fontFamily: ClavisTheme.fontFamily,
                  ),
                ),
              ],
            ),
          ),
      ],
      onSelected: (val) {
        if (val == 'configure') {
          _openManualEdit();
        } else if (val == 'delete') {
          _deleteConfig();
        }
      },
    );
  }

  Widget _buildBody() {
    if (_isLoadingConfig) {
      return Center(
        child: SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            valueColor: AlwaysStoppedAnimation<Color>(ClavisTheme.text1),
          ),
        ),
      );
    }

    if (_isPanelOpen) {
      return _buildActivePanelView();
    }

    if (_isSearching) {
      return _buildSearchingView();
    }

    if (_foundPanel != null) {
      return _buildFoundConfirmationView();
    }

    if (_searchError != null) {
      return _buildSearchErrorView();
    }

    if (_isManualEdit) {
      return _buildManualFormView();
    }

    if (_panelConfig == null) {
      return _buildNotConnectedView();
    }

    return _buildConfiguredOverview();
  }

  // --- View States ---

  Widget _buildNotConnectedView() {
    final loc = AppLocalizations.of(context);
    return WorkspaceEmpty(
      icon: Icons.dashboard_outlined,
      title: loc?.panelNotConnectedTitle ?? ClavisL10n.panelNotConnectedTitle,
      description: loc?.panelNotConnectedSubtitle ?? ClavisL10n.panelNotConnectedSubtitle,
      actions: [
        ClavisPrimaryButton(label: loc?.panelBtnAutoSearch ?? ClavisL10n.panelBtnAutoSearch,
          icon: Icons.search, onTap: _startAutoSearch),
        ClavisSecondaryButton(label: loc?.panelBtnAddManual ?? ClavisL10n.panelBtnAddManual,
          icon: Icons.edit_outlined, onTap: _openManualEdit),
      ],
    );
  }

  Widget _buildSearchingView() {
    final loc = AppLocalizations.of(context);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              valueColor: AlwaysStoppedAnimation<Color>(ClavisTheme.text1),
            ),
          ),
          const SizedBox(height: ClavisTheme.space16),
          Text(
            loc?.panelSearching ?? ClavisL10n.panelSearching,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: ClavisTheme.text1,
              fontFamily: ClavisTheme.fontFamily,
            ),
          ),
          const SizedBox(height: ClavisTheme.space8),
          Text(
            loc?.panelSearchingDetail ?? 'Выполняем команду bt default через отдельный SSH-канал…',
            style: TextStyle(
              fontSize: 13,
              color: ClavisTheme.text2,
              fontFamily: ClavisTheme.fontFamily,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFoundConfirmationView() {
    final loc = AppLocalizations.of(context);
    final found = _foundPanel!;
    return Center(
      child: Container(
        width: 440,
        padding: const EdgeInsets.all(ClavisTheme.space16),
        decoration: BoxDecoration(
          color: ClavisTheme.surface1,
          borderRadius: BorderRadius.circular(ClavisTheme.radiusCard),
          border: Border.all(color: ClavisTheme.border),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              loc?.panelFoundTitle ?? ClavisL10n.panelFoundTitle,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: ClavisTheme.text1,
                fontFamily: ClavisTheme.fontFamily,
              ),
            ),
            const SizedBox(height: ClavisTheme.space4),
            Text(
              loc?.panelFoundSubtitle ?? (loc?.addHostLabelPassphrase.contains('optional') == true ? 'Found connection parameters on server:' : 'Найдены параметры подключения к панели на сервере:'),
              style: TextStyle(
                fontSize: 13,
                color: ClavisTheme.text2,
                fontFamily: ClavisTheme.fontFamily,
              ),
            ),
            const SizedBox(height: ClavisTheme.space16),
            _buildDetailRow(loc?.panelProtocol ?? 'Протокол', found.scheme.toUpperCase()),
            _buildDetailRow(loc?.panelPort ?? 'Порт', found.port.toString()),
            _buildDetailRow(
              loc?.panelEntryPath ?? 'Путь входа',
              found.entryPath.isNotEmpty ? found.entryPath : '—',
            ),
            _buildDetailRow(loc?.panelLogin ?? 'Логин', found.username ?? '—'),
            _buildDetailRow(
              loc?.panelPasswordLabel ?? 'Пароль',
              found.password != null ? '••••••••' : '—',
            ),
            const SizedBox(height: ClavisTheme.space24),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                ClavisSecondaryButton(
                  label: loc?.btnCancel ?? 'Отмена',
                  onTap: () => setState(() => _foundPanel = null),
                ),
                const SizedBox(width: ClavisTheme.space12),
                ClavisPrimaryButton(
                  label: loc?.panelBtnSaveAndOpen ?? ClavisL10n.panelSaveAndOpen,
                  icon: Icons.check,
                  onTap: _saveFoundAndOpen,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchErrorView() {
    final loc = AppLocalizations.of(context);
    return Center(
      child: Container(
        width: 440,
        padding: const EdgeInsets.all(ClavisTheme.space16),
        decoration: BoxDecoration(
          color: ClavisTheme.surface1,
          borderRadius: BorderRadius.circular(ClavisTheme.radiusCard),
          border: Border.all(color: ClavisTheme.border),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.info_outline, size: 20, color: ClavisTheme.text2),
                const SizedBox(width: ClavisTheme.space8),
                Expanded(
                  child: Text(
                    _searchError ?? (loc?.panelNotFound ?? ClavisL10n.panelNotFound),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: ClavisTheme.text1,
                      fontFamily: ClavisTheme.fontFamily,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: ClavisTheme.space12),
            Text(
              loc?.panelNotFoundHint ?? 'Убедитесь, что aaPanel установлена на сервере, или задайте порт и путь вручную.',
              style: TextStyle(
                fontSize: 13,
                color: ClavisTheme.text2,
                fontFamily: ClavisTheme.fontFamily,
              ),
            ),
            const SizedBox(height: ClavisTheme.space24),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                ClavisSecondaryButton(
                  label: loc?.panelBack ?? 'Назад',
                  onTap: () => setState(() => _searchError = null),
                ),
                const SizedBox(width: ClavisTheme.space12),
                ClavisSecondaryButton(
                  label: loc?.panelBtnAddManual ?? ClavisL10n.panelBtnAddManual,
                  icon: Icons.edit_outlined,
                  onTap: _openManualEdit,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildManualFormView() {
    final loc = AppLocalizations.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(ClavisTheme.space16),
        child: Container(
          width: 440,
          padding: const EdgeInsets.all(ClavisTheme.space16),
          decoration: BoxDecoration(
            color: ClavisTheme.surface1,
            borderRadius: BorderRadius.circular(ClavisTheme.radiusCard),
            border: Border.all(color: ClavisTheme.border),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                loc?.panelConfigTitle ?? 'Настройка aaPanel',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: ClavisTheme.text1,
                  fontFamily: ClavisTheme.fontFamily,
                ),
              ),
              const SizedBox(height: ClavisTheme.space16),

              // Protocol selector
              Text(loc?.panelProtocol ?? 'Протокол', style: ClavisTheme.captionCaps),
              const SizedBox(height: ClavisTheme.space8),
              Row(
                children: [
                  _buildProtocolButton('HTTP', _formScheme == 'http', () {
                    setState(() => _formScheme = 'http');
                  }),
                  const SizedBox(width: ClavisTheme.space12),
                  _buildProtocolButton('HTTPS', _formScheme == 'https', () {
                    setState(() => _formScheme = 'https');
                  }),
                ],
              ),
              const SizedBox(height: ClavisTheme.space16),

              // Port field
              Text(loc?.panelPort ?? 'Порт панели', style: ClavisTheme.captionCaps),
              const SizedBox(height: ClavisTheme.space8),
              _buildStyledInputField(
                controller: _portController,
                hintText: '8888',
                keyboardType: TextInputAction.next,
              ),
              const SizedBox(height: ClavisTheme.space16),

              // Entry Path
              Text(loc?.panelEntryPath ?? 'Секретный путь входа (entryPath)', style: ClavisTheme.captionCaps),
              const SizedBox(height: ClavisTheme.space8),
              _buildStyledInputField(
                controller: _pathController,
                hintText:
                    '/ab12cd34 (${loc?.addHostLabelPassphrase.contains('optional') == true ? 'optional' : 'необязательно'})',
                keyboardType: TextInputAction.next,
              ),
              const SizedBox(height: ClavisTheme.space16),

              // Username
              Text(loc?.panelUsername ?? 'Логин панели', style: ClavisTheme.captionCaps),
              const SizedBox(height: ClavisTheme.space8),
              _buildStyledInputField(
                controller: _usernameController,
                hintText: 'aaPanel username',
                keyboardType: TextInputAction.next,
              ),
              const SizedBox(height: ClavisTheme.space16),

              // Password
              Text(loc?.panelPassword ?? 'Пароль панели', style: ClavisTheme.captionCaps),
              const SizedBox(height: ClavisTheme.space8),
              Container(
                height: ClavisTheme.controlHeight,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: ClavisTheme.surface2,
                  borderRadius: BorderRadius.circular(ClavisTheme.radiusInput),
                  border: Border.all(color: ClavisTheme.border),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _passwordController,
                        obscureText: !_isPasswordVisible,
                        cursorColor: ClavisTheme.fg,
                        style: const TextStyle(
                          color: ClavisTheme.text1,
                          fontSize: 13,
                          fontFamily: ClavisTheme.fontFamily,
                        ),
                        decoration: InputDecoration(
                          isDense: true,
                          border: InputBorder.none,
                          hintText: '••••••••',
                          hintStyle: TextStyle(
                            color: ClavisTheme.text3,
                            fontSize: 13,
                            fontFamily: ClavisTheme.fontFamily,
                          ),
                        ),
                      ),
                    ),
                    InkWell(
                      onTap: () => setState(() => _isPasswordVisible = !_isPasswordVisible),
                      child: Icon(
                        _isPasswordVisible
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        size: 16,
                        color: ClavisTheme.text2,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: ClavisTheme.space24),
              Row(
                children: [
                  if (_panelConfig != null) ...[
                    ClavisSecondaryButton(
                      label: loc?.btnDelete ?? 'Удалить',
                      icon: Icons.delete_outline,
                      onTap: _deleteConfig,
                    ),
                  ],
                  const Spacer(),
                  ClavisSecondaryButton(
                    label: loc?.btnCancel ?? 'Отмена',
                    onTap: () => setState(() => _isManualEdit = false),
                  ),
                  const SizedBox(width: ClavisTheme.space12),
                  ClavisPrimaryButton(
                    label: loc?.panelBtnSaveAndOpen ?? 'Сохранить и открыть',
                    icon: Icons.check,
                    onTap: _saveManualConfig,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildProtocolButton(String label, bool isSelected, VoidCallback onTap) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(ClavisTheme.radiusInput),
        child: Container(
          height: ClavisTheme.controlHeight,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: isSelected ? ClavisTheme.surface3 : ClavisTheme.surface2,
            borderRadius: BorderRadius.circular(ClavisTheme.radiusInput),
            border: Border.all(
              color: isSelected ? ClavisTheme.text1 : ClavisTheme.border,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
              color: isSelected ? ClavisTheme.text1 : ClavisTheme.text2,
              fontFamily: ClavisTheme.fontFamily,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildConfiguredOverview() {
    final loc = AppLocalizations.of(context);
    final cfg = _panelConfig!;
    return Center(
      child: Container(
        width: 440,
        padding: const EdgeInsets.all(ClavisTheme.space16),
        decoration: BoxDecoration(
          color: ClavisTheme.surface1,
          borderRadius: BorderRadius.circular(ClavisTheme.radiusCard),
          border: Border.all(color: ClavisTheme.border),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.dashboard_outlined, size: 28, color: ClavisTheme.text1),
                const SizedBox(width: ClavisTheme.space12),
                Expanded(
                  child: Text(
                    loc?.panelConfiguredTitle ?? 'aaPanel настроена',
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
            const SizedBox(height: ClavisTheme.space16),
            _buildDetailRow(loc?.panelRemoteAddress ?? 'Удалённый адрес', '${cfg.scheme}://127.0.0.1:${cfg.remotePort}${cfg.entryPath}'),
            if (cfg.username != null) _buildDetailRow(loc?.panelLogin ?? 'Логин', cfg.username!),
            if (cfg.password != null) _buildDetailRow(loc?.panelPasswordLabel ?? 'Пароль', '••••••••'),
            const SizedBox(height: ClavisTheme.space24),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                ClavisSecondaryButton(
                  label: loc?.panelBtnEdit ?? 'Изменить',
                  icon: Icons.edit_outlined,
                  onTap: _openManualEdit,
                ),
                const SizedBox(width: ClavisTheme.space12),
                ClavisPrimaryButton(
                  label: loc?.panelBtnOpen ?? 'Открыть панель',
                  icon: Icons.launch,
                  onTap: () => _openPanel(cfg),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLoadErrorBanner() {
    final loc = AppLocalizations.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: ClavisTheme.space16, vertical: 8),
      decoration: BoxDecoration(
        color: ClavisTheme.surface2,
        border: Border(bottom: BorderSide(color: ClavisTheme.border)),
      ),
      child: Row(
        children: [
          Icon(Icons.warning_amber_rounded, size: 16, color: ClavisTheme.text1),
          const SizedBox(width: ClavisTheme.space12),
          Expanded(
            child: Text(
              _loadErrorHint!,
              style: const TextStyle(
                fontSize: 12,
                color: ClavisTheme.text1,
                fontFamily: ClavisTheme.fontFamily,
              ),
            ),
          ),
          const SizedBox(width: ClavisTheme.space12),
          ClavisSecondaryButton(
            label: _panelConfig?.scheme == 'http'
                ? (loc?.panelSwitchToHttps ?? 'Переключить на HTTPS')
                : (loc?.panelSwitchToHttp ?? 'Переключить на HTTP'),
            icon: Icons.swap_horiz,
            onTap: _toggleSchemeAndReload,
          ),
          const SizedBox(width: ClavisTheme.space12),
          ClavisPrimaryButton(
            label: loc?.panelBtnAutoSearch ?? 'Найти автоматически',
            icon: Icons.search,
            onTap: () {
              _closePanel();
              _startAutoSearch();
            },
          ),
        ],
      ),
    );
  }

  Widget _buildActivePanelView() {
    final loc = AppLocalizations.of(context);
    return Column(
      children: [
        // Optional error banner when remote port refused or WebView failed to load
        if (_loadErrorHint != null) _buildLoadErrorBanner(),

        // WebView or error/fallback container
        Expanded(
          child: _tunnelError != null
              ? Center(
                  child: Container(
                    width: 400,
                    padding: const EdgeInsets.all(ClavisTheme.space16),
                    decoration: BoxDecoration(
                      color: ClavisTheme.surface1,
                      borderRadius: BorderRadius.circular(ClavisTheme.radiusCard),
                      border: Border.all(color: ClavisTheme.border),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.warning_amber_rounded, size: 36, color: ClavisTheme.text1),
                        const SizedBox(height: ClavisTheme.space12),
                        Text(
                          _tunnelError!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: ClavisTheme.text1,
                            fontFamily: ClavisTheme.fontFamily,
                          ),
                        ),
                        const SizedBox(height: ClavisTheme.space16),
                        ClavisPrimaryButton(
                          label: loc?.sessionReconnect ?? ClavisL10n.panelBtnReconnect,
                          onTap: () => _openPanel(_panelConfig!),
                        ),
                      ],
                    ),
                  ),
                )
              : _webviewFailed
                  ? Center(
                      child: Container(
                        width: 440,
                        padding: const EdgeInsets.all(ClavisTheme.space16),
                        decoration: BoxDecoration(
                          color: ClavisTheme.surface1,
                          borderRadius: BorderRadius.circular(ClavisTheme.radiusCard),
                          border: Border.all(color: ClavisTheme.border),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.open_in_browser, size: 40, color: ClavisTheme.text2),
                            const SizedBox(height: ClavisTheme.space12),
                            Text(
                              loc?.panelTunnelRunning ?? 'Туннель запущен',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: ClavisTheme.text1,
                                fontFamily: ClavisTheme.fontFamily,
                              ),
                            ),
                            const SizedBox(height: ClavisTheme.space8),
                            Text(
loc?.panelWebviewUnavailableDesc(_activeTunnelPort ?? 0) ??
                                  'Панель доступна по адресу 127.0.0.1:$_activeTunnelPort. Встроенный просмотрщик WebView2 недоступен. Откройте панель в системном браузере.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 13,
                                color: ClavisTheme.text2,
                                fontFamily: ClavisTheme.fontFamily,
                              ),
                            ),
                            const SizedBox(height: ClavisTheme.space24),
                            ClavisPrimaryButton(
                              label: loc?.panelBtnOpenBrowser ?? 'В браузере',
                              icon: Icons.open_in_browser,
                              onTap: _openInExternalBrowser,
                            ),
                          ],
                        ),
                      ),
                    )
                  : (_webviewController != null && _isWebviewReady)
                      ? Webview(_webviewController!)
                      : Center(
                          child: SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor:
                                  AlwaysStoppedAnimation<Color>(ClavisTheme.text1),
                            ),
                          ),
                        ),
        ),
      ],
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              color: ClavisTheme.text2,
              fontFamily: ClavisTheme.fontFamily,
            ),
          ),
          Text(
            value,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: ClavisTheme.text1,
              fontFamily: ClavisTheme.fontFamily,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStyledInputField({
    required TextEditingController controller,
    required String hintText,
    TextInputAction? keyboardType,
  }) {
    return Container(
      height: ClavisTheme.controlHeight,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: ClavisTheme.surface2,
        borderRadius: BorderRadius.circular(ClavisTheme.radiusInput),
        border: Border.all(color: ClavisTheme.border),
      ),
      child: TextField(
        controller: controller,
        cursorColor: ClavisTheme.fg,
        textInputAction: keyboardType,
        style: const TextStyle(
          color: ClavisTheme.text1,
          fontSize: 13,
          fontFamily: ClavisTheme.fontFamily,
        ),
        decoration: InputDecoration(
          isDense: true,
          border: InputBorder.none,
          hintText: hintText,
          hintStyle: TextStyle(
            color: ClavisTheme.text3,
            fontSize: 13,
            fontFamily: ClavisTheme.fontFamily,
          ),
        ),
      ),
    );
  }
}
