import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:personalcloud/utils/icon_helper.dart';

enum CategoryType { image, document, music, password, contact, video }

class CategoryModel {
  final String? id;
  final String title;
  final String iconName; // Store name instead of IconData to allow tree-shaking
  final Color color;
  final String subtitle;
  final CategoryType type;
  final String? password;
  final bool hasHiddenFolder;
  final String? hiddenFolderPassword; // Numeric password for hidden folder
  final List<String>? customSubcategories; // User-defined subcategory names

  CategoryModel({
    this.id,
    required this.title,
    required this.iconName,
    required this.color,
    required this.subtitle,
    required this.type,
    this.password,
    this.hasHiddenFolder = false,
    this.hiddenFolderPassword,
    this.customSubcategories,
  });

  // Helper to get the actual icon for UI
  IconData get icon => IconHelper.getCategoryIcon(iconName);

  Map<String, dynamic> toMap() {
    return {
      'title': title,
      'iconName': iconName,
      'colorValue': color.value,
      'subtitle': subtitle,
      'type': type.toString().split('.').last, // 'image' or 'document'
      'password': password,
      'hasHiddenFolder': hasHiddenFolder,
      'hiddenFolderPassword': hiddenFolderPassword,
      'customSubcategories': customSubcategories ?? [],
    };
  }

  static CategoryModel fromMap(Map<String, dynamic> data, String id) {
    // Map some legacy code points to icon names if needed
    String iconName = data['iconName'] ?? 'star';
    if (data.containsKey('iconCodePoint')) {
      final cp = data['iconCodePoint'] as int;
      if (cp == 0xe33d) {
        iconName = 'image';
      } else if (cp == 0xe231)
        iconName = 'folder_special';
      else if (cp == 0xe410)
        iconName = 'music_note';
      else if (cp == 0xe11e)
        iconName = 'contacts';
      else if (cp == 0xe3ae)
        iconName = 'lock';
      else if (cp == 0xe28d)
        iconName = 'description';
    }

    // Repair logic for default categories to correct legacy/corrupt database values
    String title = data['title'] as String? ?? '';
    if (title.toLowerCase() == 'save passwords') {
      title = 'Passwords';
    } else if (title.toLowerCase() == 'save contacts') {
      title = 'Contacts';
    }

    if (iconName == 'star') {
      if (title == 'Images') {
        iconName = 'image';
      } else if (title == 'Documents') {
        iconName = 'description';
      } else if (title == 'Important Documents') {
        iconName = 'folder_special';
      } else if (title == 'Music') {
        iconName = 'music_note';
      } else if (title == 'Videos') {
        iconName = 'videocam';
      } else if (title == 'Passwords' || title == 'Save Passwords') {
        iconName = 'lock';
      } else if (title == 'Contacts' || title == 'Save Contacts') {
        iconName = 'contacts';
      }
    }

    return CategoryModel(
      id: id,
      title: title,
      iconName: iconName,
      color: Color(data['colorValue'] ?? 0xFF000000),
      subtitle: data['subtitle'] ?? '',
      type: CategoryType.values.firstWhere(
        (e) => e.toString().split('.').last == data['type'],
        orElse: () => CategoryType.image,
      ),
      password: data['password'],
      hasHiddenFolder: data['hasHiddenFolder'] ?? false,
      hiddenFolderPassword: data['hiddenFolderPassword'],
      customSubcategories: (data['customSubcategories'] as List<dynamic>?)
          ?.map((e) => e.toString())
          .toList(),
    );
  }

  factory CategoryModel.fromSnapshot(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    return CategoryModel.fromMap(doc.data()!, doc.id);
  }
}
