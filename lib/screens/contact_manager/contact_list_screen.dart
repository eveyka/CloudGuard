import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../models/category_model.dart';
import '../../models/contact_model.dart';
import '../../services/auth_service.dart';
import '../../services/firestore_service.dart';
import '../../widgets/enhanced_dialogs.dart';

class ContactListScreen extends StatefulWidget {
  final CategoryModel category;

  const ContactListScreen({super.key, required this.category});

  @override
  State<ContactListScreen> createState() => _ContactListScreenState();
}

class _ContactListScreenState extends State<ContactListScreen> {
  final FirestoreService _firestoreService = FirestoreService();
  final AuthService _authService = AuthService();

  // ─── Add Contact Dialog ────────────────────────────────────────────────────
  Future<void> _showAddContactDialog() async {
    await _showContactDialog();
  }

  // ─── Edit Contact Dialog ───────────────────────────────────────────────────
  Future<void> _showEditContactDialog(ContactModel contact) async {
    await _showContactDialog(existingContact: contact);
  }

  // ─── Shared Contact Dialog (Add + Edit) ───────────────────────────────────
  Future<void> _showContactDialog({ContactModel? existingContact}) async {
    final isEditing = existingContact != null;
    final nameController =
        TextEditingController(text: existingContact?.name ?? '');
    final numberController =
        TextEditingController(text: existingContact?.number ?? '');
    final formKey = GlobalKey<FormState>();

    await showDialog(
      context: context,
      builder: (context) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: Container(
          padding: EdgeInsets.all(24),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Theme.of(context).cardColor, Theme.of(context).cardColor],
            ),
          ),
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header
                Row(
                  children: [
                    Container(
                      padding: EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            widget.category.color,
                            widget.category.color.withAlpha(180),
                          ],
                        ),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(
                        isEditing ? Icons.edit_rounded : Icons.person_add_alt_1,
                        color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                        size: 24,
                      ),
                    ),
                    SizedBox(width: 14),
                    Text(
                      isEditing ? 'Edit Contact' : 'Add Contact',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 24),

                // Name Field
                TextFormField(
                  controller: nameController,
                  textCapitalization: TextCapitalization.words,
                  style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87)),
                  autofocus: !isEditing,
                  decoration: InputDecoration(
                    labelText: 'Name',
                    hintText: 'e.g., Mom, Doctor',
                    prefixIcon:
                        Icon(Icons.person_outline, color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : Colors.black45)),
                    labelStyle: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : Colors.black45)),
                    hintStyle: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white30 : Colors.black26)),
                    filled: true,
                    fillColor: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withAlpha(13),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white24 : Colors.black12)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white24 : Colors.black12)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(
                        color: widget.category.color,
                        width: 2,
                      ),
                    ),
                  ),
                  validator: (v) =>
                      v == null || v.trim().isEmpty ? 'Name is required' : null,
                ),
                SizedBox(height: 16),

                // Number Field
                TextFormField(
                  controller: numberController,
                  keyboardType: TextInputType.phone,
                  style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87)),
                  decoration: InputDecoration(
                    labelText: 'Phone Number',
                    hintText: '+91 98765 43210',
                    prefixIcon: Icon(Icons.phone_outlined,
                        color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : Colors.black45)),
                    labelStyle: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : Colors.black45)),
                    hintStyle: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white30 : Colors.black26)),
                    filled: true,
                    fillColor: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withAlpha(13),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white24 : Colors.black12)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white24 : Colors.black12)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(
                        color: widget.category.color,
                        width: 2,
                      ),
                    ),
                  ),
                  validator: (v) => v == null || v.trim().isEmpty
                      ? 'Number is required'
                      : null,
                ),
                SizedBox(height: 24),

                // Action Buttons
                Row(
                  children: [
                    Expanded(
                      child: TextButton(
                        onPressed: () => Navigator.pop(context),
                        style: TextButton.styleFrom(
                          padding: EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: BorderSide(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white24 : Colors.black12)),
                          ),
                        ),
                        child: Text(
                          'Cancel',
                          style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : Colors.black54)),
                        ),
                      ),
                    ),
                    SizedBox(width: 12),
                    Expanded(
                      child: Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              widget.category.color,
                              widget.category.color.withAlpha(200),
                            ],
                          ),
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: [
                            BoxShadow(
                              color: widget.category.color.withAlpha(77),
                              blurRadius: 10,
                              offset: Offset(0, 4),
                            ),
                          ],
                        ),
                        child: ElevatedButton(
                          onPressed: () async {
                            if (!formKey.currentState!.validate()) return;
                            final user = _authService.currentUser;
                            if (user == null) return;

                            if (isEditing) {
                              // Edit existing contact
                              final updated = ContactModel(
                                id: existingContact.id,
                                name: nameController.text.trim(),
                                number: numberController.text.trim(),
                                dateAdded: existingContact.dateAdded,
                              );
                              await _firestoreService.updateContact(
                                  user.uid, updated);
                            } else {
                              // Add new contact
                              final newContact = ContactModel(
                                name: nameController.text.trim(),
                                number: numberController.text.trim(),
                                dateAdded: DateTime.now(),
                              );
                              await _firestoreService.addContact(
                                  user.uid, newContact);
                            }
                            if (!context.mounted) return;
                            Navigator.pop(context);
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.transparent,
                            shadowColor: Colors.transparent,
                            padding: EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: Text(
                            isEditing ? 'Save Changes' : 'Add',
                            style: TextStyle(
                              color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                            ),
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
    );
  }

  // ─── Delete Contact ────────────────────────────────────────────────────────
  Future<void> _deleteContact(ContactModel contact) async {
    final user = _authService.currentUser;
    if (user == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Theme.of(context).cardColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          'Delete Contact?',
          style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87), fontWeight: FontWeight.bold),
        ),
        content: Text(
          '"${contact.name}" will be permanently deleted.',
          style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : Colors.black54)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('Cancel', style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : Colors.black45))),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      await _firestoreService.deleteContact(user.uid, contact.id);
      if (mounted) {
        EnhancedDialog.showSuccessSnackbar(context, '"${contact.name}" deleted');
      }
    }
  }

  // ─── Options Bottom Sheet ──────────────────────────────────────────────────
  void _showContactOptions(ContactModel contact) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: EdgeInsets.fromLTRB(24, 16, 24, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Handle bar
            Container(
              width: 40,
              height: 4,
              margin: EdgeInsets.only(bottom: 20),
              decoration: BoxDecoration(
                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white24 : Colors.black12),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            // Contact Info Header
            Row(
              children: [
                Container(
                  padding: EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: widget.category.color.withAlpha(38),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.person, color: widget.category.color, size: 28),
                ),
                SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        contact.name,
                        style: TextStyle(
                          color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        contact.number,
                        style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : Colors.black45), fontSize: 14),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            SizedBox(height: 24),
            Divider(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white12 : Colors.black12)),
            SizedBox(height: 8),

            // Call
            _optionTile(
              icon: Icons.call_rounded,
              iconColor: Colors.greenAccent,
              label: 'Call',
              onTap: () {
                Navigator.pop(context);
                _makePhoneCall(contact.number);
              },
            ),

            // Copy
            _optionTile(
              icon: Icons.copy_rounded,
              iconColor: Colors.blueAccent,
              label: 'Copy Number',
              onTap: () {
                Navigator.pop(context);
                _copyToClipboard(contact.number);
              },
            ),

            // Edit
            _optionTile(
              icon: Icons.edit_rounded,
              iconColor: Colors.orangeAccent,
              label: 'Edit Contact',
              onTap: () {
                Navigator.pop(context);
                _showEditContactDialog(contact);
              },
            ),

            // Delete
            _optionTile(
              icon: Icons.delete_rounded,
              iconColor: Colors.redAccent,
              label: 'Delete Contact',
              isDestructive: true,
              onTap: () {
                Navigator.pop(context);
                _deleteContact(contact);
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _optionTile({
    required IconData icon,
    required Color iconColor,
    required String label,
    required VoidCallback onTap,
    bool isDestructive = false,
  }) {
    return ListTile(
      contentPadding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      leading: Container(
        padding: EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: iconColor.withAlpha(26),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, color: iconColor, size: 22),
      ),
      title: Text(
        label,
        style: TextStyle(
          color: isDestructive ? Colors.redAccent : (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
          fontWeight: FontWeight.w500,
          fontSize: 15,
        ),
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      onTap: onTap,
    );
  }

  void _copyToClipboard(String text) {
    Clipboard.setData(ClipboardData(text: text));
    EnhancedDialog.showSuccessSnackbar(context, 'Number copied to clipboard');
  }

  Future<void> _makePhoneCall(String phoneNumber) async {
    final Uri launchUri = Uri(scheme: 'tel', path: phoneNumber);
    if (await canLaunchUrl(launchUri)) {
      await launchUrl(launchUri);
    } else {
      if (mounted) {
        EnhancedDialog.showErrorSnackbar(context, 'Could not launch dialer');
      }
    }
  }

  // ─── Build ─────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final user = _authService.currentUser;
    if (user == null) {
      return Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(
          widget.category.title,
          style: TextStyle(fontWeight: FontWeight.bold, color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87)),
        ),
        backgroundColor: Colors.transparent,
        foregroundColor: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
        elevation: 0,
      ),
      body: StreamBuilder<List<ContactModel>>(
        stream: _firestoreService.getContacts(user.uid),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
            return Center(child: CircularProgressIndicator());
          }

          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
          }

          final contacts = snapshot.data ?? [];

          if (contacts.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    widget.category.icon,
                    size: 64,
                    color: widget.category.color.withAlpha(128),
                  ),
                  SizedBox(height: 16),
                  Text(
                    'No Contacts Saved Yet',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w500,
                      color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : Colors.black45),
                    ),
                  ),
                  SizedBox(height: 8),
                  Text(
                    'Tap + to add a new contact',
                    style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white38 : Colors.black38)),
                  ),
                ],
              ),
            ).animate().fadeIn(duration: 400.ms).scale(begin: const Offset(0.9, 0.9), end: const Offset(1, 1));
          }

          return ListView.separated(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 80),
            itemCount: contacts.length,
            separatorBuilder: (_, i) => SizedBox(height: 10),
            itemBuilder: (context, index) {
              final contact = contacts[index];
              return GestureDetector(
                onLongPress: () => _showContactOptions(contact),
                child: Container(
                  decoration: BoxDecoration(
                    color: Theme.of(context).cardColor,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white10 : Colors.black12)),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withAlpha(77),
                        blurRadius: 8,
                        offset: Offset(0, 2),
                      ),
                    ],
                  ),
                  child: ListTile(
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    leading: Container(
                      padding: EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: widget.category.color.withAlpha(38),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(Icons.person, color: widget.category.color),
                    ),
                    title: Text(
                      contact.name,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                      ),
                    ),
                    subtitle: Text(
                      contact.number,
                      style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white60 : Colors.black54)),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Call button
                        IconButton(
                          icon: Icon(Icons.call, color: Colors.greenAccent),
                          onPressed: () => _makePhoneCall(contact.number),
                          tooltip: 'Call',
                        ),
                        // More options
                        IconButton(
                          icon: Icon(
                            Icons.more_vert,
                            color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : Colors.black45),
                          ),
                          onPressed: () => _showContactOptions(contact),
                          tooltip: 'More options',
                        ),
                      ],
                    ),
                  ),
                ),
              )
                  .animate()
                  .fadeIn(delay: Duration(milliseconds: 40 * index))
                  .slideX(begin: 0.08, end: 0);
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showAddContactDialog,
        backgroundColor: widget.category.color,
        icon: Icon(
          Icons.person_add_alt_1,
          color: ThemeData.estimateBrightnessForColor(widget.category.color) == Brightness.dark
              ? Colors.white
              : const Color(0xFF1F1B00),
        ),
        label: Text(
          'Add Contact',
          style: TextStyle(
            color: ThemeData.estimateBrightnessForColor(widget.category.color) == Brightness.dark
                ? Colors.white
                : const Color(0xFF1F1B00),
            fontWeight: FontWeight.bold,
          ),
        ),
      ).animate().scale(
        delay: const Duration(milliseconds: 300),
        curve: Curves.easeOutBack,
      ),
    );
  }
}
