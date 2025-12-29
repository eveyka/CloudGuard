# Hidden Folder Feature - Personal Cloud App

## Overview
The Hidden Folder feature allows users to create secure, PIN-protected folders within any category to store sensitive files. Each category can have its own hidden folder with a unique numeric PIN.

## Features

### 🔐 **Secure Storage**
- **Numeric PIN Protection**: 4-6 digit PIN (numbers only)
- **Separate Storage**: Hidden files are stored separately from regular files
- **Per-Category**: Each category can have its own hidden folder
- **Visual Indicator**: Categories with hidden folders show a key badge

### 🎨 **Modern UI**
- **Long Press Activation**: Long press on any category card to access hidden folder options
- **Bottom Sheet Menu**: Beautiful modal with gradient icons
- **Numeric PIN Dialog**: Amber-themed dialog with PIN-style input
- **Visual Feedback**: Success/error snackbars for all actions

## How to Use

### Creating a Hidden Folder

1. **Long Press** on any category card
2. Select **"Create Hidden Folder"** from the bottom sheet
3. Enter a **4-6 digit numeric PIN**
4. Confirm to create the hidden folder
5. A small **key badge** appears on the category icon

### Accessing Hidden Files

1. **Long Press** on a category with a hidden folder (has key badge)
2. Select **"Open Hidden Folder"**
3. Enter your **numeric PIN**
4. Browse and manage hidden files

### Removing Hidden Folder

1. **Long Press** on a category with a hidden folder
2. Select **"Remove Hidden Folder"**
3. Confirm deletion (⚠️ **This permanently deletes all hidden files**)

## UI Components

### 1. Category Card Badge
**Visual Indicator**:
- Small amber key icon on top-right of category icon
- White border for contrast
- Only visible when `hasHiddenFolder = true`

### 2. Hidden Folder Options Bottom Sheet
**Design**:
- Rounded top corners (28px)
- Handle bar at top
- Title: "Hidden Folder Options"
- Category name subtitle

**Options** (when no hidden folder):
- 🗂️ **Create Hidden Folder**
  - Amber gradient icon
  - "Secure files with numeric PIN"

**Options** (when hidden folder exists):
- 🗂️ **Open Hidden Folder**
  - Amber gradient icon
  - "Enter PIN to access hidden files"
  
- 🗑️ **Remove Hidden Folder**
  - Red gradient icon
  - "Delete all hidden files permanently"

### 3. Numeric PIN Dialog
**Features**:
- Amber gradient key icon
- Center-aligned PIN input
- 4-6 digit limit
- Number-only keyboard
- Password visibility toggle
- Letter-spaced display (••••••)
- Info box with instructions

**Validation**:
- Minimum 4 digits
- Maximum 6 digits
- Numbers only (auto-filters non-numeric input)

## Technical Implementation

### CategoryModel Updates
```dart
class CategoryModel {
  // ... existing fields
  final bool hasHiddenFolder;
  final String? hiddenFolderPassword; // Numeric PIN
}
```

### CategoryCard Updates
```dart
class CategoryCard {
  final bool hasHiddenFolder;
  final VoidCallback? onLongPress;
  
  // Shows key badge if hasHiddenFolder = true
}
```

### CategoryDetailScreen Updates
```dart
class CategoryDetailScreen {
  final bool isHiddenFolder; // Differentiates hidden from regular files
}
```

### FileModel (Future Enhancement)
```dart
class FileModel {
  final bool isHidden; // Marks file as hidden
  // Hidden files filtered in queries
}
```

## Security Features

### PIN Requirements
- **Length**: 4-6 digits
- **Type**: Numbers only (0-9)
- **Validation**: Real-time input filtering
- **Storage**: Encrypted in Firestore (recommended)

### Access Control
- PIN required for every access
- No "remember PIN" option
- Incorrect PIN shows error message
- No PIN recovery (by design for security)

## User Flow Diagrams

### Create Hidden Folder Flow
```
Long Press Category
    ↓
Bottom Sheet Opens
    ↓
Tap "Create Hidden Folder"
    ↓
Enter 4-6 Digit PIN
    ↓
Confirm
    ↓
Hidden Folder Created
    ↓
Key Badge Appears
```

### Access Hidden Folder Flow
```
Long Press Category (with key badge)
    ↓
Bottom Sheet Opens
    ↓
Tap "Open Hidden Folder"
    ↓
Enter PIN
    ↓
Verify PIN
    ↓
Navigate to Hidden Files
```

### Remove Hidden Folder Flow
```
Long Press Category (with key badge)
    ↓
Bottom Sheet Opens
    ↓
Tap "Remove Hidden Folder"
    ↓
Confirm Deletion Warning
    ↓
Delete All Hidden Files
    ↓
Remove Hidden Folder
    ↓
Key Badge Disappears
```

## Color Scheme

### Amber Theme (Hidden Folder)
- **Light**: `#FFA726` (Colors.amber.shade400)
- **Dark**: `#F57C00` (Colors.amber.shade700)
- **Usage**: PIN dialog, create/access options

### Red Theme (Remove)
- **Light**: `#EF5350` (Colors.red.shade400)
- **Dark**: `#E53935` (Colors.red.shade600)
- **Usage**: Remove hidden folder option

## File Locations

### Updated Files
1. ✅ `lib/models/category_model.dart` - Added hidden folder fields
2. ✅ `lib/widgets/category_card.dart` - Added badge and long press
3. ✅ `lib/widgets/enhanced_dialogs.dart` - Added numeric PIN dialog
4. ✅ `lib/screens/home_screen.dart` - Added hidden folder logic
5. ✅ `lib/screens/category_detail_screen.dart` - Added isHiddenFolder param

### New Components
- `showNumericPasswordDialog()` - Numeric PIN input dialog
- `_showHiddenFolderOptions()` - Bottom sheet menu
- `_buildHiddenFolderOption()` - Menu item builder
- `_createHiddenFolder()` - Create hidden folder logic
- `_accessHiddenFolder()` - Access hidden folder logic
- `_removeHiddenFolder()` - Remove hidden folder logic

## Future Enhancements

### Planned Features
1. **Biometric Authentication**: Fingerprint/Face ID support
2. **PIN Recovery**: Security questions or email recovery
3. **Multiple PINs**: Different PINs for different users
4. **Auto-lock**: Automatically lock after inactivity
5. **Decoy Mode**: Show fake files if wrong PIN entered
6. **File Encryption**: Encrypt hidden files at rest
7. **Stealth Mode**: Hide the key badge completely

### Database Enhancements
1. Store hidden files with `isHidden: true` flag
2. Filter hidden files in regular queries
3. Separate collection for hidden files
4. Encrypted PIN storage
5. Audit log for access attempts

## Best Practices

### For Users
- ✅ Use a memorable but secure PIN
- ✅ Don't share your PIN
- ✅ Regularly backup hidden files
- ⚠️ Remember: No PIN recovery available
- ⚠️ Removing hidden folder deletes all files

### For Developers
- ✅ Validate PIN on every access
- ✅ Filter hidden files from regular queries
- ✅ Encrypt PINs in database
- ✅ Log access attempts for security
- ✅ Implement proper error handling

## Testing Checklist

- [ ] Create hidden folder with 4-digit PIN
- [ ] Create hidden folder with 6-digit PIN
- [ ] Try creating with less than 4 digits (should fail)
- [ ] Try creating with more than 6 digits (should fail)
- [ ] Try entering non-numeric characters (should filter)
- [ ] Access hidden folder with correct PIN
- [ ] Access hidden folder with incorrect PIN (should fail)
- [ ] Upload files to hidden folder
- [ ] Verify files don't appear in regular view
- [ ] Remove hidden folder and verify deletion
- [ ] Check key badge appears/disappears correctly
- [ ] Test long press on multiple categories
- [ ] Verify each category can have separate PIN

## Known Limitations

1. **No PIN Recovery**: If PIN is forgotten, hidden folder cannot be accessed
2. **Manual Deletion**: Removing hidden folder requires manual confirmation
3. **Single PIN**: Each category supports only one PIN
4. **No Sharing**: Hidden folders cannot be shared with other users

## Support & Troubleshooting

### Common Issues

**Q: I forgot my PIN. How do I recover it?**
A: Currently, there is no PIN recovery. You'll need to remove the hidden folder (which deletes all files) and create a new one.

**Q: Can I change my PIN?**
A: Not directly. You need to remove the hidden folder and create a new one with a different PIN.

**Q: Why numbers only?**
A: Numeric PINs are easier to remember and enter quickly, especially on mobile devices.

**Q: Are hidden files encrypted?**
A: Currently, hidden files are stored separately but not encrypted. Encryption is planned for future updates.

---

**Version**: 1.0.0
**Last Updated**: December 21, 2025
**Status**: ✅ Implemented
