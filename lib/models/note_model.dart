import 'package:cloud_firestore/cloud_firestore.dart';

class NoteModel {
  final String id;
  final String title;
  final String content;
  final DateTime dateAdded;
  final int color; // Store color as int (ARGB)
  final bool isArchived;
  final bool isPinned;
  final List<String> tags;
  final int pattern; // Background pattern: 0=Solid,1=Grid,2=Dotted,3=Ruled,4=Circuit
  final String? drawingData;
  final String? theme;

  NoteModel({
    required this.id,
    required this.title,
    required this.content,
    required this.dateAdded,
    this.color = 0xFF1E1E1E, // Default dark navy
    this.isArchived = false,
    this.isPinned = false,
    this.tags = const [],
    this.pattern = 0,
    this.drawingData,
    this.theme,
  });

  Map<String, dynamic> toMap() {
    return {
      'title': title,
      'content': content,
      'dateAdded': Timestamp.fromDate(dateAdded),
      'color': color,
      'isArchived': isArchived,
      'isPinned': isPinned,
      'tags': tags,
      'pattern': pattern,
      if (drawingData != null) 'drawingData': drawingData,
      if (theme != null) 'theme': theme,
    };
  }

  factory NoteModel.fromSnapshot(DocumentSnapshot doc) {
    final rawData = doc.data();
    if (rawData == null || rawData is! Map<String, dynamic>) {
      return NoteModel(
        id: doc.id,
        title: '',
        content: '',
        dateAdded: DateTime.now(),
      );
    }
    final data = rawData;
    return NoteModel(
      id: doc.id,
      title: (data['title'] as String?) ?? '',
      content: (data['content'] as String?) ?? '',
      dateAdded: (data['dateAdded'] is Timestamp)
          ? (data['dateAdded'] as Timestamp).toDate()
          : DateTime.now(),
      color: (data['color'] as num?)?.toInt() ?? 0xFF1E1E1E,
      isArchived: (data['isArchived'] as bool?) ?? false,
      isPinned: (data['isPinned'] as bool?) ?? false,
      tags: (data['tags'] is List)
          ? (data['tags'] as List).map((e) => e.toString()).toList()
          : const [],
      pattern: (data['pattern'] as num?)?.toInt() ?? 0,
      drawingData: data['drawingData'] as String?,
      theme: data['theme'] as String?,
    );
  }
}
