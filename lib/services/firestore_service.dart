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
import 'package:personalcloud/models/user_storage_model.dart';
import 'package:personalcloud/services/r2_service.dart';
import 'package:flutter/material.dart';

class FirestoreService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  // --- User Data ---
  // Special users who receive extra free storage (email → bytes)
  static const Map<String, int> _specialStorageGrants = {
    'nehasubba21@gmail.com': 1 * 1024 * 1024 * 1024, // 1 GB
    'jupiterbania472@gmail.com': 1 * 1024 * 1024 * 1024, // 1 GB
  };

  Future<void> saveUser(
    User user, {
    String? uniqueId,
    bool? hasPassword,
    bool? setupCompleted,
    bool? setupDismissed,
  }) async {
    final userDoc = _db.collection('users').doc(user.uid);

    final data = <String, dynamic>{
      'email': user.email,
      'displayName': user.displayName,
      'lastLogin': Timestamp.now(),
    };
    if (uniqueId != null && uniqueId.trim().isNotEmpty) {
      data['uniqueId'] = uniqueId.trim().toLowerCase();
    }
    if (setupCompleted != null) {
      data['setupCompleted'] = setupCompleted;
    }
    if (setupDismissed != null) {
      data['setupDismissed'] = setupDismissed;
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
    } else if (hasPassword == false) {
      data['hasPassword'] = false;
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
          'baseStorage': finalBytes,
          'usedStorage': 0,
          'currentPlan': 'Free Tier',
          'planStatus': 'active',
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
          'baseStorage': grantedBytes,
        });
      }
    }
  }

  Future<Map<String, int>> getUserStorageInfo(String userId) async {
    final doc = await _db.collection('users').doc(userId).get();
    if (doc.exists && doc.data() != null) {
      final info = UserStorageInfo.fromFirestore(doc.data()!);
      return {
        'usedStorage': info.usedStorage,
        'maxStorage': info.maxStorage,
      };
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

    return {
      'usedStorage': 0,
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
        final info = UserStorageInfo.fromFirestore(doc.data()!);
        return {
          'usedStorage': info.usedStorage,
          'maxStorage': info.maxStorage,
        };
      }
      return {
        'usedStorage': 0,
        'maxStorage': 100 * 1024 * 1024, // 100 MB fallback
      };
    });
  }

  /// Real-time stream of rich UserStorageInfo including plan expiration & grace periods.
  Stream<UserStorageInfo> getUserStorageDetailsStream(String userId) {
    return _db
        .collection('users')
        .doc(userId)
        .snapshots()
        .map((doc) {
      if (doc.exists && doc.data() != null) {
        return UserStorageInfo.fromFirestore(doc.data()!);
      }
      return UserStorageInfo(
        usedStorage: 0,
        maxStorage: 100 * 1024 * 1024,
        baseStorage: 100 * 1024 * 1024,
      );
    });
  }

  Future<UserStorageInfo> getUserStorageDetails(String userId) async {
    final doc = await _db.collection('users').doc(userId).get();
    if (doc.exists && doc.data() != null) {
      return UserStorageInfo.fromFirestore(doc.data()!);
    }
    return UserStorageInfo(
      usedStorage: 0,
      maxStorage: 100 * 1024 * 1024,
      baseStorage: 100 * 1024 * 1024,
    );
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

  /// Activates a purchased storage plan with expiry and 1-month (30-day) grace period.
  Future<void> activateSubscriptionPlan({
    required String userId,
    required String planId,
    required String planName,
    required int storageGB,
    required String billingCycle, // 'Monthly' or 'Yearly'
    required double price,
    String paymentId = '',
  }) async {
    final now = DateTime.now();
    final isMonthly = billingCycle.trim().toLowerCase() == 'monthly';
    final expiresAt = isMonthly
        ? now.add(const Duration(days: 30))
        : now.add(const Duration(days: 365));
    final graceExpiresAt = expiresAt.add(const Duration(days: 30));
    final planBytes = storageGB * 1024 * 1024 * 1024;

    final userDoc = await _db.collection('users').doc(userId).get();
    int baseStorage = 100 * 1024 * 1024;
    if (userDoc.exists && userDoc.data() != null) {
      baseStorage = (userDoc.data()!['baseStorage'] ?? 100 * 1024 * 1024) as int;
    }

    // Set updated plan details in user profile
    await _db.collection('users').doc(userId).set({
      'maxStorage': planBytes,
      'baseStorage': baseStorage,
      'currentPlan': planName,
      'planId': planId,
      'storageGB': storageGB,
      'billingCycle': isMonthly ? 'monthly' : 'yearly',
      'planPurchasedAt': Timestamp.fromDate(now),
      'planExpiresAt': Timestamp.fromDate(expiresAt),
      'gracePeriodExpiresAt': Timestamp.fromDate(graceExpiresAt),
      'planStatus': 'active',
      'lastPaymentId': paymentId,
    }, SetOptions(merge: true));

    // Save payment history transaction
    await _db.collection('users').doc(userId).collection('payments').add({
      'planId': planId,
      'planName': planName,
      'storageGB': storageGB,
      'billingCycle': isMonthly ? 'monthly' : 'yearly',
      'price': price,
      'paymentId': paymentId,
      'purchasedAt': Timestamp.fromDate(now),
      'expiresAt': Timestamp.fromDate(expiresAt),
      'gracePeriodExpiresAt': Timestamp.fromDate(graceExpiresAt),
      'status': 'success',
    });

    // Add confirmation notification
    final notif = NotificationModel(
      id: '',
      title: '🎉 Plan Activated: $planName',
      description:
          'Your $storageGB GB storage plan is active until ${_formatDate(expiresAt)}. Enjoy your cloud storage!',
      type: 'system',
      timestamp: DateTime.now(),
    );
    await addNotification(userId, notif);
  }

  /// Parses size string (e.g. "12.5 MB", "1.2 GB", "500 KB", "1024 B") into bytes.
  int parseSizeBytes(String sizeStr) {
    try {
      final cleaned = sizeStr.trim().toUpperCase();
      if (cleaned.isEmpty || cleaned == '0 B') return 0;

      final regex = RegExp(r'([\d\.]+)\s*([A-Z]+)');
      final match = regex.firstMatch(cleaned);
      if (match != null) {
        final value = double.tryParse(match.group(1) ?? '0') ?? 0.0;
        final unit = match.group(2) ?? 'B';

        switch (unit) {
          case 'GB':
            return (value * 1024 * 1024 * 1024).toInt();
          case 'MB':
            return (value * 1024 * 1024).toInt();
          case 'KB':
            return (value * 1024).toInt();
          case 'B':
          default:
            return value.toInt();
        }
      }
    } catch (e) {
      debugPrint('Error parsing size string: $sizeStr ($e)');
    }
    return 0;
  }

  /// Recalculates exact used storage by summing all active files in user collection.
  /// Guarantees 100% accurate storage data.
  Future<int> reconcileStorage(String userId) async {
    try {
      final filesSnapshot = await _db
          .collection('users')
          .doc(userId)
          .collection('files')
          .get();

      int totalCalculatedBytes = 0;
      for (final doc in filesSnapshot.docs) {
        final data = doc.data();
        final sizeStr = data['size'] as String? ?? '';
        totalCalculatedBytes += parseSizeBytes(sizeStr);
      }

      final userDoc = await _db.collection('users').doc(userId).get();
      if (userDoc.exists && userDoc.data() != null) {
        final currentUsed = (userDoc.data()!['usedStorage'] ?? 0) as int;
        if (currentUsed != totalCalculatedBytes) {
          await _db.collection('users').doc(userId).update({
            'usedStorage': totalCalculatedBytes,
          });
        }
      }
      return totalCalculatedBytes;
    } catch (e) {
      debugPrint('Error reconciling storage: $e');
      return 0;
    }
  }

  /// Checks if 1-month grace period after plan expiry has passed without payment update.
  /// If expired, permanently deletes extra files exceeding the base free storage limit.
  Future<void> enforcePlanExpirationAndCleanup(String userId) async {
    try {
      final userDoc = await _db.collection('users').doc(userId).get();
      if (!userDoc.exists || userDoc.data() == null) return;
      final data = userDoc.data()!;

      final storageInfo = UserStorageInfo.fromFirestore(data);

      // If user has permanent Admin custom storage or plan has no expiration, do not touch it!
      if (storageInfo.isAdminCustom || data['adminCustomStorage'] == true || storageInfo.planExpiresAt == null) {
        return;
      }

      // If plan is not expired or user is still within active/grace period, nothing to delete yet
      if (!storageInfo.isExpired) return;
      if (storageInfo.isInGracePeriod) return;

      // 1-Month Grace Period has EXPIRED! Permanent deletion of extra storage files
      if (storageInfo.isGracePeriodExpired) {
        final baseBytes = storageInfo.baseStorage;
        int currentUsed = storageInfo.usedStorage;

        final r2Service = CloudflareR2Service();

        // If used storage exceeds base storage, remove excess files
        if (currentUsed > baseBytes) {
          final filesSnapshot = await _db
              .collection('users')
              .doc(userId)
              .collection('files')
              .orderBy('dateAdded', descending: false) // Oldest first
              .get();

          final allDocs = filesSnapshot.docs;
          // Priority: delete non-important files first, then important if still exceeding
          final nonImportantDocs = allDocs
              .where((d) => (d.data()['isImportant'] ?? false) == false)
              .toList();
          final importantDocs = allDocs
              .where((d) => (d.data()['isImportant'] ?? false) == true)
              .toList();

          final deleteOrder = [...nonImportantDocs, ...importantDocs];
          int deletedCount = 0;
          int freedBytes = 0;

          for (final doc in deleteOrder) {
            if (currentUsed <= baseBytes) break;

            final fileData = doc.data();
            final filePath = fileData['path'] as String? ?? '';
            final sizeStr = fileData['size'] as String? ?? '';
            final fileBytes = parseSizeBytes(sizeStr);

            // 1. Delete from Cloudflare R2
            if (filePath.isNotEmpty) {
              try {
                await r2Service.deleteFile(filePath);
              } catch (e) {
                debugPrint('R2 deletion error during cleanup: $e');
              }
            }

            // 2. Delete from Firestore
            await doc.reference.delete();

            currentUsed = (currentUsed - fileBytes).clamp(0, currentUsed);
            freedBytes += fileBytes;
            deletedCount++;
          }

          // Add notification to user
          final notif = NotificationModel(
            id: '',
            title: '⚠️ Extra Storage Permanently Deleted',
            description:
                'Your 1-month grace period expired without renewal. Extra storage files ($deletedCount files, ${_formatBytesHelper(freedBytes)}) were permanently deleted to restore your account to the free tier.',
            type: 'system',
            timestamp: DateTime.now(),
          );
          await addNotification(userId, notif);
        }

        // Reset maxStorage to baseStorage and clear expired plan
        await _db.collection('users').doc(userId).update({
          'maxStorage': baseBytes,
          'usedStorage': currentUsed,
          'planStatus': 'expired_purged',
          'currentPlan': 'Free Tier',
          'planExpiresAt': null,
          'gracePeriodExpiresAt': null,
        });
      }
    } catch (e) {
      debugPrint('Error enforcing plan expiration cleanup: $e');
    }
  }

  String _formatDate(DateTime dt) {
    return '${dt.day}/${dt.month}/${dt.year}';
  }

  String _formatBytesHelper(int bytes) {
    if (bytes <= 0) return '0 B';
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1048576) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1073741824) return '${(bytes / 1048576).toStringAsFixed(1)} MB';
    return '${(bytes / 1073741824).toStringAsFixed(1)} GB';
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

  Future<bool> checkIfEmailExists(String email) async {
    final cleanEmail = email.trim().toLowerCase();
    if (cleanEmail.isEmpty) return false;
    try {
      final query = await _db
          .collection('users')
          .where('email', isEqualTo: cleanEmail)
          .limit(1)
          .get();
      return query.docs.isNotEmpty;
    } catch (_) {
      return true; // Fallback
    }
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
        title: 'Passwords',
        iconName: 'lock',
        color: Colors.deepPurple,
        subtitle: 'Secure your credentials',
        type: CategoryType.password,
      ),
      CategoryModel(
        title: 'Contacts',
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
      // Check if this default category title exists in our grouped map (handling legacy 'Save Passwords' / 'Save Contacts')
      final exists = groupedByTitle.containsKey(category.title) ||
          (category.title == 'Passwords' &&
              groupedByTitle.containsKey('Save Passwords')) ||
          (category.title == 'Contacts' &&
              groupedByTitle.containsKey('Save Contacts'));
      if (!exists) {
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
        .snapshots()
        .map((snapshot) {
          final files = snapshot.docs
              .map((doc) => FileModel.fromSnapshot(doc))
              .toList();
          files.sort((a, b) => b.dateAdded.compareTo(a.dateAdded));
          return files;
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
        .update({
          'isDeleted': true,
          'deletedAt': Timestamp.now(),
        });
  }

  Future<void> batchSoftDeleteFiles(String userId, List<String> fileIds) async {
    if (fileIds.isEmpty) return;
    final batch = _db.batch();
    for (final id in fileIds) {
      final docRef = _db.collection('users').doc(userId).collection('files').doc(id);
      batch.update(docRef, {
        'isDeleted': true,
        'deletedAt': Timestamp.now(),
      });
    }
    await batch.commit();
  }

  Future<void> batchToggleImportance(String userId, List<String> fileIds, bool setImportant) async {
    if (fileIds.isEmpty) return;
    final batch = _db.batch();
    for (final id in fileIds) {
      final docRef = _db.collection('users').doc(userId).collection('files').doc(id);
      batch.update(docRef, {'isImportant': setImportant});
    }
    await batch.commit();
  }

  Future<void> restoreFile(String userId, String fileId) async {
    await _db
        .collection('users')
        .doc(userId)
        .collection('files')
        .doc(fileId)
        .update({
          'isDeleted': false,
          'deletedAt': FieldValue.delete(),
        });
  }

  Future<void> setFileHidden(String userId, String fileId, bool isHidden) async {
    await _db
        .collection('users')
        .doc(userId)
        .collection('files')
        .doc(fileId)
        .update({'isHidden': isHidden});
  }

  Future<void> batchSetFilesHidden(String userId, List<String> fileIds, bool isHidden) async {
    if (fileIds.isEmpty) return;
    final batch = _db.batch();
    for (final id in fileIds) {
      final docRef = _db.collection('users').doc(userId).collection('files').doc(id);
      batch.update(docRef, {'isHidden': isHidden});
    }
    await batch.commit();
  }

  /// Automatically and permanently purges files that have been in Trash for more than 30 days.
  /// Deletes from both Cloudflare R2 and Firestore, and decrements used storage.
  Future<int> purgeExpiredTrashFiles(String userId) async {
    try {
      final snapshot = await _db
          .collection('users')
          .doc(userId)
          .collection('files')
          .where('isDeleted', isEqualTo: true)
          .get();

      if (snapshot.docs.isEmpty) return 0;

      final now = DateTime.now();
      final r2Service = CloudflareR2Service();
      int purgedCount = 0;
      int freedBytes = 0;

      for (final doc in snapshot.docs) {
        final data = doc.data();
        final timestamp = data['deletedAt'];
        DateTime? deletedDate;

        if (timestamp is Timestamp) {
          deletedDate = timestamp.toDate();
        } else {
          // If legacy trash item without deletedAt timestamp, set timestamp to now so it gets 30 days
          await doc.reference.update({'deletedAt': Timestamp.fromDate(now)});
          continue;
        }

        final differenceInDays = now.difference(deletedDate).inDays;
        if (differenceInDays >= 30) {
          final filePath = data['path'] as String? ?? '';
          final sizeStr = data['size'] as String? ?? '';
          final fileBytes = parseSizeBytes(sizeStr);

          // 1. Delete from Cloudflare R2
          if (filePath.isNotEmpty) {
            try {
              await r2Service.deleteFile(filePath);
            } catch (e) {
              debugPrint('Error deleting expired file from R2 ($filePath): $e');
            }
          }

          // 2. Delete from Firestore
          await doc.reference.delete();

          if (fileBytes > 0) {
            freedBytes += fileBytes;
          }
          purgedCount++;
        }
      }

      if (freedBytes > 0) {
        await updateUsedStorage(userId, -freedBytes);
      }

      if (purgedCount > 0) {
        debugPrint('Automatically purged $purgedCount expired trash files (${_formatBytesHelper(freedBytes)})');
      }

      return purgedCount;
    } catch (e) {
      debugPrint('Error purging expired trash files: $e');
      return 0;
    }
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
          // Sort in-memory: Pinned notes first, then by dateAdded descending
          notes.sort((a, b) {
            if (a.isPinned != b.isPinned) {
              return a.isPinned ? -1 : 1;
            }
            return b.dateAdded.compareTo(a.dateAdded);
          });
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

  Future<void> toggleNotePin(
    String userId,
    String noteId,
    bool currentStatus,
  ) async {
    await _db
        .collection('users')
        .doc(userId)
        .collection('notes')
        .doc(noteId)
        .update({'isPinned': !currentStatus});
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

    if (snapshot.docs.isEmpty) return;

    // Process in chunks of 400 to strictly respect Firestore's 500-write limit per batch
    const chunkSize = 400;
    for (int i = 0; i < snapshot.docs.length; i += chunkSize) {
      final chunk = snapshot.docs.sublist(
        i,
        i + chunkSize > snapshot.docs.length ? snapshot.docs.length : i + chunkSize,
      );
      final batch = _db.batch();
      for (var doc in chunk) {
        batch.update(doc.reference, {'isRead': true});
      }
      await batch.commit();
    }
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
