class SshTunnel {
  final String id;
  final String name;
  final String hostId;
  final int localPort;
  final String remoteHost;
  final int remotePort;
  bool isRunning;

  SshTunnel({
    required this.id,
    required this.name,
    required this.hostId,
    required this.localPort,
    required this.remoteHost,
    required this.remotePort,
    this.isRunning = false,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'hostId': hostId,
        'localPort': localPort,
        'remoteHost': remoteHost,
        'remotePort': remotePort,
      };

  factory SshTunnel.fromJson(Map<String, dynamic> json) => SshTunnel(
        id: json['id'] as String,
        name: json['name'] as String,
        hostId: json['hostId'] as String,
        localPort: json['localPort'] as int,
        remoteHost: (json['remoteHost'] as String?) ?? '127.0.0.1',
        remotePort: json['remotePort'] as int,
        isRunning: false,
      );
}
