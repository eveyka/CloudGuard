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
    final rawData = doc.data();
    if (rawData == null || rawData is! Map<String, dynamic>) {
      return ImportantDateModel(
        id: doc.id,
        title: '',
        date: DateTime.now(),
        type: 'Other',
        description: '',
      );
    }
    final data = rawData;
    return ImportantDateModel(
      id: doc.id,
      title: (data['title'] as String?) ?? '',
      date: (data['date'] is Timestamp)
          ? (data['date'] as Timestamp).toDate()
          : DateTime.now(),
      type: (data['type'] as String?) ?? 'Other',
      description: (data['description'] as String?) ?? '',
    );
  }
}
