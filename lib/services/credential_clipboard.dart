import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';

/// The cleanup belongs to the app, since the originating panel can close early.
abstract final class CredentialClipboard {
  static Timer? _expiry;
  static const _windows = MethodChannel('clavis/credential_clipboard');
  static String? _pending;
  static int? _sequence;
  static int _generation = 0;
  static int _lockEpoch = 0;

  static Future<void> copyPassword(String text) async {
    final epoch = _lockEpoch;
    if (defaultTargetPlatform == TargetPlatform.windows) {
      _sequence = (await _windows.invokeMethod<int>('copy', text))!;
    } else {
      await Clipboard.setData(ClipboardData(text: text));
      _pending = text;
    }
    _generation++;
    _expiry?.cancel();
    _expiry = Timer(const Duration(seconds: 30), _clearIfUnchanged);
    if (_lockEpoch != epoch) await _clearIfUnchanged();
  }

  static Future<void> onLock() async {
    _lockEpoch++;
    await _clearIfUnchanged();
  }

  static Future<void> _clearIfUnchanged() async {
    if (_pending == null && _sequence == null) return;
    final generation = _generation;
    try {
      if (_sequence != null) {
        await _windows.invokeMethod<void>('clear', _sequence);
      } else {
        final current = await Clipboard.getData('text/plain');
        if (generation == _generation && current?.text == _pending) {
          await Clipboard.setData(const ClipboardData(text: ''));
        }
      }
    } catch (_) {
      // If the clipboard is busy on lock, the expiry timer still retries.
      if (_expiry?.isActive == true) return;
    }
    if (generation == _generation) {
      _expiry?.cancel();
      _expiry = null;
      _pending = null;
      _sequence = null;
    }
  }
}
