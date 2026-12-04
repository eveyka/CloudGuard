import 'model_helpers.dart';

class ReminderModel {
  final String id;
  final String title;
  final DateTime dateTime;
  final bool isCompleted;

  ReminderModel({
    required this.id,
    required this.title,
    required this.dateTime,
    this.isCompleted = false,
  });

  Map<String, dynamic> toMap() {
    return {
      'title': title,
      'dateTime': dateTime.toIso8601String(),
      'isCompleted': isCompleted,
    };
  }

  factory ReminderModel.fromMap(Map<String, dynamic> data, {String? id}) {
    return ReminderModel(
      id: id ?? (data['id']?.toString() ?? ''),
      title: data['title'] ?? '',
      dateTime: parseModelDate(data['dateTime']),
      isCompleted: data['isCompleted'] ?? false,
    );
  }
}
