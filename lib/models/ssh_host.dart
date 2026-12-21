import 'dart:convert';

enum SshAuthType { password, privateKey }

class SshHost {
  final String id;
  final String name;
  final String host;
  final int port;
  final String username;
  final SshAuthType authType;
  final String? password;
  final String? privateKey;
  final String? passphrase;
  final String group;

  SshHost({
    required this.id,
    required this.name,
    required this.host,
    this.port = 22,
    this.username = 'root',
    this.authType = SshAuthType.password,
    this.password,
    this.privateKey,
    this.passphrase,
    this.group = 'Default',
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'host': host,
      'port': port,
      'username': username,
      'authType': authType.index,
      'password': password,
      'privateKey': privateKey,
      'passphrase': passphrase,
      'group': group,
    };
  }

  factory SshHost.fromMap(Map<String, dynamic> map) {
    final rawAuthIdx = (map['authType'] as num?)?.toInt() ?? 0;
    final safeAuthIdx = rawAuthIdx.clamp(0, SshAuthType.values.length - 1);
    final rawPort = (map['port'] as num?)?.toInt() ?? 22;
    return SshHost(
      id: map['id'] as String,
      name: map['name'] as String,
      host: map['host'] as String,
      port: (rawPort >= 1 && rawPort <= 65535) ? rawPort : 22,
      username: (map['username'] as String?) ?? 'root',
      authType: SshAuthType.values[safeAuthIdx],
      password: map['password'] as String?,
      privateKey: map['privateKey'] as String?,
      passphrase: map['passphrase'] as String?,
      group: (map['group'] as String?) ?? 'Default',
    );
  }

  String toJson() => json.encode(toMap());

  factory SshHost.fromJson(String source) =>
      SshHost.fromMap(json.decode(source) as Map<String, dynamic>);
}
