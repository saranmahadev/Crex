import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';

/// What the app asks of the phone's security.
abstract interface class Device {
  /// Replaced in tests.
  static Device instance = PhoneDevice();

  /// Whether the phone has a screen lock to unlock with.
  Future<bool> canLock();

  /// Shows the phone's fingerprint, face or PIN prompt.
  Future<bool> unlock();

  Future<void> openSecuritySettings();

  /// Hides the app in the recent-apps list and blocks screenshots.
  Future<void> hidePreview(bool hide);

  /// Keeps a call running when the app is in the background.
  Future<void> callService(bool on, {bool camera = false});

  Future<void> openAppSettings();
}

class PhoneDevice implements Device {
  static const _channel = MethodChannel('crex/device');
  final _auth = LocalAuthentication();

  @override
  Future<bool> canLock() async {
    try {
      return await _auth.isDeviceSupported();
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> unlock() async {
    try {
      return await _auth.authenticate(
        localizedReason: 'Unlock Crex',
        persistAcrossBackgrounding: true,
      );
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> openSecuritySettings() => _invoke('securitySettings');

  @override
  Future<void> hidePreview(bool hide) => _invoke('hidePreview', hide);

  @override
  Future<void> callService(bool on, {bool camera = false}) =>
      _invoke('callService', {'on': on, 'camera': camera});

  @override
  Future<void> openAppSettings() => _invoke('appSettings');

  Future<void> _invoke(String method, [Object? argument]) async {
    try {
      await _channel.invokeMethod<void>(method, argument);
    } on MissingPluginException {
      // Android only.
    } on PlatformException {
      // Nothing to show: the phone refused.
    }
  }
}
