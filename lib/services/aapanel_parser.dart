class ParsedPanel {
  final String scheme; // 'http' or 'https'
  final int port;
  final String entryPath; // e.g. '/ab12cd34' or ''
  final String? username;
  final String? password;

  const ParsedPanel({
    required this.scheme,
    required this.port,
    required this.entryPath,
    this.username,
    this.password,
  });

  @override
  String toString() {
    return 'ParsedPanel(scheme: $scheme, port: $port, entryPath: $entryPath, username: $username, password: ${password != null ? '***' : null})';
  }
}

/// Pure function to parse aaPanel terminal output (from `bt 14` or `bt default`).
///
/// Strips ANSI escape sequences, extracts URL (preferring Internal address),
/// ignores host from URL (since it will be routed over 127.0.0.1 tunnel),
/// extracts username and password if present.
/// If no URL is found, returns null.
ParsedPanel? parseAaPanelOutput(String text) {
  if (text.isEmpty) return null;

  // 1. Strip ANSI escape sequences: OSC, DCS/APC, CSI (7-bit & 8-bit C1), and BiDi/control chars [BUG-412]
  final cleanText = text
      .replaceAll(RegExp(r'(?:\x1B\]|\x9D)[^\x07\x1B\x9C]*(?:\x07|\x1B\\|\x9C)'), '')
      .replaceAll(RegExp(r'\x1B[PX^_].*?\x1B\\', dotAll: true), '')
      .replaceAll(RegExp(r'(?:\x1B\[|\x9B)[0-9;?: ]*[a-zA-Z]'), '')
      .replaceAll(
        RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F\x7F-\x9F\u200E\u200F\u061C\u202A-\u202E\u2066-\u2069]'),
        '',
      )
      .replaceAll('\r', '');

  final lines = cleanText.split('\n');

  String? foundUrlString;
  String? username;
  String? password;

  // URL matching pattern
  final urlRegex = RegExp(r'https?://[^\s<>"{}|\\^`]+', caseSensitive: false);

  // Pass 1: Look for internal / local / LAN address first [BUG-411]
  for (final line in lines) {
    final lower = line.toLowerCase();
    if (lower.contains('internal') ||
        lower.contains('local') ||
        lower.contains('внутренн') ||
        lower.contains('локальн') ||
        lower.contains('内网')) {
      final match = urlRegex.firstMatch(line);
      if (match != null) {
        foundUrlString = match.group(0);
        break;
      }
    }
  }

  // Pass 2: If no internal address found, look for any line with a valid URL
  if (foundUrlString == null) {
    for (final line in lines) {
      final match = urlRegex.firstMatch(line);
      if (match != null) {
        foundUrlString = match.group(0);
        break;
      }
    }
  }

  if (foundUrlString == null) {
    return null;
  }

  // Clean trailing punctuations like dots, commas, closing parens/brackets (preserving IPv6 like [::1]) [BUG-411]
  while (foundUrlString!.endsWith('.') ||
      foundUrlString.endsWith(',') ||
      foundUrlString.endsWith(')') ||
      foundUrlString.endsWith('>') ||
      (foundUrlString.endsWith(']') && !foundUrlString.contains('['))) {
    foundUrlString = foundUrlString.substring(0, foundUrlString.length - 1);
  }

  if (foundUrlString.contains('..')) {
    return null;
  }
  final uri = Uri.tryParse(foundUrlString);
  if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
    return null;
  }

  final scheme = uri.scheme.toLowerCase();
  final port = uri.hasPort
      ? uri.port
      : (scheme == 'https' ? 443 : 8888);
  if (port < 1 || port > 65535) {
    return null;
  }

  var entryPath = uri.path.trim();
  if (entryPath == '/') entryPath = '';
  if (entryPath.isNotEmpty && !entryPath.startsWith('/')) {
    entryPath = '/$entryPath';
  }
  if (entryPath.endsWith('/') && entryPath.length > 1) {
    entryPath = entryPath.substring(0, entryPath.length - 1);
  }
  if (entryPath.contains('..') ||
      entryPath.startsWith('//') ||
      entryPath.length > 256 ||
      (entryPath.isNotEmpty && !RegExp(r'^/[A-Za-z0-9._~/-]*$').hasMatch(entryPath))) {
    return null;
  }

  // Pass 3: Extract username and password without quadratic whitespace backtracking
  final userRegex = RegExp(
    r'(?:^|[\s,;|])(?:username|логин|пользователь|用户名)\s*(?:[:：]\s*)?([^\s]+)',
    caseSensitive: false,
  );
  final passRegex = RegExp(
    r'(?:^|[\s,;|])(?:password|пароль|密码)\s*(?:[:：]\s*)?([^\s]+)',
    caseSensitive: false,
  );

  for (final rawLine in lines) {
    final line = rawLine.trim();
    if (username == null) {
      final match = userRegex.firstMatch(line);
      if (match != null) {
        final val = match.group(1)?.trim();
        if (val != null && val.isNotEmpty) {
          username = val;
        }
      }
    }

    if (password == null) {
      final match = passRegex.firstMatch(line);
      if (match != null) {
        final val = match.group(1)?.trim();
        if (val != null && val.isNotEmpty) {
          password = val;
        }
      }
    }
  }

  return ParsedPanel(
    scheme: scheme,
    port: port,
    entryPath: entryPath,
    username: username,
    password: password,
  );
}
