import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:personalcloud/main.dart';

void main() {
  testWidgets('Add category advanced smoke test', (WidgetTester tester) async {
    // Build our app and trigger a frame.
    await tester.pumpWidget(const MyApp());

    // Verify initial state
    expect(find.text('My Cloud'), findsOneWidget);

    // Tap the add folder icon
    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle(); // Wait for bottom sheet

    // Verify bottom sheet title
    expect(find.text('Create New Category'), findsOneWidget);

    // Enter Name
    await tester.enterText(find.byType(TextField), 'Project X Files');

    // Select Type (Documents) - Find by text 'Documents'
    await tester.tap(find.text('Documents'));
    await tester.pump();

    // Select an Icon (search for one of the grid icons, e.g., Icons.favorite which is in our list)
    // We need to scroll to it if it's not visible, but GridView.builder builds lazily.
    // Let's just pick the first one which is usually folder default or tap the Grid.
    // For simplicity in this smoke test, we'll just use the default selected icon.

    // Create
    await tester.tap(find.text('Create Category'));
    await tester.pumpAndSettle(); // Wait for sheet to close

    // Verify new category is in the list with correct subtitle details
    expect(find.text('Project X Files'), findsOneWidget);
    // Since we selected Document type, the subtitle should say 'files' not 'images'
    expect(find.text('0 files'), findsOneWidget);
  });
}
