import '../models/ssh_host.dart';

class HostDraft {
  final String? id;
  final String? name;
  final String host;
  final String username;
  final int port;
  final SshAuthType authType;
  final String? privateKey;

  const HostDraft({
    this.id,
    this.name,
    required this.host,
    required this.username,
    this.port = 22,
    this.authType = SshAuthType.password,
    this.privateKey,
  });

  factory HostDraft.fromHost(SshHost host) {
    return HostDraft(
      id: host.id,
      name: host.name,
      host: host.host,
      username: host.username,
      port: host.port,
      authType: host.authType,
      privateKey: host.privateKey,
    );
  }
}

enum DuplicateCheckStatus { none, sameAddressOtherUser, exact }

class DuplicateCheckResult {
  final DuplicateCheckStatus status;
  final SshHost? existingHost;

  const DuplicateCheckResult({
    required this.status,
    this.existingHost,
  });

  bool get isExact => status == DuplicateCheckStatus.exact;
  bool get isSameAddressOtherUser => status == DuplicateCheckStatus.sameAddressOtherUser;
  bool get isNone => status == DuplicateCheckStatus.none;

  static const none = DuplicateCheckResult(status: DuplicateCheckStatus.none);

  factory DuplicateCheckResult.exact(SshHost host) =>
      DuplicateCheckResult(status: DuplicateCheckStatus.exact, existingHost: host);

  factory DuplicateCheckResult.sameAddressOtherUser(SshHost host) =>
      DuplicateCheckResult(status: DuplicateCheckStatus.sameAddressOtherUser, existingHost: host);
}

/// Checks whether [draft] duplicates any host in [existing].
///
/// Rules:
/// - Address is trimmed and lowercased.
/// - Username is case-sensitive and trimmed.
/// - Port defaults to 22 if <= 0.
/// - Exact match (address + port + user): returns [DuplicateCheckStatus.exact].
/// - Same address + port, but different user: returns [DuplicateCheckStatus.sameAddressOtherUser].
/// - [ignoreHostId] allows editing an existing host without colliding with itself.
String _normalizeHostAddress(String raw) {
  var addr = raw.trim().toLowerCase();
  if (addr.startsWith('[') && addr.endsWith(']') && addr.length > 2) {
    addr = addr.substring(1, addr.length - 1);
  }
  while (addr.endsWith('.')) {
    addr = addr.substring(0, addr.length - 1);
  }
  return addr;
}

DuplicateCheckResult checkDuplicate(
  List<SshHost> existing,
  HostDraft draft, {
  String? ignoreHostId,
}) {
  final draftAddress = _normalizeHostAddress(draft.host);
  if (draftAddress.isEmpty) {
    return DuplicateCheckResult.none;
  }

  final draftUser = draft.username.trim();
  final draftPort = draft.port <= 0 ? 22 : draft.port;
  final effectiveIgnoreId = ignoreHostId ?? draft.id;

  SshHost? sameAddressMatch;

  for (final host in existing) {
    if (effectiveIgnoreId != null && host.id == effectiveIgnoreId) {
      continue;
    }

    final existingAddress = _normalizeHostAddress(host.host);
    final existingPort = host.port <= 0 ? 22 : host.port;
    final existingUser = host.username.trim();

    if (existingAddress == draftAddress && existingPort == draftPort) {
      if (existingUser == draftUser) {
        return DuplicateCheckResult.exact(host);
      } else {
        sameAddressMatch ??= host;
      }
    }
  }

  if (sameAddressMatch != null) {
    return DuplicateCheckResult.sameAddressOtherUser(sameAddressMatch);
  }

  return DuplicateCheckResult.none;
}
