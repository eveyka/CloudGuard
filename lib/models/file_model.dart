import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';

enum FileType { image, document, music }

class FileModel {
  final String id;
  final String name;
  final String path;
  final FileType type;
  final DateTime dateAdded;
  final bool isImportant;
  final String size;
  final bool isDeleted; // Soft delete flag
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
    this.downloadUrl,
    this.isDeleted = false,
    this.isHidden = false,
    this.categoryId,
    this.section,
    this.localFile,
  });

  final String? downloadUrl;

  Map<String, dynamic> toMap() {
    return {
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
  }

  factory FileModel.fromSnapshot(DocumentSnapshot doc) {
    Map<String, dynamic> data = doc.data() as Map<String, dynamic>;
    return FileModel(
      id: doc.id,
      name: data['name'] ?? '',
      path: data['path'] ?? '',
      type: FileType.values.firstWhere(
        (e) => e.toString().split('.').last == data['type'],
        orElse: () => FileType.image,
      ),
      dateAdded: (data['dateAdded'] as Timestamp).toDate(),
      isImportant: data['isImportant'] ?? false,
      size: data['size'] ?? '0 KB',
      downloadUrl: data['downloadUrl'],
      isDeleted: data['isDeleted'] ?? false,
      isHidden: data['isHidden'] ?? false,
      categoryId: data['categoryId'],
      section: data['section'],
    );
  }
}
