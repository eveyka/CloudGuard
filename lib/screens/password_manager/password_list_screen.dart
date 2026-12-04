import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../../models/category_model.dart';
import '../../models/password_model.dart';
import '../../services/auth_service.dart';
import '../../services/firestore_service.dart';
import '../../utils/app_theme.dart';
import '../../utils/icon_helper.dart';
import '../../widgets/enhanced_dialogs.dart';
import '../../widgets/skeleton_loader.dart';

class PasswordListScreen extends StatefulWidget {
  final CategoryModel category;
  /// If set, only passwords with this subcategory are shown
  final String? subcategoryFilter;

  const PasswordListScreen({
    super.key,
    required this.category,
    this.subcategoryFilter,
  });

  @override
  State<PasswordListScreen> createState() => _PasswordListScreenState();
}

class _PasswordListScreenState extends State<PasswordListScreen> {
  final FirestoreService _firestoreService = FirestoreService();
  final AuthService _authService = AuthService();
  late Stream<List<PasswordModel>> _passwordsStream;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  static const _builtInSubcats = [
    'Email',
    'Instagram',
    'Facebook',
    'Other',
  ];

  List<String> get _allSubcats {
    return [
      ..._builtInSubcats.where((s) => s != 'Other'),
      ...(widget.category.customSubcategories ?? []),
      'Other',
    ];
  }

  @override
  void initState() {
    super.initState();
    _initStream();
  }

  void _initStream() {
    final user = _authService.currentUser;
    if (user != null) {
      _passwordsStream = _firestoreService.getPasswords(user.uid);
    } else {
      _passwordsStream = Stream.value([]);
    }
  }

  Future<void> _showAddPasswordDialog() async {
    final nameController = TextEditingController();
    final usernameController = TextEditingController();
    final passwordController = TextEditingController();
    final noteController = TextEditingController();
    final formKey = GlobalKey<FormState>();
    bool obscurePassword = true;
    String selectedIcon = '';
    // Pre-select the active subcategory filter
    String selectedSubcategory = widget.subcategoryFilter ?? '';
    // If 'Other' was the filter, treat it as an empty subcategory internally
    if (selectedSubcategory == 'Other') selectedSubcategory = '';

    // Auto-detect icon as user types
    String autoDetectedIcon = '';
    void Function(void Function())? stateSetter;

    nameController.addListener(() {
      final detected = IconHelper.detectIcon(nameController.text);
      if (detected != autoDetectedIcon) {
        autoDetectedIcon = detected;
        if (stateSetter != null) {
          stateSetter!(() {});
        }
      }
    });

    await showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Dismiss',
      barrierColor: Colors.black.withValues(alpha: 0.6),
      transitionDuration: Duration(milliseconds: 300),
      pageBuilder: (context, animation, secondaryAnimation) => Center(
        child: Material(
          color: Colors.transparent,
          child: StatefulBuilder(
            builder: (context, setDialogState) {
              stateSetter = setDialogState;
              return Container(
                margin: EdgeInsets.symmetric(horizontal: 24),
                decoration: BoxDecoration(
                  color: Theme.of(context).cardColor,
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(
                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.1),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.2),
                      blurRadius: 40,
                      spreadRadius: -10,
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(28),
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Form(
                      key: formKey,
                      child: SingleChildScrollView(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: Theme.of(context).colorScheme.primary.withValues(
                                      alpha: 0.15,
                                    ),
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  child: Icon(
                                    Icons.vpn_key_rounded,
                                    color: Theme.of(context).colorScheme.primary,
                                  ),
                                ),
                                SizedBox(width: 16),
                                Text(
                                  'New Entry',
                                  style: TextStyle(
                                    fontSize: 22,
                                    fontWeight: FontWeight.bold,
                                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ],
                            ),
                            SizedBox(height: 32),
                            _buildPremiumTextField(
                              controller: nameController,
                              label: 'Service Name',
                              icon: Icons.public_rounded,
                              hint: 'e.g., Netflix, Google',
                              textCapitalization: TextCapitalization.words,
                            ),
                            SizedBox(height: 20),
                            _buildPremiumTextField(
                              controller: usernameController,
                              label: 'Username / Email',
                              icon: Icons.person_outline_rounded,
                            ),
                            SizedBox(height: 20),
                            _buildPremiumTextField(
                              controller: passwordController,
                              label: 'Password',
                              icon: Icons.lock_outline_rounded,
                              isPassword: true,
                              obscureText: obscurePassword,
                              onToggleObscure: () {
                                setDialogState(() {
                                  obscurePassword = !obscurePassword;
                                });
                              },
                            ),
                            const SizedBox(height: 8),
                            Align(
                              alignment: Alignment.centerRight,
                              child: GestureDetector(
                                onTap: () {
                                  final generated = _generateStrongPassword();
                                  setDialogState(() {
                                    passwordController.text = generated;
                                    obscurePassword = false;
                                  });
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.auto_fix_high_rounded,
                                        size: 14,
                                        color: Theme.of(context).colorScheme.primary,
                                      ),
                                      const SizedBox(width: 5),
                                      Text(
                                        'Generate Strong Password',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: Theme.of(context).colorScheme.primary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            SizedBox(height: 20),
                            _buildPremiumTextField(
                              controller: noteController,
                              label: 'Note (Optional)',
                              icon: Icons.notes_rounded,
                              hint: 'Additional context...',
                              maxLines: 3,
                              isRequired: false,
                              textCapitalization: TextCapitalization.sentences,
                            ),
                            SizedBox(height: 24),
                            Text(
                              'Select Icon',
                              style: TextStyle(
                                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : Colors.black54),
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            SizedBox(height: 12),
                            SizedBox(
                              height: 60,
                              child: ListView(
                                scrollDirection: Axis.horizontal,
                                children: [
                                  // Auto Icon (if detected)
                                  if (autoDetectedIcon.isNotEmpty)
                                    _buildIconOption(
                                      autoDetectedIcon,
                                      selectedIcon,
                                      (icon) => setDialogState(
                                        () => selectedIcon = icon,
                                      ),
                                      isAuto: true,
                                    ),

                                  // Common Icons
                                  ...IconHelper.serviceIcons.keys
                                      .where(
                                        (iconName) =>
                                            iconName != autoDetectedIcon,
                                      )
                                      .map((iconName) {
                                        return _buildIconOption(
                                          iconName,
                                          selectedIcon,
                                          (icon) => setDialogState(
                                            () => selectedIcon = icon,
                                          ),
                                        );
                                      }),
                                ],
                              ),
                            ),
                            SizedBox(height: 20),
                            // ── Subcategory picker ──────────────────────────
                            Text(
                              'Subcategory',
                              style: TextStyle(
                                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : Colors.black54),
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            SizedBox(height: 10),
                            SizedBox(
                              height: 38,
                              child: ListView(
                                scrollDirection: Axis.horizontal,
                                children: [
                                  ..._allSubcats.map((s) {
                                    final isSelected =
                                        selectedSubcategory == s ||
                                        (s == 'Other' &&
                                            selectedSubcategory.isEmpty);
                                    return GestureDetector(
                                      onTap: () => setDialogState(() {
                                        selectedSubcategory =
                                            s == 'Other' ? '' : s;
                                      }),
                                      child: Container(
                                        margin: EdgeInsets.only(right: 8),
                                        padding: EdgeInsets.symmetric(
                                          horizontal: 14,
                                          vertical: 8,
                                        ),
                                        decoration: BoxDecoration(
                                          color: isSelected
                                              ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.25)
                                              : (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.05),
                                          borderRadius:
                                              BorderRadius.circular(10),
                                          border: Border.all(
                                            color: isSelected
                                                ? Theme.of(context).colorScheme.primary
                                                : (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87)
                                                    .withValues(alpha: 0.1),
                                          ),
                                        ),
                                        child: Text(
                                          s,
                                          style: TextStyle(
                                            color: isSelected
                                                ? (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87)
                                                : (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(
                                                    alpha: 0.5),
                                            fontSize: 13,
                                            fontWeight: isSelected
                                                ? FontWeight.w700
                                                : FontWeight.w500,
                                          ),
                                        ),
                                      ),
                                    );
                                  }),
                                ],
                              ),
                            ),
                            SizedBox(height: 36),
                            Row(
                              children: [
                                Expanded(
                                  child: TextButton(
                                    onPressed: () => Navigator.pop(context),
                                    style: TextButton.styleFrom(
                                      padding: EdgeInsets.symmetric(
                                        vertical: 16,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(16),
                                      ),
                                    ),
                                    child: Text(
                                      'Cancel',
                                      style: TextStyle(
                                        color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(
                                          alpha: 0.5,
                                        ),
                                        fontSize: 16,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ),
                                SizedBox(width: 16),
                                Expanded(
                                  child: ElevatedButton(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: Theme.of(context).colorScheme.primary,
                                      foregroundColor: ThemeData.estimateBrightnessForColor(Theme.of(context).colorScheme.primary) == Brightness.dark ? Colors.white : const Color(0xFF1F1B00),
                                      padding: EdgeInsets.symmetric(
                                        vertical: 16,
                                      ),
                                      elevation: 0,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(16),
                                      ),
                                    ),
                                    onPressed: () async {
                                      if (formKey.currentState!.validate()) {
                                        final user = _authService.currentUser;
                                        if (user != null) {
                                          final newPassword = PasswordModel(
                                            name: nameController.text.trim(),
                                            username: usernameController.text
                                                .trim(),
                                            password: passwordController.text
                                                .trim(),
                                            iconName: selectedIcon.isEmpty
                                                ? IconHelper.detectIcon(
                                                    nameController.text,
                                                  )
                                                : selectedIcon,
                                            dateAdded: DateTime.now(),
                                            subcategory: selectedSubcategory,
                                            note: noteController.text.trim(),
                                          );
                                          await _firestoreService.addPassword(
                                            user.uid,
                                            newPassword,
                                          );
                                          if (!context.mounted) return;
                                          Navigator.pop(context);
                                        }
                                      }
                                    },
                                    child: Text(
                                      'Save Entry',
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
      transitionBuilder: (context, animation, secondaryAnimation, child) {
        return Transform.scale(
          scale: CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutBack,
          ).value,
          child: child,
        );
      },
    );
  }

  Future<void> _showEditPasswordDialog(PasswordModel password) async {
    final nameController = TextEditingController(text: password.name);
    final usernameController = TextEditingController(text: password.username);
    final passwordController = TextEditingController(text: password.password);
    final noteController = TextEditingController(text: password.note);
    final formKey = GlobalKey<FormState>();
    bool obscurePassword = true;
    String selectedIcon = password.iconName;
    String selectedSubcategory = password.subcategory;
    String autoDetectedIcon = IconHelper.detectIcon(password.name);
    void Function(void Function())? stateSetter;

    nameController.addListener(() {
      final detected = IconHelper.detectIcon(nameController.text);
      if (detected != autoDetectedIcon) {
        autoDetectedIcon = detected;
        if (stateSetter != null) stateSetter!(() {});
      }
    });

    await showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Dismiss',
      barrierColor: Colors.black.withValues(alpha: 0.6),
      transitionDuration: Duration(milliseconds: 300),
      pageBuilder: (context, animation, secondaryAnimation) => Center(
        child: Material(
          color: Colors.transparent,
          child: StatefulBuilder(
            builder: (context, setDialogState) {
              stateSetter = setDialogState;
              return Container(
                margin: EdgeInsets.symmetric(horizontal: 24),
                decoration: BoxDecoration(
                  color: Theme.of(context).cardColor,
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(
                    color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.3),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.25),
                      blurRadius: 48,
                      spreadRadius: -8,
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(28),
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Form(
                      key: formKey,
                      child: SingleChildScrollView(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: Theme.of(context).colorScheme.secondary.withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  child: Icon(
                                    Icons.edit_rounded,
                                    color: Theme.of(context).colorScheme.secondary,
                                  ),
                                ),
                                SizedBox(width: 16),
                                Text(
                                  'Edit Entry',
                                  style: TextStyle(
                                    fontSize: 22,
                                    fontWeight: FontWeight.bold,
                                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ],
                            ),
                            SizedBox(height: 32),
                            _buildPremiumTextField(
                              controller: nameController,
                              label: 'Service Name',
                              icon: Icons.public_rounded,
                              hint: 'e.g., Netflix, Google',
                              textCapitalization: TextCapitalization.words,
                            ),
                            SizedBox(height: 20),
                            _buildPremiumTextField(
                              controller: usernameController,
                              label: 'Username / Email',
                              icon: Icons.person_outline_rounded,
                            ),
                            SizedBox(height: 20),
                            _buildPremiumTextField(
                              controller: passwordController,
                              label: 'Password',
                              icon: Icons.lock_outline_rounded,
                              isPassword: true,
                              obscureText: obscurePassword,
                              onToggleObscure: () {
                                setDialogState(() {
                                  obscurePassword = !obscurePassword;
                                });
                              },
                            ),
                            const SizedBox(height: 8),
                            Align(
                              alignment: Alignment.centerRight,
                              child: GestureDetector(
                                onTap: () {
                                  final generated = _generateStrongPassword();
                                  setDialogState(() {
                                    passwordController.text = generated;
                                    obscurePassword = false;
                                  });
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.auto_fix_high_rounded,
                                        size: 14,
                                        color: Theme.of(context).colorScheme.primary,
                                      ),
                                      const SizedBox(width: 5),
                                      Text(
                                        'Generate Strong Password',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: Theme.of(context).colorScheme.primary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            SizedBox(height: 20),
                            _buildPremiumTextField(
                              controller: noteController,
                              label: 'Note (Optional)',
                              icon: Icons.notes_rounded,
                              hint: 'Additional context...',
                              maxLines: 3,
                              isRequired: false,
                              textCapitalization: TextCapitalization.sentences,
                            ),
                            SizedBox(height: 24),
                            Text(
                              'Select Icon',
                              style: TextStyle(
                                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : Colors.black54),
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            SizedBox(height: 12),
                            SizedBox(
                              height: 60,
                              child: ListView(
                                scrollDirection: Axis.horizontal,
                                children: [
                                  if (autoDetectedIcon.isNotEmpty)
                                    _buildIconOption(
                                      autoDetectedIcon,
                                      selectedIcon,
                                      (icon) => setDialogState(() => selectedIcon = icon),
                                      isAuto: true,
                                    ),
                                  ...IconHelper.serviceIcons.keys
                                      .where((n) => n != autoDetectedIcon)
                                      .map((iconName) => _buildIconOption(
                                            iconName,
                                            selectedIcon,
                                            (icon) => setDialogState(() => selectedIcon = icon),
                                          )),
                                ],
                              ),
                            ),
                            SizedBox(height: 20),
                            Text(
                              'Subcategory',
                              style: TextStyle(
                                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : Colors.black54),
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            SizedBox(height: 10),
                            SizedBox(
                              height: 38,
                              child: ListView(
                                scrollDirection: Axis.horizontal,
                                children: [
                                  ..._allSubcats.map((s) {
                                    final isSelected =
                                        selectedSubcategory == s ||
                                        (s == 'Other' && selectedSubcategory.isEmpty);
                                    return GestureDetector(
                                      onTap: () => setDialogState(() {
                                        selectedSubcategory = s == 'Other' ? '' : s;
                                      }),
                                      child: Container(
                                        margin: EdgeInsets.only(right: 8),
                                        padding: EdgeInsets.symmetric(
                                          horizontal: 14, vertical: 8),
                                        decoration: BoxDecoration(
                                          color: isSelected
                                              ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.25)
                                              : (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.05),
                                          borderRadius: BorderRadius.circular(10),
                                          border: Border.all(
                                            color: isSelected
                                                ? Theme.of(context).colorScheme.primary
                                                : (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.1),
                                          ),
                                        ),
                                        child: Text(
                                          s,
                                          style: TextStyle(
                                            color: isSelected
                                                ? (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87)
                                                : (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.5),
                                            fontSize: 13,
                                            fontWeight: isSelected
                                                ? FontWeight.w700
                                                : FontWeight.w500,
                                          ),
                                        ),
                                      ),
                                    );
                                  }),
                                ],
                              ),
                            ),
                            SizedBox(height: 36),
                            Row(
                              children: [
                                Expanded(
                                  child: TextButton(
                                    onPressed: () => Navigator.pop(context),
                                    style: TextButton.styleFrom(
                                      padding: EdgeInsets.symmetric(vertical: 16),
                                      shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(16)),
                                    ),
                                    child: Text(
                                      'Cancel',
                                      style: TextStyle(
                                        color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.5),
                                        fontSize: 16,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ),
                                SizedBox(width: 16),
                                Expanded(
                                  child: ElevatedButton(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: Colors.orangeAccent,
                                      foregroundColor: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                                      padding: EdgeInsets.symmetric(vertical: 16),
                                      elevation: 0,
                                      shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(16)),
                                    ),
                                    onPressed: () async {
                                      if (formKey.currentState!.validate()) {
                                        final user = _authService.currentUser;
                                        if (user != null) {
                                          final updated = PasswordModel(
                                            id: password.id,
                                            name: nameController.text.trim(),
                                            username: usernameController.text.trim(),
                                            password: passwordController.text.trim(),
                                            iconName: selectedIcon.isEmpty
                                                ? IconHelper.detectIcon(nameController.text)
                                                : selectedIcon,
                                            dateAdded: password.dateAdded,
                                            subcategory: selectedSubcategory,
                                            note: noteController.text.trim(),
                                          );
                                          await _firestoreService.updatePassword(
                                              user.uid, updated);
                                          if (!context.mounted) return;
                                          Navigator.pop(context);
                                        }
                                      }
                                    },
                                    child: Text(
                                      'Update',
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
      transitionBuilder: (context, animation, secondaryAnimation, child) {
        return Transform.scale(
          scale: CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutBack,
          ).value,
          child: child,
        );
      },
    );
  }

  Future<void> _showDeleteConfirmDialog(PasswordModel password) async {
    final confirmed = await showGeneralDialog<bool>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Dismiss',
      barrierColor: Colors.black.withValues(alpha: 0.6),
      transitionDuration: Duration(milliseconds: 250),
      pageBuilder: (context, animation, secondaryAnimation) => Center(
        child: Material(
          color: Colors.transparent,
          child: Container(
            margin: EdgeInsets.symmetric(horizontal: 32),
            padding: EdgeInsets.all(28),
            decoration: BoxDecoration(
              color: Theme.of(context).cardColor,
              borderRadius: BorderRadius.circular(28),
              border: Border.all(
                color: Colors.redAccent.withValues(alpha: 0.3),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.redAccent.withValues(alpha: 0.2),
                  blurRadius: 40,
                  spreadRadius: -8,
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.redAccent.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.delete_forever_rounded,
                    color: Colors.redAccent,
                    size: 36,
                  ),
                ),
                SizedBox(height: 20),
                Text(
                  'Delete Entry?',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                  ),
                ),
                SizedBox(height: 10),
                Text(
                  'Are you sure you want to delete "${password.name}"? This action cannot be undone.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.55),
                    height: 1.5,
                  ),
                ),
                SizedBox(height: 28),
                Row(
                  children: [
                    Expanded(
                      child: TextButton(
                        onPressed: () => Navigator.pop(context, false),
                        style: TextButton.styleFrom(
                          padding: EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14)),
                          backgroundColor: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.05),
                        ),
                        child: Text(
                          'Cancel',
                          style: TextStyle(
                            color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.6),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    SizedBox(width: 14),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () => Navigator.pop(context, true),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.redAccent,
                          foregroundColor: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                          padding: EdgeInsets.symmetric(vertical: 14),
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14)),
                        ),
                        child: Text(
                          'Delete',
                          style: TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 15),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
      transitionBuilder: (context, animation, secondaryAnimation, child) {
        return ScaleTransition(
          scale: CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutBack,
          ),
          child: child,
        );
      },
    );

    if (confirmed == true) {
      final user = _authService.currentUser;
      if (user != null && mounted) {
        await _firestoreService.deletePassword(user.uid, password.id);
        if (mounted) {
          EnhancedDialog.showSuccessSnackbar(context, '"${password.name}" deleted');
        }
      }
    }
  }


  Widget _buildPremiumTextField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    String? hint,
    bool isPassword = false,
    bool obscureText = false,
    bool isRequired = true,
    int maxLines = 1,
    VoidCallback? onToggleObscure,
    TextCapitalization textCapitalization = TextCapitalization.none,
  }) {
    return TextFormField(
      controller: controller,
      textCapitalization: textCapitalization,
      obscureText: obscureText,
      maxLines: obscureText ? 1 : maxLines,
      style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87)),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        hintStyle: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.2)),
        labelStyle: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.6)),
        prefixIcon: Icon(
          icon,
          color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.8),
        ),
        suffixIcon: isPassword
            ? IconButton(
                icon: Icon(
                  obscureText
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.5),
                ),
                onPressed: onToggleObscure,
              )
            : null,
        filled: true,
        fillColor: Colors.black.withValues(alpha: 0.2),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.05)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.05)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(
            color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.5),
          ),
        ),
      ),
      validator: (value) =>
          isRequired && (value == null || value.isEmpty) ? 'Required' : null,
    );
  }

  Widget _buildIconOption(
    String iconName,
    String selectedIcon,
    Function(String) onSelect, {
    bool isAuto = false,
  }) {
    final isSelected =
        selectedIcon == iconName || (selectedIcon.isEmpty && isAuto);
    return GestureDetector(
      onTap: () => onSelect(iconName),
      child: Container(
        width: 50,
        height: 50,
        alignment: Alignment.center,
        margin: EdgeInsets.only(right: 12),
        decoration: BoxDecoration(
          color: isSelected
              ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.2)
              : (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected
                ? Theme.of(context).colorScheme.primary
                : (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.1),
          ),
        ),
        child: IconHelper.buildIcon(
          iconName,
          color: isSelected ? (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87) : (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : Colors.black54),
          size: 24,
        ),
      ),
    );
  }

  Timer? _clipboardClearTimer;

  String _generateStrongPassword({int length = 16}) {
    const chars =
        'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789!@#\$%^&*_-+=';
    final rng = Random.secure();
    return List.generate(length, (_) => chars[rng.nextInt(chars.length)]).join();
  }

  void _copyToClipboard(String text, String label) {
    Clipboard.setData(ClipboardData(text: text));
    final isSensitive = label.toLowerCase().contains('password');
    if (isSensitive) {
      _clipboardClearTimer?.cancel();
      _clipboardClearTimer = Timer(const Duration(seconds: 30), () {
        Clipboard.setData(const ClipboardData(text: ''));
      });
    }
    if (!mounted) return;
    EnhancedDialog.showSuccessSnackbar(
      context,
      isSensitive
          ? '$label copied (auto-clears in 30s)'
          : '$label copied to clipboard',
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppThemeType>(
      valueListenable: AppTheme.themeNotifier,
      builder: (context, currentTheme, child) {
        final user = _authService.currentUser;
        if (user == null) {
          return Scaffold(
            backgroundColor: Theme.of(context).scaffoldBackgroundColor,
            body: Center(
              child: CircularProgressIndicator(
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
          );
        }

        final primaryColor = Theme.of(context).colorScheme.primary;
        final secondaryColor = Theme.of(context).colorScheme.secondary;

        return Scaffold(
          backgroundColor: Theme.of(context).scaffoldBackgroundColor,
          body: Stack(
            children: [
              // Background ambient glows
              Positioned(
                top: -150,
                right: -150,
                child: Container(
                  width: 400,
                  height: 400,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        primaryColor.withValues(alpha: 0.15),
                        Colors.transparent,
                      ],
                      stops: const [0.1, 0.8],
                    ),
                  ),
                ),
              ),
              Positioned(
                bottom: -100,
                left: -100,
                child: Container(
                  width: 350,
                  height: 350,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        secondaryColor.withValues(alpha: 0.1),
                        Colors.transparent,
                      ],
                      stops: const [0.1, 0.8],
                    ),
                  ),
                ),
              ),

              SafeArea(
                child: Column(
                  children: [
                    _buildModernAppBar(primaryColor),
                    _buildSearchBar(),
                    Expanded(
                      child: StreamBuilder<List<PasswordModel>>(
                        stream: _passwordsStream,
                        builder: (context, snapshot) {
                          if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
                            return const SkeletonPasswordsView(itemCount: 6);
                          }

                          if (snapshot.hasError) {
                            return Center(
                              child: Text(
                                'Error: ${snapshot.error}',
                                style: const TextStyle(color: Colors.redAccent),
                              ),
                            );
                          }

                          var passwords = snapshot.data ?? [];

                          // 1. First apply Subcategory Filter
                          if (widget.subcategoryFilter != null) {
                            if (widget.subcategoryFilter == 'Other') {
                              final allKnown = [
                                ..._builtInSubcats,
                                ...(widget.category.customSubcategories ?? []),
                              ];
                              passwords = passwords.where((p) {
                                return !allKnown.contains(p.subcategory) ||
                                    p.subcategory.isEmpty;
                              }).toList();
                            } else {
                              passwords = passwords
                                  .where((p) =>
                                      p.subcategory == widget.subcategoryFilter)
                                  .toList();
                            }
                          }

                          // 2. Then apply Search Filter
                          if (_searchQuery.isNotEmpty) {
                            passwords = passwords
                                .where(
                                  (p) =>
                                      p.name.toLowerCase().contains(
                                        _searchQuery.toLowerCase(),
                                      ) ||
                                      p.username.toLowerCase().contains(
                                        _searchQuery.toLowerCase(),
                                      ),
                                )
                                .toList();
                          }

                          if (passwords.isEmpty) {
                            return _buildEmptyState();
                          }

                          return ListView.builder(
                            padding: const EdgeInsets.fromLTRB(20, 10, 20, 100),
                            itemCount: passwords.length,
                            physics: const BouncingScrollPhysics(),
                            itemBuilder: (context, index) {
                              return RepaintBoundary(
                                child: Padding(
                                  padding: const EdgeInsets.only(bottom: 16),
                                  child: PasswordCard(
                                    password: passwords[index],
                                    category: widget.category,
                                    onCopy: (val, lab) =>
                                        _copyToClipboard(val, lab),
                                    onEdit: () => _showEditPasswordDialog(
                                        passwords[index]),
                                    onDelete: () => _showDeleteConfirmDialog(
                                        passwords[index]),
                                  ),
                                ),
                              );
                            },
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          floatingActionButton:
              FloatingActionButton.extended(
                onPressed: _showAddPasswordDialog,
                backgroundColor: primaryColor,
                icon: Icon(
                  Icons.add_rounded,
                  color: ThemeData.estimateBrightnessForColor(primaryColor) == Brightness.dark ? Colors.white : const Color(0xFF1F1B00),
                ),
                label: Text(
                  'Add Entry',
                  style: TextStyle(
                    color: ThemeData.estimateBrightnessForColor(primaryColor) == Brightness.dark ? Colors.white : const Color(0xFF1F1B00),
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1,
                  ),
                ),
                elevation: 8,
              ).animate().scale(
                delay: const Duration(milliseconds: 300),
                curve: Curves.easeOutBack,
              ),
        );
      },
    );
  }

  Widget _buildModernAppBar(Color primaryColor) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              GestureDetector(
                onTap: () => Navigator.pop(context),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.05),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.1),
                    ),
                  ),
                  child: Icon(
                    Icons.arrow_back_ios_new_rounded,
                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                    size: 20,
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.category.title,
                    style: TextStyle(
                      color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      letterSpacing: -0.5,
                    ),
                  ),
                  Text(
                    'Vault Manager',
                    style: TextStyle(
                      color: primaryColor,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 1.2,
                    ),
                  ),
                ],
              ),
            ],
          ),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  primaryColor.withValues(alpha: 0.2),
                  primaryColor.withValues(alpha: 0.05),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: primaryColor.withValues(alpha: 0.2),
              ),
            ),
            child: Icon(widget.category.icon, color: primaryColor),
          ),
        ],
      ),
    ).animate().fadeIn().slideY(begin: -0.2, end: 0, curve: Curves.easeOutQuad);
  }

  Widget _buildSearchBar() {
    return Padding(
          padding: EdgeInsets.fromLTRB(20, 16, 20, 16),
          child: Container(
            height: 54,
            decoration: BoxDecoration(
              color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.03),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.05)),
            ),
            child: TextField(
              controller: _searchController,
              onChanged: (value) => setState(() => _searchQuery = value),
              style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87)),
              decoration: InputDecoration(
                hintText: 'Search vaults...',
                hintStyle: TextStyle(
                  color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.3),
                ),
                prefixIcon: Icon(
                  Icons.search_rounded,
                  color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.4),
                ),
                border: InputBorder.none,
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 16,
                ),
              ),
            ),
          ),
        )
        .animate()
        .fadeIn(delay: Duration(milliseconds: 100))
        .slideY(begin: -0.2, end: 0);
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
                padding: EdgeInsets.all(32),
                decoration: BoxDecoration(
                  color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.02),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.05),
                  ),
                ),
                child: Icon(
                  widget.category.icon,
                  size: 64,
                  color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.2),
                ),
              )
              .animate(onPlay: (controller) => controller.repeat(reverse: true))
              .scale(
                begin: Offset(0.95, 0.95),
                end: Offset(1.05, 1.05),
                duration: Duration(seconds: 2),
              ),
          SizedBox(height: 24),
          Text(
            'Digital Vault Empty',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
              letterSpacing: -0.5,
            ),
          ),
          SizedBox(height: 12),
          Text(
            _searchQuery.isEmpty
                ? 'Your credentials are safe here.\nTap + to secure a new password.'
                : 'No passwords matching your search.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 15,
              color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.5),
              height: 1.5,
            ),
          ),
        ],
      ).animate().fadeIn(duration: Duration(milliseconds: 800)),
    );
  }
}

class PasswordCard extends StatefulWidget {
  final PasswordModel password;
  final CategoryModel category;
  final Function(String, String) onCopy;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const PasswordCard({
    super.key,
    required this.password,
    required this.category,
    required this.onCopy,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  State<PasswordCard> createState() => _PasswordCardState();
}

class _PasswordCardState extends State<PasswordCard> {
  bool _isVisible = false;
  bool _isExpanded = false;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: Duration(milliseconds: 200),
      curve: Curves.easeInOut,
      decoration: BoxDecoration(
        color: _isExpanded
            ? (Theme.of(context).brightness == Brightness.dark
                ? Theme.of(context).cardColor.withValues(alpha: 0.8)
                : Theme.of(context).cardColor)
            : Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: _isExpanded
              ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.3)
              : (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.05),
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Theme(
          data: Theme.of(context).copyWith(
            dividerColor: Colors.transparent,
            splashColor: Colors.transparent,
            highlightColor: Colors.transparent,
          ),
          child: ExpansionTile(
            onExpansionChanged: (expanded) {
              setState(() => _isExpanded = expanded);
            },
            key: PageStorageKey(widget.password.id),
            tilePadding: EdgeInsets.symmetric(
              horizontal: 20,
              vertical: 12,
            ),
            iconColor: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
            collapsedIconColor: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.5),
            leading: Container(
              width: 48,
              height: 48,
              alignment: Alignment.center,
              padding: EdgeInsets.all(10),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Theme.of(context).colorScheme.primary.withValues(alpha: 0.3),
                    Theme.of(context).colorScheme.primary.withValues(alpha: 0.1),
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.3),
                ),
              ),
              child: () {
                final String effectiveIconName =
                    widget.password.iconName.isNotEmpty
                    ? widget.password.iconName
                    : IconHelper.detectIcon(widget.password.name);

                if (effectiveIconName.isNotEmpty) {
                  return IconHelper.buildIcon(
                    effectiveIconName,
                    color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.9),
                    size: 24,
                  );
                }

                return Text(
                  widget.password.name.isNotEmpty
                      ? widget.password.name[0].toUpperCase()
                      : '?',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.9),
                    fontWeight: FontWeight.bold,
                    fontSize: 20,
                  ),
                );
              }(),
            ),
            title: Text(
              widget.password.name,
              style: TextStyle(
                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                fontWeight: FontWeight.bold,
                fontSize: 18,
                letterSpacing: -0.3,
              ),
            ),
            subtitle: Padding(
              padding: EdgeInsets.only(top: 4.0),
              child: Text(
                widget.password.username,
                style: TextStyle(
                  color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.5),
                  fontSize: 13,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            children:
                [
                      Padding(
                        padding: EdgeInsets.fromLTRB(20, 0, 20, 20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Container(
                              height: 1,
                              color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.05),
                              margin: EdgeInsets.only(bottom: 16),
                            ),
                            _buildDetailField(
                              'Username / Email',
                              widget.password.username,
                              Icons.alternate_email_rounded,
                            ),
                            SizedBox(height: 12),
                            _buildDetailField(
                              'Password',
                              widget.password.password,
                              Icons.password_rounded,
                              isPassword: true,
                            ),
                            if (widget.password.note.isNotEmpty) ...[
                              SizedBox(height: 12),
                              _buildDetailField(
                                'Note',
                                widget.password.note,
                                Icons.notes_rounded,
                                isNote: true,
                              ),
                            ],
                            SizedBox(height: 16),
                            // ── Edit / Delete action row ──────────────────
                            Row(
                              children: [
                                Expanded(
                                  child: _buildActionButton(
                                    label: 'Edit',
                                    icon: Icons.edit_rounded,
                                    color: Colors.orangeAccent,
                                    onTap: widget.onEdit,
                                  ),
                                ),
                                SizedBox(width: 12),
                                Expanded(
                                  child: _buildActionButton(
                                    label: 'Delete',
                                    icon: Icons.delete_rounded,
                                    color: Colors.redAccent,
                                    onTap: widget.onDelete,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ]
                    .animate(interval: Duration(milliseconds: 50))
                    .fadeIn()
                    .slideY(begin: -0.1, end: 0),
          ),
        ),
      ),
    );
  }

  Widget _buildActionButton({
    required String label,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withValues(alpha: 0.25)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: color, size: 18),
            SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.bold,
                fontSize: 14,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailField(
    String label,
    String value,
    IconData icon, {
    bool isPassword = false,
    bool isNote = false,
  }) {
    return Container(
      padding: EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.03)),
      ),
      child: Row(
        crossAxisAlignment:
            isNote ? CrossAxisAlignment.start : CrossAxisAlignment.center,
        children: [
          Icon(icon, size: 20, color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.4)),
          SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.4),
                    letterSpacing: 0.5,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  (isPassword && !_isVisible) ? '••••••••••••' : value,
                  style: TextStyle(
                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                    fontSize: isNote ? 14 : 16,
                    fontFamily: isPassword ? 'Courier' : 'Inter',
                    fontWeight: isNote ? FontWeight.w400 : FontWeight.w600,
                    letterSpacing: isPassword ? 1.0 : 0.0,
                    height: isNote ? 1.4 : 1.0,
                  ),
                ),
              ],
            ),
          ),
          if (isPassword)
            GestureDetector(
              onTap: () => setState(() => _isVisible = !_isVisible),
              child: Container(
                padding: EdgeInsets.all(8),
                margin: EdgeInsets.only(right: 8),
                decoration: BoxDecoration(
                  color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  _isVisible
                      ? Icons.visibility_off_rounded
                      : Icons.visibility_rounded,
                  size: 18,
                  color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.7),
                ),
              ),
            ),
          GestureDetector(
            onTap: () => widget.onCopy(value, label),
            child: Container(
              padding: EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                Icons.copy_rounded,
                size: 18,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
