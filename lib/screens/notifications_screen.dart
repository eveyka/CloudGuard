import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:personalcloud/utils/app_theme.dart';
import '../widgets/scale_tap.dart';
import '../widgets/skeleton_loader.dart';
import '../models/notification_model.dart';
import '../services/firestore_service.dart';
import '../services/auth_service.dart';

class NotificationsScreen extends StatefulWidget {
  final bool isTab;
  const NotificationsScreen({super.key, this.isTab = false});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  final FirestoreService _firestoreService = FirestoreService();
  final AuthService _authService = AuthService();
  String _selectedFilter = 'All'; // 'All', 'Alerts', 'Security', 'System'
  bool _isMarkingRead = false;

  @override
  void initState() {
    super.initState();
    _markAllAsRead();
  }

  void _markAllAsRead() {
    final user = _authService.currentUser;
    if (user != null && !_isMarkingRead) {
      _isMarkingRead = true;
      _firestoreService.markAllNotificationsAsRead(user.uid).whenComplete(() {
        if (mounted) {
          _isMarkingRead = false;
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = _authService.currentUser;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = Theme.of(context).colorScheme.primary;
    final secondaryColor = Theme.of(context).colorScheme.secondary;

    if (user == null) {
      return const Scaffold(
        body: Center(child: Text('User not logged in.')),
      );
    }

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        child: Column(
          children: [
            // ─── Header Section ──────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              child: Row(
                children: [
                  if (!widget.isTab) ...[
                    GestureDetector(
                      onTap: () => Navigator.maybePop(context),
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Theme.of(context).cardColor,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: isDark ? Colors.white10 : Colors.black12,
                            width: 1.2,
                          ),
                        ),
                        child: Icon(
                          Icons.arrow_back_rounded,
                          color: isDark ? Colors.white : Colors.black87,
                          size: 20,
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Notifications',
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.white : Colors.black87,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Stay updated with your activity',
                          style: TextStyle(
                            fontSize: 13,
                            color: isDark ? Colors.white60 : Colors.black54,
                          ),
                        ),
                      ],
                    ),
                  ),
                  // User Profile Avatar with Cyber / Theme Outline
                  Container(
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        colors: [primaryColor, secondaryColor],
                      ),
                    ),
                    child: CircleAvatar(
                      radius: 20,
                      backgroundColor: Theme.of(context).cardColor,
                      backgroundImage: user.photoURL != null
                          ? CachedNetworkImageProvider(user.photoURL!)
                          : null,
                      child: user.photoURL == null
                          ? Text(
                              user.displayName?.substring(0, 1).toUpperCase() ?? 'J',
                              style: TextStyle(
                                color: primaryColor,
                                fontWeight: FontWeight.bold,
                              ),
                            )
                          : null,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // ─── Horizontal Filter Chips ──────────────────────────────────────
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  _buildFilterChip('All', Icons.grid_view_rounded),
                  _buildFilterChip('Alerts', Icons.notifications_none_rounded),
                  _buildFilterChip('Security', Icons.shield_outlined),
                  _buildFilterChip('System', Icons.settings_outlined),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // ─── Notifications List Stream ────────────────────────────────────
            Expanded(
              child: StreamBuilder<List<NotificationModel>>(
                stream: _firestoreService.getNotifications(user.uid),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const SkeletonNotificationsView(itemCount: 6);
                  }

                  if (!snapshot.hasData || snapshot.data!.isEmpty) {
                    return _buildEmptyState(isDark);
                  }

                  // Auto-mark unread notifications as read upon loading
                  final allNotifications = snapshot.data!;
                  if (allNotifications.any((n) => !n.isRead)) {
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted) {
                        _markAllAsRead();
                      }
                    });
                  }
                  final filteredNotifications = allNotifications.where((n) {
                    if (_selectedFilter == 'All') return true;
                    // Chip label mapping: 'Alerts' -> 'alert', 'Security' -> 'security', 'System' -> 'system'
                    final filterType = _selectedFilter.toLowerCase().replaceAll('alerts', 'alert');
                    return n.type == filterType;
                  }).toList();

                  if (filteredNotifications.isEmpty) {
                    return _buildEmptyState(isDark);
                  }

                  // Group by Today, Yesterday, This Week, Older
                  final grouped = _groupNotifications(filteredNotifications);

                  return RefreshIndicator(
                    onRefresh: () async {
                      setState(() {});
                    },
                    color: primaryColor,
                    backgroundColor: Theme.of(context).cardColor,
                    child: ListView.builder(
                      padding: const EdgeInsets.only(
                        left: 20,
                        right: 20,
                        top: 0,
                        bottom: 180,
                      ),
                      itemCount: grouped.keys.length,
                      itemBuilder: (context, groupIdx) {
                        final groupTitle = grouped.keys.elementAt(groupIdx);
                        final items = grouped[groupTitle]!;

                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(top: 14, bottom: 12),
                              child: Text(
                                groupTitle,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                  color: isDark ? Colors.white38 : Colors.black45,
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ),
                            ListView.builder(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              itemCount: items.length,
                              itemBuilder: (context, itemIdx) {
                                final notif = items[itemIdx];
                                return _buildNotificationTile(notif, user.uid, isDark)
                                    .animate()
                                    .fadeIn(duration: 350.ms, delay: (50 * itemIdx).ms)
                                    .slideY(begin: 0.08, end: 0, curve: Curves.easeOut);
                              },
                            ),
                          ],
                        );
                      },
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterChip(String label, IconData icon) {
    final isSelected = _selectedFilter == label;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = Theme.of(context).colorScheme.primary;
    final isCute = AppTheme.isCuteTheme(AppTheme.themeNotifier.value);
    final selectedTextColor = isCute ? const Color(0xFF13151B) : Colors.white;

    return ScaleTap(
      onTap: () {
        setState(() {
          _selectedFilter = label;
        });
      },
      child: Container(
        margin: const EdgeInsets.only(right: 12),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: isSelected
              ? primaryColor
              : Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected
                ? Colors.transparent
                : (isDark ? Colors.white12 : Colors.black.withValues(alpha: 0.08)),
            width: 1.2,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: primaryColor.withValues(alpha: 0.35),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  )
                ]
              : null,
        ),
        child: Row(
          children: [
            Icon(
              icon,
              size: 16,
              color: isSelected ? selectedTextColor : (isDark ? Colors.white70 : Colors.black87),
            ),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: isSelected ? selectedTextColor : (isDark ? Colors.white70 : Colors.black87),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNotificationTile(NotificationModel notif, String userId, bool isDark) {
    final style = _getNotificationStyle(notif.title, notif.type);
    final IconData iconData = style['icon'];
    final List<Color> gradientColors = style['gradient'];
    final Color iconColor = style['color'];
    final primaryColor = Theme.of(context).colorScheme.primary;

    return Dismissible(
      key: Key(notif.id),
      direction: DismissDirection.endToStart,
      onDismissed: (_) {
        _firestoreService.deleteNotification(userId, notif.id);
      },
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        decoration: BoxDecoration(
          color: Colors.redAccent.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Icon(
          Icons.delete_outline_rounded,
          color: Colors.redAccent,
        ),
      ),
      child: GestureDetector(
        onTap: () {
          if (!notif.isRead) {
            _firestoreService.markNotificationAsRead(userId, notif.id);
          }
        },
        child: Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isDark ? primaryColor.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.04),
              width: 1.2,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Left: Icon Container with Gradient Background
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  gradient: LinearGradient(
                    colors: gradientColors,
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                child: Icon(
                  iconData,
                  color: iconColor,
                  size: 20,
                ),
              ),
              const SizedBox(width: 14),

              // Middle: Title and Subtitle Info
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      notif.title,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      notif.description,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: isDark ? Colors.white60 : Colors.black54,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),

              // Right: Time and Blue Unread Dot
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    _formatTimestamp(notif.timestamp),
                    style: TextStyle(
                      fontSize: 10.5,
                      color: isDark ? Colors.white30 : Colors.black38,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (!notif.isRead)
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: primaryColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState(bool isDark) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.notifications_off_rounded,
            size: 64,
            color: isDark ? Colors.white24 : Colors.black26,
          ),
          const SizedBox(height: 16),
          Text(
            'No notifications found',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white60 : Colors.black54,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Your system reports will appear here.',
            style: TextStyle(
              fontSize: 13,
              color: isDark ? Colors.white30 : Colors.black38,
            ),
          ),
        ],
      ),
    );
  }

  Map<String, dynamic> _getNotificationStyle(String title, String type) {
    IconData iconData = Icons.notifications_rounded;
    List<Color> gradientColors = [const Color(0xFF1E293B), const Color(0xFF0F172A)];
    Color iconColor = const Color(0xFF007DFF);

    final cleanTitle = title.toLowerCase();

    if (cleanTitle.contains('upload')) {
      iconData = Icons.folder_rounded;
      gradientColors = [const Color(0xFF1E3A8A).withValues(alpha: 0.6), const Color(0xFF0F172A)];
      iconColor = const Color(0xFF3B82F6);
    } else if (cleanTitle.contains('scan') || cleanTitle.contains('threat')) {
      iconData = Icons.verified_user_rounded;
      gradientColors = [const Color(0xFF064E3B).withValues(alpha: 0.6), const Color(0xFF022C22)];
      iconColor = const Color(0xFF10B981);
    } else if (cleanTitle.contains('lock') || cleanTitle.contains('vault')) {
      iconData = Icons.lock_outline_rounded;
      gradientColors = [const Color(0xFF581C87).withValues(alpha: 0.6), const Color(0xFF0F172A)];
      iconColor = const Color(0xFFA855F7);
    } else if (cleanTitle.contains('music') || cleanTitle.contains('song')) {
      iconData = Icons.music_note_rounded;
      gradientColors = [const Color(0xFF701A75).withValues(alpha: 0.6), const Color(0xFF0F172A)];
      iconColor = const Color(0xFFEC4899);
    } else if (cleanTitle.contains('password')) {
      iconData = Icons.security_rounded;
      gradientColors = [const Color(0xFF78350F).withValues(alpha: 0.6), const Color(0xFF0F172A)];
      iconColor = const Color(0xFFF59E0B);
    } else if (cleanTitle.contains('document') || cleanTitle.contains('shared')) {
      iconData = Icons.description_rounded;
      gradientColors = [const Color(0xFF134E5E).withValues(alpha: 0.6), const Color(0xFF0F172A)];
      iconColor = const Color(0xFF06B6D4);
    } else if (cleanTitle.contains('contact')) {
      iconData = Icons.people_alt_rounded;
      gradientColors = [const Color(0xFF1E1B4B).withValues(alpha: 0.6), const Color(0xFF0F172A)];
      iconColor = const Color(0xFF6366F1);
    } else if (cleanTitle.contains('backup')) {
      iconData = Icons.cloud_done_rounded;
      gradientColors = [const Color(0xFF1E3A8A).withValues(alpha: 0.6), const Color(0xFF0F172A)];
      iconColor = const Color(0xFF3B82F6);
    } else {
      if (type == 'alert') {
        iconData = Icons.warning_amber_rounded;
        gradientColors = [const Color(0xFF7F1D1D).withValues(alpha: 0.6), const Color(0xFF450A0A)];
        iconColor = const Color(0xFFEF4444);
      } else if (type == 'security') {
        iconData = Icons.security_rounded;
        gradientColors = [const Color(0xFF064E3B).withValues(alpha: 0.6), const Color(0xFF022C22)];
        iconColor = const Color(0xFF10B981);
      } else {
        iconData = Icons.notifications_active_rounded;
        gradientColors = [const Color(0xFF1E3A8A).withValues(alpha: 0.6), const Color(0xFF0F172A)];
        iconColor = const Color(0xFF007DFF);
      }
    }

    return {
      'icon': iconData,
      'gradient': gradientColors,
      'color': iconColor,
    };
  }

  Map<String, List<NotificationModel>> _groupNotifications(List<NotificationModel> list) {
    final Map<String, List<NotificationModel>> groups = {
      'Today': [],
      'Yesterday': [],
      'This Week': [],
      'Older': [],
    };

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final startOfWeek = today.subtract(Duration(days: today.weekday - 1));

    for (var notif in list) {
      final notifDate = DateTime(notif.timestamp.year, notif.timestamp.month, notif.timestamp.day);
      if (notifDate.isAtSameMomentAs(today)) {
        groups['Today']!.add(notif);
      } else if (notifDate.isAtSameMomentAs(yesterday)) {
        groups['Yesterday']!.add(notif);
      } else if (notifDate.isAfter(startOfWeek.subtract(const Duration(days: 1)))) {
        groups['This Week']!.add(notif);
      } else {
        groups['Older']!.add(notif);
      }
    }

    groups.removeWhere((key, value) => value.isEmpty);
    return groups;
  }

  String _formatTimestamp(DateTime dt) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final cleanDt = DateTime(dt.year, dt.month, dt.day);

    if (cleanDt.isAtSameMomentAs(today) || cleanDt.isAtSameMomentAs(yesterday)) {
      return DateFormat('hh:mm a').format(dt);
    } else {
      return DateFormat('d MMMM, hh:mm a').format(dt);
    }
  }
}
