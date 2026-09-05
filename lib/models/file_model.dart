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
      type: () {
        final rawType = (data['type'] as String?)?.toLowerCase().trim() ?? '';
        if (rawType == 'image' || rawType == 'images' || rawType == 'photo' || rawType == 'photos') {
          return FileType.image;
        }
        if (rawType == 'video' || rawType == 'videos' || rawType == 'movie' || rawType == 'movies') {
          return FileType.video;
        }
        if (rawType == 'music' || rawType == 'audio' || rawType == 'sound' || rawType == 'song' || rawType == 'songs') {
          return FileType.music;
        }
        if (rawType == 'document' || rawType == 'documents' || rawType == 'doc' || rawType == 'docs' || rawType == 'file' || rawType == 'pdf') {
          return FileType.document;
        }
        // Fallback by file extension
        final fileName = (data['name'] as String? ?? '').toLowerCase();
        final ext = fileName.contains('.') ? fileName.split('.').last : '';
        if (['jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp', 'heic', 'svg'].contains(ext)) {
          return FileType.image;
        }
        if (['mp4', 'mov', 'avi', 'mkv', 'webm', '3gp', 'm4v', 'flv'].contains(ext)) {
          return FileType.video;
        }
        if (['mp3', 'wav', 'flac', 'm4a', 'aac', 'ogg', 'wma', 'opus'].contains(ext)) {
          return FileType.music;
        }
        return FileType.document;
      }(),
      dateAdded: data['dateAdded'] is Timestamp
          ? (data['dateAdded'] as Timestamp).toDate()
          : (data['dateAdded'] is DateTime
              ? data['dateAdded'] as DateTime
              : DateTime.now()),
      isImportant: data['isImportant'] ?? false,
      size: data['size'] ?? '0 KB',
      downloadUrl: data['downloadUrl'],
      isDeleted: data['isDeleted'] ?? false,
      deletedAt: deletedAt,
      isHidden: data['isHidden'] ?? false,
      categoryId: data['categoryId'],
      section: data['section'],
    );
  }

  /// Calculates size in bytes from the formatted size string for sorting & calculations
  int get sizeBytes {
    if (size.isEmpty) return 0;
    final parts = size.trim().split(' ');
    if (parts.isEmpty) return 0;
    final val = double.tryParse(parts[0]) ?? 0.0;
    if (parts.length == 1) return val.toInt();
    final unit = parts[1].toUpperCase();
    if (unit.startsWith('K')) return (val * 1024).toInt();
    if (unit.startsWith('M')) return (val * 1024 * 1024).toInt();
    if (unit.startsWith('G')) return (val * 1024 * 1024 * 1024).toInt();
    if (unit.startsWith('T')) return (val * 1024 * 1024 * 1024 * 1024).toInt();
    return val.toInt();
  }

  FileModel copyWith({
    String? id,
    String? name,
    String? path,
    FileType? type,
    DateTime? dateAdded,
    bool? isImportant,
    String? size,
    String? downloadUrl,
    bool? isDeleted,
    DateTime? deletedAt,
    bool? isHidden,
    String? categoryId,
    String? section,
    File? localFile,
  }) {
    return FileModel(
      id: id ?? this.id,
      name: name ?? this.name,
      path: path ?? this.path,
      type: type ?? this.type,
      dateAdded: dateAdded ?? this.dateAdded,
      isImportant: isImportant ?? this.isImportant,
      size: size ?? this.size,
      downloadUrl: downloadUrl ?? this.downloadUrl,
      isDeleted: isDeleted ?? this.isDeleted,
      deletedAt: deletedAt ?? this.deletedAt,
      isHidden: isHidden ?? this.isHidden,
      categoryId: categoryId ?? this.categoryId,
      section: section ?? this.section,
      localFile: localFile ?? this.localFile,
    );
  }
}
