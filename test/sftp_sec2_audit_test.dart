import 'package:flutter_test/flutter_test.dart';
import 'package:clavis/services/sftp_service.dart';

void main() {
  test('Rename preserves the remote parent including relative paths', () {
    expect(SftpService.renamedPath('file.txt', 'new.txt'), 'new.txt');
    expect(SftpService.renamedPath('/file.txt', 'new.txt'), '/new.txt');
    expect(SftpService.renamedPath('/data/file.txt', 'x'), '/data/x');
  });

  test('Normalize Windows filenames and reserved device names', () {
    expect(SftpService.sanitizeFileName('invoice.pdf.'), 'invoice.pdf');
    expect(SftpService.sanitizeFileName('CON .txt'), '_CON .txt');
  });

  test('Remove control characters from the local filename', () {
    expect(SftpService.sanitizeFileName('data\u0000.txt'), 'data.txt');
  });

  test('Resolve remote parent segments before comparing move destinations', () {
    expect(SftpService.normalizeRemotePath('/data/other/../../data/dir1/child'),
        '/data/dir1/child');
  });

  test('Protect system directories while allowing ordinary user paths', () {
    for (final path in ['/', '/home', '/var', '/tmp', '/opt', '/ETC', '/c:/Windows']) {
      expect(SftpService.isCriticalOrRootPath(path), isTrue);
    }
    expect(SftpService.isCriticalOrRootPath('/home/example/docs'), isFalse);
  });
}
