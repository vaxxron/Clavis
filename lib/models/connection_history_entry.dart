class ConnectionHistoryEntry {
  final String? hostId;
  final String host;
  final String username;
  final int port;
  final String? name;
  final DateTime timestamp;

  const ConnectionHistoryEntry({
    this.hostId,
    required this.host,
    this.username = 'root',
    this.port = 22,
    this.name,
    required this.timestamp,
  });

  Map<String, dynamic> toMap() => {
        'hostId': hostId,
        'host': host,
        'username': username,
        'port': port,
        'name': name,
        'timestamp': timestamp.millisecondsSinceEpoch,
      };

  factory ConnectionHistoryEntry.fromMap(Map<String, dynamic> map) => ConnectionHistoryEntry(
        hostId: map['hostId'] as String?,
        host: (map['host'] as String?) ?? '',
        username: (map['username'] as String?) ?? 'root',
        port: (map['port'] as num?)?.toInt() ?? 22,
        name: map['name'] as String?,
        timestamp: DateTime.fromMillisecondsSinceEpoch(
          (map['timestamp'] as num?)?.toInt() ?? 0,
        ),
      );
}
