import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:personalcloud/models/category_model.dart';
import 'package:personalcloud/models/file_model.dart';
import 'package:personalcloud/models/reminder_model.dart';
import 'package:personalcloud/models/note_model.dart';
import 'package:personalcloud/models/important_date_model.dart';
import 'package:personalcloud/models/password_model.dart';
import 'package:personalcloud/models/contact_model.dart';
import 'package:personalcloud/models/announcement_model.dart';
import 'package:personalcloud/models/notification_model.dart';
import 'package:flutter/material.dart';

class FirestoreService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  // --- User Data ---
  // Special users who receive extra free storage (email → bytes)
  static const Map<String, int> _specialStorageGrants = {
    'nehasubba21@gmail.com': 1 * 1024 * 1024 * 1024, // 1 GB
    'jupiterbania472@gmail.com': 1 * 1024 * 1024 * 1024, // 1 GB
  };

  Future<void> saveUser(User user, {String? uniqueId, bool? hasPassword}) async {
    final userDoc = _db.collection('users').doc(user.uid);

    final data = <String, dynamic>{
      'email': user.email,
      'displayName': user.displayName,
      'lastLogin': Timestamp.now(),
    };
    if (uniqueId != null) {
      data['uniqueId'] = uniqueId.trim().toLowerCase();
    }

    // Check if user has password provider locally in their session
    bool userHasPassword = false;
    for (UserInfo userInfo in user.providerData) {
      if (userInfo.providerId == 'password') {
        userHasPassword = true;
        break;
      }
    }

    if (hasPassword == true || userHasPassword) {
      data['hasPassword'] = true;
    }

    await userDoc.set(data, SetOptions(merge: true));

    // Ensure defaults exist and remove any duplicates
    await _ensureDefaultCategories(user.uid);

    // Initialize storage if not exists, then apply any special grants
    await _initializeStorage(user.uid, user.email);
    await _applySpecialStorageGrants(user.uid, user.email);
  }

  Future<void> _initializeStorage(String userId, String? email) async {
    final userDoc = _db.collection('users').doc(userId);
    final doc = await userDoc.get();
    if (doc.exists && doc.data() != null) {
      final data = doc.data()!;
      if (!data.containsKey('maxStorage')) {
        // Check if this email gets a special storage grant
        final specialBytes =
            email != null ? _specialStorageGrants[email.toLowerCase()] : null;

        int defaultBytes = 100 * 1024 * 1024; // 100 MB default fallback
        try {
          final configDoc = await _db.collection('settings').doc('app_config').get();
          if (configDoc.exists && configDoc.data() != null) {
            final configData = configDoc.data()!;
            final defaultMB = configData['default_free_storage_mb'] as num?;
            if (defaultMB != null) {
              defaultBytes = (defaultMB * 1024 * 1024).toInt();
            }
          }
        } catch (e) {
          debugPrint('Error fetching default free storage setting: $e');
        }

        final finalBytes = specialBytes ?? defaultBytes;
        await userDoc.update({
          'maxStorage': finalBytes,
          'usedStorage': 0,
        });
      }
    }
  }

  /// Ensures special users always have at least their granted storage limit.
  /// This upgrades existing accounts that were created before the grant was added.
  Future<void> _applySpecialStorageGrants(String userId, String? email) async {
    if (email == null) return;
    final grantedBytes = _specialStorageGrants[email.toLowerCase()];
    if (grantedBytes == null) return;

    final doc = await _db.collection('users').doc(userId).get();
    if (doc.exists && doc.data() != null) {
      final current = (doc.data()!['maxStorage'] ?? 0) as int;
      if (current < grantedBytes) {
        await _db.collection('users').doc(userId).update({
          'maxStorage': grantedBytes,
        });
      }
    }
  }

  Future<Map<String, int>> getUserStorageInfo(String userId) async {
    final doc = await _db.collection('users').doc(userId).get();
    if (doc.exists && doc.data() != null) {
      final data = doc.data()!;
      if (data.containsKey('maxStorage')) {
        return {
          'usedStorage': (data['usedStorage'] ?? 0) as int,
          'maxStorage': data['maxStorage'] as int,
        };
      }
    }

    // Fetch dynamic default limit
    int defaultBytes = 100 * 1024 * 1024; // 100 MB default fallback
    try {
      final configDoc = await _db.collection('settings').doc('app_config').get();
      if (configDoc.exists && configDoc.data() != null) {
        final configData = configDoc.data()!;
        final defaultMB = configData['default_free_storage_mb'] as num?;
        if (defaultMB != null) {
          defaultBytes = (defaultMB * 1024 * 1024).toInt();
        }
      }
    } catch (e) {
      debugPrint('Error fetching default free storage setting: $e');
    }

    final usedStorage = (doc.exists && doc.data() != null)
        ? (doc.data()!['usedStorage'] ?? 0) as int
        : 0;

    return {
      'usedStorage': usedStorage,
      'maxStorage': defaultBytes,
    };
  }

  /// Real-time stream of user storage info — updates whenever Firestore doc changes.
  Stream<Map<String, int>> getUserStorageStream(String userId) {
    return _db
        .collection('users')
        .doc(userId)
        .snapshots()
        .map((doc) {
      if (doc.exists && doc.data() != null) {
        final data = doc.data()!;
        if (data.containsKey('maxStorage')) {
          return {
            'usedStorage': (data['usedStorage'] ?? 0) as int,
            'maxStorage': data['maxStorage'] as int,
          };
        }
      }
      return {
        'usedStorage': 0,
        'maxStorage': 100 * 1024 * 1024, // 100 MB fallback
      };
    });
  }


  Future<void> updateUsedStorage(String userId, int bytesDelta) async {
    await _db.collection('users').doc(userId).update({
      'usedStorage': FieldValue.increment(bytesDelta),
    });
  }

  Future<void> upgradeStorage(String userId, int additionalBytes) async {
    await _db.collection('users').doc(userId).update({
      'maxStorage': FieldValue.increment(additionalBytes),
    });
  }

  Future<Map<String, dynamic>?> getUserData(String userId) async {
    final doc = await _db.collection('users').doc(userId).get();
    return doc.data();
  }

  Future<bool> isUniqueIdAvailable(String uniqueId) async {
    final cleanId = uniqueId.trim().toLowerCase();
    if (cleanId.isEmpty) return false;
    final query = await _db
        .collection('users')
        .where('uniqueId', isEqualTo: cleanId)
        .limit(1)
        .get();
    return query.docs.isEmpty;
  }

  Future<String?> getEmailByUniqueId(String uniqueId) async {
    final cleanId = uniqueId.trim().toLowerCase();
    if (cleanId.isEmpty) return null;
    final query = await _db
        .collection('users')
        .where('uniqueId', isEqualTo: cleanId)
        .limit(1)
        .get();
    if (query.docs.isNotEmpty) {
      return query.docs.first.data()['email'] as String?;
    }
    return null;
  }

  Future<void> _ensureDefaultCategories(String userId) async {
    final userCategoriesRef = _db
        .collection('users')
        .doc(userId)
        .collection('categories');

    final snapshot = await userCategoriesRef.get();

    // 1. Identify and remove duplicates
    final Map<String, List<QueryDocumentSnapshot>> groupedByTitle = {};
    for (var doc in snapshot.docs) {
      final data = doc.data();
      final title = data['title'] as String? ?? '';
      if (title.isEmpty) continue;

      if (!groupedByTitle.containsKey(title)) {
        groupedByTitle[title] = [];
      }
      groupedByTitle[title]!.add(doc);
    }

    // Delete duplicates (keep the first one found)
    for (var entry in groupedByTitle.entries) {
      if (entry.value.length > 1) {
        // Keep the first one, delete the rest
        for (var i = 1; i < entry.value.length; i++) {
          await entry.value[i].reference.delete();
        }
      }
    }

    // 2. Add missing defaults
    final List<CategoryModel> defaults = [
      CategoryModel(
        title: 'Important Images',
        iconName: 'star',
        color: Colors.amber,
        subtitle: 'Your favorite photos',
        type: CategoryType.image,
      ),
      CategoryModel(
        title: 'Images',
        iconName: 'image',
        color: Colors.blue,
        subtitle: 'All your photos',
        type: CategoryType.image,
      ),
      CategoryModel(
        title: 'Documents',
        iconName: 'description',
        color: Colors.green,
        subtitle: 'All your docs',
        type: CategoryType.document,
      ),
      CategoryModel(
        title: 'Important Documents',
        iconName: 'folder_special',
        color: Colors.red,
        subtitle: 'Vital records',
        type: CategoryType.document,
      ),
      CategoryModel(
        title: 'Music',
        iconName: 'music_note',
        color: Colors.purple,
        subtitle: 'Your favorite tunes',
        type: CategoryType.music,
      ),
      CategoryModel(
        title: 'Videos',
        iconName: 'videocam',
        color: const Color(0xFF1976D2),
        subtitle: 'Your videos',
        type: CategoryType.video,
      ),
      CategoryModel(
        title: 'Save Passwords',
        iconName: 'lock',
        color: Colors.deepPurple,
        subtitle: 'Secure your credentials',
        type: CategoryType.password,
      ),
      CategoryModel(
        title: 'Save Contacts',
        iconName: 'contacts',
        color: Colors.teal,
        subtitle: 'Important numbers',
        type: CategoryType.contact,
      ),
      CategoryModel(
        title: 'Cards',
        iconName: 'credit_card',
        color: Colors.orange,
        subtitle: 'Saved cards',
        type: CategoryType.document,
      ),
    ];

    for (var category in defaults) {
      // Check if this default category title exists in our grouped map
      if (!groupedByTitle.containsKey(category.title)) {
        await addCategory(userId, category);
      }
    }
  }

  // --- Categories ---
  Stream<List<CategoryModel>> getCategories(String userId) {
    return _db
        .collection('users')
        .doc(userId)
        .collection('categories')
        .snapshots()
        .map((snapshot) {
          return snapshot.docs
              .map((doc) => CategoryModel.fromSnapshot(doc))
              .toList();
        });
  }

  Future<void> addCategory(String userId, CategoryModel category) async {
    await _db
        .collection('users')
        .doc(userId)
        .collection('categories')
        .add(category.toMap());
  }

  Future<void> deleteCategory(String userId, String categoryId) async {
    await _db
        .collection('users')
        .doc(userId)
        .collection('categories')
        .doc(categoryId)
        .delete();
  }

  Future<void> updateCategory(String userId, CategoryModel category) async {
    if (category.id == null) return;
    await _db
        .collection('users')
        .doc(userId)
        .collection('categories')
        .doc(category.id)
        .update(category.toMap());
  }

  // --- Files ---
  Stream<List<FileModel>> getFiles(String userId) {
    return _db
        .collection('users')
        .doc(userId)
        .collection('files')
        .orderBy('dateAdded', descending: true)
        .snapshots()
        .map((snapshot) {
          return snapshot.docs
              .map((doc) => FileModel.fromSnapshot(doc))
              .toList();
        });
  }

  Future<List<FileModel>> getHiddenFiles(
    String userId,
    String categoryId,
  ) async {
    final snapshot = await _db
        .collection('users')
        .doc(userId)
        .collection('files')
        .where('categoryId', isEqualTo: categoryId)
        .where('isHidden', isEqualTo: true)
        .get();

    return snapshot.docs.map((doc) => FileModel.fromSnapshot(doc)).toList();
  }

  Future<void> addFile(String userId, FileModel file, {String? customId}) async {
    if (customId != null && customId.isNotEmpty) {
      await _db
          .collection('users')
          .doc(userId)
          .collection('files')
          .doc(customId)
          .set(file.toMap());
    } else {
      await _db
          .collection('users')
          .doc(userId)
          .collection('files')
          .add(file.toMap());
    }
    
    // Add upload notification
    final notif = NotificationModel(
      id: '',
      title: 'File Uploaded Successfully',
      description: '${file.name} has been uploaded to your CloudGuard',
      type: 'system',
      timestamp: DateTime.now(),
    );
    await addNotification(userId, notif);
  }

  Future<void> deleteFile(String userId, String fileId) async {
    await _db
        .collection('users')
        .doc(userId)
        .collection('files')
        .doc(fileId)
        .delete();
  }

  Future<void> toggleFileImportance(
    String userId,
    String fileId,
    bool currentStatus,
  ) async {
    await _db
        .collection('users')
        .doc(userId)
        .collection('files')
        .doc(fileId)
        .update({'isImportant': !currentStatus});
  }

  Future<void> updateFile(String userId, FileModel file) async {
    if (file.id.isEmpty) {
      return; 
    }
    await _db
        .collection('users')
        .doc(userId)
        .collection('files')
        .doc(file.id)
        .update(file.toMap());
  }

  Future<void> softDeleteFile(String userId, String fileId) async {
    await _db
        .collection('users')
        .doc(userId)
        .collection('files')
        .doc(fileId)
        .update({'isDeleted': true});
  }

  Future<void> restoreFile(String userId, String fileId) async {
    await _db
        .collection('users')
        .doc(userId)
        .collection('files')
        .doc(fileId)
        .update({'isDeleted': false});
  }

  // --- Reminders ---
  Stream<List<ReminderModel>> getReminders(String userId) {
    return _db
        .collection('users')
        .doc(userId)
        .collection('reminders')
        .orderBy('dateTime', descending: false)
        .snapshots()
        .map((snapshot) {
          return snapshot.docs
              .map((doc) => ReminderModel.fromSnapshot(doc))
              .toList();
        });
  }

  Future<void> addReminder(String userId, ReminderModel reminder) async {
    await _db
        .collection('users')
        .doc(userId)
        .collection('reminders')
        .add(reminder.toMap());
  }

  Future<void> toggleReminder(
    String userId,
    String reminderId,
    bool currentStatus,
  ) async {
    await _db
        .collection('users')
        .doc(userId)
        .collection('reminders')
        .doc(reminderId)
        .update({'isCompleted': !currentStatus});
  }

  Future<void> deleteReminder(String userId, String reminderId) async {
    await _db
        .collection('users')
        .doc(userId)
        .collection('reminders')
        .doc(reminderId)
        .delete();
  }

  // --- Notes ---
  Stream<List<NoteModel>> getNotes(String userId, {bool isArchived = false}) {
    return _db
        .collection('users')
        .doc(userId)
        .collection('notes')
        .snapshots()
        .map((snapshot) {
          final notes = snapshot.docs
              .map((doc) => NoteModel.fromSnapshot(doc))
              .where((note) => note.isArchived == isArchived)
              .toList();
          // Sort in-memory by dateAdded descending
          notes.sort((a, b) => b.dateAdded.compareTo(a.dateAdded));
          return notes;
        });
  }

  Future<String> addNote(String userId, NoteModel note) async {
    final docRef = await _db
        .collection('users')
        .doc(userId)
        .collection('notes')
        .add(note.toMap());
    return docRef.id;
  }

  Future<void> updateNote(String userId, NoteModel note) async {
    if (note.id.isEmpty) return;
    await _db
        .collection('users')
        .doc(userId)
        .collection('notes')
        .doc(note.id)
        .update(note.toMap());
  }

  Future<void> toggleNoteArchive(
    String userId,
    String noteId,
    bool currentStatus,
  ) async {
    await _db
        .collection('users')
        .doc(userId)
        .collection('notes')
        .doc(noteId)
        .update({'isArchived': !currentStatus});
  }

  Future<void> deleteNote(String userId, String noteId) async {
    await _db
        .collection('users')
        .doc(userId)
        .collection('notes')
        .doc(noteId)
        .delete();
  }

  // --- Important Dates ---
  Stream<List<ImportantDateModel>> getImportantDates(String userId) {
    return _db
        .collection('users')
        .doc(userId)
        .collection('important_dates')
        .orderBy('date', descending: false)
        .snapshots()
        .map((snapshot) {
          return snapshot.docs
              .map((doc) => ImportantDateModel.fromSnapshot(doc))
              .toList();
        });
  }

  Future<String> addImportantDate(
    String userId,
    ImportantDateModel importantDate,
  ) async {
    final docRef = await _db
        .collection('users')
        .doc(userId)
        .collection('important_dates')
        .add(importantDate.toMap());
    return docRef.id;
  }

  Future<void> deleteImportantDate(String userId, String dateId) async {
    await _db
        .collection('users')
        .doc(userId)
        .collection('important_dates')
        .doc(dateId)
        .delete();
  }

  // --- Passwords ---
  Stream<List<PasswordModel>> getPasswords(String userId) {
    return _db
        .collection('users')
        .doc(userId)
        .collection('passwords')
        .orderBy('dateAdded', descending: true)
        .snapshots()
        .map((snapshot) {
          return snapshot.docs
              .map((doc) => PasswordModel.fromSnapshot(doc))
              .toList();
        });
  }

  Future<void> addPassword(String userId, PasswordModel password) async {
    await _db
        .collection('users')
        .doc(userId)
        .collection('passwords')
        .add(password.toMap());
        
    // Add password notification
    final notif = NotificationModel(
      id: '',
      title: 'Password Saved',
      description: 'A new password has been saved securely.',
      type: 'security',
      timestamp: DateTime.now(),
    );
    await addNotification(userId, notif);
  }

  Future<void> deletePassword(String userId, String passwordId) async {
    await _db
        .collection('users')
        .doc(userId)
        .collection('passwords')
        .doc(passwordId)
        .delete();
  }

  Future<void> updatePassword(String userId, PasswordModel password) async {
    if (password.id.isEmpty) return;
    await _db
        .collection('users')
        .doc(userId)
        .collection('passwords')
        .doc(password.id)
        .update(password.toMap());
  }

  // --- Contacts ---
  Stream<List<ContactModel>> getContacts(String userId) {
    return _db
        .collection('users')
        .doc(userId)
        .collection('contacts')
        .orderBy('dateAdded', descending: true)
        .snapshots()
        .map((snapshot) {
          return snapshot.docs
              .map((doc) => ContactModel.fromSnapshot(doc))
              .toList();
        });
  }

  Future<void> addContact(String userId, ContactModel contact) async {
    await _db
        .collection('users')
        .doc(userId)
        .collection('contacts')
        .add(contact.toMap());

    // Add contact notification
    final notif = NotificationModel(
      id: '',
      title: 'New Contact Added',
      description: '“${contact.name}” has been added to your contacts.',
      type: 'system',
      timestamp: DateTime.now(),
    );
    await addNotification(userId, notif);
  }

  Future<void> deleteContact(String userId, String contactId) async {
    await _db
        .collection('users')
        .doc(userId)
        .collection('contacts')
        .doc(contactId)
        .delete();
  }

  Future<void> updateContact(String userId, ContactModel contact) async {
    if (contact.id.isEmpty) return;
    await _db
        .collection('users')
        .doc(userId)
        .collection('contacts')
        .doc(contact.id)
        .update({
          'name': contact.name,
          'number': contact.number,
        });
  }

  // --- Announcements ---
  Stream<List<AnnouncementModel>> getAnnouncements() {
    return _db
        .collection('announcements')
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs
          .map((doc) => AnnouncementModel.fromSnapshot(doc))
          .toList();
    });
  }

  // --- Notifications ---
  Stream<List<NotificationModel>> getNotifications(String userId) {
    return _db
        .collection('users')
        .doc(userId)
        .collection('notifications')
        .orderBy('timestamp', descending: true)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs
          .map((doc) => NotificationModel.fromSnapshot(doc))
          .toList();
    });
  }

  Future<void> addNotification(String userId, NotificationModel notification) async {
    await _db
        .collection('users')
        .doc(userId)
        .collection('notifications')
        .add(notification.toMap());
  }

  Future<void> markNotificationAsRead(String userId, String notificationId) async {
    await _db
        .collection('users')
        .doc(userId)
        .collection('notifications')
        .doc(notificationId)
        .update({'isRead': true});
  }

  Future<void> markAllNotificationsAsRead(String userId) async {
    final snapshot = await _db
        .collection('users')
        .doc(userId)
        .collection('notifications')
        .where('isRead', isEqualTo: false)
        .get();
    
    final batch = _db.batch();
    for (var doc in snapshot.docs) {
      batch.update(doc.reference, {'isRead': true});
    }
    await batch.commit();
  }

  Future<void> deleteNotification(String userId, String notificationId) async {
    await _db
        .collection('users')
        .doc(userId)
        .collection('notifications')
        .doc(notificationId)
        .delete();
  }
}
