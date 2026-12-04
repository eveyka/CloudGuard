import 'model_helpers.dart';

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
      'dateAdded': dateAdded.toIso8601String(),
    };
  }

  factory ContactModel.fromMap(Map<String, dynamic> data, {String? id}) {
    return ContactModel(
      id: id ?? (data['id']?.toString() ?? ''),
      name: data['name'] ?? '',
      number: data['number'] ?? '',
      dateAdded: parseModelDate(data['dateAdded']),
    );
  }
}
