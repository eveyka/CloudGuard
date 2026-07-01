import 'package:flutter/material.dart';
import 'package:personalcloud/models/category_model.dart';
import 'package:personalcloud/utils/icon_helper.dart';

class AddCategorySheet extends StatefulWidget {
  final CategoryModel? editingCategory;
  
  const AddCategorySheet({super.key, this.editingCategory});

  @override
  State<AddCategorySheet> createState() => _AddCategorySheetState();
}

class _AddCategorySheetState extends State<AddCategorySheet> {
  final TextEditingController _nameController = TextEditingController();
  CategoryType _selectedType = CategoryType.image;
  IconData _selectedIcon = Icons.folder;

  @override
  void initState() {
    super.initState();
    if (widget.editingCategory != null) {
      _nameController.text = widget.editingCategory!.title;
      _selectedType = widget.editingCategory!.type;
      _selectedIcon = widget.editingCategory!.icon;
    }
  }

  // A curated list of 100+ icons suitable for files/folders
  final List<IconData> _availableIcons = [
    // Folders & Files
    Icons.folder,
    Icons.folder_open,
    Icons.snippet_folder,
    Icons.create_new_folder,
    Icons.topic, Icons.file_copy, Icons.assignment, Icons.note,
    Icons.description, Icons.source, Icons.article, Icons.book,
    Icons.library_books,
    Icons.collections_bookmark,
    Icons.pages,
    Icons.menu_book,

    // Images & Media
    Icons.image, Icons.photo, Icons.photo_album, Icons.camera_alt,
    Icons.collections, Icons.panorama, Icons.landscape, Icons.portrait,
    Icons.filter_hdr, Icons.wb_sunny, Icons.bedtime, Icons.nature_people,
    Icons.movie, Icons.video_library, Icons.play_circle, Icons.music_note,

    // Business & Work
    Icons.work, Icons.business_center, Icons.cases, Icons.archive,
    Icons.inventory, Icons.unarchive, Icons.inbox, Icons.all_inbox,
    Icons.analytics, Icons.pie_chart, Icons.bar_chart, Icons.show_chart,
    Icons.attach_money, Icons.receipt, Icons.calculate, Icons.table_chart,

    // Personal & Lifestyle
    Icons.person, Icons.people, Icons.family_restroom, Icons.pets,
    Icons.home, Icons.cottage, Icons.apartment, Icons.kitchen,
    Icons.shopping_cart,
    Icons.shopping_bag,
    Icons.local_mall,
    Icons.card_giftcard,
    Icons.flight, Icons.luggage, Icons.directions_car, Icons.map,

    // Tech & Device
    Icons.computer, Icons.laptop, Icons.smartphone, Icons.tablet,
    Icons.memory, Icons.sd_storage, Icons.cloud, Icons.cloud_circle,
    Icons.wifi, Icons.router, Icons.settings, Icons.build,

    // Security & Misc
    Icons.lock, Icons.lock_open, Icons.vpn_key, Icons.security,
    Icons.shield, Icons.verified_user, Icons.privacy_tip, Icons.fingerprint,
    Icons.star, Icons.favorite, Icons.bookmark, Icons.label,
    Icons.flag, Icons.assistant_photo, Icons.push_pin, Icons.campaign,

    // Education & Science
    Icons.school, Icons.menu_book, Icons.auto_stories, Icons.history_edu,
    Icons.science, Icons.biotech, Icons.functions, Icons.rule,

    // Medical
    Icons.medical_services,
    Icons.healing,
    Icons.local_hospital,
    Icons.medication,

    // Emoticons & Shapes
    Icons.emoji_emotions,
    Icons.emoji_events,
    Icons.emoji_objects,
    Icons.emoji_flags,
    Icons.circle, Icons.square, Icons.change_history, Icons.category,

    // Additional generic
    Icons.grid_view, Icons.list, Icons.view_quilt, Icons.dashboard,
    Icons.bolt, Icons.local_fire_department, Icons.water_drop, Icons.grass,
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor, // Dark theme modal background
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
               Text(
                widget.editingCategory == null ? 'Create New Category' : 'Edit Category',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87)),
              ),
              IconButton(
                icon: Icon(Icons.close, color: (Theme.of(context).brightness == Brightness.dark ? Colors.white60 : Colors.black54)),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
          SizedBox(height: 20),

          // Name Field
          TextField(
            controller: _nameController,
            decoration: InputDecoration(
              labelText: 'Category Name',
              hintText: 'e.g., Vacation 2024',
              filled: true,
              fillColor: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.05),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white12 : Colors.black12)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white12 : Colors.black12)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: Color(0xFF6C63FF)),
              ),
              prefixIcon: Icon(Icons.edit, color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : Colors.black45)),
              hintStyle: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white30 : Colors.black26)),
              labelStyle: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : Colors.black54)),
            ),
            style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87)),
            textCapitalization: TextCapitalization.words,
          ),

          SizedBox(height: 20),

          // Type Selector
          Text(
            'Content Type',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : Colors.black45),
            ),
          ),
          SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _buildTypeOption(
                  CategoryType.image,
                  'Images',
                  Icons.image_outlined,
                ),
              ),
              SizedBox(width: 10),
              Expanded(
                child: _buildTypeOption(
                  CategoryType.video,
                  'Videos',
                  Icons.videocam_outlined,
                ),
              ),
              SizedBox(width: 10),
              Expanded(
                child: _buildTypeOption(
                  CategoryType.document,
                  'Docs',
                  Icons.description_outlined,
                ),
              ),
            ],
          ),

          SizedBox(height: 24),

          // Icon Selector
          Text(
            'Select Icon',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : Colors.black45),
            ),
          ),
          SizedBox(height: 10),
          SizedBox(
            height: 200, // Fixed height for scrollable grid
            child: Container(
              decoration: BoxDecoration(
                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.05),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white12 : Colors.black12)),
              ),
              child: GridView.builder(
                padding: EdgeInsets.all(12),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 6,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                ),
                itemCount: _availableIcons.length,
                itemBuilder: (context, index) {
                  final icon = _availableIcons[index];
                  final isSelected = _selectedIcon == icon;
                  return InkWell(
                    onTap: () {
                      setState(() {
                        _selectedIcon = icon;
                      });
                    },
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      decoration: BoxDecoration(
                        color: isSelected
                            ? Color(0xFF6C63FF)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(8),
                        border: isSelected
                            ? null
                            : Border.all(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white30 : Colors.black26)),
                      ),
                      child: Icon(
                        icon,
                        size: 20,
                        color: isSelected ? (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87) : (Theme.of(context).brightness == Brightness.dark ? Colors.white60 : Colors.black54),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),

          SizedBox(height: 24),

          FilledButton(
            onPressed: () {
              if (_nameController.text.trim().isEmpty) return;

              final selectedIconName = IconHelper.getIconName(_selectedIcon);
              
              if (widget.editingCategory != null) {
                // Return updated model
                Navigator.pop(
                  context,
                  CategoryModel(
                    id: widget.editingCategory!.id,
                    title: _nameController.text.trim(),
                    iconName: selectedIconName,
                    color: widget.editingCategory!.color, // preserve existing color
                    subtitle: widget.editingCategory!.subtitle, // preserve subtitle
                    type: _selectedType,
                    password: widget.editingCategory!.password,
                    hasHiddenFolder: widget.editingCategory!.hasHiddenFolder,
                    hiddenFolderPassword: widget.editingCategory!.hiddenFolderPassword,
                    customSubcategories: widget.editingCategory!.customSubcategories,
                  ),
                );
              } else {
                Navigator.pop(
                context,
                CategoryModel(
                  title: _nameController.text.trim(),
                  iconName: selectedIconName,
                  color: _selectedType == CategoryType.image
                      ? Colors.blue
                      : _selectedType == CategoryType.video
                      ? Color(0xFF1976D2)
                      : Colors.teal,
                  subtitle: _selectedType == CategoryType.image
                      ? '0 images'
                      : _selectedType == CategoryType.video
                      ? '0 videos'
                      : '0 files',
                  type: _selectedType,
                ),
              );
              }
            },
            style: FilledButton.styleFrom(
              padding: EdgeInsets.symmetric(vertical: 16),
              backgroundColor: Color(0xFF6C63FF),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(
              widget.editingCategory == null ? 'Create Category' : 'Save Changes',
              style: TextStyle(fontSize: 16, color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87), fontWeight: FontWeight.bold),
            ),
          ),
          // Add extra padding for bottom safe area
          SizedBox(height: MediaQuery.of(context).viewInsets.bottom),
        ],
      ),
    );
  }

  Widget _buildTypeOption(CategoryType type, String label, IconData icon) {
    final isSelected = _selectedType == type;
    return InkWell(
      onTap: () => setState(() => _selectedType = type),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isSelected
              ? Color(0xFF6C63FF).withOpacity(0.15)
              : (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.05),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? Color(0xFF6C63FF) : (Theme.of(context).brightness == Brightness.dark ? Colors.white12 : Colors.black12),
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              color: isSelected ? Color(0xFF6C63FF) : (Theme.of(context).brightness == Brightness.dark ? Colors.white60 : Colors.black54),
              size: 20,
            ),
            SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                color: isSelected ? Color(0xFF6C63FF) : (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : Colors.black54),
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
