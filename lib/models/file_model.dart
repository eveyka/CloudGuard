import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';

enum FileType { image, document, music, video }

class FileModel {
  final String id;
  final String name;
  final String path;
  final FileType type;
  final DateTime dateAdded;
  final bool isImportant;
  final String size;
  final bool isDeleted; // Soft delete flag
  final DateTime? deletedAt; // Timestamp when file was moved to trash
  final bool isHidden; // Hidden folder flag
  final String? categoryId; // Category this file belongs to
  final String? section; // Sub-section (e.g., 'government_id', 'education')
  final File? localFile; // For optimistic UI updates
  final bool isEncrypted; // Zero-Knowledge End-to-End Encryption flag
  final String? encryptionAlgorithm; // e.g., 'AES-256-CBC'

  FileModel({
    required this.id,
    required this.name,
    required this.path,
    required this.type,
    required this.dateAdded,
    this.isImportant = false,
    required this.size,
    String? downloadUrl,
    this.isDeleted = false,
    this.deletedAt,
    this.isHidden = false,
    this.categoryId,
    this.section,
    this.localFile,
    this.isEncrypted = true,
    this.encryptionAlgorithm = 'AES-256-CBC',
  }) : downloadUrl = _resolveUrl(downloadUrl);

  final String? downloadUrl;

  static String? _resolveUrl(String? url) {
    if (url == null || url.isEmpty) return url;
    try {
      if (Platform.isAndroid) {
        if (url.contains('://localhost')) {
          return url.replaceAll('://localhost', '://10.0.2.2');
        }
        if (url.contains('://127.0.0.1')) {
          return url.replaceAll('://127.0.0.1', '://10.0.2.2');
        }
      }
    } catch (_) {}
    return url;
  }

  Map<String, dynamic> toMap() {
    final map = <String, dynamic>{
      'name': name,
      'path': path,
      'type': type.toString().split('.').last, // 'image' or 'document'
      'dateAdded': Timestamp.fromDate(dateAdded),
      'isImportant': isImportant,
      'size': size,
      'downloadUrl': downloadUrl,
      'isDeleted': isDeleted,
      'isHidden': isHidden,
      'categoryId': categoryId,
      'section': section,
      'isEncrypted': isEncrypted,
      'encryptionAlgorithm': encryptionAlgorithm,
    };
    if (deletedAt != null) {
      map['deletedAt'] = Timestamp.fromDate(deletedAt!);
    }
    return map;
  }

  factory FileModel.fromSnapshot(DocumentSnapshot doc) {
    Map<String, dynamic> data = doc.data() as Map<String, dynamic>;

    String rawPath = data['path'] ?? '';
    final urlStr = data['downloadUrl'] as String?;

    // Repair old records that didn't save the 'path' by extracting from URL
    if (rawPath.isEmpty && urlStr != null && urlStr.isNotEmpty) {
      try {
        final uri = Uri.parse(urlStr);
        if (uri.pathSegments.isNotEmpty) {
          final startIdx = uri.pathSegments[0] == 'personalcloud-files' ? 1 : 0;
          if (startIdx < uri.pathSegments.length) {
            rawPath = uri.pathSegments.sublist(startIdx).join('/');
          }
        }
      } catch (_) {}
    }

    DateTime? deletedAt;
    if (data['deletedAt'] is Timestamp) {
      deletedAt = (data['deletedAt'] as Timestamp).toDate();
    }

    return FileModel(
      id: doc.id,
      name: data['name'] ?? '',
      path: rawPath,
      type: FileType.values.firstWhere(
        (e) => e.toString().split('.').last == data['type'],
        orElse: () => FileType.image,
      ),
      dateAdded: (data['dateAdded'] as Timestamp).toDate(),
      isImportant: data['isImportant'] ?? false,
      size: data['size'] ?? '0 KB',
      downloadUrl: data['downloadUrl'],
      isDeleted: data['isDeleted'] ?? false,
      deletedAt: deletedAt,
      isHidden: data['isHidden'] ?? false,
      categoryId: data['categoryId'],
      section: data['section'],
      isEncrypted: data['isEncrypted'] ?? false, // Legacy files default to false
      encryptionAlgorithm: data['encryptionAlgorithm'],
    );
  }
}
