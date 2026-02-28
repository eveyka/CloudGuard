import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

enum CategoryType { image, document, music, password, contact }

class CategoryModel {
  final String? id;
  final String title;
  final IconData icon;
  final Color color;
  final String subtitle;
  final CategoryType type;
  final String? password;
  final bool hasHiddenFolder;
  final String? hiddenFolderPassword; // Numeric password for hidden folder

  CategoryModel({
    this.id,
    required this.title,
    required this.icon,
    required this.color,
    required this.subtitle,
    required this.type,
    this.password,
    this.hasHiddenFolder = false,
    this.hiddenFolderPassword,
  });

  Map<String, dynamic> toMap() {
    return {
      'title': title,
      'iconCodePoint': icon.codePoint,
      'iconFontFamily': icon.fontFamily,
      'iconFontPackage': icon.fontPackage,
      'colorValue': color.value,
      'subtitle': subtitle,
      'type': type.toString().split('.').last, // 'image' or 'document'
      'password': password,
      'hasHiddenFolder': hasHiddenFolder,
      'hiddenFolderPassword': hiddenFolderPassword,
    };
  }

  static CategoryModel fromMap(Map<String, dynamic> data, String id) {
    return CategoryModel(
      id: id,
      title: data['title'] ?? '',
      icon: IconData(
        data['iconCodePoint'] ?? 0xe000,
        fontFamily: data['iconFontFamily'] ?? 'MaterialIcons',
        fontPackage: data['iconFontPackage'],
      ),
      color: Color(data['colorValue'] ?? 0xFF000000),
      subtitle: data['subtitle'] ?? '',
      type: CategoryType.values.firstWhere(
        (e) => e.toString().split('.').last == data['type'],
        orElse: () => CategoryType.image,
      ),
      password: data['password'],
      hasHiddenFolder: data['hasHiddenFolder'] ?? false,
      hiddenFolderPassword: data['hiddenFolderPassword'],
    );
  }

  factory CategoryModel.fromSnapshot(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    return CategoryModel.fromMap(doc.data()!, doc.id);
  }
}
