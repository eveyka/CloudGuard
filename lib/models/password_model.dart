import 'package:cloud_firestore/cloud_firestore.dart';

class PasswordModel {
  final String id;
  final String name; // e.g. Netflix, Facebook
  final String username;
  final String password;
  final DateTime dateAdded;

  PasswordModel({
    this.id = '',
    required this.name,
    required this.username,
    required this.password,
    required this.dateAdded,
  });

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'username': username,
      'password': password,
      'dateAdded': Timestamp.fromDate(dateAdded),
    };
  }

  factory PasswordModel.fromSnapshot(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return PasswordModel(
      id: doc.id,
      name: data['name'] ?? '',
      username: data['username'] ?? '',
      password: data['password'] ?? '',
      dateAdded: (data['dateAdded'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }
}
