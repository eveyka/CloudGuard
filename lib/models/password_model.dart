import 'package:cloud_firestore/cloud_firestore.dart';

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
      'dateAdded': Timestamp.fromDate(dateAdded),
      'subcategory': subcategory,
      'note': note,
    };
  }

  factory PasswordModel.fromSnapshot(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return PasswordModel(
      id: doc.id,
      name: data['name'] ?? '',
      username: data['username'] ?? '',
      password: data['password'] ?? '',
      iconName: data['iconName'] ?? '',
      dateAdded: (data['dateAdded'] as Timestamp?)?.toDate() ?? DateTime.now(),
      subcategory: data['subcategory'] ?? '',
      note: data['note'] ?? '',
    );
  }
}
