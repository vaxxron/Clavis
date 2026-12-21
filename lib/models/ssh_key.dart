class SshKey {
  final String id;
  final String name;
  final String type; // 'ed25519', 'rsa'
  final String publicKey;
  final String privateKey;
  final String? passphrase;
  final DateTime createdAt;

  SshKey({
    required this.id,
    required this.name,
    required this.type,
    required this.publicKey,
    required this.privateKey,
    this.passphrase,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'type': type,
        'publicKey': publicKey,
        'privateKey': privateKey,
        'passphrase': passphrase,
        'createdAt': createdAt.toIso8601String(),
      };

  factory SshKey.fromJson(Map<String, dynamic> json) => SshKey(
        id: json['id'] as String,
        name: json['name'] as String,
        type: (json['type'] as String?) ?? 'ed25519',
        publicKey: json['publicKey'] as String,
        privateKey: json['privateKey'] as String,
        passphrase: json['passphrase'] as String?,
        createdAt: json['createdAt'] != null
            ? DateTime.parse(json['createdAt'] as String)
            : DateTime.now(),
      );
}
