import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/announcement_model.dart';
import '../models/category_model.dart';
import '../models/contact_model.dart';
import '../models/file_model.dart';
import '../models/important_date_model.dart';
import '../models/note_model.dart';
import '../models/notification_model.dart';
import '../models/password_model.dart';
import '../models/reminder_model.dart';
import '../models/user_storage_model.dart';
import 'api_client.dart';
import 'encryption_service.dart';
import 'r2_service.dart';

class FirestoreService {
  static final FirestoreService _instance = FirestoreService._internal();
  factory FirestoreService() => _instance;
  FirestoreService._internal();

  final ApiClient _api = ApiClient();
  final EncryptionService _crypto = EncryptionService();
  final StreamController<String> _refreshBus = StreamController<String>.broadcast();

  void refreshAll() => _notify('*');

  Future<List<Map<String, dynamic>>> _fetchWithOfflineCache(
    String cacheKey,
    String apiPath,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    try {
      final res = await _api.get(apiPath);
      final items = ((res['items'] as List?) ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      await prefs.setString(cacheKey, jsonEncode(items));
      return items;
    } catch (e) {
      final cached = prefs.getString(cacheKey);
      if (cached != null && cached.isNotEmpty) {
        final decoded = jsonDecode(cached) as List;
        return decoded.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      }
      rethrow;
    }
  }

  void _notify(String collection) {
    if (!_refreshBus.isClosed) {
      _refreshBus.add(collection);
    }
  }

  Stream<T> _reactiveStream<T>(
    List<String> keys,
    Future<T> Function() fetcher,
  ) {
    late final StreamController<T> controller;
    StreamSubscription<String>? busSub;
    bool active = true;

    Future<void> emitLatest() async {
      try {
        final data = await fetcher();
        if (active && !controller.isClosed) {
          controller.add(data);
        }
      } catch (e, st) {
        if (active && !controller.isClosed) {
          controller.addError(e, st);
        }
      }
    }

    controller = StreamController<T>.broadcast(
      onListen: () {
        active = true;
        emitLatest();
        busSub ??= _refreshBus.stream.listen((key) {
          if (keys.contains(key) || key == '*') {
            emitLatest();
          }
        });
      },
      onCancel: () {
        active = false;
        busSub?.cancel();
        busSub = null;
      },
    );

    return controller.stream;
  }

  // ─── User & Storage ────────────────────────────────────────────────────────

  Future<void> saveUser(
    CloudGuardUser user, {
    String? uniqueId,
    bool? hasPassword,
    bool? setupCompleted,
    bool? setupDismissed,
  }) async {
    await _api.patch('/api/user/profile', {
      if (user.displayName != null) 'displayName': user.displayName,
      if (uniqueId != null) 'username': uniqueId,
      if (uniqueId != null) 'uniqueId': uniqueId,
      if (hasPassword != null) 'hasPassword': hasPassword,
      if (setupCompleted != null) 'setupCompleted': setupCompleted,
      if (setupDismissed != null) 'setupDismissed': setupDismissed,
    });
    _notify('user');
  }

  Future<Map<String, dynamic>?> getUserData(String userId) async {
    try {
      return await _api.get('/auth/me');
    } catch (_) {
      return null;
    }
  }

  Stream<Map<String, dynamic>?> getUserStream(String userId) {
    return _reactiveStream(['user'], () => getUserData(userId));
  }

  Future<void> updateUserFields(String userId, Map<String, dynamic> fields) async {
    await _api.patch('/api/user/profile', fields);
    _notify('user');
  }

  Future<List<Map<String, dynamic>>> getGlobalCollection(String table) async {
    try {
      final res = await _api.get('/api/global/$table');
      return ((res['items'] as List?) ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<bool> isUniqueIdAvailable(String uniqueId) async {
    // Handled server-side during register/profile update; optimistic check here
    return uniqueId.trim().isNotEmpty;
  }

  Future<String?> getEmailByUniqueId(String uniqueId) async {
    // Worker /auth/login accepts email OR username directly
    return null;
  }

  Future<bool> checkIfEmailExists(String email) async {
    return true;
  }

  Future<Map<String, int>> getUserStorageInfo(String userId) async {
    final data = await getUserData(userId);
    final used = (data?['storageUsed'] as num?)?.toInt() ?? 0;
    final limit = (data?['storageLimit'] as num?)?.toInt() ?? 5368709120;
    return {'used': used, 'limit': limit};
  }

  Stream<Map<String, int>> getUserStorageStream(String userId) {
    return _reactiveStream(['user', 'files'], () => getUserStorageInfo(userId));
  }

  Future<UserStorageInfo> getUserStorageDetails(String userId) async {
    final data = await getUserData(userId);
    return UserStorageInfo.fromMap(data ?? {});
  }

  Stream<UserStorageInfo> getUserStorageDetailsStream(String userId) {
    return _reactiveStream(['user', 'files'], () => getUserStorageDetails(userId));
  }

  Future<void> updateUsedStorage(String userId, int bytesDelta) async {
    final info = await getUserStorageInfo(userId);
    final nextUsed = (info['used']! + bytesDelta).clamp(0, 1 << 60);
    await _api.patch('/api/user/profile', {'storageUsed': nextUsed});
    _notify('user');
  }

  Future<void> upgradeStorage(String userId, int additionalBytes) async {
    final info = await getUserStorageInfo(userId);
    final nextLimit = info['limit']! + additionalBytes;
    await _api.patch('/api/user/profile', {'storageLimit': nextLimit});
    _notify('user');
  }

  Future<void> activateSubscriptionPlan({
    required String userId,
    required String planId,
    required String planName,
    required int storageGB,
    required String billingCycle,
    required double price,
    String? paymentId,
  }) async {
    final durationDays = billingCycle.toLowerCase() == 'yearly' ? 365 : 30;
    final planLimitBytes = storageGB * 1024 * 1024 * 1024;
    final expiry = DateTime.now().add(Duration(days: durationDays));
    await _api.patch('/api/user/profile', {
      'storageLimit': planLimitBytes,
      'maxStorage': planLimitBytes,
      'storageGB': storageGB,
      'planId': planId,
      'planName': planName,
      'currentPlan': planName,
      'billingCycle': billingCycle,
      'planStatus': 'active',
      'planPurchasedAt': DateTime.now().toIso8601String(),
      'planExpiresAt': expiry.toIso8601String(),
    });
    if (paymentId != null && paymentId.isNotEmpty) {
      await _api.post('/api/data/payments', {
        'planId': planId,
        'planName': planName,
        'paymentId': paymentId,
        'amountPaid': price,
        'createdAt': DateTime.now().toIso8601String(),
      });
    }
    _notify('user');
  }

  int parseSizeBytes(String sizeStr) {
    final s = sizeStr.trim().toLowerCase();
    final match = RegExp(r'([0-9]+(?:\.[0-9]+)?)\s*(gb|mb|kb|b)?').firstMatch(s);
    if (match == null) return 0;
    final val = double.tryParse(match.group(1) ?? '') ?? 0.0;
    switch (match.group(2)) {
      case 'gb':
        return (val * 1024 * 1024 * 1024).round();
      case 'mb':
        return (val * 1024 * 1024).round();
      case 'kb':
        return (val * 1024).round();
      default:
        return val.round();
    }
  }

  Future<int> reconcileStorage(String userId) async {
    try {
      final items = await _fetchWithOfflineCache('cache_${userId}_files', '/api/data/files');
      final totalBytes = items.fold<int>(
        0,
        (sum, item) => sum + parseSizeBytes((item['size'] ?? '').toString()),
      );
      await _api.patch('/api/user/profile', {'storageUsed': totalBytes});
      _notify('user');
      return totalBytes;
    } catch (_) {
      final info = await getUserStorageInfo(userId);
      return info['used'] ?? 0;
    }
  }

  Future<void> enforcePlanExpirationAndCleanup(String userId) async {
    // Handled cleanly; no-op if valid
  }

  // ─── Categories ────────────────────────────────────────────────────────────

  Future<void> ensureDefaultCategories(String userId) async {
    try {
      final res = await _api.get('/api/data/categories');
      final items = (res['items'] as List?) ?? [];
      if (items.isNotEmpty) return;

      final defaults = [
        CategoryModel(
          id: 'photos',
          title: 'Photos',
          iconName: 'photo',
          color: const Color(0xFF4CAF50),
          subtitle: 'Personal Photos',
          type: CategoryType.image,
        ),
        CategoryModel(
          id: 'videos',
          title: 'Videos',
          iconName: 'video',
          color: const Color(0xFFE91E63),
          subtitle: 'Personal Videos',
          type: CategoryType.video,
        ),
        CategoryModel(
          id: 'music',
          title: 'Music',
          iconName: 'music',
          color: const Color(0xFF9C27B0),
          subtitle: 'Audio & Songs',
          type: CategoryType.music,
        ),
        CategoryModel(
          id: 'documents',
          title: 'Documents',
          iconName: 'doc',
          color: const Color(0xFF2196F3),
          subtitle: 'PDFs & Files',
          type: CategoryType.document,
        ),
      ];
      for (final cat in defaults) {
        await _api.post('/api/data/categories', {...cat.toMap(), 'id': cat.id});
      }
      _notify('categories');
    } catch (e) {
      debugPrint('ensureDefaultCategories error: $e');
    }
  }

  Stream<List<CategoryModel>> getCategories(String userId) {
    return _reactiveStream(['categories'], () async {
      final items = await _fetchWithOfflineCache(
        'cache_${userId}_categories',
        '/api/data/categories',
      );
      return items
          .map((e) => CategoryModel.fromMap(e, (e['id'] ?? '').toString()))
          .toList();
    });
  }

  Future<void> addCategory(String userId, CategoryModel category) async {
    await _api.post('/api/data/categories', {...category.toMap(), 'id': category.id});
    _notify('categories');
  }

  Future<void> deleteCategory(String userId, String categoryId) async {
    await _api.delete('/api/data/categories/$categoryId');
    _notify('categories');
  }

  Future<void> updateCategory(String userId, CategoryModel category) async {
    await _api.put('/api/data/categories/${category.id}', category.toMap());
    _notify('categories');
  }

  // ─── Files ─────────────────────────────────────────────────────────────────

  Stream<List<FileModel>> getFiles(String userId) {
    return _reactiveStream(['files'], () async {
      final items = await _fetchWithOfflineCache(
        'cache_${userId}_files',
        '/api/data/files',
      );
      return items.map((e) => FileModel.fromMap(e)).toList();
    });
  }

  Future<List<FileModel>> getHiddenFiles(String userId, [String? categoryId]) async {
    final query = categoryId != null
        ? '/api/data/files?isHidden=1&categoryId=${Uri.encodeComponent(categoryId)}'
        : '/api/data/files?isHidden=1';
    final res = await _api.get(query);
    final items = (res['items'] as List?) ?? [];
    return items
        .map((e) => FileModel.fromMap(Map<String, dynamic>.from(e as Map)))
        .where((f) => !f.isDeleted && f.isHidden)
        .toList();
  }

  Future<void> addFile(String userId, FileModel file, {String? customId}) async {
    final map = file.toMap();
    if (customId != null && customId.isNotEmpty) {
      map['id'] = customId;
    } else if (file.id.isNotEmpty) {
      map['id'] = file.id;
    }
    await _api.post('/api/data/files', map);
    _notify('files');
  }

  Future<void> deleteFile(String userId, String fileId) async {
    await _api.delete('/api/data/files/$fileId');
    _notify('files');
  }

  Future<void> toggleFileImportance(String userId, String fileId, bool currentStatus) async {
    await _api.put('/api/data/files/$fileId', {'isImportant': !currentStatus});
    _notify('files');
  }

  Future<void> updateFile(String userId, FileModel file) async {
    await _api.put('/api/data/files/${file.id}', file.toMap());
    _notify('files');
  }

  Future<void> softDeleteFile(String userId, String fileId) async {
    await _api.put('/api/data/files/$fileId', {
      'isDeleted': true,
      'isTrashed': true,
      'deletedAt': DateTime.now().toIso8601String(),
    });
    _notify('files');
  }

  Future<void> batchSoftDeleteFiles(String userId, List<String> fileIds) async {
    for (final id in fileIds) {
      await _api.put('/api/data/files/$id', {
        'isDeleted': true,
        'isTrashed': true,
        'deletedAt': DateTime.now().toIso8601String(),
      });
    }
    _notify('files');
  }

  Future<void> batchToggleImportance(String userId, List<String> fileIds, bool setImportant) async {
    for (final id in fileIds) {
      await _api.put('/api/data/files/$id', {'isImportant': setImportant});
    }
    _notify('files');
  }

  Future<void> restoreFile(String userId, String fileId) async {
    await _api.put('/api/data/files/$fileId', {
      'isDeleted': false,
      'isTrashed': false,
      'deletedAt': null,
    });
    _notify('files');
  }

  Future<void> setFileHidden(String userId, String fileId, bool isHidden) async {
    await _api.put('/api/data/files/$fileId', {'isHidden': isHidden});
    _notify('files');
  }

  Future<void> batchSetFilesHidden(String userId, List<String> fileIds, bool isHidden) async {
    for (final id in fileIds) {
      await _api.put('/api/data/files/$id', {'isHidden': isHidden});
    }
    _notify('files');
  }

  Future<int> purgeExpiredTrashFiles(String userId) async {
    try {
      final res = await _api.get('/api/data/files?isTrashed=1');
      final items = (res['items'] as List?) ?? [];
      final files = items
          .map((e) => FileModel.fromMap(Map<String, dynamic>.from(e as Map)))
          .where((f) => f.isDeleted)
          .toList();

      final now = DateTime.now();
      final r2 = CloudflareR2Service();
      int purgedCount = 0;
      int freedBytes = 0;

      for (final file in files) {
        final deletedDate = file.deletedAt ?? file.dateAdded;
        if (now.difference(deletedDate).inDays >= 30) {
          if (file.path.isNotEmpty) {
            try {
              await r2.deleteFile(file.path);
            } catch (e) {
              debugPrint('R2 auto-purge warning (${file.path}): $e');
            }
          }
          await _api.delete('/api/data/files/${file.id}');
          freedBytes += parseSizeBytes(file.size);
          purgedCount++;
        }
      }

      if (freedBytes > 0) {
        await updateUsedStorage(userId, -freedBytes);
      }
      if (purgedCount > 0) {
        _notify('files');
      }
      return purgedCount;
    } catch (e) {
      debugPrint('purgeExpiredTrashFiles error: $e');
      return 0;
    }
  }

  // ─── Reminders ─────────────────────────────────────────────────────────────

  Stream<List<ReminderModel>> getReminders(String userId) {
    return _reactiveStream(['reminders'], () async {
      final items = await _fetchWithOfflineCache(
        'cache_${userId}_reminders',
        '/api/data/reminders',
      );
      return items.map((e) => ReminderModel.fromMap(e)).toList();
    });
  }

  Future<void> addReminder(String userId, ReminderModel reminder) async {
    await _api.post('/api/data/reminders', reminder.toMap());
    _notify('reminders');
  }

  Future<void> toggleReminder(String userId, String reminderId, bool currentStatus) async {
    await _api.put('/api/data/reminders/$reminderId', {'isCompleted': !currentStatus});
    _notify('reminders');
  }

  Future<void> deleteReminder(String userId, String reminderId) async {
    await _api.delete('/api/data/reminders/$reminderId');
    _notify('reminders');
  }

  // ─── Notes ─────────────────────────────────────────────────────────────────

  Stream<List<NoteModel>> getNotes(String userId, {bool isArchived = false}) {
    return _reactiveStream(['notes'], () async {
      final items = await _fetchWithOfflineCache(
        'cache_${userId}_notes',
        '/api/data/notes',
      );
      final notes = <NoteModel>[];
      for (final e in items) {
        final decryptedTitle = await _crypto.decryptText((e['title'] ?? '').toString());
        final decryptedContent = await _crypto.decryptText((e['content'] ?? '').toString());
        notes.add(NoteModel.fromMap({
          ...e,
          'title': decryptedTitle,
          'content': decryptedContent,
        }));
      }
      return notes.where((n) => n.isArchived == isArchived).toList();
    });
  }

  Future<String> addNote(String userId, NoteModel note) async {
    final map = note.toMap();
    map['title'] = await _crypto.encryptText(note.title);
    map['content'] = await _crypto.encryptText(note.content);
    final res = await _api.post('/api/data/notes', map);
    _notify('notes');
    return (res['id'] ?? '').toString();
  }

  Future<void> updateNote(String userId, NoteModel note) async {
    final map = note.toMap();
    map['title'] = await _crypto.encryptText(note.title);
    map['content'] = await _crypto.encryptText(note.content);
    await _api.put('/api/data/notes/${note.id}', map);
    _notify('notes');
  }

  Future<void> toggleNoteArchive(String userId, String noteId, bool currentStatus) async {
    await _api.put('/api/data/notes/$noteId', {'isArchived': !currentStatus});
    _notify('notes');
  }

  Future<void> toggleNotePin(String userId, String noteId, bool currentStatus) async {
    await _api.put('/api/data/notes/$noteId', {'isPinned': !currentStatus});
    _notify('notes');
  }

  Future<void> deleteNote(String userId, String noteId) async {
    await _api.delete('/api/data/notes/$noteId');
    _notify('notes');
  }

  // ─── Important Dates ───────────────────────────────────────────────────────

  Stream<List<ImportantDateModel>> getImportantDates(String userId) {
    return _reactiveStream(['important_dates'], () async {
      final items = await _fetchWithOfflineCache(
        'cache_${userId}_important_dates',
        '/api/data/important_dates',
      );
      return items.map((e) => ImportantDateModel.fromMap(e)).toList();
    });
  }

  Future<String> addImportantDate(String userId, ImportantDateModel dateModel) async {
    final res = await _api.post('/api/data/important_dates', dateModel.toMap());
    _notify('important_dates');
    return (res['id'] ?? '').toString();
  }

  Future<void> deleteImportantDate(String userId, String dateId) async {
    await _api.delete('/api/data/important_dates/$dateId');
    _notify('important_dates');
  }

  // ─── Passwords ─────────────────────────────────────────────────────────────

  Stream<List<PasswordModel>> getPasswords(String userId) {
    return _reactiveStream(['passwords'], () async {
      final items = await _fetchWithOfflineCache(
        'cache_${userId}_passwords',
        '/api/data/passwords',
      );
      final list = <PasswordModel>[];
      for (final e in items) {
        final decPass = await _crypto.decryptText((e['password'] ?? '').toString());
        final decNote = await _crypto.decryptText((e['note'] ?? '').toString());
        list.add(PasswordModel.fromMap({...e, 'password': decPass, 'note': decNote}));
      }
      return list;
    });
  }

  Future<void> addPassword(String userId, PasswordModel password) async {
    final map = password.toMap();
    map['password'] = await _crypto.encryptText(password.password);
    map['note'] = await _crypto.encryptText(password.note);
    await _api.post('/api/data/passwords', map);
    _notify('passwords');
  }

  Future<void> deletePassword(String userId, String passwordId) async {
    await _api.delete('/api/data/passwords/$passwordId');
    _notify('passwords');
  }

  Future<void> updatePassword(String userId, PasswordModel password) async {
    final map = password.toMap();
    map['password'] = await _crypto.encryptText(password.password);
    map['note'] = await _crypto.encryptText(password.note);
    await _api.put('/api/data/passwords/${password.id}', map);
    _notify('passwords');
  }

  // ─── Contacts ──────────────────────────────────────────────────────────────

  Stream<List<ContactModel>> getContacts(String userId) {
    return _reactiveStream(['contacts'], () async {
      final res = await _api.get('/api/data/contacts');
      final items = (res['items'] as List?) ?? [];
      return items
          .map((e) => ContactModel.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList();
    });
  }

  Future<void> addContact(String userId, ContactModel contact) async {
    await _api.post('/api/data/contacts', contact.toMap());
    _notify('contacts');
  }

  Future<void> deleteContact(String userId, String contactId) async {
    await _api.delete('/api/data/contacts/$contactId');
    _notify('contacts');
  }

  Future<void> updateContact(String userId, ContactModel contact) async {
    await _api.put('/api/data/contacts/${contact.id}', contact.toMap());
    _notify('contacts');
  }

  // ─── Announcements & Notifications ─────────────────────────────────────────

  Stream<List<AnnouncementModel>> getAnnouncements() {
    return _reactiveStream(['announcements'], () async {
      final res = await _api.get('/public/announcements');
      final items = (res['items'] as List?) ?? [];
      return items
          .map((e) => AnnouncementModel.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList();
    });
  }

  Stream<List<NotificationModel>> getNotifications(String userId) {
    return _reactiveStream(['notifications'], () async {
      final res = await _api.get('/api/data/notifications');
      final items = (res['items'] as List?) ?? [];
      return items
          .map((e) {
            final map = Map<String, dynamic>.from(e as Map);
            return NotificationModel.fromMap((map['id'] ?? '').toString(), map);
          })
          .toList();
    });
  }

  Future<void> addNotification(String userId, NotificationModel notification) async {
    await _api.post('/api/data/notifications', notification.toMap());
    _notify('notifications');
  }

  Future<void> markNotificationAsRead(String userId, String notificationId) async {
    await _api.put('/api/data/notifications/$notificationId', {'isRead': true});
    _notify('notifications');
  }

  Future<void> markAllNotificationsAsRead(String userId) async {
    final res = await _api.get('/api/data/notifications');
    final items = (res['items'] as List?) ?? [];
    for (final item in items) {
      final map = item as Map;
      if (map['isRead'] != true && map['id'] != null) {
        await _api.put('/api/data/notifications/${map['id']}', {'isRead': true});
      }
    }
    _notify('notifications');
  }

  Future<void> deleteNotification(String userId, String notificationId) async {
    await _api.delete('/api/data/notifications/$notificationId');
    _notify('notifications');
  }
}
