import 'package:cloud_firestore/cloud_firestore.dart';

class ImportantDateModel {
  final String id;
  final String title;
  final DateTime date;
  final String type; // 'Birthday', 'Anniversary', 'Other'
  final String description;

  ImportantDateModel({
    required this.id,
    required this.title,
    required this.date,
    required this.type,
    this.description = '',
  });

  Map<String, dynamic> toMap() {
    return {
      'title': title,
      'date': Timestamp.fromDate(date),
      'type': type,
      'description': description,
    };
  }

  factory ImportantDateModel.fromSnapshot(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return ImportantDateModel(
      id: doc.id,
      title: data['title'] ?? '',
      date: (data['date'] as Timestamp).toDate(),
      type: data['type'] ?? 'Other',
      description: data['description'] ?? '',
    );
  }
}
