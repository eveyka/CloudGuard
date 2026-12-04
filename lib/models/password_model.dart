import 'model_helpers.dart';

class PasswordModel {
  final String id;
  final String name; // e.g. Netflix, Facebook
  final String username;
  final String password;
  final String iconName; // Added to store icon identifier
  final DateTime dateAdded;
  final String subcategory; // e.g. 'Email', 'Social', 'Banking', custom name
  final String note; // Added to store extra info

  PasswordModel({
    this.id = '',
    required this.name,
    required this.username,
    required this.password,
    this.iconName = '',
    required this.dateAdded,
    this.subcategory = '',
    this.note = '',
  });

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'username': username,
      'password': password,
      'iconName': iconName,
      'dateAdded': dateAdded.toIso8601String(),
      'subcategory': subcategory,
      'note': note,
    };
  }

  factory PasswordModel.fromMap(Map<String, dynamic> data, {String? id}) {
    return PasswordModel(
      id: id ?? (data['id']?.toString() ?? ''),
      name: data['name'] ?? '',
      username: data['username'] ?? '',
      password: data['password'] ?? '',
      iconName: data['iconName'] ?? '',
      dateAdded: parseModelDate(data['dateAdded']),
      subcategory: data['subcategory'] ?? '',
      note: data['note'] ?? '',
    );
  }
}
