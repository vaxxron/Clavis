import 'package:clavis/services/sftp_service.dart';
import 'package:clavis/services/ssh_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xterm/xterm.dart';

class _RecordingTerminal extends Terminal {
  final rendered = <String>[];

  @override
  void write(String data) => rendered.add(data);
}

void main() {
  test('interactive echo is available in the same event', () {
    final terminal = _RecordingTerminal();
    final buffer = TerminalThrottledBuffer(terminal);
    addTearDown(buffer.dispose);
    buffer.write('я');
    expect(terminal.rendered, ['я']);
  });

  testWidgets('bulk output yields to frames, pauses and resumes in order', (tester) async {
    final terminal = _RecordingTerminal();
    final transitions = <bool>[];
    final buffer = TerminalThrottledBuffer(
      terminal,
      scheduler: tester.binding,
      onBackpressure: transitions.add,
    );
    addTearDown(buffer.dispose);
    final text = '${'x' * 4095}😀${'y' * 70000}';
    buffer.write(text);
    buffer.write('end');
    expect(terminal.rendered, isEmpty);
    expect(transitions, [true]);
    await tester.pump(const Duration(milliseconds: 16));
    expect(terminal.rendered, isNotEmpty);
    expect(terminal.rendered.join().length, lessThan(text.length));
    await tester.pumpAndSettle(const Duration(milliseconds: 16));
    expect(transitions, [true, false]);
    expect(terminal.rendered.join(), '${text}end');
    expect(terminal.rendered.any((s) => s.startsWith('\ude00') || s.endsWith('\ud83d')), isFalse);
  });

  test('split control sequences are filtered before rendering', () {
    final terminal = _RecordingTerminal();
    final buffer = TerminalThrottledBuffer(terminal);
    addTearDown(buffer.dispose);
    for (final part in ['a\x1b', ']5', '2;c;abc\x1b', '\\b\x1b[3', '1mc']) {
      buffer.write(part);
      buffer.flush();
    }
    expect(terminal.rendered.join(), 'ab\x1b[31mc');
  });

  testWidgets('terminal accepts keyboard input and paints the echo after a burst', (tester) async {
    final terminal = Terminal(maxLines: 500);
    final buffer = TerminalThrottledBuffer(terminal, scheduler: tester.binding);
    addTearDown(buffer.dispose);
    final sent = <String>[];
    terminal.onOutput = (data) {
      sent.add(data);
      buffer.write(data);
    };
    await tester.pumpWidget(
      MaterialApp(home: TerminalView(terminal, hardwareKeyboardOnly: true, autofocus: true)),
    );
    await tester.pump();
    buffer.write('line\r\n' * 1000);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA, character: 'a', platform: 'windows');
    await tester.pumpAndSettle(const Duration(milliseconds: 16));
    expect(sent.join(), 'a');
    expect(terminal.buffer.getText().trimRight(), endsWith('a'));
    expect(tester.takeException(), isNull);
  });

  test('completed transfers no longer receive cancellation', () {
    final token = SftpCancellationToken();
    var count = 0;
    void listener() => count++;
    token.onCancel(listener);
    token.removeListener(listener);
    token.cancel();
    expect(count, 0);
    token.onCancel(listener);
    token.cancel();
    expect(count, 1);
  });

  test('closing storage is idempotent and rejects later operations', () async {
    final worker = SftpWorker();
    worker.disconnect();
    worker.disconnect();
    expect(worker.isConnected, isFalse);
    await expectLater(worker.listDirectory('/'), throwsStateError);
  });
}
