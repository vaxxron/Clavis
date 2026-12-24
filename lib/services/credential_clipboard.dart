import 'dart:async';
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// The cleanup belongs to the app, since the originating panel can close early.
abstract final class CredentialClipboard {
  static const _windows = MethodChannel('clavis/credential_clipboard');
  static const int _maxClearRetries = 15;
  static Timer? _expiry;
  static String? _pendingDigest;
  static int? _sequence;
  static int _generation = 0;
  static int _lockEpoch = 0;
  static int _clearRetries = 0;

  static String _hashText(String text) =>
      sha256.convert(utf8.encode(text)).toString();

  static void _scheduleClear(Duration delay) {
    _expiry?.cancel();
    _expiry = Timer(delay, () {
      unawaited(_clearIfUnchanged(fromTimer: true));
    });
  }

  static Future<void> copyPassword(String text) async {
    final epoch = _lockEpoch;
    final myGeneration = ++_generation;
    if (defaultTargetPlatform == TargetPlatform.windows) {
      final sequence = await _windows.invokeMethod<int>('copy', text);
      if (sequence == null) {
        throw PlatformException(
          code: 'clipboard',
          message: 'Password copy unavailable',
        );
      }
      if (myGeneration == _generation) {
        _sequence = sequence;
        _pendingDigest = null;
      } else {
        // A newer copy superseded this one; best-effort clear only this stale sequence.
        unawaited(_windows.invokeMethod<void>('clear', sequence).catchError((Object _) {}));
        return;
      }
    } else {
      await Clipboard.setData(ClipboardData(text: text));
      if (myGeneration == _generation) {
        _pendingDigest = _hashText(text);
        _sequence = null;
      } else {
        return;
      }
    }
    _clearRetries = 0;
    _scheduleClear(const Duration(seconds: 30));
    if (_lockEpoch != epoch) {
      await _clearIfUnchanged(fromTimer: false);
    }
  }

  static Future<void> onLock() async {
    _lockEpoch++;
    await _clearIfUnchanged(fromTimer: false);
  }

  static Future<void> _clearIfUnchanged({required bool fromTimer}) async {
    if (_pendingDigest == null && _sequence == null) return;
    final generation = _generation;
    final sequence = _sequence;
    final digest = _pendingDigest;
    try {
      if (sequence != null) {
        await _windows.invokeMethod<void>('clear', sequence);
      } else {
        final current = await Clipboard.getData('text/plain');
        final currentText = current?.text;
        if (generation == _generation &&
            currentText != null &&
            _hashText(currentText) == digest) {
          await Clipboard.setData(const ClipboardData(text: ''));
        }
      }
    } catch (_) {
      // Retry when the clipboard is temporarily locked/busy by another app.
      if (generation == _generation) {
        if (!fromTimer && _expiry?.isActive == true) return;
        if (_clearRetries < _maxClearRetries) {
          _clearRetries++;
          _scheduleClear(const Duration(seconds: 2));
          return;
        }
      }
    }
    if (generation == _generation) {
      _expiry?.cancel();
      _expiry = null;
      _pendingDigest = null;
      _sequence = null;
      _clearRetries = 0;
    }
  }
}
