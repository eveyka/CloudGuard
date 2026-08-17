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
    final data = doc.data() as Map<String, dynamic>;
    return NoteModel(
      id: doc.id,
      title: data['title'] ?? '',
      content: data['content'] ?? '',
      dateAdded: (data['dateAdded'] as Timestamp).toDate(),
      color: data['color'] ?? 0xFF1E1E1E,
      isArchived: data['isArchived'] ?? false,
      isPinned: data['isPinned'] ?? false,
      tags: List<String>.from(data['tags'] ?? []),
      pattern: data['pattern'] ?? 0,
      drawingData: data['drawingData'],
      theme: data['theme'],
    );
  }
}
