import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:personalcloud/models/category_model.dart';
import 'package:personalcloud/models/file_model.dart';
import 'package:personalcloud/models/reminder_model.dart';
import 'package:personalcloud/models/note_model.dart';
import 'package:personalcloud/models/important_date_model.dart';
import 'package:personalcloud/models/password_model.dart';
import 'package:personalcloud/models/contact_model.dart';
import 'package:flutter/material.dart';

class FirestoreService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  // --- User Data ---
  Future<void> saveUser(User user) async {
    final userDoc = _db.collection('users').doc(user.uid);

    await userDoc.set({
      'email': user.email,
      'displayName': user.displayName,
      'lastLogin': Timestamp.now(),
    }, SetOptions(merge: true));

    // Ensure defaults exist and remove any duplicates
    await _ensureDefaultCategories(user.uid);

    // Initialize storage if not exists
    await _initializeStorage(user.uid);
  }

  Future<void> _initializeStorage(String userId) async {
    final userDoc = _db.collection('users').doc(userId);
    final doc = await userDoc.get();
    if (doc.exists && doc.data() != null) {
      final data = doc.data()!;
      if (!data.containsKey('maxStorage')) {
        await userDoc.update({
          'maxStorage': 100 * 1024 * 1024, // 100 MB in bytes
          'usedStorage': 0,
        });
      }
    }
  }

  Future<Map<String, int>> getUserStorageInfo(String userId) async {
    final doc = await _db.collection('users').doc(userId).get();
    if (doc.exists && doc.data() != null) {
      final data = doc.data()!;
      return {
        'usedStorage': (data['usedStorage'] ?? 0) as int,
        'maxStorage': (data['maxStorage'] ?? (100 * 1024 * 1024)) as int,
      };
    }
    return {'usedStorage': 0, 'maxStorage': 100 * 1024 * 1024};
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
        icon: Icons.star,
        color: Colors.amber,
        subtitle: 'Your favorite photos',
        type: CategoryType.image,
      ),
      CategoryModel(
        title: 'Images',
        icon: Icons.image,
        color: Colors.blue,
        subtitle: 'All your photos',
        type: CategoryType.image,
      ),
      CategoryModel(
        title: 'Documents',
        icon: Icons.description,
        color: Colors.green,
        subtitle: 'All your docs',
        type: CategoryType.document,
      ),
      CategoryModel(
        title: 'Important Documents',
        icon: Icons.folder_special,
        color: Colors.red,
        subtitle: 'Vital records',
        type: CategoryType.document,
      ),
      CategoryModel(
        title: 'Music',
        icon: Icons.music_note,
        color: Colors.purple,
        subtitle: 'Your favorite tunes',
        type: CategoryType.music,
      ),
      CategoryModel(
        title: 'Save Passwords',
        icon: Icons.lock,
        color: Colors.deepPurple,
        subtitle: 'Secure your credentials',
        type: CategoryType.password,
      ),
      CategoryModel(
        title: 'Save Contacts',
        icon: Icons.contacts,
        color: Colors.teal,
        subtitle: 'Important numbers',
        type: CategoryType.contact,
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

  Future<void> addFile(String userId, FileModel file) async {
    await _db
        .collection('users')
        .doc(userId)
        .collection('files')
        .add(file.toMap());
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
    if (file.id.isEmpty)
      return; // Removed '!' since id is non-nullable string in model but Firestore id comes separate? Wait, id is String.
    // Actually FileModel definition has String id.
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
  Stream<List<NoteModel>> getNotes(String userId) {
    return _db
        .collection('users')
        .doc(userId)
        .collection('notes')
        .orderBy('dateAdded', descending: true)
        .snapshots()
        .map((snapshot) {
          return snapshot.docs
              .map((doc) => NoteModel.fromSnapshot(doc))
              .toList();
        });
  }

  Future<void> addNote(String userId, NoteModel note) async {
    await _db
        .collection('users')
        .doc(userId)
        .collection('notes')
        .add(note.toMap());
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
  }

  Future<void> deletePassword(String userId, String passwordId) async {
    await _db
        .collection('users')
        .doc(userId)
        .collection('passwords')
        .doc(passwordId)
        .delete();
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
  }

  Future<void> deleteContact(String userId, String contactId) async {
    await _db
        .collection('users')
        .doc(userId)
        .collection('contacts')
        .doc(contactId)
        .delete();
  }

  // --- Admin & Global Settings ---
  Stream<DocumentSnapshot> getAppSettings() {
    return _db.collection('settings').doc('app_config').snapshots();
  }

  Future<void> updateAppSettings(Map<String, dynamic> data) async {
    await _db
        .collection('settings')
        .doc('app_config')
        .set(data, SetOptions(merge: true));
  }

  Stream<List<Map<String, dynamic>>> getCoupons() {
    return _db.collection('coupons').snapshots().map((snapshot) {
      return snapshot.docs.map((doc) => {...doc.data(), 'id': doc.id}).toList();
    });
  }

  Future<void> addCoupon(Map<String, dynamic> data) async {
    await _db.collection('coupons').add(data);
  }

  Future<void> deleteCoupon(String id) async {
    await _db.collection('coupons').doc(id).delete();
  }
}
