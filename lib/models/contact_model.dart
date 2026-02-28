import 'package:cloud_firestore/cloud_firestore.dart';

class ContactModel {
  final String id;
  final String name;
  final String number;
  final DateTime dateAdded;

  ContactModel({
    this.id = '',
    required this.name,
    required this.number,
    required this.dateAdded,
  });

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'number': number,
      'dateAdded': Timestamp.fromDate(dateAdded),
    };
  }

  factory ContactModel.fromSnapshot(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return ContactModel(
      id: doc.id,
      name: data['name'] ?? '',
      number: data['number'] ?? '',
      dateAdded: (data['dateAdded'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }
}
