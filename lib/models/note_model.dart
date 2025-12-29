import 'package:cloud_firestore/cloud_firestore.dart';

class NoteModel {
  final String id;
  final String title;
  final String content;
  final DateTime dateAdded;
  final int color; // Store color as int (ARGB)

  NoteModel({
    required this.id,
    required this.title,
    required this.content,
    required this.dateAdded,
    this.color = 0xFFFFFFFF, // Default white
  });

  Map<String, dynamic> toMap() {
    return {
      'title': title,
      'content': content,
      'dateAdded': Timestamp.fromDate(dateAdded),
      'color': color,
    };
  }

  factory NoteModel.fromSnapshot(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return NoteModel(
      id: doc.id,
      title: data['title'] ?? '',
      content: data['content'] ?? '',
      dateAdded: (data['dateAdded'] as Timestamp).toDate(),
      color: data['color'] ?? 0xFFFFFFFF,
    );
  }
}
