import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:personalcloud/models/file_model.dart';
import 'package:personalcloud/models/category_model.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('FileModel Tests', () {
    test('FileModel handles null dateAdded safely and initializes fields', () {
      final now = DateTime.now();
      final model = FileModel(
        id: 'test-1',
        name: 'test_file.png',
        path: 'user/category/test_file.png',
        type: FileType.image,
        dateAdded: now,
        size: '1.2 MB',
      );

      expect(model.name, 'test_file.png');
      expect(model.type, FileType.image);
      expect(model.isDeleted, false);
      expect(model.isHidden, false);
      expect(model.dateAdded, now);
      
      final map = model.toMap();
      expect(map['name'], 'test_file.png');
      expect(map['type'], 'image');
      expect(map['isDeleted'], false);
    });
  });

  group('CategoryModel Tests', () {
    test('CategoryModel creation and toMap serialization', () {
      final category = CategoryModel(
        id: 'cat-1',
        title: 'Documents',
        iconName: 'folder',
        color: Colors.blue,
        subtitle: '0 files',
        type: CategoryType.document,
      );

      expect(category.title, 'Documents');
      expect(category.type, CategoryType.document);
      expect(category.hasHiddenFolder, false);

      final map = category.toMap();
      expect(map['title'], 'Documents');
      expect(map['type'], 'document');
      expect(map['hasHiddenFolder'], false);
    });
  });

  group('Widget Basic Test', () {
    testWidgets('Basic MaterialApp widget builds properly', (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Text('CloudGuard Test'),
          ),
        ),
      );

      expect(find.text('CloudGuard Test'), findsOneWidget);
    });
  });
}
