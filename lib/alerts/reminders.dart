/// Start reminders scheduled on the phone, so they show with the app closed.
library;

import 'dart:async';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../platform/local_store.dart';

typedef Start = ({String room, String name, DateTime at});

typedef Reminder = ({
  int id,
  String room,
  String title,
  String body,
  DateTime at,
});

/// One hour and ten minutes before each start that is still ahead. No money is
/// shown, as a locked screen is not private.
List<Reminder> remindersFor(List<Start> starts, DateTime now) => [
  for (final (i, start) in starts.indexed)
    for (final (j, (minutes, words)) in const [
      (60, '1 hour'),
      (10, '10 minutes'),
    ].indexed)
      if (start.at.subtract(Duration(minutes: minutes)).isAfter(now))
        (
          id: i * 2 + j,
          room: start.room,
          title: 'Auction starts in $words',
          body: start.name,
          at: start.at.subtract(Duration(minutes: minutes)),
        ),
];

abstract interface class Notifier {
  Future<void> requestPermission();

  /// Drops every scheduled reminder, then sets these.
  Future<void> schedule(List<Reminder> reminders);

  /// The room of each reminder the person taps, including one that opened the app.
  Stream<String> get opened;
}

class Reminders {
  Reminders(this.notifier);

  /// Replaced in tests.
  static Reminders instance = Reminders(PhoneNotifier());

  final Notifier notifier;

  static const _on = 'reminders_on', _asked = 'reminders_asked';

  Future<bool> get on async => await LocalStore.instance.read(_on) != '0';
  Future<bool> get asked async => await LocalStore.instance.read(_asked) == '1';

  Future<void> setOn(bool value) async {
    await LocalStore.instance.write(_on, value ? null : '0');
    if (value) await notifier.requestPermission();
  }

  /// Records the answer to the one time the app asks.
  Future<void> answer(bool allow) async {
    await LocalStore.instance.write(_asked, '1');
    if (allow) await notifier.requestPermission();
  }

  Future<void> sync(List<Start> starts) async {
    await notifier.schedule(
      await on ? remindersFor(starts, DateTime.now()) : const [],
    );
  }

  Future<void> clear() => notifier.schedule(const []);
}

class PhoneNotifier implements Notifier {
  final _plugin = FlutterLocalNotificationsPlugin();
  final _opened = StreamController<String>.broadcast();
  Future<void>? _ready;

  Future<void> _start() => _ready ??= () async {
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_stat_crex'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
      onDidReceiveNotificationResponse: (response) {
        if (response.payload case final room?) _opened.add(room);
      },
    );
  }();

  @override
  Stream<String> get opened async* {
    try {
      await _start();
      final launch = await _plugin.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp ?? false) {
        if (launch!.notificationResponse?.payload case final room?) yield room;
      }
    } catch (_) {
      // Without notifications there is nothing to open.
    }
    yield* _opened.stream;
  }

  @override
  Future<void> requestPermission() async {
    try {
      await _start();
      await _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.requestNotificationsPermission();
      await _plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >()
          ?.requestPermissions(alert: true, sound: true);
    } catch (_) {
      // Refused or unavailable: the alerts list still works.
    }
  }

  @override
  Future<void> schedule(List<Reminder> reminders) async {
    try {
      await _start();
      await _plugin.cancelAll();
      for (final r in reminders) {
        await _plugin.zonedSchedule(
          id: r.id,
          title: r.title,
          body: r.body,
          payload: r.room,
          scheduledDate: tz.TZDateTime.from(r.at, tz.UTC),
          notificationDetails: const NotificationDetails(
            android: AndroidNotificationDetails(
              'start_reminders',
              'Start reminders',
              channelDescription: 'Before an auction you are in begins',
              importance: Importance.high,
              priority: Priority.high,
            ),
            iOS: DarwinNotificationDetails(),
          ),
          // Needs no special permission; Android may be a few minutes late.
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        );
      }
    } catch (_) {
      // A phone that refuses still shows the alerts list.
    }
  }
}
