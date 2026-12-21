import 'dart:convert';

class PanelConfig {
  final String hostId;
  final String scheme; // 'http' or 'https'
  final int remotePort;
  final String entryPath; // e.g. '/ab12cd34' or ''
  final String? username;
  final String? password;

  const PanelConfig({
    required this.hostId,
    this.scheme = 'http',
    this.remotePort = 8888,
    this.entryPath = '',
    this.username,
    this.password,
  });

  Map<String, dynamic> toMap() {
    return {
      'hostId': hostId,
      'scheme': scheme,
      'remotePort': remotePort,
      'entryPath': entryPath,
      'username': username,
      'password': password,
    };
  }

  factory PanelConfig.fromMap(Map<String, dynamic> map) {
    final rawScheme = ((map['scheme'] as String?) ?? 'http').toLowerCase();
    final safeScheme = rawScheme == 'https' ? 'https' : 'http';
    final rawPort = (map['remotePort'] as num?)?.toInt() ?? 8888;
    final safePort = (rawPort >= 1 && rawPort <= 65535) ? rawPort : 8888;
    final rawPath = (map['entryPath'] as String?) ?? '';
    final safePath = (rawPath.isEmpty ||
            (!rawPath.contains('..') &&
                !rawPath.startsWith('//') &&
                RegExp(r'^/[A-Za-z0-9._~/-]{0,255}$').hasMatch(rawPath)))
        ? rawPath
        : '';
    return PanelConfig(
      hostId: (map['hostId'] as String?) ?? '',
      scheme: safeScheme,
      remotePort: safePort,
      entryPath: safePath,
      username: map['username'] as String?,
      password: map['password'] as String?,
    );
  }

  String toJson() => json.encode(toMap());

  factory PanelConfig.fromJson(String source) =>
      PanelConfig.fromMap(json.decode(source) as Map<String, dynamic>);
}
