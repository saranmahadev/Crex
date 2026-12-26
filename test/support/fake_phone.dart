import 'dart:async';

import 'package:crex/account/app_lock.dart';
import 'package:crex/alerts/reminders.dart';
import 'package:crex/platform/device.dart';
import 'package:crex/platform/local_store.dart';

/// The phone's storage, lock and notifications, recorded in memory.
class FakePhone implements LocalStore, Device, Notifier {
  /// Reminders have been asked about, so the sheet stays away by default.
  final stored = <String, String>{'reminders_asked': '1'};
  bool hasScreenLock = true;
  bool unlocks = true;
  int prompts = 0;
  int permissionAsks = 0;
  bool settingsOpened = false;
  bool previewHidden = false;
  List<Reminder> scheduled = const [];
  final taps = StreamController<String>.broadcast();
  DateTime now = DateTime(2026, 12, 25, 10);

  void install() {
    LocalStore.instance = this;
    Device.instance = this;
    Reminders.instance = Reminders(this);
    AppLock.instance = AppLock(clock: () => now);
  }

  @override
  Future<String?> read(String key) async => stored[key];
  @override
  Future<void> write(String key, String? value) async =>
      value == null ? stored.remove(key) : stored[key] = value;

  @override
  Future<bool> canLock() async => hasScreenLock;
  @override
  Future<bool> unlock() async {
    prompts++;
    return unlocks;
  }

  @override
  Future<void> openSecuritySettings() async => settingsOpened = true;
  bool inCall = false;

  @override
  Future<void> callService(bool on, {bool camera = false}) async => inCall = on;

  @override
  Future<void> openAppSettings() async => settingsOpened = true;

  @override
  Future<void> hidePreview(bool hide) async => previewHidden = hide;

  @override
  Future<void> requestPermission() async => permissionAsks++;
  @override
  Future<void> schedule(List<Reminder> reminders) async =>
      scheduled = reminders;
  @override
  Stream<String> get opened => taps.stream;
}
