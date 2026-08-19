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

    // Explicitly create notification channels for Android 8.0+
    final androidImpl = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (androidImpl != null) {
      await androidImpl.createNotificationChannel(
        const AndroidNotificationChannel(
          _reminderChannelId,
          'Reminders',
          description: 'Notifications for your reminders',
          importance: Importance.max,
          enableVibration: true,
          playSound: true,
        ),
      );
      await androidImpl.createNotificationChannel(
        const AndroidNotificationChannel(
          _datesChannelId,
          'Important Dates',
          description: 'Birthday & anniversary notifications',
          importance: Importance.max,
          enableVibration: true,
          playSound: true,
        ),
      );
      await androidImpl.createNotificationChannel(
        const AndroidNotificationChannel(
          _progressChannelId,
          'Progress Updates',
          description: 'Notifications for upload and download progress',
          importance: Importance.low,
          playSound: false,
          enableVibration: false,
        ),
      );
      await androidImpl.createNotificationChannel(
        const AndroidNotificationChannel(
          _completedChannelId,
          'Completed Downloads & Uploads',
          description: 'Notifications when downloads and uploads finish',
          importance: Importance.high,
          playSound: true,
          enableVibration: true,
        ),
      );
    }
  }

  // ─── Permissions ────────────────────────────────────────────────────────────
  Future<void> requestPermissions() async {
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (android != null) {
      await android.requestNotificationsPermission();
      try {
        await android.requestExactAlarmsPermission();
      } catch (_) {}
    }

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

  // ─── Schedule Important Date Notifications (2-days before, 1-day before + day-of) ─────────
  Future<void> scheduleImportantDateNotifications(
    ImportantDateModel dateModel,
  ) async {
    final now = DateTime.now();

    final String emoji = _emojiForType(dateModel.type);
    final String typeLabel = dateModel.type.toLowerCase();
    final String personName = dateModel.title;

    const detailsBefore = NotificationDetails(
      android: _datesOneDayBeforeAndroid,
      iOS: DarwinNotificationDetails(),
    );

    const detailsDayOf = NotificationDetails(
      android: _datesDayOfAndroid,
      iOS: DarwinNotificationDetails(),
    );

    // Schedule for the next 3 consecutive years
    for (int yearOffset = 0; yearOffset < 3; yearOffset++) {
      // ── 1. 2 days before at 11:00 AM ─────────────────────────────────────────
      DateTime twoDaysBefore = DateTime(
        now.year + yearOffset,
        dateModel.date.month,
        dateModel.date.day,
        11,
        0,
      ).subtract(const Duration(days: 2));

      if (twoDaysBefore.isBefore(now)) {
        twoDaysBefore = DateTime(
          now.year + yearOffset + 1,
          dateModel.date.month,
          dateModel.date.day,
          11,
          0,
        ).subtract(const Duration(days: 2));
      }

      await _scheduleWithFallback(
        id: _notificationId(dateModel.id, yearOffset, 0),
        title: '$emoji 2 days left: $personName\'s $typeLabel!',
        body: 'Get ready! $personName\'s $typeLabel is in 2 days.',
        scheduledDate: twoDaysBefore,
        details: detailsBefore,
      );

      // ── 2. 1 day before at 10:00 PM (22:00) ──────────────────────────────────
      DateTime oneDayBefore = DateTime(
        now.year + yearOffset,
        dateModel.date.month,
        dateModel.date.day,
        22,
        0,
      ).subtract(const Duration(days: 1));

      if (oneDayBefore.isBefore(now)) {
        oneDayBefore = DateTime(
          now.year + yearOffset + 1,
          dateModel.date.month,
          dateModel.date.day,
          22,
          0,
        ).subtract(const Duration(days: 1));
      }

      await _scheduleWithFallback(
        id: _notificationId(dateModel.id, yearOffset, 1),
        title: '$emoji Tomorrow is $personName\'s $typeLabel!',
        body: 'Don\'t forget — $personName\'s $typeLabel is tomorrow 🎊',
        scheduledDate: oneDayBefore,
        details: detailsBefore,
      );

      // ── 3. Day-of at 6:00 AM ────────────────────────────────────────────────
      DateTime dayOf = DateTime(
        now.year + yearOffset,
        dateModel.date.month,
        dateModel.date.day,
        6,
        0,
      );

      if (dayOf.isBefore(now)) {
        dayOf = DateTime(
          now.year + yearOffset + 1,
          dateModel.date.month,
          dateModel.date.day,
          6,
          0,
        );
      }

      await _scheduleWithFallback(
        id: _notificationId(dateModel.id, yearOffset, 2),
        title: '$emoji Happy $typeLabel! — $personName',
        body: 'Today is $personName\'s $typeLabel 🎉 Wish them now!',
        scheduledDate: dayOf,
        details: detailsDayOf,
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
    for (int yearOffset = 0; yearOffset < 3; yearOffset++) {
      await _plugin.cancel(_notificationId(dateId, yearOffset, 0));
      await _plugin.cancel(_notificationId(dateId, yearOffset, 1));
      await _plugin.cancel(_notificationId(dateId, yearOffset, 2));
    }
  }

  Future<void> cancelAll() async {
    await _plugin.cancelAll();
  }

  // ─── Private helpers ────────────────────────────────────────────────────────
  int _notificationId(String dateId, int yearOffset, int typeOffset) {
    final base = dateId.hashCode & 0x0FFFFFFF; // safe positive 28-bit base
    return base + (yearOffset * 10) + typeOffset;
  }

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
    // Only schedule if the date is in the future
    if (!scheduledDate.isAfter(DateTime.now())) {
      return;
    }

    try {
      await _plugin.zonedSchedule(
        id,
        title,
        body,
        tz.TZDateTime.from(scheduledDate, tz.local),
        details,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      );
    } catch (e) {
      try {
        await _plugin.zonedSchedule(
          id,
          title,
          body,
          tz.TZDateTime.from(scheduledDate, tz.local),
          details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        );
      } catch (fallbackError) {
        // Fallback silently without breaking the app
      }
    }
  }

  /// Sends an immediate test notification to verify device notification support.
  Future<void> showTestNotification() async {
    const AndroidNotificationDetails androidDetails = AndroidNotificationDetails(
      _datesChannelId,
      'Important Dates',
      channelDescription: 'Birthday & anniversary notifications',
      importance: Importance.max,
      priority: Priority.high,
      playSound: true,
      enableVibration: true,
    );
    const NotificationDetails details = NotificationDetails(
      android: androidDetails,
      iOS: DarwinNotificationDetails(),
    );
    await _plugin.show(
      99999,
      '🔔 CloudGuard Test Notification',
      'Notifications and exact alarms are working properly on your device!',
      details,
    );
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

  // ─── Progress Notification Methods ──────────────────────────────────────────
  static const String _progressChannelId = 'progress_channel';
  static const String _completedChannelId = 'completed_channel';

  final Map<int, int> _lastProgressMap = {};
  final Map<int, int> _lastProgressTimeMap = {};
  final Set<int> _finishedNotificationIds = {};

  /// Shows or updates a progress notification in the system shade with throttling.
  Future<void> showProgressNotification({
    required int id,
    required String title,
    required String body,
    required int progress,
    required int maxProgress,
    bool indeterminate = false,
  }) async {
    // If this notification is already completed/finished, ignore any trailing updates
    if (_finishedNotificationIds.contains(id)) {
      return;
    }

    final now = DateTime.now().millisecondsSinceEpoch;
    final lastTime = _lastProgressTimeMap[id] ?? 0;
    final lastProgress = _lastProgressMap[id] ?? -1;

    // Throttle progress updates: update at most once every 200ms OR when progress jumped by >= 5%
    if (progress != 0 && progress != maxProgress && (now - lastTime < 200) && (progress - lastProgress < 5)) {
      return;
    }

    _lastProgressTimeMap[id] = now;
    _lastProgressMap[id] = progress;

    final AndroidNotificationDetails androidDetails = AndroidNotificationDetails(
      _progressChannelId,
      'Progress Updates',
      channelDescription: 'Notifications for upload and download progress',
      importance: Importance.low, // low so it doesn't buzz repeatedly
      priority: Priority.low,
      showProgress: true,
      maxProgress: maxProgress,
      progress: progress,
      indeterminate: indeterminate,
      onlyAlertOnce: true, // Crucial to prevent sound/buzz on every progress tick
      ongoing: true, // Make it sticky/persistent while downloading
      autoCancel: false,
    );

    final NotificationDetails details = NotificationDetails(
      android: androidDetails,
      iOS: const DarwinNotificationDetails(
        presentAlert: false,
        presentBadge: false,
        presentSound: false,
      ),
    );

    try {
      await _plugin.show(id, title, body, details);
    } catch (_) {}
  }

  /// Updates the progress notification to a finished/dismissible state (Success/Failure).
  Future<void> showFinishedNotification({
    required int id,
    required String title,
    required String body,
    bool isSuccess = true,
  }) async {
    // 1. Mark as finished so any in-flight progress callbacks cannot overwrite it
    _finishedNotificationIds.add(id);
    _lastProgressMap.remove(id);
    _lastProgressTimeMap.remove(id);

    // 2. Explicitly cancel the ongoing progress notification so Android clears the 100% progress bar
    try {
      await _plugin.cancel(id);
      await Future.delayed(const Duration(milliseconds: 100));
    } catch (_) {}

    // 3. Post the finished notification with high priority and auto-cancel
    final AndroidNotificationDetails androidDetails = AndroidNotificationDetails(
      _completedChannelId,
      'Completed Downloads & Uploads',
      channelDescription: 'Notifications when downloads and uploads finish',
      importance: Importance.high, // Alert the user that the operation finished
      priority: Priority.high,
      showProgress: false,
      ongoing: false,
      autoCancel: true,
      playSound: true,
      enableVibration: true,
    );

    final NotificationDetails details = NotificationDetails(
      android: androidDetails,
      iOS: const DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      ),
    );

    try {
      await _plugin.show(id, title, body, details);
    } catch (_) {}

    // Clean up finished ID cache after 15 seconds so ID can be reused if needed
    Future.delayed(const Duration(seconds: 15), () {
      _finishedNotificationIds.remove(id);
    });
  }
}
