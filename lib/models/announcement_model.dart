import 'model_helpers.dart';

class AnnouncementModel {
  final String id;
  final String title;
  final String message;
  final String type; // 'general', 'update', 'maintenance', 'promo', 'alert'
  final String? url;
  final DateTime createdAt;

  AnnouncementModel({
    required this.id,
    required this.title,
    required this.message,
    required this.type,
    this.url,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'title': title,
      'message': message,
      'type': type,
      'url': url,
      'createdAt': createdAt.toIso8601String(),
    };
  }

  factory AnnouncementModel.fromMap(Map<String, dynamic> data, {String? id}) {
    return AnnouncementModel(
      id: id ?? (data['id']?.toString() ?? ''),
      title: data['title'] ?? '',
      message: data['message'] ?? '',
      type: data['type'] ?? 'general',
      url: data['url'],
      createdAt: parseModelDate(data['createdAt']),
    );
  }
}
