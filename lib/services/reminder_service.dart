import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import '../repositories/challenge_repository.dart';

class ReminderService {
  ReminderService({ChallengeRepository? repository})
      : _repository = repository ?? ChallengeRepository();

  final ChallengeRepository _repository;
  final _plugin = FlutterLocalNotificationsPlugin();

  static const _notificationId = 1;
  static const _enabledKey = 'reminder_enabled';
  static const _hourKey = 'reminder_hour';
  static const _minuteKey = 'reminder_minute';

  // Call once in main() before runApp().
  Future<void> init() async {
    tz.initializeTimeZones();

    // Works whether flutter_timezone returns a String or an object.
    final dynamic tzInfo = await FlutterTimezone.getLocalTimezone();
    final String tzName = tzInfo is String ? tzInfo : tzInfo.identifier as String;
    tz.setLocalLocation(tz.getLocation(tzName));

    await _plugin.initialize(
      const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          // We ask for permission ourselves, at a good moment.
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
    );
  }

  Future<bool> requestPermission() async {
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    final ios = _plugin.resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin>();

    final androidGranted = await android?.requestNotificationsPermission();
    final iosGranted =
        await ios?.requestPermissions(alert: true, badge: true, sound: true);

    return androidGranted ?? iosGranted ?? false;
  }

  // Turn reminders on at a given time. Returns false if permission denied.
  Future<bool> enable(TimeOfDay time) async {
    final granted = await requestPermission();
    if (!granted) return false;

    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_enabledKey, true);
    await prefs.setInt(_hourKey, time.hour);
    await prefs.setInt(_minuteKey, time.minute);

    await refresh();
    return true;
  }

  Future<void> disable() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_enabledKey, false);
    await _plugin.cancel(_notificationId);
  }

  Future<({bool enabled, TimeOfDay time})> getSettings() async {
    final prefs = await SharedPreferences.getInstance();
    return (
      enabled: prefs.getBool(_enabledKey) ?? false,
      time: TimeOfDay(
        hour: prefs.getInt(_hourKey) ?? 19,
        minute: prefs.getInt(_minuteKey) ?? 0,
      ),
    );
  }

  // Reschedules the reminder. Call on app launch and after saving a result.
  // If today's challenge is already done, the first reminder moves to tomorrow.
  Future<void> refresh() async {
    final settings = await getSettings();
    if (!settings.enabled) return;

    bool completedToday;
    try {
      completedToday = await _repository.hasCompletedToday();
    } catch (_) {
      completedToday = false; // e.g. not signed in yet
    }

    await _schedule(settings.time, skipToday: completedToday);
  }

  Future<void> _schedule(TimeOfDay time, {required bool skipToday}) async {
    final now = tz.TZDateTime.now(tz.local);

    var next = tz.TZDateTime(
        tz.local, now.year, now.month, now.day, time.hour, time.minute);
    if (skipToday || !next.isAfter(now)) {
      next = tz.TZDateTime(
          tz.local, now.year, now.month, now.day + 1, time.hour, time.minute);
    }

    await _plugin.cancel(_notificationId);
    await _plugin.zonedSchedule(
      _notificationId,
      'Your Daily Challenge is ready',
      "Take a minute to complete today's challenge!",
      next,
      const NotificationDetails(
        android: AndroidNotificationDetails(
          'daily_reminder',
          'Daily reminders',
          channelDescription: 'Reminds you to do your Daily Challenge',
          importance: Importance.defaultImportance,
        ),
        iOS: DarwinNotificationDetails(),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      matchDateTimeComponents: DateTimeComponents.time,
    );
  }
}