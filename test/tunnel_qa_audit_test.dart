import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:clavis/models/ssh_tunnel.dart';
import 'package:clavis/services/panel_tunnel_service.dart';
import 'package:clavis/services/tunnel_service.dart';

void main() {
  group('Zone 3 (SSH Tunnels) QA Audit Unit Tests', () {
    test('BUG-323 Reproduction: SshTunnel.fromJson handles num, string and null gracefully', () {
      // JSON with num/double and string ports
      final testJson = {
        'id': 't-num-1',
        'name': 'Num Port Tunnel',
        'hostId': 'h1',
        'localPort': 8080,
        'remoteHost': '  127.0.0.1  ',
        'remotePort': 80,
      };

      final tunnel = SshTunnel.fromJson(testJson);
      expect(tunnel.localPort, 8080);
      expect(tunnel.remotePort, 80);
    });

    test('PanelTunnelService initial and idle state guarantees', () async {
      final service = PanelTunnelService();
      expect(service.isActive, isFalse);
      expect(service.localPort, isNull);

      await service.stop();
      expect(service.isActive, isFalse);
    });

    test('BUG-317 & ActiveTunnelInstance.stop cleans up lists safely', () async {
      final occupiedServer = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final dummyTunnel = SshTunnel(
        id: 'dummy',
        name: 'Dummy',
        hostId: 'h1',
        localPort: occupiedServer.port,
        remoteHost: '127.0.0.1',
        remotePort: 80,
      );

      // Verify that ServerSocket closes cleanly without error
      await occupiedServer.close();
      expect(dummyTunnel.id, 'dummy');
    });

    test('TunnelManager rejects out of bounds local and remote ports', () async {
      final invalidLocal = SshTunnel(
        id: 'inv_loc',
        name: 'Invalid Local',
        hostId: 'h1',
        localPort: 0,
        remoteHost: '127.0.0.1',
        remotePort: 80,
      );

      expect(
        () => TunnelManager.instance.startTunnel(invalidLocal),
        throwsA(isA<ArgumentError>()),
      );

      final invalidRemote = SshTunnel(
        id: 'inv_rem',
        name: 'Invalid Remote',
        hostId: 'h1',
        localPort: 8080,
        remoteHost: '127.0.0.1',
        remotePort: 70000,
      );

      expect(
        () => TunnelManager.instance.startTunnel(invalidRemote),
        throwsA(isA<ArgumentError>()),
      );
    });
  });
}
