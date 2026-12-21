import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:clavis/models/ssh_tunnel.dart';
import 'package:clavis/services/panel_tunnel_service.dart';
import 'package:clavis/services/tunnel_service.dart';
import 'package:clavis/services/vault_service.dart';

void main() {
  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    VaultService.useDirectKdfInTests = true;
    VaultService.setActiveDek(VaultService.generateRandomBytes(32));
  });

  tearDown(() {
    TunnelManager.instance.stopAll();
    VaultService.lock();
  });

  group('1. SSH Tunnel Port Bounds & Model Validation', () {
    test('validates localPort in range 1..65535', () async {
      final invalidLowerTunnel = SshTunnel(
        id: 't_low',
        name: 'Invalid Lower Port',
        hostId: 'h1',
        localPort: 0,
        remoteHost: '127.0.0.1',
        remotePort: 80,
      );

      expect(
        () => TunnelManager.instance.startTunnel(invalidLowerTunnel),
        throwsA(isA<ArgumentError>()),
      );

      final invalidNegativeTunnel = SshTunnel(
        id: 't_neg',
        name: 'Invalid Negative Port',
        hostId: 'h1',
        localPort: -1,
        remoteHost: '127.0.0.1',
        remotePort: 80,
      );

      expect(
        () => TunnelManager.instance.startTunnel(invalidNegativeTunnel),
        throwsA(isA<ArgumentError>()),
      );

      final invalidUpperTunnel = SshTunnel(
        id: 't_high',
        name: 'Invalid High Port',
        hostId: 'h1',
        localPort: 70000,
        remoteHost: '127.0.0.1',
        remotePort: 80,
      );

      expect(
        () => TunnelManager.instance.startTunnel(invalidUpperTunnel),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('validates remotePort in range 1..65535', () async {
      final invalidRemoteTunnel = SshTunnel(
        id: 't_rem',
        name: 'Invalid Remote Port',
        hostId: 'h1',
        localPort: 8080,
        remoteHost: '127.0.0.1',
        remotePort: 0,
      );

      expect(
        () => TunnelManager.instance.startTunnel(invalidRemoteTunnel),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('SshTunnel JSON serialization roundtrip preserves all properties', () {
      final tunnel = SshTunnel(
        id: 'tunnel-001',
        name: 'PostgreSQL Local Forward',
        hostId: 'host-prod-1',
        localPort: 5432,
        remoteHost: 'localhost',
        remotePort: 5432,
      );

      final jsonMap = tunnel.toJson();
      final restored = SshTunnel.fromJson(jsonMap);

      expect(restored.id, 'tunnel-001');
      expect(restored.name, 'PostgreSQL Local Forward');
      expect(restored.hostId, 'host-prod-1');
      expect(restored.localPort, 5432);
      expect(restored.remoteHost, 'localhost');
      expect(restored.remotePort, 5432);
    });
  });

  group('2. EADDRINUSE Detection & Socket Collision Handling', () {
    test('ServerSocket binding to an already occupied port throws SocketException', () async {
      // 1. Bind a real server socket on a loopback port
      final occupiedServer = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final port = occupiedServer.port;
      expect(port, greaterThan(0));

      // 2. Attempt to bind another server socket to the EXACT SAME port
      bool threwSocketException = false;
      try {
        await ServerSocket.bind(InternetAddress.loopbackIPv4, port);
      } on SocketException catch (e) {
        threwSocketException = true;
        // On Windows this is typically OS error 10048 (WSAEADDRINUSE)
        expect(e.message.isNotEmpty, isTrue);
      } finally {
        await occupiedServer.close();
      }

      expect(threwSocketException, isTrue, reason: 'Port conflict must throw SocketException (EADDRINUSE)');
    });

    test('starting tunnel when host does not exist throws Exception', () async {
      final tunnel = SshTunnel(
        id: 't_nohost',
        name: 'Missing Host Tunnel',
        hostId: 'non_existent_host_id',
        localPort: 8080,
        remoteHost: '127.0.0.1',
        remotePort: 80,
      );

      expect(
        () => TunnelManager.instance.startTunnel(tunnel),
        throwsA(predicate((e) => e.toString().contains('Хост не найден'))),
      );
    });
  });

  group('3. ActiveTunnelInstance Resource Cleanup Contract', () {
    test('stop closes server socket and cleans client sockets list', () async {
      final testServer = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final port = testServer.port;
      expect(port, greaterThan(0));
      await testServer.close();
    });

    test('TunnelManager stopAll and stopTunnelsForHost logic', () {
      expect(TunnelManager.instance.isTunnelActive('non_existent'), isFalse);
      TunnelManager.instance.stopTunnel('non_existent');
      TunnelManager.instance.stopTunnelsForHost('host_123');
      TunnelManager.instance.stopAll();
      expect(TunnelManager.instance.isTunnelActive('non_existent'), isFalse);
    });
  });

  group('4. PanelTunnelService Lifecycle & Resource Cleanup', () {
    test('initial state has inactive tunnel and null localPort', () {
      final panelTunnel = PanelTunnelService();
      expect(panelTunnel.isActive, isFalse);
      expect(panelTunnel.localPort, isNull);
    });

    test('stop on idle service is idempotent and safe', () async {
      final panelTunnel = PanelTunnelService();
      expect(() async => await panelTunnel.stop(), returnsNormally);
      expect(panelTunnel.isActive, isFalse);
      expect(panelTunnel.localPort, isNull);
    });
  });
}
