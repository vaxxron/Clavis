import 'package:flutter_test/flutter_test.dart';
import 'package:clavis/models/panel_config.dart';

void main() {
  group('PanelConfig model tests', () {
    test('toJson and fromJson preserves all fields', () {
      final config = PanelConfig(
        hostId: 'host-123',
        scheme: 'https',
        remotePort: 8888,
        entryPath: '/safe_path',
        username: 'admin',
        password: 'secret_password_123',
      );

      final jsonStr = config.toJson();
      final restored = PanelConfig.fromJson(jsonStr);

      expect(restored.hostId, 'host-123');
      expect(restored.scheme, 'https');
      expect(restored.remotePort, 8888);
      expect(restored.entryPath, '/safe_path');
      expect(restored.username, 'admin');
      expect(restored.password, 'secret_password_123');
    });

    test('handles nullable username and password gracefully', () {
      final config = PanelConfig(
        hostId: 'host-456',
        scheme: 'http',
        remotePort: 7800,
        entryPath: '',
      );

      final jsonStr = config.toJson();
      final restored = PanelConfig.fromJson(jsonStr);

      expect(restored.hostId, 'host-456');
      expect(restored.scheme, 'http');
      expect(restored.remotePort, 7800);
      expect(restored.entryPath, '');
      expect(restored.username, isNull);
      expect(restored.password, isNull);
    });
  });
}
