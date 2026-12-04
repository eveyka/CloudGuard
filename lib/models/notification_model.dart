import 'model_helpers.dart';

class NotificationModel {
  final String id;
  final String title;
  final String description;
  final String type; // 'alert', 'security', 'system'
  final DateTime timestamp;
  final bool isRead;

  NotificationModel({
    required this.id,
    required this.title,
    required this.description,
    required this.type,
    required this.timestamp,
    this.isRead = false,
  });

  Map<String, dynamic> toMap() {
    return {
      'title': title,
      'description': description,
      'type': type,
      'timestamp': timestamp.toIso8601String(),
      'isRead': isRead,
    };
  }

  factory NotificationModel.fromMap(String id, Map<String, dynamic> map) {
    return NotificationModel(
      id: id.isNotEmpty ? id : (map['id']?.toString() ?? ''),
      title: map['title'] ?? '',
      description: map['description'] ?? '',
      type: map['type'] ?? 'system',
      timestamp: parseModelDate(map['timestamp']),
      isRead: map['isRead'] ?? false,
    );
  }
}
