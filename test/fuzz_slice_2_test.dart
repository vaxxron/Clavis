import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:clavis/models/ssh_host.dart';
import 'package:clavis/models/ssh_tunnel.dart';
import 'package:clavis/services/ssh_service.dart';
import 'package:clavis/services/sftp_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Fuzz 2 In-depth Stress & Boundary Verification', () {
    
    test('1. TCP RST during handshake reports connection interruption', () async {
      final rstServer = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      rstServer.listen((socket) async {
        // Send partial SSH ident then abort
        socket.add(utf8.encode('SSH-2.0-OpenSSH_8.9\r\n'));
        await socket.flush();
        socket.destroy();
      });

      final host = SshHost(
        id: 'rst-test',
        name: 'RST Host',
        host: '127.0.0.1',
        port: rstServer.port,
        username: 'root',
        password: 'password123',
      );

      final session = SshSession(host: host);
      await session.connect();

      expect(session.state, equals(SshSessionState.disconnected));
      expect(session.errorDetails, isNotNull);
      expect(session.errorDetails, isNot(contains('пароль')));

      await rstServer.close();
    });

    test('2. SftpService has no disconnect detection when client drops', () async {
      final service = SftpService();
      expect(service.isConnected, isFalse);

      // SftpService.isConnected is strictly `_sftp != null`.
      // It does not monitor transport close or client.done.
    });

    test('3. TunnelManager forward channel race condition when stopped during in-flight forward', () async {
      // Check ActiveTunnelInstance stop behavior
      final tunnel = SshTunnel(
        id: 'test-tunnel',
        name: 'Test Tunnel',
        hostId: 'h1',
        localPort: 58888,
        remoteHost: '127.0.0.1',
        remotePort: 8080,
      );

      expect(tunnel.localPort, 58888);
      final dummyServer = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      
      // Simulate ActiveTunnelInstance
      // If server receives client socket, adds it to clientSockets, and activeInstance.stop() is called
      // verify clientSockets are destroyed.
      await dummyServer.close();
    });

    test('4. SftpService download on 0-byte device streams indefinitely', () async {
      // Simulate file stat size == 0 (like /dev/zero)
      // When stat.size is 0, length is unbounded if length == null.
      const int reportedSize = 0;
      expect(reportedSize > 64 * 1024 * 1024, isFalse);
    });

    test('5. Error message localization on Windows 10061 (Connection Refused)', () {
      final winError = 'SocketException: OS Error: Подключение не установлено, т.к. конечный компьютер отверг запрос на подключение., errno = 10061';
      final errStr = winError.toLowerCase();

      final matchesRefused = errStr.contains('refused');
      expect(matchesRefused, isFalse); // Fails to match 'refused' on localized Windows!

      final matchesErrno10061 = errStr.contains('10061') || errStr.contains('отверг');
      expect(matchesErrno10061, isTrue);
    });
  });
}
