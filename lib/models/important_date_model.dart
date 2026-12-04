import 'model_helpers.dart';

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
      'date': date.toIso8601String(),
      'type': type,
      'description': description,
    };
  }

  factory ImportantDateModel.fromMap(Map<String, dynamic> data, {String? id}) {
    return ImportantDateModel(
      id: id ?? (data['id']?.toString() ?? ''),
      title: (data['title'] as String?) ?? '',
      date: parseModelDate(data['date']),
      type: (data['type'] as String?) ?? 'Other',
      description: (data['description'] as String?) ?? '',
    );
  }
}
