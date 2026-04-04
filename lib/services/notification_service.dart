import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;
import 'package:personalcloud/models/reminder_model.dart';
import 'package:personalcloud/models/important_date_model.dart';

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();

  factory NotificationService() => _instance;

  NotificationService._internal();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  // ─── Notification Channel IDs ───────────────────────────────────────────────
  static const String _reminderChannelId = 'reminders_channel';
  static const String _datesChannelId = 'important_dates_channel';

  // ─── Android Notification Details ──────────────────────────────────────────
  static const AndroidNotificationDetails _reminderAndroid =
      AndroidNotificationDetails(
        _reminderChannelId,
        'Reminders',
        channelDescription: 'Notifications for your reminders',
        importance: Importance.max,
        priority: Priority.high,
        fullScreenIntent: true,
        category: AndroidNotificationCategory.reminder,
        color: Color(0xFF3B82F6),
        enableVibration: true,
        playSound: true,
      );

  static const AndroidNotificationDetails _datesDayOfAndroid =
      AndroidNotificationDetails(
        _datesChannelId,
        'Important Dates',
        channelDescription: 'Birthday & anniversary notifications',
        importance: Importance.max,
        priority: Priority.high,
        category: AndroidNotificationCategory.event,
        color: Color(0xFFEC4899),
        enableVibration: true,
        playSound: true,
      );

  static const AndroidNotificationDetails _datesOneDayBeforeAndroid =
      AndroidNotificationDetails(
        _datesChannelId,
        'Important Dates',
        channelDescription: 'Birthday & anniversary notifications',
        importance: Importance.high,
        priority: Priority.high,
        category: AndroidNotificationCategory.event,
        color: Color(0xFFEC4899),
        enableVibration: true,
        playSound: true,
      );

  // ─── Init ───────────────────────────────────────────────────────────────────
  Future<void> init() async {
    tz_data.initializeTimeZones();
    try {
      final String timeZoneName =
          (await FlutterTimezone.getLocalTimezone()).identifier;
      tz.setLocalLocation(tz.getLocation(timeZoneName));
    } catch (_) {
      tz.setLocalLocation(tz.UTC);
    }

    const AndroidInitializationSettings androidInit =
        AndroidInitializationSettings('@mipmap/ic_launcher');

    const DarwinInitializationSettings darwinInit =
        DarwinInitializationSettings(
          requestSoundPermission: false,
          requestBadgePermission: false,
          requestAlertPermission: false,
        );

    const InitializationSettings initSettings = InitializationSettings(
      android: androidInit,
      iOS: darwinInit,
      macOS: darwinInit,
    );

    await _plugin.initialize(
      initSettings,
      onDidReceiveNotificationResponse: (NotificationResponse response) async {
        // Handle notification tap if needed
      },
    );
  }

  // ─── Permissions ────────────────────────────────────────────────────────────
  Future<void> requestPermissions() async {
    await _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.requestNotificationsPermission();

    await _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.requestExactAlarmsPermission();

    await _plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >()
        ?.requestPermissions(alert: true, badge: true, sound: true);
  }

  // ─── Schedule Reminder Notification ────────────────────────────────────────
  Future<void> scheduleReminderNotification({
    required int id,
    required String title,
    required DateTime scheduledDate,
  }) async {
    const details = NotificationDetails(
      android: _reminderAndroid,
      iOS: DarwinNotificationDetails(),
    );

    await _scheduleWithFallback(
      id: id,
      title: '⏰ Reminder: $title',
      body: 'You have a reminder set for now.',
      scheduledDate: scheduledDate,
      details: details,
    );
  }

  // ─── Schedule Important Date Notifications (1-day before + day-of) ─────────
  Future<void> scheduleImportantDateNotifications(
    ImportantDateModel dateModel,
  ) async {
    final now = DateTime.now();

    // Compute this year's occurrence at 9:00 AM
    DateTime occurrence = DateTime(
      now.year,
      dateModel.date.month,
      dateModel.date.day,
      9,
      0,
    );

    // If already past this year, schedule for next year
    if (occurrence.isBefore(now)) {
      occurrence = DateTime(
        now.year + 1,
        dateModel.date.month,
        dateModel.date.day,
        9,
        0,
      );
    }

    final String emoji = _emojiForType(dateModel.type);
    final String typeLabel = dateModel.type.toLowerCase();
    final String personName = dateModel.title;

    // ── 1 day before at 9:00 AM ─────────────────────────────────────────────
    final dayBefore = occurrence.subtract(const Duration(days: 1));
    if (dayBefore.isAfter(now)) {
      const details = NotificationDetails(
        android: _datesOneDayBeforeAndroid,
        iOS: DarwinNotificationDetails(),
      );
      await _scheduleWithFallback(
        id: _oneDayBeforeId(dateModel.id),
        title: '$emoji Tomorrow is $personName\'s $typeLabel!',
        body: 'Don\'t forget — ${dateModel.title}\'s $typeLabel is tomorrow 🎊',
        scheduledDate: dayBefore,
        details: details,
      );
    }

    // ── Day-of at 9:00 AM ───────────────────────────────────────────────────
    if (occurrence.isAfter(now)) {
      const details = NotificationDetails(
        android: _datesDayOfAndroid,
        iOS: DarwinNotificationDetails(),
      );
      await _scheduleWithFallback(
        id: _dayOfId(dateModel.id),
        title: '$emoji Happy ${dateModel.type}! — ${dateModel.title}',
        body: 'Today is ${dateModel.title}\'s $typeLabel 🎉 Wish them now!',
        scheduledDate: occurrence,
        details: details,
      );
    }
  }

  // ─── Re-schedule ALL notifications on app restart ──────────────────────────
  /// Call this on app start (after user is logged in) to restore notifications
  /// for all reminders and important dates fetched from Firestore.
  Future<void> rescheduleAllFromFirestore({
    required List<ReminderModel> reminders,
    required List<ImportantDateModel> importantDates,
  }) async {
    // Cancel all pending so we start fresh (avoids duplicates)
    await _plugin.cancelAll();

    final now = DateTime.now();

    // Reminders: only schedule future ones that are not completed
    for (final reminder in reminders) {
      if (!reminder.isCompleted && reminder.dateTime.isAfter(now)) {
        await scheduleReminderNotification(
          id: reminder.dateTime.millisecondsSinceEpoch ~/ 1000,
          title: reminder.title,
          scheduledDate: reminder.dateTime,
        );
      }
    }

    // Important dates
    for (final date in importantDates) {
      await scheduleImportantDateNotifications(date);
    }
  }

  // ─── Cancel helpers ─────────────────────────────────────────────────────────
  Future<void> cancelNotification(int id) async {
    await _plugin.cancel(id);
  }

  Future<void> cancelImportantDateNotifications(String dateId) async {
    await _plugin.cancel(_oneDayBeforeId(dateId));
    await _plugin.cancel(_dayOfId(dateId));
  }

  Future<void> cancelAll() async {
    await _plugin.cancelAll();
  }

  // ─── Private helpers ────────────────────────────────────────────────────────
  int _oneDayBeforeId(String dateId) => dateId.hashCode;
  int _dayOfId(String dateId) => dateId.hashCode + 1;

  String _emojiForType(String type) {
    switch (type) {
      case 'Birthday':
        return '🎂';
      case 'Anniversary':
        return '💕';
      default:
        return '📅';
    }
  }

  Future<void> _scheduleWithFallback({
    required int id,
    required String title,
    required String body,
    required DateTime scheduledDate,
    required NotificationDetails details,
  }) async {
    try {
      await _plugin.zonedSchedule(
        id,
        title,
        body,
        tz.TZDateTime.from(scheduledDate, tz.local),
        details,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      );
    } on PlatformException catch (e) {
      if (e.code == 'exact_alarms_not_permitted') {
        await _plugin.zonedSchedule(
          id,
          title,
          body,
          tz.TZDateTime.from(scheduledDate, tz.local),
          details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        );
      } else {
        rethrow;
      }
    }
  }

  // ─── Legacy method kept for backward compatibility ──────────────────────────
  Future<void> scheduleNotification({
    required int id,
    required String title,
    required String body,
    required DateTime scheduledDate,
  }) async {
    const details = NotificationDetails(
      android: _reminderAndroid,
      iOS: DarwinNotificationDetails(),
    );
    await _scheduleWithFallback(
      id: id,
      title: title,
      body: body,
      scheduledDate: scheduledDate,
      details: details,
    );
  }
}
