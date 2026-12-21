class SshSnippet {
  final String id;
  final String title;
  final String command;

  SshSnippet({
    required this.id,
    required this.title,
    required this.command,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'command': command,
      };

  factory SshSnippet.fromJson(Map<String, dynamic> json) => SshSnippet(
        id: json['id'] as String,
        title: json['title'] as String,
        command: json['command'] as String,
      );
}
