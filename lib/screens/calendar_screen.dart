import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:personalcloud/widgets/enhanced_dialogs.dart';
import 'package:personalcloud/widgets/note_background_painter.dart';
import 'package:personalcloud/widgets/skeleton_loader.dart';
import 'package:intl/intl.dart';
import 'package:personalcloud/models/note_model.dart';
import 'package:personalcloud/models/important_date_model.dart';
import 'package:personalcloud/services/auth_service.dart';
import 'package:personalcloud/services/firestore_service.dart';
import 'package:personalcloud/services/notification_service.dart';
import 'package:table_calendar/table_calendar.dart';
import 'package:personalcloud/utils/app_router.dart';

class CalendarScreen extends StatefulWidget {
  final int initialTabIndex;
  const CalendarScreen({super.key, this.initialTabIndex = 0});

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final FirestoreService _firestoreService = FirestoreService();
  final AuthService _authService = AuthService();

  DateTime _selectedDay = DateTime.now();

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 3,
      vsync: this,
      initialIndex: widget.initialTabIndex.clamp(0, 2),
    );
    _selectedDay = DateTime.now();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final user = _authService.currentUser;
    if (user == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Theme.of(context).scaffoldBackgroundColor,
              Theme.of(context).cardColor,
              Theme.of(context).scaffoldBackgroundColor,
            ],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              // Custom App Bar
              RepaintBoundary(
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Row(
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          color: Theme.of(context).cardColor,
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: [
                            BoxShadow(
                              color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.1),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: IconButton(
                          icon: Icon(
                            Icons.arrow_back_ios_new,
                            size: 20,
                            color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                          ),
                          onPressed: () => Navigator.pop(context),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Calendar & Notes',
                              style: TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.bold,
                                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                              ),
                            ),
                            Text(
                              DateFormat('EEEE, MMMM d').format(DateTime.now()),
                              style: TextStyle(
                                fontSize: 13,
                                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white60 : Colors.black54),
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              // Custom Tab Bar
              RepaintBoundary(
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: BoxDecoration(
                    color: (Theme.of(context).brightness == Brightness.dark ? const Color(0xFF1C1F28) : Colors.white),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: (Theme.of(context).brightness == Brightness.dark ? Colors.white10 : const Color(0xFFE2E8F0)),
                      width: 1.2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: (Theme.of(context).brightness == Brightness.dark
                            ? Colors.black.withValues(alpha: 0.3)
                            : const Color(0x0A0F172A)),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: TabBar(
                    controller: _tabController,
                    indicator: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF2563EB), Color(0xFF1D4ED8)],
                      ),
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF2563EB).withValues(alpha: 0.35),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    labelColor: Colors.white,
                    unselectedLabelColor: (Theme.of(context).brightness == Brightness.dark ? Colors.white60 : const Color(0xFF64748B)),
                    labelStyle: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                    unselectedLabelStyle: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                    ),
                    indicatorSize: TabBarIndicatorSize.tab,
                    dividerColor: Colors.transparent,
                    padding: const EdgeInsets.all(4),
                    tabs: const [
                      Tab(text: 'Calendar'),
                      Tab(text: 'Notes'),
                      Tab(text: 'Dates'),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              // Tab Content
              Expanded(
                child: TabBarView(
                  controller: _tabController,
                  physics: const BouncingScrollPhysics(),
                  children: [
                    _CalendarTab(
                      userId: user.uid,
                      initialSelectedDay: _selectedDay,
                      onDaySelected: (selectedDay) {
                        _selectedDay = selectedDay;
                      },
                      firestoreService: _firestoreService,
                    ),
                    _NotesTab(
                      userId: user.uid,
                      firestoreService: _firestoreService,
                    ),
                    _DatesTab(
                      userId: user.uid,
                      firestoreService: _firestoreService,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      floatingActionButton: RepaintBoundary(
        child: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [Colors.blueAccent, Colors.blue.shade600],
            ),
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.blueAccent.withValues(alpha: 0.1),
                blurRadius: 12,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: FloatingActionButton(
            onPressed: () {
              if (_tabController.index == 0) {
                _showAddDateDialog(
                  context,
                  user.uid,
                  _firestoreService,
                  preSelectedDate: _selectedDay,
                );
              } else if (_tabController.index == 1) {
                _showAddNoteDialog(
                  context,
                  user.uid,
                  _firestoreService,
                );
              } else {
                _showAddDateDialog(
                  context,
                  user.uid,
                  _firestoreService,
                  preSelectedDate: _selectedDay,
                );
              }
            },
            backgroundColor: Colors.transparent,
            elevation: 0,
            child: const Icon(Icons.add, size: 28, color: Colors.white),
          ),
        ),
      ),
    );
  }
}

// ─── Top-level Dialog & Notification Helpers ───────────────────────────────

void _showAddNoteDialog(
  BuildContext context,
  String userId,
  FirestoreService firestoreService, {
  NoteModel? noteToEdit,
}) {
  Navigator.push(
    context,
    AppRouter.slideUp(
      _NoteEditor(
        userId: userId,
        noteToEdit: noteToEdit,
        firestoreService: firestoreService,
      ),
    ),
  );
}

void _showAddDateDialog(
  BuildContext context,
  String userId,
  FirestoreService firestoreService, {
  DateTime? preSelectedDate,
}) {
  final titleController = TextEditingController();
  
  // Convert UTC preSelectedDate from TableCalendar to local DateTime
  DateTime initialDate = DateTime.now();
  if (preSelectedDate != null) {
    initialDate = DateTime(preSelectedDate.year, preSelectedDate.month, preSelectedDate.day);
  }
  
  DateTime selectedDate = initialDate;
  String selectedType = 'Birthday';

  final List<Map<String, dynamic>> types = [
    {
      'name': 'Birthday',
      'icon': Icons.cake_rounded,
      'color': Colors.pink.shade400,
      'gradient': [Colors.pink.shade300, Colors.pink.shade600],
    },
    {
      'name': 'Anniversary',
      'icon': Icons.favorite_rounded,
      'color': Colors.purple.shade400,
      'gradient': [Colors.purple.shade300, Colors.purple.shade600],
    },
    {
      'name': 'Other',
      'icon': Icons.event_note_rounded,
      'color': Colors.teal.shade400,
      'gradient': [Colors.teal.shade300, Colors.teal.shade600],
    },
  ];

  showGeneralDialog(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Dismiss',
    barrierColor: Colors.black.withValues(alpha: 0.55),
    transitionDuration: Duration(milliseconds: 350),
    pageBuilder: (context, animation, secondaryAnimation) {
      return StatefulBuilder(
        builder: (context, setDialogState) {
          final selectedTypeData = types.firstWhere(
            (t) => t['name'] == selectedType,
            orElse: () => types[0],
          );
          final activeColor = selectedTypeData['color'] as Color;
          final activeGradient = selectedTypeData['gradient'] as List<Color>;

          return Dialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(28),
            ),
            elevation: 16,
            backgroundColor: Colors.transparent,
            child: Container(
              constraints: BoxConstraints(maxWidth: 420),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(28),
                color: Theme.of(context).cardColor,
                border: Border.all(
                  color: (Theme.of(context).brightness == Brightness.dark
                      ? Colors.white.withValues(alpha: 0.08)
                      : Colors.black.withValues(alpha: 0.08)),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.3),
                    blurRadius: 24,
                    offset: Offset(0, 12),
                  ),
                ],
              ),
              padding: EdgeInsets.all(24),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Dynamic Header
                    Row(
                      children: [
                        AnimatedContainer(
                          duration: Duration(milliseconds: 300),
                          padding: EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: activeColor.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(16),
                            boxShadow: [
                              BoxShadow(
                                color: activeColor.withValues(alpha: 0.1),
                                blurRadius: 8,
                                offset: Offset(0, 4),
                              ),
                            ],
                          ),
                          child: Icon(
                            selectedTypeData['icon'] as IconData,
                            color: activeColor,
                            size: 28,
                          ),
                        ),
                        SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Add Important Date',
                                style: TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.bold,
                                  color: (Theme.of(context).brightness == Brightness.dark
                                      ? Colors.white
                                      : Colors.black87),
                                ),
                              ),
                              SizedBox(height: 2),
                              Text(
                                'Save annual events & reminders',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: (Theme.of(context).brightness == Brightness.dark
                                      ? Colors.white54
                                      : Colors.black54),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: 24),

                    // Title Field
                    TextField(
                      controller: titleController,
                      textCapitalization: TextCapitalization.sentences,
                      style: TextStyle(
                        color: (Theme.of(context).brightness == Brightness.dark
                            ? Colors.white
                            : Colors.black87),
                        fontSize: 16,
                      ),
                      decoration: InputDecoration(
                        labelText: 'Event Title',
                        labelStyle: TextStyle(
                          color: (Theme.of(context).brightness == Brightness.dark
                              ? Colors.white70
                              : Colors.black54),
                        ),
                        hintText: 'e.g. Mom\'s Birthday',
                        hintStyle: TextStyle(
                          color: (Theme.of(context).brightness == Brightness.dark
                              ? Colors.white30
                              : Colors.black38),
                        ),
                        prefixIcon: Icon(
                          Icons.bookmark_outline_rounded,
                          color: activeColor,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide(
                            color: (Theme.of(context).brightness == Brightness.dark
                                ? Colors.white12
                                : Colors.black12),
                          ),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide(
                            color: (Theme.of(context).brightness == Brightness.dark
                                ? Colors.white12
                                : Colors.black12),
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide(
                            color: activeColor,
                            width: 2,
                          ),
                        ),
                        filled: true,
                        fillColor: (Theme.of(context).brightness == Brightness.dark
                            ? Colors.white
                            : Colors.black87).withValues(alpha: 0.04),
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 16,
                        ),
                      ),
                      autofocus: true,
                    ),
                    SizedBox(height: 20),

                    // Type Selection Title
                    Text(
                      'Event Type',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: (Theme.of(context).brightness == Brightness.dark
                            ? Colors.white70
                            : Colors.black87),
                      ),
                    ),
                    SizedBox(height: 10),

                    // Pill-style type selector
                    Row(
                      children: types.map((type) {
                        final isSelected = selectedType == type['name'];
                        final typeColor = type['color'] as Color;
                        final typeIcon = type['icon'] as IconData;
                        final typeName = type['name'] as String;

                        return Expanded(
                          child: GestureDetector(
                            onTap: () {
                              setDialogState(() {
                                selectedType = typeName;
                              });
                            },
                            child: AnimatedContainer(
                              duration: Duration(milliseconds: 250),
                              margin: EdgeInsets.symmetric(horizontal: 4),
                              padding: EdgeInsets.symmetric(vertical: 12),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? typeColor.withValues(alpha: 0.12)
                                    : (Theme.of(context).brightness == Brightness.dark
                                        ? Colors.white
                                        : Colors.black87).withValues(alpha: 0.04),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: isSelected ? typeColor : Colors.transparent,
                                  width: 1.5,
                                ),
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    typeIcon,
                                    color: isSelected
                                        ? typeColor
                                        : (Theme.of(context).brightness == Brightness.dark
                                            ? Colors.white54
                                            : Colors.black54),
                                    size: 24,
                                  ),
                                  SizedBox(height: 6),
                                  Text(
                                    typeName,
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                                      color: isSelected
                                          ? typeColor
                                          : (Theme.of(context).brightness == Brightness.dark
                                              ? Colors.white54
                                              : Colors.black54),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    SizedBox(height: 20),

                    // Date Picker Card
                    InkWell(
                      onTap: () async {
                        final date = await showDatePicker(
                          context: context,
                          initialDate: selectedDate,
                          firstDate: DateTime(1900),
                          lastDate: DateTime(2100),
                          builder: (context, child) {
                            return Theme(
                              data: Theme.of(context).copyWith(
                                colorScheme: Theme.of(context).colorScheme.copyWith(
                                  primary: activeColor,
                                  onPrimary: Colors.white,
                                  onSurface: (Theme.of(context).brightness == Brightness.dark
                                      ? Colors.white
                                      : Colors.black87),
                                ),
                                textButtonTheme: TextButtonThemeData(
                                  style: TextButton.styleFrom(
                                    foregroundColor: activeColor,
                                  ),
                                ),
                              ),
                              child: child!,
                            );
                          },
                        );
                        if (date != null) {
                          setDialogState(() => selectedDate = date);
                        }
                      },
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        padding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                        decoration: BoxDecoration(
                          color: (Theme.of(context).brightness == Brightness.dark
                              ? Colors.white
                              : Colors.black87).withValues(alpha: 0.04),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: (Theme.of(context).brightness == Brightness.dark
                                ? Colors.white.withValues(alpha: 0.08)
                                : Colors.black.withValues(alpha: 0.08)),
                          ),
                        ),
                        child: Row(
                          children: [
                            AnimatedContainer(
                              duration: Duration(milliseconds: 300),
                              padding: EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: activeColor.withValues(alpha: 0.1),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                Icons.calendar_today_rounded,
                                color: activeColor,
                                size: 20,
                              ),
                            ),
                            SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Event Date',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: (Theme.of(context).brightness == Brightness.dark
                                          ? Colors.white54
                                          : Colors.black54),
                                    ),
                                  ),
                                  SizedBox(height: 2),
                                  Text(
                                    DateFormat('EEEE, MMMM d, y').format(selectedDate),
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.bold,
                                      color: (Theme.of(context).brightness == Brightness.dark
                                          ? Colors.white
                                          : Colors.black87),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Icon(
                              Icons.arrow_forward_ios_rounded,
                              size: 14,
                              color: (Theme.of(context).brightness == Brightness.dark
                                  ? Colors.white30
                                  : Colors.black38),
                            ),
                          ],
                        ),
                      ),
                    ),
                    SizedBox(height: 28),

                    // Action Buttons
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => Navigator.pop(context),
                            style: OutlinedButton.styleFrom(
                              padding: EdgeInsets.symmetric(vertical: 16),
                              side: BorderSide(
                                color: (Theme.of(context).brightness == Brightness.dark
                                    ? Colors.white12
                                    : Colors.black12),
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                            child: Text(
                              'Cancel',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: (Theme.of(context).brightness == Brightness.dark
                                    ? Colors.white70
                                    : Colors.black54),
                              ),
                            ),
                          ),
                        ),
                        SizedBox(width: 12),
                        Expanded(
                          child: AnimatedContainer(
                            duration: Duration(milliseconds: 300),
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: activeGradient,
                              ),
                              borderRadius: BorderRadius.circular(16),
                              boxShadow: [
                                BoxShadow(
                                  color: activeColor.withValues(alpha: 0.35),
                                  blurRadius: 10,
                                  offset: Offset(0, 4),
                                ),
                              ],
                            ),
                            child: ElevatedButton(
                              onPressed: () async {
                                if (titleController.text.trim().isEmpty) return;

                                final dateModel = ImportantDateModel(
                                  id: '',
                                  title: titleController.text.trim(),
                                  date: selectedDate,
                                  type: selectedType,
                                );
                                final docId = await firestoreService
                                    .addImportantDate(userId, dateModel);

                                // Schedule notifications
                                await NotificationService().scheduleImportantDateNotifications(
                                  ImportantDateModel(
                                    id: docId,
                                    title: dateModel.title,
                                    date: dateModel.date,
                                    type: dateModel.type,
                                  ),
                                );

                                if (context.mounted) Navigator.pop(context);
                              },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.transparent,
                                shadowColor: Colors.transparent,
                                padding: EdgeInsets.symmetric(vertical: 16),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                              ),
                              child: Text(
                                'Add Event',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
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
          );
        },
      );
    },
    transitionBuilder: (context, animation, secondaryAnimation, child) {
      final scale = Tween<double>(begin: 0.85, end: 1.0).animate(
        CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutBack,
        ),
      );
      final opacity = Tween<double>(begin: 0.0, end: 1.0).animate(
        CurvedAnimation(
          parent: animation,
          curve: Curves.easeInOut,
        ),
      );
      return ScaleTransition(
        scale: scale,
        child: FadeTransition(
          opacity: opacity,
          child: child,
        ),
      );
    },
  );
}

// ─── Stateful Calendar Tab ──────────────────────────────────────────────────

class _CalendarTab extends StatefulWidget {
  final String userId;
  final DateTime initialSelectedDay;
  final ValueChanged<DateTime> onDaySelected;
  final FirestoreService firestoreService;

  const _CalendarTab({
    required this.userId,
    required this.initialSelectedDay,
    required this.onDaySelected,
    required this.firestoreService,
  });

  @override
  State<_CalendarTab> createState() => _CalendarTabState();
}

class _CalendarTabState extends State<_CalendarTab>
    with AutomaticKeepAliveClientMixin {
  late Stream<List<ImportantDateModel>> _importantDatesStream;
  late DateTime _focusedDay;
  late DateTime _selectedDay;
  late CalendarFormat _calendarFormat;

  @override
  void initState() {
    super.initState();
    _importantDatesStream = widget.firestoreService.getImportantDates(widget.userId);
    _selectedDay = widget.initialSelectedDay;
    _focusedDay = widget.initialSelectedDay;
    _calendarFormat = CalendarFormat.month;
  }

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);

    return StreamBuilder<List<ImportantDateModel>>(
      stream: _importantDatesStream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: EdgeInsets.all(16.0),
              child: Text(
                'Error loading calendar events: ${snapshot.error}',
                style: TextStyle(color: Colors.redAccent),
                textAlign: TextAlign.center,
              ),
            ),
          );
        }

        if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
          return const SkeletonFilesList(itemCount: 5);
        }

        final dates = snapshot.data ?? [];

        // Group dates by MM-DD key
        final Map<String, List<ImportantDateModel>> eventsMap = {};
        for (final d in dates) {
          final key = '${d.date.month}-${d.date.day}';
          eventsMap.putIfAbsent(key, () => []).add(d);
        }

        // Filter important dates for the selected day (recurring yearly)
        final selectedDates = dates.where((d) {
          return d.date.month == _selectedDay.month &&
              d.date.day == _selectedDay.day;
        }).toList();

        // Sort by title
        selectedDates.sort((a, b) => a.title.compareTo(b.title));

        return CustomScrollView(
          physics: const BouncingScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(
              child: Column(
                children: [
                  // Calendar Widget
                  RepaintBoundary(
                    child: Container(
                      margin: EdgeInsets.symmetric(horizontal: 16),
                      decoration: BoxDecoration(
                        color: Theme.of(context).cardColor,
                        borderRadius: BorderRadius.circular(24),
                        boxShadow: [
                          BoxShadow(
                            color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.1),
                            blurRadius: 12,
                            offset: Offset(0, 4),
                          ),
                        ],
                      ),
                      child: TableCalendar<ImportantDateModel>(
                      firstDay: DateTime.utc(2020, 1, 1),
                      lastDay: DateTime.utc(2030, 12, 31),
                      focusedDay: _focusedDay,
                      calendarFormat: _calendarFormat,
                      availableCalendarFormats: const {
                        CalendarFormat.month: 'Month',
                        CalendarFormat.twoWeeks: '2 Weeks',
                        CalendarFormat.week: 'Week',
                      },
                      selectedDayPredicate: (day) {
                        return isSameDay(_selectedDay, day);
                      },
                      onDaySelected: (selectedDay, focusedDay) {
                        setState(() {
                          _selectedDay = selectedDay;
                          _focusedDay = focusedDay;
                        });
                        widget.onDaySelected(selectedDay);
                      },
                      onFormatChanged: (format) {
                        if (_calendarFormat != format) {
                          setState(() {
                            _calendarFormat = format;
                          });
                        }
                      },
                      onPageChanged: (focusedDay) {
                        setState(() {
                          _focusedDay = focusedDay;
                        });
                      },
                      eventLoader: (day) {
                        final key = '${day.month}-${day.day}';
                        return eventsMap[key] ?? [];
                      },
                      calendarStyle: CalendarStyle(
                        defaultTextStyle: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87)),
                        weekendTextStyle: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white60 : Colors.black54)),
                        outsideTextStyle: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white30 : Colors.black26)),
                        markersMaxCount: 4,
                        markerDecoration: BoxDecoration(
                          color: Colors.blueAccent,
                          shape: BoxShape.circle,
                        ),
                        selectedDecoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [Colors.blueAccent, Colors.blue.shade600],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: Colors.blue.withValues(alpha: 0.1),
                              blurRadius: 8,
                              offset: Offset(0, 4),
                            ),
                          ],
                        ),
                        todayDecoration: BoxDecoration(
                          color: Colors.blue.withValues(alpha: 0.1),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.blueAccent,
                            width: 1.5,
                          ),
                        ),
                        todayTextStyle: TextStyle(
                          color: Colors.blueAccent,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      daysOfWeekStyle: DaysOfWeekStyle(
                        weekdayStyle: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87)),
                        weekendStyle: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white60 : Colors.black54)),
                      ),
                      headerStyle: HeaderStyle(
                        titleTextStyle: TextStyle(
                          color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                        formatButtonVisible: true,
                        titleCentered: true,
                        formatButtonTextStyle: TextStyle(
                          color: Colors.blueAccent,
                          fontWeight: FontWeight.bold,
                        ),
                        formatButtonDecoration: BoxDecoration(
                          color: Colors.transparent,
                          border: Border.fromBorderSide(
                            BorderSide(color: Colors.blueAccent),
                          ),
                          borderRadius: BorderRadius.all(Radius.circular(12.0)),
                        ),
                        leftChevronIcon: Icon(
                          Icons.chevron_left,
                          color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                        ),
                        rightChevronIcon: Icon(
                          Icons.chevron_right,
                          color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                  // Header for List
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 20),
                    child: Row(
                      children: [
                        Text(
                          DateFormat('EEEE, MMMM d').format(_selectedDay),
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                          ),
                        ),
                        Spacer(),
                        if (selectedDates.isNotEmpty)
                          Container(
                            padding: EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.blue.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              '${selectedDates.length} Dates',
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.blue.shade800,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  SizedBox(height: 8),
                ],
              ),
            ),
            if (selectedDates.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.event_note_rounded,
                        size: 64,
                        color: (Theme.of(context).brightness == Brightness.dark ? Colors.white12 : Colors.black12),
                      ),
                      SizedBox(height: 16),
                      Text(
                        'No important dates for this day',
                        style: TextStyle(
                          color: (Theme.of(context).brightness == Brightness.dark ? Colors.white60 : Colors.black54),
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      SizedBox(height: 8),
                      Text(
                        'Tap + to add one',
                        style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white30 : Colors.black26), fontSize: 14),
                      ),
                      SizedBox(height: 50),
                    ],
                  ),
                ),
              )
            else
              SliverPadding(
                padding: EdgeInsets.fromLTRB(16, 8, 16, 80),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate((context, index) {
                    final dateItem = selectedDates[index];
                    final isBirthday = dateItem.type == 'Birthday';
                    final isAnniversary = dateItem.type == 'Anniversary';

                    IconData icon;
                    Color iconColor;

                    if (isBirthday) {
                      icon = Icons.cake;
                      iconColor = Colors.blue;
                    } else if (isAnniversary) {
                      icon = Icons.favorite;
                      iconColor = Colors.blueAccent;
                    } else {
                      icon = Icons.event;
                      iconColor = Colors.lightBlue;
                    }

                    return RepaintBoundary(
                      child: Dismissible(
                        key: Key(dateItem.id),
                        direction: DismissDirection.endToStart,
                        background: Container(
                          margin: EdgeInsets.only(bottom: 12),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [Colors.red.shade400, Colors.red.shade600],
                            ),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          alignment: Alignment.centerRight,
                          padding: EdgeInsets.only(right: 24),
                          child: Icon(
                            Icons.delete_sweep,
                            color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                            size: 32,
                          ),
                        ),
                        onDismissed: (direction) {
                          widget.firestoreService.deleteImportantDate(widget.userId, dateItem.id);
                          NotificationService().cancelImportantDateNotifications(dateItem.id);
                          EnhancedDialog.showSuccessSnackbar(context, 'Important date deleted');
                        },
                        child: Container(
                          margin: EdgeInsets.only(bottom: 12),
                          decoration: BoxDecoration(
                            color: Theme.of(context).cardColor,
                            borderRadius: BorderRadius.circular(20),
                            boxShadow: [
                              BoxShadow(
                                color: iconColor.withValues(alpha: 0.1),
                                blurRadius: 12,
                                offset: Offset(0, 4),
                              ),
                            ],
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(20),
                            child: Container(
                              decoration: BoxDecoration(
                                border: Border(
                                    left: BorderSide(color: iconColor, width: 4)),
                              ),
                              child: ListTile(
                                contentPadding: EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 8,
                                ),
                                leading: Container(
                                  padding: EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: [
                                        iconColor.withValues(alpha: 0.8),
                                        iconColor,
                                      ],
                                    ),
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  child: Icon(
                                    icon,
                                    color: Theme.of(context).cardColor,
                                    size: 24,
                                  ),
                                ),
                                title: Text(
                                  dateItem.title,
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 16,
                                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                                  ),
                                ),
                                subtitle: Text(
                                  dateItem.type,
                                  style: TextStyle(
                                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white60 : Colors.black54),
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                trailing: Text(
                                  DateFormat('MMMM d, y').format(dateItem.date),
                                  style: TextStyle(
                                    color: Colors.blueGrey,
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }, childCount: selectedDates.length),
                ),
              ),
          ],
        );
      },
    );
  }
}

// ─── Stateful Notes Tab ─────────────────────────────────────────────────────

class _NotesTab extends StatefulWidget {
  final String userId;
  final FirestoreService firestoreService;

  const _NotesTab({
    required this.userId,
    required this.firestoreService,
  });

  @override
  State<_NotesTab> createState() => _NotesTabState();
}

class _NotesTabState extends State<_NotesTab>
    with AutomaticKeepAliveClientMixin {
  late Stream<List<NoteModel>> _notesStream;
  String _searchQuery = '';
  String? _selectedTag;
  bool _showArchived = false;
  final TextEditingController _searchController = TextEditingController();
  final Map<String, List<DrawingStroke>> _drawingStrokesCache = {};

  @override
  void initState() {
    super.initState();
    _loadNotes();
  }

  void _loadNotes() {
    _notesStream = widget.firestoreService.getNotes(widget.userId, isArchived: _showArchived);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  bool get wantKeepAlive => true;

  bool _isDarkColor(Color color) {
    return ThemeData.estimateBrightnessForColor(color) == Brightness.dark;
  }

  Future<void> _confirmDeleteNote(
    BuildContext context,
    String userId,
    NoteModel note,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text('Delete Note?'),
        content: Text('This action cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('Cancel'),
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

    if (confirmed == true) {
      await widget.firestoreService.deleteNote(userId, note.id);
    }
  }

  void _showNoteOptions(BuildContext context, String userId, NoteModel note) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: Color(note.color),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white10 : Colors.black12)),
                  ),
                  child: Icon(
                    Icons.note_alt_rounded,
                    color: _isDarkColor(Color(note.color))
                        ? Colors.white
                        : const Color(0xFF334155),
                  ),
                ),
                SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        note.title.isEmpty ? 'Untitled Note' : note.title,
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        'Last edited ${DateFormat('MMM d, h:mm a').format(note.dateAdded)}',
                        style: TextStyle(
                          fontSize: 12,
                          color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : Colors.black45),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            SizedBox(height: 24),
            ListTile(
              leading: Icon(
                note.isPinned ? Icons.push_pin_outlined : Icons.push_pin_rounded,
                color: Colors.amber,
              ),
              title: Text(note.isPinned ? 'Unpin Note' : 'Pin Note to Top'),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              onTap: () {
                widget.firestoreService.toggleNotePin(
                  userId,
                  note.id,
                  note.isPinned,
                );
                Navigator.pop(context);
                EnhancedDialog.showSuccessSnackbar(
                  context,
                  note.isPinned ? 'Note unpinned' : 'Note pinned to top',
                );
              },
            ),
            ListTile(
              leading: Icon(
                note.isArchived ? Icons.unarchive_outlined : Icons.archive_outlined,
                color: Colors.blueAccent,
              ),
              title: Text(note.isArchived ? 'Unarchive' : 'Archive Note'),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              onTap: () {
                widget.firestoreService.toggleNoteArchive(
                  userId,
                  note.id,
                  note.isArchived,
                );
                Navigator.pop(context);
                EnhancedDialog.showSuccessSnackbar(
                  context,
                  note.isArchived ? 'Note unarchived' : 'Note archived',
                );
              },
            ),
            ListTile(
              leading: Icon(Icons.delete_outline, color: Colors.redAccent),
              title: Text(
                'Delete Note',
                style: TextStyle(color: Colors.redAccent),
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              onTap: () {
                Navigator.pop(context);
                _confirmDeleteNote(context, userId, note);
              },
            ),
            SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  Widget _buildNoteCardContent(String content, Color textColor, Color subTextColor) {
    if (!content.contains('- [ ] ') && !content.contains('- [x] ') && !content.contains('- [X] ')) {
      return Text(
        content,
        style: TextStyle(
          fontSize: 13,
          height: 1.55,
          color: textColor.withValues(alpha: 0.82),
        ),
        maxLines: 9,
        overflow: TextOverflow.ellipsis,
      );
    }

    final lines = content.split('\n').take(6).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: lines.map((line) {
        if (line.startsWith('- [ ] ')) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 2.5),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.check_box_outline_blank_rounded,
                  size: 13.5,
                  color: subTextColor,
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    line.substring(6),
                    style: TextStyle(
                      fontSize: 12.5,
                      color: textColor.withValues(alpha: 0.85),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          );
        } else if (line.startsWith('- [x] ') || line.startsWith('- [X] ')) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 2.5),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.check_box_rounded,
                  size: 13.5,
                  color: Color(0xFF10B981),
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    line.substring(6),
                    style: TextStyle(
                      fontSize: 12.5,
                      color: subTextColor,
                      decoration: TextDecoration.lineThrough,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          );
        }
        return Text(
          line,
          style: TextStyle(
            fontSize: 12.5,
            color: textColor.withValues(alpha: 0.82),
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        );
      }).toList(),
    );
  }

  Widget _buildNoteCard(BuildContext context, String userId, NoteModel note) {
    final Color cardBg = Color(note.color);
    final bool isArtTheme = note.theme != null && note.theme!.isNotEmpty;
    final bool dark = isArtTheme
        ? (note.theme != 'golden')
        : _isDarkColor(cardBg);
    final isScreenDark = Theme.of(context).brightness == Brightness.dark;
    final Color textColor = dark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final Color subTextColor = dark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final Color borderColor = dark
        ? Colors.white.withValues(alpha: 0.12)
        : (isScreenDark ? Colors.white.withValues(alpha: 0.10) : const Color(0xFFE2E8F0));

    // Word count badge
    final int wordCount = note.content.trim().isEmpty
        ? 0
        : note.content.trim().split(RegExp(r'\s+')).length;

    // Cache deserialized strokes to avoid expensive JSON decoding on scroll/build
    List<DrawingStroke>? cachedStrokes;
    if (note.drawingData != null && note.drawingData!.isNotEmpty) {
      final cacheKey = '${note.id}_${note.drawingData.hashCode}';
      cachedStrokes = _drawingStrokesCache.putIfAbsent(
        cacheKey,
        () => deserializeStrokes(note.drawingData),
      );
    }

    return RepaintBoundary(
      child: GestureDetector(
        onTap: () => _showAddNoteDialog(context, userId, widget.firestoreService, noteToEdit: note),
        onLongPress: () => _showNoteOptions(context, userId, note),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          margin: const EdgeInsets.only(bottom: 10),
          decoration: BoxDecoration(
            color: isArtTheme ? Colors.transparent : cardBg,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: note.isPinned ? Colors.amber.withValues(alpha: 0.7) : borderColor,
              width: note.isPinned ? 1.8 : 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: note.isPinned
                    ? Colors.amber.withValues(alpha: 0.20)
                    : (dark ? Colors.black.withValues(alpha: 0.25) : const Color(0x0A0F172A)),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: Stack(
              children: [
                // Art theme background layer
                if (isArtTheme)
                  Positioned.fill(
                    child: CustomPaint(
                      painter: NoteThemePainter(theme: note.theme),
                    ),
                  ),
                // Background pattern layer
                if (note.pattern != 0)
                  Positioned.fill(
                    child: CustomPaint(
                      painter: NoteBackgroundPainter(
                        pattern: note.pattern,
                        lineColor: textColor,
                      ),
                    ),
                  ),
                // Drawing preview layer
                if (cachedStrokes != null && cachedStrokes.isNotEmpty)
                  Positioned.fill(
                    child: CustomPaint(
                      painter: NoteDrawingPainter(
                        strokes: cachedStrokes,
                        scaleToFit: true,
                      ),
                    ),
                  ),
              // Pinned indicator badge
              if (note.isPinned)
                Positioned(
                  top: 8,
                  right: 8,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: Colors.amber.withValues(alpha: 0.25),
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.amber.withValues(alpha: 0.6), width: 1),
                    ),
                    child: const Icon(Icons.push_pin_rounded, size: 12, color: Colors.amberAccent),
                  ),
                ),
              // Content
              Padding(
                padding: EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (note.title.isNotEmpty)
                      Padding(
                        padding: EdgeInsets.only(bottom: 8, right: note.isPinned ? 20 : 0),
                        child: Text(
                          note.title,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            height: 1.25,
                            color: textColor,
                            letterSpacing: -0.3,
                          ),
                        ),
                      ),
                    if (note.content.isNotEmpty)
                      _buildNoteCardContent(note.content, textColor, subTextColor),
                    if (note.tags.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Wrap(
                          spacing: 4,
                          runSpacing: 4,
                          children: note.tags.map((tag) => Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: textColor.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              tag.startsWith('#') ? tag : '#$tag',
                              style: TextStyle(
                                fontSize: 9.5,
                                color: subTextColor,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          )).toList(),
                        ),
                      ),
                    SizedBox(height: 14),
                    Row(
                      children: [
                        // Pattern indicator dot
                        if (note.pattern != 0)
                          Container(
                            margin: EdgeInsets.only(right: 6),
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: subTextColor.withValues(alpha: 0.5),
                            ),
                          ),
                        Text(
                          DateFormat('MMM d').format(note.dateAdded),
                          style: TextStyle(fontSize: 10.5, color: subTextColor),
                        ),
                        Spacer(),
                        if (wordCount > 0)
                          Text(
                            '$wordCount w',
                            style: TextStyle(
                              fontSize: 10,
                              color: subTextColor.withValues(alpha: 0.6),
                              letterSpacing: 0.3,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

  @override
  Widget build(BuildContext context) {
    super.build(context);

    return StreamBuilder<List<NoteModel>>(
      stream: _notesStream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: EdgeInsets.all(16.0),
              child: Text(
                'Error loading notes: ${snapshot.error}',
                style: TextStyle(color: Colors.redAccent),
                textAlign: TextAlign.center,
              ),
            ),
          );
        }

        if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
          return const SkeletonNotesView(itemCount: 6);
        }
        if (!snapshot.hasData || snapshot.data!.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  _showArchived ? Icons.inventory_2_outlined : Icons.lightbulb_outline,
                  size: 64,
                  color: _showArchived
                      ? Colors.blueAccent.withValues(alpha: 0.3)
                      : Colors.orange.withValues(alpha: 0.1),
                ),
                const SizedBox(height: 16),
                Text(
                  _showArchived ? 'No Archived Notes' : 'No Notes Saved Yet',
                  style: TextStyle(
                    fontSize: 18,
                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white60 : Colors.black54),
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _showArchived
                      ? 'Notes you archive will appear here safely.'
                      : 'Tap + to add a new note',
                  style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white60 : Colors.black54)),
                ),
                if (_showArchived) ...[
                  const SizedBox(height: 14),
                  ElevatedButton.icon(
                    onPressed: () {
                      setState(() {
                        _showArchived = false;
                        _loadNotes();
                      });
                    },
                    icon: const Icon(Icons.arrow_back_rounded, size: 16),
                    label: const Text('View Active Notes'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF2563EB),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ],
              ],
            ),
          );
        }

        final allNotes = snapshot.data!;

        // Collect all unique tags for filter chips (ignoring empty tags)
        final Set<String> allTagsSet = {};
        for (final n in allNotes) {
          for (final t in n.tags) {
            if (t.trim().isNotEmpty) {
              allTagsSet.add(t.trim());
            }
          }
        }
        final List<String> availableTags = allTagsSet.toList();

        // Apply search & tag filter
        final filteredNotes = allNotes.where((n) {
          if (_selectedTag != null && !n.tags.contains(_selectedTag)) {
            return false;
          }
          if (_searchQuery.isNotEmpty) {
            final q = _searchQuery.toLowerCase();
            final matchTitle = n.title.toLowerCase().contains(q);
            final matchContent = n.content.toLowerCase().contains(q);
            final matchTags = n.tags.any((t) => t.toLowerCase().contains(q));
            return matchTitle || matchContent || matchTags;
          }
          return true;
        }).toList();

        return Column(
          children: [
            // Search Bar & Archive Toggle Header
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        color: (Theme.of(context).brightness == Brightness.dark
                            ? const Color(0xFF1C1F28)
                            : Colors.white),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: (Theme.of(context).brightness == Brightness.dark
                              ? Colors.white10
                              : const Color(0xFFE2E8F0)),
                          width: 1.2,
                        ),
                      ),
                      child: TextField(
                        controller: _searchController,
                        onChanged: (val) => setState(() => _searchQuery = val.trim()),
                        style: const TextStyle(fontSize: 14),
                        decoration: InputDecoration(
                          hintText: _showArchived ? 'Search archived notes…' : 'Search notes & tags...',
                          hintStyle: TextStyle(
                            fontSize: 13,
                            color: (Theme.of(context).brightness == Brightness.dark
                                ? Colors.white38
                                : const Color(0xFF94A3B8)),
                          ),
                          prefixIcon: const Icon(Icons.search_rounded, size: 20),
                          suffixIcon: _searchQuery.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Icons.clear_rounded, size: 18),
                                  onPressed: () {
                                    _searchController.clear();
                                    setState(() => _searchQuery = '');
                                  },
                                )
                              : null,
                          border: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  // Archive Toggle Button
                  Material(
                    color: _showArchived
                        ? const Color(0xFF2563EB)
                        : (Theme.of(context).brightness == Brightness.dark
                            ? const Color(0xFF1C1F28)
                            : Colors.white),
                    borderRadius: BorderRadius.circular(16),
                    child: InkWell(
                      onTap: () {
                        setState(() {
                          _showArchived = !_showArchived;
                          _loadNotes();
                        });
                      },
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: _showArchived
                                ? const Color(0xFF2563EB)
                                : (Theme.of(context).brightness == Brightness.dark
                                    ? Colors.white10
                                    : const Color(0xFFE2E8F0)),
                            width: 1.2,
                          ),
                        ),
                        child: Icon(
                          _showArchived ? Icons.inventory_2_rounded : Icons.archive_outlined,
                          size: 20,
                          color: _showArchived
                              ? Colors.white
                              : (Theme.of(context).brightness == Brightness.dark
                                  ? Colors.white70
                                  : const Color(0xFF334155)),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (_showArchived)
              Container(
                margin: const EdgeInsets.fromLTRB(12, 4, 12, 6),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFF2563EB).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFF2563EB).withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.archive_outlined, size: 16, color: Color(0xFF2563EB)),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Viewing Archived Notes',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF2563EB),
                        ),
                      ),
                    ),
                    InkWell(
                      onTap: () {
                        setState(() {
                          _showArchived = false;
                          _loadNotes();
                        });
                      },
                      child: const Text(
                        'Exit Archive',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF2563EB),
                          decoration: TextDecoration.underline,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            if (availableTags.isNotEmpty)
              SizedBox(
                height: 42,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  children: [
                    FilterChip(
                      selected: _selectedTag == null,
                      label: const Text('All'),
                      labelStyle: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: _selectedTag == null
                            ? Colors.white
                            : (Theme.of(context).brightness == Brightness.dark
                                ? Colors.white70
                                : const Color(0xFF334155)),
                      ),
                      backgroundColor: Theme.of(context).brightness == Brightness.dark
                          ? Colors.white.withValues(alpha: 0.05)
                          : const Color(0xFFF1F5F9),
                      side: BorderSide(
                        color: _selectedTag == null
                            ? Colors.transparent
                            : (Theme.of(context).brightness == Brightness.dark
                                ? Colors.white12
                                : const Color(0xFFE2E8F0)),
                      ),
                      selectedColor: const Color(0xFF2563EB),
                      onSelected: (_) => setState(() => _selectedTag = null),
                    ),
                    const SizedBox(width: 6),
                    ...availableTags.map((tag) {
                      final isSel = _selectedTag == tag;
                      final isDark = Theme.of(context).brightness == Brightness.dark;
                      return Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: FilterChip(
                          selected: isSel,
                          label: Text(tag.startsWith('#') ? tag : '#$tag'),
                          labelStyle: TextStyle(
                            fontSize: 12,
                            fontWeight: isSel ? FontWeight.bold : FontWeight.w500,
                            color: isSel
                                ? Colors.white
                                : (isDark ? Colors.white70 : const Color(0xFF334155)),
                          ),
                          backgroundColor: isDark
                              ? Colors.white.withValues(alpha: 0.05)
                              : const Color(0xFFF1F5F9),
                          side: BorderSide(
                            color: isSel
                                ? Colors.transparent
                                : (isDark ? Colors.white12 : const Color(0xFFE2E8F0)),
                          ),
                          selectedColor: const Color(0xFF2563EB),
                          onSelected: (sel) =>
                              setState(() => _selectedTag = sel ? tag : null),
                        ),
                      );
                    }),
                  ],
                ),
              ),
            Expanded(
              child: filteredNotes.isEmpty
                  ? Center(
                      child: Text(
                        'No matching notes found',
                        style: TextStyle(
                          color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : Colors.black45),
                        ),
                      ),
                    )
                  : ListView.builder(
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(8, 8, 8, 80),
                      itemCount: (filteredNotes.length / 2).ceil(),
                      itemBuilder: (context, rowIndex) {
                        final int leftIndex = rowIndex * 2;
                        final int rightIndex = leftIndex + 1;
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: _buildNoteCard(context, widget.userId, filteredNotes[leftIndex]),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: rightIndex < filteredNotes.length
                                  ? _buildNoteCard(context, widget.userId, filteredNotes[rightIndex])
                                  : const SizedBox.shrink(),
                            ),
                          ],
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}

// ─── Stateful Dates Tab ─────────────────────────────────────────────────────

class _DatesTab extends StatefulWidget {
  final String userId;
  final FirestoreService firestoreService;

  const _DatesTab({
    required this.userId,
    required this.firestoreService,
  });

  @override
  State<_DatesTab> createState() => _DatesTabState();
}

class _DatesTabState extends State<_DatesTab>
    with AutomaticKeepAliveClientMixin {
  late Stream<List<ImportantDateModel>> _importantDatesStream;

  @override
  void initState() {
    super.initState();
    _importantDatesStream = widget.firestoreService.getImportantDates(widget.userId);
  }

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);

    return StreamBuilder<List<ImportantDateModel>>(
      stream: _importantDatesStream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: EdgeInsets.all(16.0),
              child: Text(
                'Error loading dates: ${snapshot.error}',
                style: TextStyle(color: Colors.redAccent),
                textAlign: TextAlign.center,
              ),
            ),
          );
        }

        if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
          return Center(child: CircularProgressIndicator());
        }
        if (!snapshot.hasData || snapshot.data!.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.event_busy_outlined,
                  size: 64,
                  color: Colors.blue.withValues(alpha: 0.1),
                ),
                SizedBox(height: 16),
                Text(
                  'No Important Dates',
                  style: TextStyle(
                    fontSize: 18,
                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white60 : Colors.black54),
                    fontWeight: FontWeight.w500,
                  ),
                ),
                SizedBox(height: 8),
                Text(
                  'Tap + to save a date',
                  style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white30 : Colors.black26), fontSize: 14),
                ),
              ],
            ),
          );
        }

        final dates = snapshot.data!;
        return ListView.builder(
          physics: const BouncingScrollPhysics(),
          padding: EdgeInsets.fromLTRB(16, 16, 16, 80),
          itemCount: dates.length,
          itemBuilder: (context, index) {
            final dateItem = dates[index];
            final isBirthday = dateItem.type == 'Birthday';
            final isAnniversary = dateItem.type == 'Anniversary';

            IconData icon;
            Color iconColor;

            if (isBirthday) {
              icon = Icons.cake;
              iconColor = Colors.blue;
            } else if (isAnniversary) {
              icon = Icons.favorite;
              iconColor = Colors.blueAccent;
            } else {
              icon = Icons.event;
              iconColor = Colors.lightBlue;
            }

            return RepaintBoundary(
              child: Dismissible(
              key: Key(dateItem.id),
              direction: DismissDirection.endToStart,
              background: Container(
                margin: EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Colors.red.shade400, Colors.red.shade600],
                  ),
                  borderRadius: BorderRadius.circular(20),
                ),
                alignment: Alignment.centerRight,
                padding: EdgeInsets.only(right: 24),
                child: Icon(
                  Icons.delete_sweep,
                  color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                  size: 32,
                ),
              ),
              onDismissed: (direction) {
                widget.firestoreService.deleteImportantDate(widget.userId, dateItem.id);
                NotificationService().cancelImportantDateNotifications(dateItem.id);
                EnhancedDialog.showSuccessSnackbar(context, 'Important date deleted');
              },
              child: Container(
                margin: EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: Theme.of(context).cardColor,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: iconColor.withValues(alpha: 0.1),
                      blurRadius: 12,
                      offset: Offset(0, 4),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    decoration: BoxDecoration(
                      border: Border(
                          left: BorderSide(color: iconColor, width: 4)),
                    ),
                    child: ListTile(
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      leading: Container(
                        padding: EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              iconColor.withValues(alpha: 0.8),
                              iconColor,
                            ],
                          ),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Icon(
                          icon,
                          color: Theme.of(context).cardColor,
                          size: 24,
                        ),
                      ),
                      title: Text(
                        dateItem.title,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                        ),
                      ),
                      subtitle: Text(
                        dateItem.type,
                        style: TextStyle(
                          color: (Theme.of(context).brightness == Brightness.dark ? Colors.white60 : Colors.black54),
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      trailing: Text(
                        DateFormat('MMMM d, y').format(dateItem.date),
                        style: TextStyle(
                          color: Colors.blueGrey,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
        );
      },
    );
  }
}

// ── Structured Checklist & Block Models ──────────────────────────────────────
enum NoteBlockType { text, checklist }

class NoteDocumentSnapshot {
  final String title;
  final String content;
  final List<DrawingStroke> strokes;
  final int focusedBlockIndex;
  final int cursorOffset;

  NoteDocumentSnapshot({
    required this.title,
    required this.content,
    required this.strokes,
    this.focusedBlockIndex = -1,
    this.cursorOffset = 0,
  });
}

class NoteBlock {
  final String id;
  NoteBlockType type;
  final TextEditingController textController;
  final FocusNode focusNode;
  final NoteChecklistGroup? checklistGroup;

  NoteBlock.text({
    required this.id,
    String initialText = '',
  })  : type = NoteBlockType.text,
        textController = TextEditingController(text: initialText),
        focusNode = FocusNode(),
        checklistGroup = null;

  NoteBlock.checklist({
    required this.id,
    required NoteChecklistGroup group,
  })  : type = NoteBlockType.checklist,
        textController = TextEditingController(),
        focusNode = FocusNode(),
        checklistGroup = group;

  void dispose() {
    textController.dispose();
    focusNode.dispose();
    checklistGroup?.dispose();
  }
}

class NoteChecklistItem {
  String text;
  bool isDone;
  final TextEditingController controller;

  NoteChecklistItem({
    required this.text,
    required this.isDone,
  }) : controller = TextEditingController(text: text);

  void dispose() {
    controller.dispose();
  }
}

class NoteChecklistGroup {
  final String id;
  final String title;
  final List<NoteChecklistItem> items;
  final TextEditingController inputController = TextEditingController();
  final FocusNode focusNode = FocusNode();
  final TextEditingController titleController;
  bool isEditing;

  NoteChecklistGroup({
    required this.id,
    required this.title,
    required this.items,
    this.isEditing = false,
  }) : titleController = TextEditingController(text: title);

  void dispose() {
    inputController.dispose();
    focusNode.dispose();
    titleController.dispose();
    for (final item in items) {
      item.dispose();
    }
  }
}

// Advanced Note Editor
class _NoteEditor extends StatefulWidget {
  final String userId;
  final NoteModel? noteToEdit;
  final FirestoreService firestoreService;

  const _NoteEditor({
    required this.userId,
    this.noteToEdit,
    required this.firestoreService,
  });

  @override
  State<_NoteEditor> createState() => _NoteEditorState();
}

class _NoteEditorState extends State<_NoteEditor>
    with SingleTickerProviderStateMixin {
  late TextEditingController _titleController;
  late int _selectedColor;
  late int _selectedPattern;
  late bool _isPinned;
  late List<String> _tags;
  String? _currentNoteId;
  DateTime? _dateAdded;
  bool _isSaving = false;
  bool _isSavingDb = false;
  bool _needsAnotherSave = false;
  bool _isExiting = false;
  Timer? _debounce;

  // ── Futuristic Drawing State ──
  bool _isDrawingMode = false;
  bool _isScrollEnabled = false;
  List<DrawingStroke> _strokes = [];
  List<ActiveShape> _placedShapes = [];
  int _brushColor = 0xFF00E5FF; // Default Cyan Glow
  double _brushWidth = 4.0;
  String _brushType = 'neon'; // neon, solid, highlight, eraser
  
  final List<_DrawingHistoryState> _undoHistory = [];
  final List<_DrawingHistoryState> _redoHistory = [];
  final GlobalKey _canvasKey = GlobalKey();
  String _selectedTheme = '';
  bool _toolbarVisible = true;
  ActiveShape? _activeShape;

  // ── Curated modern & cute palette (Pastel & Light + Sleek Dark) ───────────
  static final List<Map<String, dynamic>> _palette = [
    // Clean & Cute Pastel / Light Paper Colors
    {'color': 0xFFFFFFFF, 'label': 'White Paper'},
    {'color': 0xFFFFFDF5, 'label': 'Warm Cream'},
    {'color': 0xFFF0FDF4, 'label': 'Soft Mint'},
    {'color': 0xFFFDF2F8, 'label': 'Blush Pink'},
    {'color': 0xFFF0F9FF, 'label': 'Sky Blue'},
    {'color': 0xFFFAF5FF, 'label': 'Lavender'},
    {'color': 0xFFFFFBEB, 'label': 'Soft Amber'},
    {'color': 0xFFF8FAFC, 'label': 'Cool Slate'},
    // Sleek, Minimal Dark Colors
    {'color': 0xFF1C1C2E, 'label': 'Midnight'},
    {'color': 0xFF1A2233, 'label': 'Deep Navy'},
    {'color': 0xFF1E2A1E, 'label': 'Forest'},
    {'color': 0xFF2A1E1E, 'label': 'Mahogany'},
    {'color': 0xFF221E2A, 'label': 'Plum'},
    {'color': 0xFF18181B, 'label': 'Onyx'},
  ];

  // ── Pattern definitions ─────────────────────────────────────────────────
  static final List<Map<String, dynamic>> _patterns = [
    {'index': 0, 'icon': Icons.square_rounded, 'label': 'Solid'},
    {'index': 1, 'icon': Icons.grid_4x4, 'label': 'Grid'},
    {'index': 2, 'icon': Icons.scatter_plot_outlined, 'label': 'Dots'},
    {'index': 3, 'icon': Icons.format_align_left, 'label': 'Ruled'},
    {'index': 4, 'icon': Icons.device_hub, 'label': 'Circuit'},
  ];

  static final List<Map<String, dynamic>> _themes = [
    {'id': 'none', 'label': 'No Theme', 'icon': Icons.block},
    {'id': 'cyberpunk', 'label': 'Cyberpunk', 'icon': Icons.grid_3x3_rounded},
    {'id': 'aurora', 'label': 'Aurora', 'icon': Icons.lens_blur_rounded},
    {'id': 'golden', 'label': 'Golden Dunes', 'icon': Icons.waves_rounded},
    {'id': 'matrix', 'label': 'Matrix', 'icon': Icons.code_rounded},
    {'id': 'cosmos', 'label': 'Cosmos', 'icon': Icons.wb_twilight_rounded},
  ];

  final List<NoteBlock> _blocks = [];
  final List<NoteDocumentSnapshot> _undoStack = [];
  final List<NoteDocumentSnapshot> _redoStack = [];
  bool _isPerformingUndoRedo = false;
  Timer? _wordSnapshotDebounce;

  @override
  void initState() {
    super.initState();
    _titleController =
        TextEditingController(text: widget.noteToEdit?.title ?? '');
    _loadBlocksFromContent(widget.noteToEdit?.content ?? '');
    _selectedColor = widget.noteToEdit?.color ?? 0;
    _selectedPattern = widget.noteToEdit?.pattern ?? 0;
    _isPinned = widget.noteToEdit?.isPinned ?? false;
    _tags = List<String>.from(widget.noteToEdit?.tags ?? []);
    _currentNoteId = widget.noteToEdit?.id;
    _dateAdded = widget.noteToEdit?.dateAdded;
    _selectedTheme = widget.noteToEdit?.theme ?? '';
    final drawingDecoded = deserializeStrokesAndShapes(widget.noteToEdit?.drawingData);
    _strokes = drawingDecoded.strokes;
    _placedShapes = drawingDecoded.shapes;

    _titleController.addListener(() {
      _onTextChanged(newText: _titleController.text, blockIndex: -1);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.noteToEdit == null && _selectedColor == 0) {
      final isDark = Theme.of(context).brightness == Brightness.dark;
      _selectedColor = isDark ? 0xFF1C1C2E : 0xFFFFFFFF;
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _wordSnapshotDebounce?.cancel();
    _titleController.dispose();
    for (final b in _blocks) {
      b.dispose();
    }
    super.dispose();
  }

  void _loadBlocksFromContent(String fullContent) {
    for (final b in _blocks) {
      b.dispose();
    }
    _blocks.clear();

    if (fullContent.trim().isEmpty) {
      _addTextBlockInternal('');
      return;
    }

    final lines = fullContent.split('\n');
    List<String> currentTextLines = [];
    NoteChecklistGroup? currentGroup;

    void flushCurrentText() {
      if (currentTextLines.isNotEmpty) {
        final joined = currentTextLines.join('\n').trim();
        if (joined.isNotEmpty) {
          _addTextBlockInternal(joined);
        }
        currentTextLines = [];
      }
    }

    for (int i = 0; i < lines.length; i++) {
      final line = lines[i];
      final trimmed = line.trim();

      if (trimmed.startsWith('### Checklist:') ||
          trimmed.startsWith('### Tasks') ||
          trimmed.startsWith('### Checklist')) {
        flushCurrentText();
        String groupTitle = 'Checklist';
        if (trimmed.contains(':')) {
          groupTitle = trimmed.substring(trimmed.indexOf(':') + 1).trim();
        } else if (trimmed.startsWith('### ')) {
          groupTitle = trimmed.substring(4).trim();
        }
        currentGroup = NoteChecklistGroup(
          id: '${DateTime.now().millisecondsSinceEpoch}_$i',
          title: groupTitle.isEmpty ? 'Checklist' : groupTitle,
          items: [],
        );
        _blocks.add(NoteBlock.checklist(
          id: currentGroup.id,
          group: currentGroup,
        ));
      } else if (trimmed.startsWith('- [ ] ') ||
          trimmed.startsWith('- [x] ') ||
          trimmed.startsWith('- [X] ')) {
        flushCurrentText();
        final bool isDone =
            trimmed.startsWith('- [x] ') || trimmed.startsWith('- [X] ');
        final String itemText = trimmed.substring(6);
        if (currentGroup == null) {
          currentGroup = NoteChecklistGroup(
            id: '${DateTime.now().millisecondsSinceEpoch}_$i',
            title: 'Checklist Tasks',
            items: [],
          );
          _blocks.add(NoteBlock.checklist(
            id: currentGroup.id,
            group: currentGroup,
          ));
        }
        currentGroup.items.add(NoteChecklistItem(text: itemText, isDone: isDone));
      } else {
        if (trimmed.isNotEmpty && currentGroup != null && !trimmed.startsWith('- ')) {
          currentGroup = null;
        }
        if (currentGroup == null) {
          currentTextLines.add(line);
        }
      }
    }

    flushCurrentText();

    if (_blocks.isEmpty) {
      _addTextBlockInternal('');
    }
  }

  void _addTextBlockInternal(String text, [int? index]) {
    final block = NoteBlock.text(
      id: '${DateTime.now().millisecondsSinceEpoch}_${_blocks.length}',
      initialText: text,
    );
    block.textController.addListener(_onChanged);
    if (index != null && index >= 0 && index <= _blocks.length) {
      _blocks.insert(index, block);
    } else {
      _blocks.add(block);
    }
  }

  String _compileFullContent() {
    final List<String> parts = [];
    for (final block in _blocks) {
      if (block.type == NoteBlockType.text) {
        final t = block.textController.text.trim();
        if (t.isNotEmpty) {
          parts.add(t);
        }
      } else if (block.type == NoteBlockType.checklist && block.checklistGroup != null) {
        final group = block.checklistGroup!;
        if (group.items.isEmpty && group.titleController.text.trim().isEmpty) continue;
        final groupTitle = group.titleController.text.trim().isEmpty
            ? 'Checklist'
            : group.titleController.text.trim();
        final List<String> groupLines = [];
        groupLines.add('### Checklist: $groupTitle');
        for (final item in group.items) {
          final itemText = item.controller.text.trim().isNotEmpty
              ? item.controller.text.trim()
              : item.text.trim();
          if (itemText.isEmpty) continue;
          final prefix = item.isDone ? '- [x] ' : '- [ ] ';
          groupLines.add('$prefix$itemText');
        }
        if (groupLines.isNotEmpty) {
          parts.add(groupLines.join('\n'));
        }
      }
    }
    return parts.join('\n\n');
  }

  void _onTextChanged({String? newText, int? blockIndex}) {
    if (_isPerformingUndoRedo) return;

    // Word boundary triggers immediate snapshot for word-to-word undo
    if (newText != null &&
        (newText.endsWith(' ') ||
            newText.endsWith('\n') ||
            newText.endsWith('.') ||
            newText.endsWith(',') ||
            newText.endsWith('!') ||
            newText.endsWith('?') ||
            newText.endsWith(';') ||
            newText.endsWith(':'))) {
      _recordSnapshot(blockIndex: blockIndex);
    } else {
      // Short debounce (280ms) for mid-word typing pauses or backspacing
      _wordSnapshotDebounce?.cancel();
      _wordSnapshotDebounce = Timer(const Duration(milliseconds: 280), () {
        if (mounted) {
          _recordSnapshot(blockIndex: blockIndex);
        }
      });
    }
    _onChanged();
  }

  void _recordSnapshot({int? blockIndex, int? cursorOffset}) {
    if (_isPerformingUndoRedo) return;
    final currentContent = _compileFullContent();
    final currentTitle = _titleController.text;

    int activeBlockIdx = blockIndex ?? -1;
    int activeCursor = cursorOffset ?? 0;

    if (activeBlockIdx == -1) {
      for (int i = 0; i < _blocks.length; i++) {
        if (_blocks[i].focusNode.hasFocus) {
          activeBlockIdx = i;
          activeCursor = _blocks[i].textController.selection.baseOffset;
          break;
        }
      }
    }

    if (_undoStack.isNotEmpty) {
      final last = _undoStack.last;
      if (last.title == currentTitle &&
          last.content == currentContent &&
          last.strokes.length == _strokes.length) {
        return;
      }
    }

    _undoStack.add(NoteDocumentSnapshot(
      title: currentTitle,
      content: currentContent,
      strokes: _strokes.map((s) => DrawingStroke(
        points: s.points.map((p) => DrawingPoint(x: p.x, y: p.y)).toList(),
        color: s.color,
        strokeWidth: s.strokeWidth,
        isGlow: s.isGlow,
        opacity: s.opacity,
      )).toList(),
      focusedBlockIndex: activeBlockIdx,
      cursorOffset: activeCursor,
    ));

    if (_undoStack.length > 100) {
      _undoStack.removeAt(0);
    }
    _redoStack.clear();
  }

  void _undo() {
    if (_undoStack.isEmpty) return;
    _isPerformingUndoRedo = true;

    int activeBlockIdx = -1;
    int activeCursor = 0;
    for (int i = 0; i < _blocks.length; i++) {
      if (_blocks[i].focusNode.hasFocus) {
        activeBlockIdx = i;
        activeCursor = _blocks[i].textController.selection.baseOffset;
        break;
      }
    }

    final currentSnapshot = NoteDocumentSnapshot(
      title: _titleController.text,
      content: _compileFullContent(),
      strokes: _strokes.map((s) => DrawingStroke(
        points: s.points.map((p) => DrawingPoint(x: p.x, y: p.y)).toList(),
        color: s.color,
        strokeWidth: s.strokeWidth,
        isGlow: s.isGlow,
        opacity: s.opacity,
      )).toList(),
      focusedBlockIndex: activeBlockIdx,
      cursorOffset: activeCursor,
    );
    _redoStack.add(currentSnapshot);

    final previous = _undoStack.removeLast();
    setState(() {
      _titleController.text = previous.title;
      _loadBlocksFromContent(previous.content);
      _strokes = previous.strokes.map((s) => DrawingStroke(
        points: s.points.map((p) => DrawingPoint(x: p.x, y: p.y)).toList(),
        color: s.color,
        strokeWidth: s.strokeWidth,
        isGlow: s.isGlow,
        opacity: s.opacity,
      )).toList();
    });

    if (previous.focusedBlockIndex >= 0 && previous.focusedBlockIndex < _blocks.length) {
      final b = _blocks[previous.focusedBlockIndex];
      final int offset = previous.cursorOffset.clamp(0, b.textController.text.length);
      b.textController.selection = TextSelection.collapsed(offset: offset);
      Future.microtask(() {
        if (mounted) b.focusNode.requestFocus();
      });
    }

    _isPerformingUndoRedo = false;
    _onChanged();
  }

  void _redo() {
    if (_redoStack.isEmpty) return;
    _isPerformingUndoRedo = true;

    int activeBlockIdx = -1;
    int activeCursor = 0;
    for (int i = 0; i < _blocks.length; i++) {
      if (_blocks[i].focusNode.hasFocus) {
        activeBlockIdx = i;
        activeCursor = _blocks[i].textController.selection.baseOffset;
        break;
      }
    }

    final currentSnapshot = NoteDocumentSnapshot(
      title: _titleController.text,
      content: _compileFullContent(),
      strokes: _strokes.map((s) => DrawingStroke(
        points: s.points.map((p) => DrawingPoint(x: p.x, y: p.y)).toList(),
        color: s.color,
        strokeWidth: s.strokeWidth,
        isGlow: s.isGlow,
        opacity: s.opacity,
      )).toList(),
      focusedBlockIndex: activeBlockIdx,
      cursorOffset: activeCursor,
    );
    _undoStack.add(currentSnapshot);

    final next = _redoStack.removeLast();
    setState(() {
      _titleController.text = next.title;
      _loadBlocksFromContent(next.content);
      _strokes = next.strokes.map((s) => DrawingStroke(
        points: s.points.map((p) => DrawingPoint(x: p.x, y: p.y)).toList(),
        color: s.color,
        strokeWidth: s.strokeWidth,
        isGlow: s.isGlow,
        opacity: s.opacity,
      )).toList();
    });

    if (next.focusedBlockIndex >= 0 && next.focusedBlockIndex < _blocks.length) {
      final b = _blocks[next.focusedBlockIndex];
      final int offset = next.cursorOffset.clamp(0, b.textController.text.length);
      b.textController.selection = TextSelection.collapsed(offset: offset);
      Future.microtask(() {
        if (mounted) b.focusNode.requestFocus();
      });
    }

    _isPerformingUndoRedo = false;
    _onChanged();
  }

  void _insertChecklist({int? afterIndex}) {
    _recordSnapshot();
    setState(() {
      final newGroup = NoteChecklistGroup(
        id: '${DateTime.now().millisecondsSinceEpoch}_${_blocks.length}',
        title: 'Checklist Tasks',
        items: [],
        isEditing: true,
      );
      final newBlock = NoteBlock.checklist(
        id: newGroup.id,
        group: newGroup,
      );

      int insertPos = (afterIndex != null && afterIndex >= 0 && afterIndex < _blocks.length)
          ? afterIndex + 1
          : _blocks.length;

      _blocks.insert(insertPos, newBlock);

      Future.delayed(const Duration(milliseconds: 120), () {
        if (mounted) {
          newGroup.focusNode.requestFocus();
        }
      });
    });
    _onChanged();
  }

  void _insertTextBlock({int? afterIndex}) {
    _recordSnapshot();
    setState(() {
      int insertPos = (afterIndex != null && afterIndex >= 0 && afterIndex < _blocks.length)
          ? afterIndex + 1
          : _blocks.length;
      _addTextBlockInternal('', insertPos);
      Future.delayed(const Duration(milliseconds: 120), () {
        if (mounted && insertPos < _blocks.length) {
          _blocks[insertPos].focusNode.requestFocus();
        }
      });
    });
    _onChanged();
  }

  void _moveBlockUp(int index) {
    if (index <= 0 || index >= _blocks.length) return;
    _recordSnapshot();
    setState(() {
      final item = _blocks.removeAt(index);
      _blocks.insert(index - 1, item);
    });
    _onChanged();
  }

  void _moveBlockDown(int index) {
    if (index < 0 || index >= _blocks.length - 1) return;
    _recordSnapshot();
    setState(() {
      final item = _blocks.removeAt(index);
      _blocks.insert(index + 1, item);
    });
    _onChanged();
  }

  void _deleteBlock(int index) {
    if (index < 0 || index >= _blocks.length) return;
    _recordSnapshot();
    setState(() {
      final removed = _blocks.removeAt(index);
      removed.dispose();
    });
    _onChanged();
  }

  void _addItemToGroup(NoteChecklistGroup group, String taskText) {
    final trimmed = taskText.trim();
    if (trimmed.isEmpty) return;
    _recordSnapshot();
    setState(() {
      group.items.add(NoteChecklistItem(text: trimmed, isDone: false));
      group.inputController.clear();
    });
    _onChanged();
  }

  void _toggleItemInGroup(NoteChecklistGroup group, int itemIndex) {
    if (itemIndex < 0 || itemIndex >= group.items.length) return;
    HapticFeedback.selectionClick();
    setState(() {
      group.items[itemIndex].isDone = !group.items[itemIndex].isDone;
    });
    _recordSnapshot();
    _onChanged();
  }

  void _deleteItemInGroup(NoteChecklistGroup group, int itemIndex) {
    if (itemIndex < 0 || itemIndex >= group.items.length) return;
    HapticFeedback.lightImpact();
    setState(() {
      final removed = group.items.removeAt(itemIndex);
      removed.dispose();
    });
    _recordSnapshot();
    _onChanged();
  }

  void _uncheckCompletedInGroup(NoteChecklistGroup group) {
    HapticFeedback.selectionClick();
    setState(() {
      for (final item in group.items) {
        if (item.isDone) {
          item.isDone = false;
        }
      }
    });
    _recordSnapshot();
    _onChanged();
  }

  void _toggleAllInGroup(NoteChecklistGroup group, bool markAllDone) {
    HapticFeedback.selectionClick();
    setState(() {
      for (final item in group.items) {
        item.isDone = markAllDone;
      }
    });
    _recordSnapshot();
    _onChanged();
  }



  void _showAddTagDialog() {
    final tagCtrl = TextEditingController();
    final List<Map<String, String>> presets = [
      {'name': 'Work', 'emoji': '💼'},
      {'name': 'Personal', 'emoji': '👤'},
      {'name': 'Ideas', 'emoji': '💡'},
      {'name': 'Todo', 'emoji': '📝'},
      {'name': 'Urgent', 'emoji': '📌'},
      {'name': 'Goals', 'emoji': '🎯'},
      {'name': 'Private', 'emoji': '🔒'},
      {'name': 'Study', 'emoji': '📚'},
      {'name': 'Shopping', 'emoji': '🛒'},
      {'name': 'Favorite', 'emoji': '⭐'},
    ];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return Container(
              decoration: BoxDecoration(
                color: Theme.of(ctx).cardColor,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
              ),
              padding: EdgeInsets.fromLTRB(
                20,
                16,
                20,
                MediaQuery.of(ctx).viewInsets.bottom + 24,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 16),
                      decoration: BoxDecoration(
                        color: isDark ? Colors.white24 : Colors.black12,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Theme.of(ctx).colorScheme.primary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          Icons.local_offer_rounded,
                          color: Theme.of(ctx).colorScheme.primary,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        'Manage Tags 🏷️',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.white : Colors.black87,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Tag input field + Add button
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: tagCtrl,
                          autofocus: true,
                          style: TextStyle(color: isDark ? Colors.white : Colors.black87),
                          decoration: InputDecoration(
                            hintText: 'Type tag name…',
                            prefixText: '# ',
                            filled: true,
                            fillColor: isDark
                                ? Colors.white.withValues(alpha: 0.05)
                                : Colors.black.withValues(alpha: 0.04),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide.none,
                            ),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          ),
                          onSubmitted: (v) {
                            final val = v.trim().replaceAll('#', '');
                            if (val.isNotEmpty && !_tags.contains(val)) {
                              setState(() => _tags.add(val));
                              setSheetState(() {});
                              _onChanged();
                              tagCtrl.clear();
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Theme.of(ctx).colorScheme.primary,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        ),
                        onPressed: () {
                          final val = tagCtrl.text.trim().replaceAll('#', '');
                          if (val.isNotEmpty && !_tags.contains(val)) {
                            setState(() => _tags.add(val));
                            setSheetState(() {});
                            _onChanged();
                            tagCtrl.clear();
                          }
                        },
                        child: const Text('Add'),
                      ),
                    ],
                  ),

                  // Active Tags section
                  if (_tags.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Text(
                      'Active Tags on Note:',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white60 : Colors.black54,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: _tags.map((tag) => Chip(
                        label: Text('#$tag'),
                        deleteIcon: const Icon(Icons.close, size: 14),
                        onDeleted: () {
                          setState(() => _tags.remove(tag));
                          setSheetState(() {});
                          _onChanged();
                        },
                        backgroundColor: Theme.of(ctx).colorScheme.primary.withValues(alpha: 0.15),
                        labelStyle: TextStyle(
                          color: Theme.of(ctx).colorScheme.primary,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                          side: BorderSide(
                            color: Theme.of(ctx).colorScheme.primary.withValues(alpha: 0.3),
                          ),
                        ),
                      )).toList(),
                    ),
                  ],

                  const SizedBox(height: 16),
                  Text(
                    'Quick Presets:',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white60 : Colors.black54,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: presets.map((p) {
                      final name = p['name']!;
                      final emoji = p['emoji']!;
                      final isSelected = _tags.contains(name);
                      return FilterChip(
                        selected: isSelected,
                        label: Text('$emoji $name'),
                        onSelected: (sel) {
                          setState(() {
                            if (sel) {
                              if (!_tags.contains(name)) _tags.add(name);
                            } else {
                              _tags.remove(name);
                            }
                          });
                          setSheetState(() {});
                          _onChanged();
                        },
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _saveToUndoHistory() {
    final strokesCopy = _strokes.map((s) => DrawingStroke(
      points: List.from(s.points),
      color: s.color,
      strokeWidth: s.strokeWidth,
      isGlow: s.isGlow,
      opacity: s.opacity,
    )).toList();
    final shapesCopy = _placedShapes.map((sh) => sh.copy()).toList();
    _undoHistory.add(_DrawingHistoryState(strokes: strokesCopy, shapes: shapesCopy));
    if (_undoHistory.length > 50) {
      _undoHistory.removeAt(0);
    }
    _redoHistory.clear();
  }

  void _undoDrawing() {
    if (_undoHistory.isEmpty) return;
    final strokesCopy = _strokes.map((s) => DrawingStroke(
      points: List.from(s.points),
      color: s.color,
      strokeWidth: s.strokeWidth,
      isGlow: s.isGlow,
      opacity: s.opacity,
    )).toList();
    final shapesCopy = _placedShapes.map((sh) => sh.copy()).toList();
    _redoHistory.add(_DrawingHistoryState(strokes: strokesCopy, shapes: shapesCopy));
    final prev = _undoHistory.removeLast();
    setState(() {
      _strokes = prev.strokes;
      _placedShapes = prev.shapes;
      _activeShape = null;
    });
    _onChanged();
  }

  void _redoDrawing() {
    if (_redoHistory.isEmpty) return;
    final strokesCopy = _strokes.map((s) => DrawingStroke(
      points: List.from(s.points),
      color: s.color,
      strokeWidth: s.strokeWidth,
      isGlow: s.isGlow,
      opacity: s.opacity,
    )).toList();
    final shapesCopy = _placedShapes.map((sh) => sh.copy()).toList();
    _undoHistory.add(_DrawingHistoryState(strokes: strokesCopy, shapes: shapesCopy));
    final next = _redoHistory.removeLast();
    setState(() {
      _strokes = next.strokes;
      _placedShapes = next.shapes;
      _activeShape = null;
    });
    _onChanged();
  }

  ActiveShape? _findShapeAt(Offset pos) {
    for (int i = _placedShapes.length - 1; i >= 0; i--) {
      final s = _placedShapes[i];
      final double half = s.size / 2 + 20.0;
      if (pos.dx >= s.center.dx - half &&
          pos.dx <= s.center.dx + half &&
          pos.dy >= s.center.dy - half &&
          pos.dy <= s.center.dy + half) {
        _saveToUndoHistory();
        return _placedShapes.removeAt(i);
      }
    }
    return null;
  }

  void _startStroke(Offset localPos) {
    if (_activeShape != null) {
      final s = _activeShape!;
      final double half = s.size / 2 + 24.0;
      // If tap is inside active shape bounding box or controls bar, let overlay handle it
      if (localPos.dx >= s.center.dx - half &&
          localPos.dx <= s.center.dx + half &&
          localPos.dy >= s.center.dy - half - 60 &&
          localPos.dy <= s.center.dy + half + 24) {
        return;
      }
      _commitActiveShape();
    }

    if (_brushType == 'eraser') {
      _eraseAt(localPos);
      return;
    }

    // Check if user tapped on any existing placed shape/icon to select and edit it
    final tappedShape = _findShapeAt(localPos);
    if (tappedShape != null) {
      HapticFeedback.selectionClick();
      setState(() {
        _activeShape = tappedShape;
      });
      return;
    }

    setState(() {
      _saveToUndoHistory();
      _strokes.add(DrawingStroke(
        points: [DrawingPoint(x: localPos.dx, y: localPos.dy)],
        color: _brushColor,
        strokeWidth: _brushWidth,
        isGlow: _brushType == 'neon',
        opacity: _brushType == 'highlight' ? 0.35 : 1.0,
      ));
    });
  }

  void _updateStroke(Offset localPos) {
    if (_brushType == 'eraser') {
      _eraseAt(localPos);
      return;
    }
    if (_strokes.isEmpty) return;
    setState(() {
      _strokes.last.points.add(DrawingPoint(x: localPos.dx, y: localPos.dy));
    });
  }

  void _endStroke() {
    if (_brushType == 'eraser') return;
    _onChanged();
  }

  void _eraseAt(Offset localPos) {
    const double eraseRadius = 24.0;
    bool modified = false;
    final List<DrawingStroke> toRemove = [];
    for (final stroke in _strokes) {
      for (final pt in stroke.points) {
        final double dx = pt.x - localPos.dx;
        final double dy = pt.y - localPos.dy;
        if (dx * dx + dy * dy < eraseRadius * eraseRadius) {
          toRemove.add(stroke);
          break;
        }
      }
    }

    final List<ActiveShape> shapesToRemove = [];
    for (final shape in _placedShapes) {
      final double dx = shape.center.dx - localPos.dx;
      final double dy = shape.center.dy - localPos.dy;
      final double half = shape.size / 2;
      if (dx.abs() <= half + eraseRadius && dy.abs() <= half + eraseRadius) {
        shapesToRemove.add(shape);
      }
    }

    if (toRemove.isNotEmpty || shapesToRemove.isNotEmpty) {
      setState(() {
        if (!modified) {
          _saveToUndoHistory();
          modified = true;
        }
        _strokes.removeWhere((s) => toRemove.contains(s));
        _placedShapes.removeWhere((s) => shapesToRemove.contains(s));
      });
      _onChanged();
    }
  }

  void _clearCanvas() {
    if (_strokes.isEmpty && _placedShapes.isEmpty && _activeShape == null) return;
    setState(() {
      _saveToUndoHistory();
      _strokes.clear();
      _placedShapes.clear();
      _activeShape = null;
    });
    _onChanged();
  }

  void _onChanged() {
    if (_debounce?.isActive ?? false) _debounce!.cancel();
    if (mounted && !_isSaving) {
      setState(() => _isSaving = true);
    }
    _debounce = Timer(const Duration(milliseconds: 1400), _saveNote);
  }

  Future<void> _saveNote() async {
    if (_activeShape != null) {
      _commitActiveShape();
    }
    final compiledContent = _compileFullContent();
    if (_titleController.text.trim().isEmpty &&
        compiledContent.isEmpty &&
        _strokes.isEmpty &&
        _placedShapes.isEmpty) {
      if (mounted) setState(() => _isSaving = false);
      return;
    }

    if (_isSavingDb) {
      _needsAnotherSave = true;
      return;
    }
    _isSavingDb = true;

    try {
      final note = NoteModel(
        id: _currentNoteId ?? '',
        title: _titleController.text.trim(),
        content: compiledContent,
        dateAdded: _dateAdded ?? DateTime.now(),
        color: _selectedColor,
        isPinned: _isPinned,
        tags: _tags,
        pattern: _selectedPattern,
        drawingData: serializeStrokesAndShapes(_strokes, _placedShapes),
        theme: _selectedTheme,
      );

      if (_currentNoteId == null || _currentNoteId!.isEmpty) {
        final id = await widget.firestoreService.addNote(widget.userId, note);
        if (mounted) {
          setState(() {
            _currentNoteId = id;
            _dateAdded = note.dateAdded;
          });
        } else {
          _currentNoteId = id;
          _dateAdded = note.dateAdded;
        }
      } else {
        await widget.firestoreService.updateNote(widget.userId, note);
      }
    } catch (e) {
      debugPrint('Error saving note: $e');
    } finally {
      _isSavingDb = false;
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
      if (_needsAnotherSave) {
        _needsAnotherSave = false;
        _saveNote();
      }
    }
  }

  Future<void> _handleBackNavigation([dynamic result]) async {
    if (_isExiting) {
      if (mounted && Navigator.of(context).canPop()) {
        Navigator.of(context).pop(result);
      }
      return;
    }
    _isExiting = true;
    _debounce?.cancel();
    _wordSnapshotDebounce?.cancel();

    // Fast attempt to save note with 350ms timeout so back navigation never hangs or freezes
    try {
      await _saveNote().timeout(const Duration(milliseconds: 350));
    } catch (e) {
      debugPrint('Save note during exit completed/handled: $e');
    }

    if (mounted && Navigator.of(context).canPop()) {
      Navigator.of(context).pop(result);
    }
  }

  // ── Metadata helpers ────────────────────────────────────────────────────
  int get _wordCount {
    int count = 0;
    for (final b in _blocks) {
      if (b.type == NoteBlockType.text) {
        final t = b.textController.text.trim();
        if (t.isNotEmpty) {
          count += t.split(RegExp(r'\s+')).length;
        }
      } else if (b.checklistGroup != null) {
        for (final item in b.checklistGroup!.items) {
          if (item.text.trim().isNotEmpty) {
            count += item.text.trim().split(RegExp(r'\s+')).length;
          }
        }
      }
    }
    return count;
  }

  int get _charCount {
    int count = 0;
    for (final b in _blocks) {
      if (b.type == NoteBlockType.text) {
        count += b.textController.text.length;
      } else if (b.checklistGroup != null) {
        for (final item in b.checklistGroup!.items) {
          count += item.text.length;
        }
      }
    }
    return count;
  }

  String get _readTime {
    final mins = (_wordCount / 200).ceil();
    return mins <= 1 ? '< 1 min' : '$mins min read';
  }

  @override
  Widget build(BuildContext context) {
    final int effectiveColorVal = _selectedColor != 0
        ? _selectedColor
        : (Theme.of(context).brightness == Brightness.dark
            ? 0xFF1C1C2E
            : 0xFFFFFFFF);
    final Color bgColor = Color(effectiveColorVal);
    final bool isArtTheme = _selectedTheme.isNotEmpty;
    final bool isBgDark = isArtTheme
        ? (_selectedTheme != 'golden')
        : ThemeData.estimateBrightnessForColor(bgColor) == Brightness.dark;

    final Color onBg = isBgDark
        ? const Color(0xFFF8FAFC)
        : const Color(0xFF0F172A);
    final Color onBgFaded = isBgDark
        ? const Color(0xFF94A3B8)
        : const Color(0xFF64748B);
    final Color dividerColor = isBgDark
        ? Colors.white.withValues(alpha: 0.12)
        : Colors.black.withValues(alpha: 0.08);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        await _handleBackNavigation(result);
      },
      child: RepaintBoundary(
        child: Scaffold(
          backgroundColor: isArtTheme ? Colors.transparent : bgColor,
          body: Stack(
            children: [
              // ── Art theme background ──
              if (isArtTheme)
                Positioned.fill(
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: NoteThemePainter(theme: _selectedTheme),
                    ),
                  ),
                ),

              // ── Background pattern canvas ──
              if (_selectedPattern != 0 && !isArtTheme)
                Positioned.fill(
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: NoteBackgroundPainter(
                        pattern: _selectedPattern,
                        lineColor: onBg,
                      ),
                    ),
                  ),
                ),

              // ── Main content column ──
              SafeArea(
                child: Column(
                  children: [
                    // ── Top bar ──
                    RepaintBoundary(
                      child: _buildTopBar(onBg, onBgFaded),
                    ),

                    // ── Editor area ──
                    Expanded(
                      child: SingleChildScrollView(
                        physics: (_isDrawingMode && !_isScrollEnabled)
                            ? const NeverScrollableScrollPhysics()
                            : const BouncingScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: MediaQuery.of(context).size.height - 200,
                          ),
                          child: Stack(
                            children: [
                              // Static drawing behind text (scrolls with it)
                              if (_strokes.isNotEmpty || _placedShapes.isNotEmpty)
                                Positioned.fill(
                                  child: IgnorePointer(
                                    child: RepaintBoundary(
                                      child: CustomPaint(
                                        painter: NoteDrawingPainter(
                                          strokes: _strokes,
                                          shapes: _placedShapes,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),

                            // Active drawing canvas (scrolls with text)
                            if (_isDrawingMode)
                              Positioned.fill(
                                child: IgnorePointer(
                                  ignoring: _isScrollEnabled,
                                  child: GestureDetector(
                                    key: _canvasKey,
                                    onPanStart: (details) {
                                      final renderBox = _canvasKey.currentContext?.findRenderObject() as RenderBox?;
                                      if (renderBox != null) {
                                        final localPos = renderBox.globalToLocal(details.globalPosition);
                                        _startStroke(localPos);
                                      }
                                    },
                                    onPanUpdate: (details) {
                                      final renderBox = _canvasKey.currentContext?.findRenderObject() as RenderBox?;
                                      if (renderBox != null) {
                                        final localPos = renderBox.globalToLocal(details.globalPosition);
                                        _updateStroke(localPos);
                                      }
                                    },
                                    onPanEnd: (_) {
                                      _endStroke();
                                    },
                                    child: CustomPaint(
                                      painter: NoteDrawingPainter(
                                        strokes: _strokes,
                                        shapes: _placedShapes,
                                      ),
                                    ),
                                  ),
                                ),
                              ),

                            // Active Movable & Resizable Shape Overlay
                            if (_isDrawingMode && _activeShape != null)
                              Positioned.fill(
                                child: _buildActiveShapeOverlay(onBg, onBgFaded),
                              ),

                            // Text Content Field
                            IgnorePointer(
                              ignoring: _isDrawingMode,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  // Title field
                                  TextField(
                                    controller: _titleController,
                                    textCapitalization: TextCapitalization.sentences,
                                    style: TextStyle(
                                      fontSize: 27,
                                      fontWeight: FontWeight.w700,
                                      color: onBg,
                                      letterSpacing: -0.6,
                                      height: 1.25,
                                    ),
                                    decoration: InputDecoration(
                                      hintText: 'Title',
                                      border: InputBorder.none,
                                      hintStyle: TextStyle(color: onBgFaded),
                                    ),
                                    maxLines: null,
                                  ),
                                  // Metadata HUD & Tags
                                  _buildMetaHud(onBgFaded),
                                  const SizedBox(height: 12),
                                  // Dynamic Document Blocks (Moveable Checklists & Freeform Text)
                                  _buildDynamicDocumentBlocks(onBg, onBgFaded),
                                  const SizedBox(height: 16),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),

                  // ── Bottom Accessory Bar (When not in drawing mode) ──
                  if (!_isDrawingMode)
                    _buildBottomAccessoryBar(onBg, onBgFaded, dividerColor),

                  // ── Bottom toolbar (only shown in drawing mode) ──
                  AnimatedSize(
                    duration: const Duration(milliseconds: 280),
                    curve: Curves.easeInOutCubic,
                    alignment: Alignment.bottomCenter,
                    child: SizedBox(
                      height: (_toolbarVisible && _isDrawingMode) ? null : 0,
                      child: _isDrawingMode
                          ? _buildDrawingToolbar(onBg, onBgFaded, dividerColor)
                          : const SizedBox.shrink(),
                    ),
                  ),
                ],
              ),
            ),

            // ── Floating Restore Button for Drawing Toolbar ──
            if (_isDrawingMode && !_toolbarVisible)
              Positioned(
                bottom: 24,
                right: 20,
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0.0, end: 1.0),
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeOutBack,
                  builder: (context, val, child) {
                    return Transform.scale(
                      scale: val,
                      child: child,
                    );
                  },
                  child: GestureDetector(
                    onTap: () {
                      setState(() {
                        _toolbarVisible = true;
                      });
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                      decoration: BoxDecoration(
                        color: isBgDark ? const Color(0xFF1E293B) : Colors.white,
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(
                          color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.6),
                          width: 1.5,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.25),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                          BoxShadow(
                            color: Colors.black.withValues(alpha: isBgDark ? 0.40 : 0.08),
                            blurRadius: 10,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.brush_rounded,
                            size: 17,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Tools',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.bold,
                              color: isBgDark ? Colors.white : const Color(0xFF0F172A),
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            Icons.keyboard_arrow_up_rounded,
                            size: 18,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
    );
  }

  // ── Clean Top Bar (Back, Saved Status, Undo/Redo, Pin, More, Done) ─────────
  Widget _buildTopBar(Color onBg, Color onBgFaded) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      child: Row(
        children: [
          // ── Back Button ──
          IconButton(
            icon: Icon(Icons.arrow_back_ios_new_rounded, color: onBg, size: 20),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
            tooltip: 'Back',
            onPressed: () => _handleBackNavigation(),
          ),
          const SizedBox(width: 10),

          // ── Auto-Save Status Pill ──
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: (_isSaving || _isSavingDb)
                  ? Colors.amber.withValues(alpha: 0.15)
                  : const Color(0xFF10B981).withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: (_isSaving || _isSavingDb)
                        ? Colors.amber
                        : const Color(0xFF10B981),
                  ),
                ),
                const SizedBox(width: 5),
                Text(
                  (_isSaving || _isSavingDb) ? 'Saving' : 'Saved',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: (_isSaving || _isSavingDb)
                        ? Colors.amber.shade700
                        : const Color(0xFF10B981),
                  ),
                ),
              ],
            ),
          ),

          const Spacer(),

          // ── Undo Button ──
          IconButton(
            icon: Icon(
              Icons.undo_rounded,
              color: (_isDrawingMode ? _undoHistory.isNotEmpty : _undoStack.isNotEmpty)
                  ? onBg
                  : onBgFaded.withValues(alpha: 0.25),
              size: 21,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 5),
            constraints: const BoxConstraints(),
            tooltip: 'Undo',
            onPressed: _isDrawingMode
                ? (_undoHistory.isNotEmpty ? _undoDrawing : null)
                : (_undoStack.isNotEmpty ? _undo : null),
          ),

          // ── Redo Button ──
          IconButton(
            icon: Icon(
              Icons.redo_rounded,
              color: (_isDrawingMode ? _redoHistory.isNotEmpty : _redoStack.isNotEmpty)
                  ? onBg
                  : onBgFaded.withValues(alpha: 0.25),
              size: 21,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 5),
            constraints: const BoxConstraints(),
            tooltip: 'Redo',
            onPressed: _isDrawingMode
                ? (_redoHistory.isNotEmpty ? _redoDrawing : null)
                : (_redoStack.isNotEmpty ? _redo : null),
          ),

          // ── Pin Button ──
          IconButton(
            icon: Icon(
              _isPinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
              color: _isPinned ? Colors.amberAccent : onBgFaded,
              size: 21,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 5),
            constraints: const BoxConstraints(),
            tooltip: _isPinned ? 'Unpin Note' : 'Pin to Top',
            onPressed: () {
              setState(() {
                _isPinned = !_isPinned;
              });
              _onChanged();
              EnhancedDialog.showSuccessSnackbar(
                context,
                _isPinned ? 'Note pinned to top' : 'Note unpinned',
              );
            },
          ),

          // ── More Options Menu ──
          PopupMenuButton<String>(
            icon: Icon(Icons.more_vert_rounded, color: onBgFaded, size: 21),
            padding: const EdgeInsets.symmetric(horizontal: 5),
            constraints: const BoxConstraints(),
            tooltip: 'More Options',
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            onSelected: (val) {
              if (val == 'style') {
                _showAppearanceBottomSheet(onBg, onBgFaded);
              } else if (val == 'tag') {
                _showAddTagDialog();
              } else if (val == 'text_block') {
                _insertTextBlock();
              } else if (val == 'checklist') {
                _insertChecklist();
              }
            },
            itemBuilder: (ctx) => [
              const PopupMenuItem(
                value: 'checklist',
                child: Row(
                  children: [
                    Icon(Icons.checklist_rounded, size: 19, color: Colors.blueAccent),
                    SizedBox(width: 10),
                    Text('Add Checklist Box', style: TextStyle(fontSize: 13.5)),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'style',
                child: Row(
                  children: [
                    Icon(Icons.palette_outlined, size: 19, color: Colors.purpleAccent),
                    SizedBox(width: 10),
                    Text('Background & Style', style: TextStyle(fontSize: 13.5)),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'tag',
                child: Row(
                  children: [
                    Icon(Icons.label_outlined, size: 19, color: Colors.amberAccent),
                    SizedBox(width: 10),
                    Text('Manage Tags', style: TextStyle(fontSize: 13.5)),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'text_block',
                child: Row(
                  children: [
                    Icon(Icons.add_circle_outline_rounded, size: 19, color: Colors.tealAccent),
                    SizedBox(width: 10),
                    Text('Add Text Section', style: TextStyle(fontSize: 13.5)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(width: 6),

          // ── Done Primary Action Pill ──
          InkWell(
            onTap: () => _handleBackNavigation(),
            borderRadius: BorderRadius.circular(12),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF10B981), Color(0xFF059669)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF10B981).withValues(alpha: 0.30),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.check_rounded, color: Colors.white, size: 15),
                  SizedBox(width: 4),
                  Text(
                    'Done',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.2,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Bottom Accessory Bar (Checklist, Draw, Style, Tags, Text) ───────────────
  Widget _buildBottomAccessoryBar(Color onBg, Color onBgFaded, Color dividerColor) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xFF151922)
            : Colors.white,
        border: Border(top: BorderSide(color: dividerColor, width: 0.8)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.03),
            blurRadius: 10,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            // Checklist Item
            _buildBottomBarItem(
              icon: Icons.checklist_rounded,
              label: 'Checklist',
              isActive: _blocks.any((b) => b.type == NoteBlockType.checklist),
              activeColor: Colors.blueAccent,
              onTap: () => _insertChecklist(),
              onBg: onBg,
              onBgFaded: onBgFaded,
            ),
            // Draw Mode
            _buildBottomBarItem(
              icon: _isDrawingMode ? Icons.draw_rounded : Icons.gesture_rounded,
              label: 'Draw',
              isActive: _isDrawingMode,
              activeColor: Colors.cyanAccent,
              onTap: () {
                if (!_isDrawingMode) {
                  FocusScope.of(context).unfocus();
                }
                setState(() {
                  _isDrawingMode = !_isDrawingMode;
                  if (_isDrawingMode) {
                    _toolbarVisible = true;
                  }
                });
                if (_isDrawingMode && context.mounted) {
                  EnhancedDialog.showSuccessSnackbar(context, 'Draw Mode Active');
                }
              },
              onBg: onBg,
              onBgFaded: onBgFaded,
            ),
            // Style / Palette
            _buildBottomBarItem(
              icon: Icons.palette_outlined,
              label: 'Style',
              onTap: () => _showAppearanceBottomSheet(onBg, onBgFaded),
              onBg: onBg,
              onBgFaded: onBgFaded,
            ),
            // Tags
            _buildBottomBarItem(
              icon: Icons.label_outlined,
              label: 'Tags',
              onTap: () => _showAddTagDialog(),
              onBg: onBg,
              onBgFaded: onBgFaded,
            ),
            // Add Text
            _buildBottomBarItem(
              icon: Icons.edit_note_rounded,
              label: 'Add Text',
              onTap: () => _insertTextBlock(),
              onBg: onBg,
              onBgFaded: onBgFaded,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBottomBarItem({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool isActive = false,
    Color? activeColor,
    required Color onBg,
    required Color onBgFaded,
  }) {
    final Color color = isActive ? (activeColor ?? Colors.blueAccent) : onBgFaded;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 21, color: color),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: isActive ? FontWeight.bold : FontWeight.w500,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Dynamic Block Document Builder (Moveable Checklist & Text Anywhere) ─
  Widget _buildDynamicDocumentBlocks(Color onBg, Color onBgFaded) {
    if (_blocks.isEmpty) {
      return Container(
        margin: const EdgeInsets.only(top: 16, bottom: 20),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        decoration: BoxDecoration(
          color: onBg.withValues(alpha: 0.04),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: onBg.withValues(alpha: 0.08),
            width: 1,
          ),
        ),
        child: Column(
          children: [
            Icon(
              Icons.edit_note_rounded,
              size: 40,
              color: onBgFaded.withValues(alpha: 0.65),
            ),
            const SizedBox(height: 10),
            Text(
              'Add Content to Note',
              style: TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.bold,
                color: onBg,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Tap an option below or use the header buttons',
              style: TextStyle(
                fontSize: 12.5,
                color: onBgFaded,
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              alignment: WrapAlignment.center,
              children: [
                ElevatedButton.icon(
                  onPressed: () => _insertTextBlock(),
                  icon: const Icon(Icons.edit_note_rounded, size: 18),
                  label: const Text('Write Note', style: TextStyle(fontWeight: FontWeight.bold)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.blueAccent,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    elevation: 0,
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: () => _insertChecklist(),
                  icon: const Icon(Icons.checklist_rounded, size: 18),
                  label: const Text('Add Checklist', style: TextStyle(fontWeight: FontWeight.bold)),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: onBg,
                    side: BorderSide(color: onBg.withValues(alpha: 0.25)),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ..._blocks.asMap().entries.map((entry) {
          final int blockIndex = entry.key;
          final NoteBlock block = entry.value;

          if (block.type == NoteBlockType.text) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Focus(
                onKeyEvent: (node, event) {
                  if (event is KeyDownEvent &&
                      (event.logicalKey == LogicalKeyboardKey.backspace ||
                          event.logicalKey == LogicalKeyboardKey.delete)) {
                    if (block.textController.text.isEmpty && _blocks.length > 1) {
                      _deleteBlock(blockIndex);
                      if (blockIndex > 0) {
                        final prev = _blocks[blockIndex - 1];
                        if (prev.type == NoteBlockType.text) {
                          prev.focusNode.requestFocus();
                        } else if (prev.checklistGroup != null) {
                          prev.checklistGroup!.focusNode.requestFocus();
                        }
                      }
                      return KeyEventResult.handled;
                    }
                  }
                  return KeyEventResult.ignored;
                },
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: TextField(
                        controller: block.textController,
                        focusNode: block.focusNode,
                        textCapitalization: TextCapitalization.sentences,
                        style: TextStyle(
                          fontSize: 16.5,
                          color: onBg.withValues(alpha: 0.88),
                          height: 1.65,
                          letterSpacing: 0.1,
                        ),
                        decoration: InputDecoration(
                          hintText: 'Write notes here…',
                          border: InputBorder.none,
                          hintStyle: TextStyle(color: onBgFaded),
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(vertical: 6),
                        ),
                        maxLines: null,
                        onChanged: (val) => _onTextChanged(newText: val, blockIndex: blockIndex),
                      ),
                    ),
                    if (_blocks.length > 1)
                      IconButton(
                        icon: Icon(
                          Icons.close_rounded,
                          size: 16,
                          color: onBgFaded.withValues(alpha: 0.4),
                        ),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        visualDensity: VisualDensity.compact,
                        tooltip: 'Remove Text Section',
                        onPressed: () => _deleteBlock(blockIndex),
                      ),
                  ],
                ),
              ),
            );
          }

          // Checklist Box Block
          final NoteChecklistGroup group = block.checklistGroup!;
          final total = group.items.length;
          final doneCount = group.items.where((t) => t.isDone).length;
          final progress = total > 0 ? (doneCount / total) : 0.0;

          final bool canMoveUp = blockIndex > 0;
          final bool canMoveDown = blockIndex < _blocks.length - 1;

          return Container(
            margin: const EdgeInsets.symmetric(vertical: 8),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: onBg.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: onBg.withValues(alpha: 0.12),
                width: 1.2,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header: Icon + Title + Move Up/Down + Delete
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: Colors.blueAccent.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(
                        Icons.checklist_rounded,
                        size: 16,
                        color: Colors.blueAccent,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: group.titleController,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.bold,
                          color: onBg,
                        ),
                        decoration: InputDecoration(
                          hintText: 'Checklist Title',
                          hintStyle: TextStyle(
                            fontSize: 14,
                            color: onBgFaded.withValues(alpha: 0.5),
                          ),
                          border: InputBorder.none,
                          isDense: true,
                          contentPadding: EdgeInsets.zero,
                        ),
                        onChanged: (_) => _onChanged(),
                      ),
                    ),
                    // Move Up Action
                    if (canMoveUp) ...[
                      IconButton(
                        icon: Icon(
                          Icons.arrow_upward_rounded,
                          size: 18,
                          color: onBgFaded.withValues(alpha: 0.8),
                        ),
                        tooltip: 'Move Box Up',
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        onPressed: () => _moveBlockUp(blockIndex),
                      ),
                      const SizedBox(width: 4),
                    ],
                    // Move Down Action
                    if (canMoveDown) ...[
                      IconButton(
                        icon: Icon(
                          Icons.arrow_downward_rounded,
                          size: 18,
                          color: canMoveDown
                              ? onBgFaded.withValues(alpha: 0.8)
                              : onBgFaded.withValues(alpha: 0.2),
                        ),
                        tooltip: 'Move Box Down',
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        onPressed: () => _moveBlockDown(blockIndex),
                      ),
                      const SizedBox(width: 4),
                    ],
                    // ── Direct Finish / Edit Button outside 3-dot menu ──
                    if (group.isEditing) ...[
                      InkWell(
                        onTap: () {
                          setState(() {
                            group.isEditing = false;
                          });
                          _onChanged();
                        },
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFF10B981).withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: const Color(0xFF10B981).withValues(alpha: 0.4),
                              width: 1,
                            ),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.check_rounded, size: 14, color: Color(0xFF10B981)),
                              SizedBox(width: 4),
                              Text(
                                'Finish',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF10B981),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                    ] else ...[
                      IconButton(
                        icon: Icon(
                          Icons.edit_note_rounded,
                          size: 20,
                          color: onBgFaded.withValues(alpha: 0.85),
                        ),
                        tooltip: 'Edit & Add Tasks',
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        onPressed: () {
                          setState(() {
                            group.isEditing = true;
                            Future.delayed(const Duration(milliseconds: 80), () {
                              if (mounted) group.focusNode.requestFocus();
                            });
                          });
                        },
                      ),
                      const SizedBox(width: 4),
                    ],
                    // ── 3-Dot Options Menu (Edit & Delete) ──
                    PopupMenuButton<String>(
                      icon: Icon(
                        Icons.more_vert_rounded,
                        size: 20,
                        color: onBgFaded.withValues(alpha: 0.85),
                      ),
                      tooltip: 'Checklist Options',
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      onSelected: (value) {
                        if (value == 'edit') {
                          setState(() {
                            group.isEditing = !group.isEditing;
                            if (group.isEditing) {
                              Future.delayed(const Duration(milliseconds: 80), () {
                                if (mounted) group.focusNode.requestFocus();
                              });
                            }
                          });
                        } else if (value == 'delete') {
                          _deleteBlock(blockIndex);
                        }
                      },
                      itemBuilder: (context) => [
                        PopupMenuItem(
                          value: 'edit',
                          child: Row(
                            children: [
                              Icon(
                                group.isEditing
                                    ? Icons.check_circle_outline_rounded
                                    : Icons.edit_note_rounded,
                                size: 19,
                                color: group.isEditing
                                    ? const Color(0xFF10B981)
                                    : Colors.blueAccent,
                              ),
                              const SizedBox(width: 10),
                              Text(
                                group.isEditing ? 'Finish Editing' : 'Edit & Add Tasks',
                                style: const TextStyle(fontSize: 13.5),
                              ),
                            ],
                          ),
                        ),
                        const PopupMenuItem(
                          value: 'delete',
                          child: Row(
                            children: [
                              Icon(Icons.delete_outline_rounded, size: 19, color: Colors.redAccent),
                              SizedBox(width: 10),
                              Text(
                                'Delete Box',
                                style: TextStyle(fontSize: 13.5, color: Colors.redAccent),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),

                // Progress Bar & Action Controls
                if (total > 0) ...[
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 5,
                      backgroundColor: onBg.withValues(alpha: 0.08),
                      valueColor: AlwaysStoppedAnimation<Color>(
                        progress == 1.0 ? const Color(0xFF10B981) : Colors.blueAccent,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '$doneCount / $total done (${(progress * 100).toInt()}%)',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                          color: progress == 1.0
                              ? const Color(0xFF10B981)
                              : onBgFaded,
                        ),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (doneCount > 0) ...[
                            GestureDetector(
                              onTap: () => _uncheckCompletedInGroup(group),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                decoration: BoxDecoration(
                                  color: Colors.orangeAccent.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: const Text(
                                  'Uncheck Done',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.orangeAccent,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                          ],
                          GestureDetector(
                            onTap: () => _toggleAllInGroup(group, progress < 1.0),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                              decoration: BoxDecoration(
                                color: Colors.blueAccent.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                progress == 1.0 ? 'Uncheck All' : 'All Done',
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.blueAccent,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],

                const SizedBox(height: 8),

                // Item Rows (Interactive & Instant Response)
                ...group.items.asMap().entries.map((itemEntry) {
                  final int itemIndex = itemEntry.key;
                  final NoteChecklistItem item = itemEntry.value;

                  if (group.isEditing) {
                    // Direct Editable Row
                    return Container(
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 8),
                      decoration: BoxDecoration(
                        color: onBg.withValues(alpha: 0.05),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: onBg.withValues(alpha: 0.12),
                          width: 0.8,
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          InkResponse(
                            onTap: () => _toggleItemInGroup(group, itemIndex),
                            radius: 16,
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 70),
                              width: 22,
                              height: 22,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: item.isDone
                                    ? const Color(0xFF10B981)
                                    : Colors.transparent,
                                border: Border.all(
                                  color: item.isDone
                                      ? const Color(0xFF10B981)
                                      : onBg.withValues(alpha: 0.35),
                                  width: 1.6,
                                ),
                              ),
                              child: item.isDone
                                  ? const Icon(Icons.check, size: 14, color: Colors.white)
                                  : null,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: item.controller,
                              style: TextStyle(
                                fontSize: 14,
                                color: item.isDone ? onBgFaded : onBg,
                                decoration: item.isDone ? TextDecoration.lineThrough : null,
                                decorationColor: onBgFaded,
                              ),
                              decoration: InputDecoration(
                                hintText: 'Edit task item...',
                                hintStyle: TextStyle(fontSize: 13, color: onBgFaded.withValues(alpha: 0.5)),
                                border: InputBorder.none,
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(vertical: 6),
                              ),
                              onChanged: (val) {
                                item.text = val;
                                _onChanged();
                              },
                            ),
                          ),
                          IconButton(
                            icon: Icon(
                              Icons.close_rounded,
                              size: 16,
                              color: onBgFaded.withValues(alpha: 0.6),
                            ),
                            visualDensity: VisualDensity.compact,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                            tooltip: 'Delete Task',
                            onPressed: () => _deleteItemInGroup(group, itemIndex),
                          ),
                        ],
                      ),
                    );
                  }

                  // Normal View Row (Instant Tap Feedback)
                  return Container(
                    margin: const EdgeInsets.only(bottom: 6),
                    child: Material(
                      color: item.isDone
                          ? onBg.withValues(alpha: 0.02)
                          : onBg.withValues(alpha: 0.04),
                      borderRadius: BorderRadius.circular(10),
                      child: InkWell(
                        onTap: () => _toggleItemInGroup(group, itemIndex),
                        borderRadius: BorderRadius.circular(10),
                        splashColor: const Color(0xFF10B981).withValues(alpha: 0.12),
                        highlightColor: Colors.transparent,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 8),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 70),
                                width: 22,
                                height: 22,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: item.isDone
                                      ? const Color(0xFF10B981)
                                      : Colors.transparent,
                                  border: Border.all(
                                    color: item.isDone
                                        ? const Color(0xFF10B981)
                                        : onBg.withValues(alpha: 0.38),
                                    width: 1.8,
                                  ),
                                ),
                                child: item.isDone
                                    ? const Icon(Icons.check, size: 14, color: Colors.white)
                                    : null,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  item.text.isEmpty ? 'Empty task item' : item.text,
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: item.isDone ? onBgFaded : onBg,
                                    decoration: item.isDone ? TextDecoration.lineThrough : null,
                                    decorationColor: onBgFaded,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }),

                // Inline Multi-Task Input Adder (Only visible in Edit Mode)
                if (group.isEditing) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                    decoration: BoxDecoration(
                      color: onBg.withValues(alpha: 0.04),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: Colors.blueAccent.withValues(alpha: 0.35),
                        width: 1,
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.add_task_rounded,
                          size: 18,
                          color: Colors.blueAccent,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: group.inputController,
                            focusNode: group.focusNode,
                            style: TextStyle(fontSize: 13.5, color: onBg),
                            decoration: InputDecoration(
                              hintText: 'Add a task item (press enter to add multiple)…',
                              hintStyle: TextStyle(
                                fontSize: 12.5,
                                color: onBgFaded,
                              ),
                              border: InputBorder.none,
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(vertical: 8),
                            ),
                            textInputAction: TextInputAction.next,
                            onSubmitted: (val) {
                              _addItemToGroup(group, val);
                              group.focusNode.requestFocus();
                            },
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.arrow_upward_rounded, size: 16, color: Colors.blueAccent),
                          visualDensity: VisualDensity.compact,
                          tooltip: 'Add Task',
                          onPressed: () {
                            _addItemToGroup(group, group.inputController.text);
                            group.focusNode.requestFocus();
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton.icon(
                        onPressed: () {
                          setState(() {
                            group.isEditing = false;
                          });
                          _onChanged();
                        },
                        icon: const Icon(Icons.check_circle_rounded, size: 16, color: Color(0xFF10B981)),
                        label: const Text(
                          'Finish Editing',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF10B981),
                          ),
                        ),
                        style: TextButton.styleFrom(
                          backgroundColor: const Color(0xFF10B981).withValues(alpha: 0.12),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          );
        }),

        // Quick Bottom Adders: Only shown when checklist is active
        if (_blocks.any((b) => b.type == NoteBlockType.checklist))
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 12),
            child: Row(
              children: [
                InkWell(
                  onTap: () => _insertChecklist(),
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: Colors.blueAccent.withValues(alpha: 0.35),
                      ),
                      color: Colors.blueAccent.withValues(alpha: 0.06),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.add_task_rounded, size: 15, color: Colors.blueAccent),
                        SizedBox(width: 6),
                        Text(
                          'Add Checklist Box',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: Colors.blueAccent,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                InkWell(
                  onTap: () => _insertTextBlock(),
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: onBgFaded.withValues(alpha: 0.3),
                      ),
                      color: onBg.withValues(alpha: 0.04),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.text_fields_rounded, size: 15, color: onBgFaded),
                        const SizedBox(width: 6),
                        Text(
                          'Add Text Section',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: onBg,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  // ── Metadata HUD ─────────────────────────────────────────────────────────
  Widget _buildMetaHud(Color onBgFaded) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2, bottom: 4),
          child: Row(
            children: [
              if (_wordCount > 0) ...[
                _metaChip('$_wordCount words', onBgFaded),
                const SizedBox(width: 8),
                _metaChip('$_charCount chars', onBgFaded),
                const SizedBox(width: 8),
                _metaChip(_readTime, onBgFaded),
              ],
              const Spacer(),
              GestureDetector(
                onTap: _showAddTagDialog,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: onBgFaded.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.add, size: 12, color: onBgFaded),
                      const SizedBox(width: 2),
                      Text(
                        'Tag',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: onBgFaded,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        if (_tags.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 4),
            child: Wrap(
              spacing: 6,
              runSpacing: 4,
              children: _tags.map((tag) => Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
                decoration: BoxDecoration(
                  color: onBgFaded.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: onBgFaded.withValues(alpha: 0.25), width: 0.8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      tag.startsWith('#') ? tag : '#$tag',
                      style: TextStyle(fontSize: 11, color: onBgFaded, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(width: 5),
                    GestureDetector(
                      onTap: () {
                        setState(() => _tags.remove(tag));
                        _onChanged();
                      },
                      child: Icon(Icons.close, size: 12, color: onBgFaded),
                    ),
                  ],
                ),
              )).toList(),
            ),
          ),
      ],
    );
  }

  Widget _metaChip(String label, Color color) {
    return Text(
      label,
      style: TextStyle(
        fontSize: 10.5,
        color: color,
        letterSpacing: 0.3,
        fontWeight: FontWeight.w500,
      ),
    );
  }

  // ── Style & Background Modal Bottom Sheet (On-demand from Header) ─────────
  void _showAppearanceBottomSheet(Color onBg, Color onBgFaded) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return Container(
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF181A22) : Colors.white,
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(24)),
                border: Border.all(
                  color: isDark ? Colors.white10 : Colors.black12,
                  width: 1,
                ),
              ),
              padding: EdgeInsets.fromLTRB(
                20,
                16,
                20,
                MediaQuery.of(ctx).padding.bottom + 20,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Handle
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 16),
                      decoration: BoxDecoration(
                        color: isDark ? Colors.white24 : Colors.black12,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: Theme.of(ctx)
                                  .colorScheme
                                  .primary
                                  .withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(
                              Icons.palette_rounded,
                              color: Theme.of(ctx).colorScheme.primary,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            'Style & Background 🎨',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: isDark ? Colors.white : Colors.black87,
                            ),
                          ),
                        ],
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, size: 20),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // ── 1. Background Colors ──
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Background Color',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: isDark ? Colors.white70 : Colors.black54,
                        ),
                      ),
                      GestureDetector(
                        onTap: () {
                          Navigator.pop(ctx);
                          _showColorPickerSheet(onBg, onBgFaded);
                        },
                        child: Text(
                          '+ More Colors',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: Theme.of(ctx).colorScheme.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 44,
                    child: ListView.builder(
                      scrollDirection: Axis.horizontal,
                      itemCount: _palette.length,
                      itemBuilder: (context, i) {
                        final int colorVal = _palette[i]['color'] as int;
                        final bool sel = _selectedColor == colorVal;
                        return GestureDetector(
                          onTap: () {
                            setState(() {
                              _selectedColor = colorVal;
                              _selectedTheme = '';
                            });
                            setSheetState(() {});
                            _onChanged();
                          },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            width: sel ? 38 : 32,
                            height: sel ? 38 : 32,
                            margin: const EdgeInsets.only(right: 8),
                            decoration: BoxDecoration(
                              color: Color(colorVal),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: sel
                                    ? Theme.of(ctx).colorScheme.primary
                                    : (colorVal == 0xFFFFFFFF
                                        ? Colors.black26
                                        : Colors.black12),
                                width: sel ? 2.5 : 1,
                              ),
                              boxShadow: sel
                                  ? [
                                      BoxShadow(
                                        color: Color(colorVal)
                                            .withValues(alpha: 0.5),
                                        blurRadius: 6,
                                        spreadRadius: 1,
                                      )
                                    ]
                                  : null,
                            ),
                            child: sel
                                ? Icon(
                                    Icons.check,
                                    size: 16,
                                    color: ThemeData.estimateBrightnessForColor(
                                                Color(colorVal)) ==
                                            Brightness.dark
                                        ? Colors.white
                                        : const Color(0xFF0F172A),
                                  )
                                : null,
                          ),
                        );
                      },
                    ),
                  ),

                  const SizedBox(height: 18),

                  // ── 2. Artistic Themes ──
                  Text(
                    'Art Themes',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white70 : Colors.black54,
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 40,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: _themes.map((t) {
                        final String themeId = t['id'] as String;
                        final bool sel =
                            (themeId == 'none' && _selectedTheme.isEmpty) ||
                                _selectedTheme == themeId;
                        return GestureDetector(
                          onTap: () {
                            setState(() {
                              _selectedTheme = themeId == 'none' ? '' : themeId;
                            });
                            setSheetState(() {});
                            _onChanged();
                          },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            margin: const EdgeInsets.only(right: 8),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 6),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(14),
                              color: sel
                                  ? Theme.of(ctx)
                                      .colorScheme
                                      .primary
                                      .withValues(alpha: 0.15)
                                  : (isDark
                                      ? Colors.white.withValues(alpha: 0.05)
                                      : Colors.black.withValues(alpha: 0.04)),
                              border: Border.all(
                                color: sel
                                    ? Theme.of(ctx).colorScheme.primary
                                    : (isDark
                                        ? Colors.white12
                                        : Colors.black12),
                                width: sel ? 1.5 : 0.8,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  t['icon'] as IconData,
                                  size: 14,
                                  color: sel
                                      ? Theme.of(ctx).colorScheme.primary
                                      : (isDark
                                          ? Colors.white60
                                          : Colors.black54),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  t['label'] as String,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: sel
                                        ? Theme.of(ctx).colorScheme.primary
                                        : (isDark
                                            ? Colors.white70
                                            : Colors.black87),
                                    fontWeight: sel
                                        ? FontWeight.bold
                                        : FontWeight.normal,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),

                  const SizedBox(height: 18),

                  // ── 3. Background Patterns ──
                  Text(
                    'Paper Pattern',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white70 : Colors.black54,
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 40,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: _patterns.map((p) {
                        final int idx = p['index'] as int;
                        final bool sel = _selectedPattern == idx;
                        return GestureDetector(
                          onTap: () {
                            setState(() {
                              _selectedPattern = idx;
                            });
                            setSheetState(() {});
                            _onChanged();
                          },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            margin: const EdgeInsets.only(right: 8),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 6),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(14),
                              color: sel
                                  ? Theme.of(ctx)
                                      .colorScheme
                                      .primary
                                      .withValues(alpha: 0.15)
                                  : (isDark
                                      ? Colors.white.withValues(alpha: 0.05)
                                      : Colors.black.withValues(alpha: 0.04)),
                              border: Border.all(
                                color: sel
                                    ? Theme.of(ctx).colorScheme.primary
                                    : (isDark
                                        ? Colors.white12
                                        : Colors.black12),
                                width: sel ? 1.5 : 0.8,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  p['icon'] as IconData,
                                  size: 14,
                                  color: sel
                                      ? Theme.of(ctx).colorScheme.primary
                                      : (isDark
                                          ? Colors.white60
                                          : Colors.black54),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  p['label'] as String,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: sel
                                        ? Theme.of(ctx).colorScheme.primary
                                        : (isDark
                                            ? Colors.white70
                                            : Colors.black87),
                                    fontWeight: sel
                                        ? FontWeight.bold
                                        : FontWeight.normal,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _showColorPickerSheet(Color onBg, Color onBgFaded) {
    final List<Map<String, dynamic>> extendedColors = [
      {'color': 0xFF000000, 'name': 'Pure Black'},
      {'color': 0xFF0F172A, 'name': 'Slate Black'},
      {'color': 0xFF334155, 'name': 'Slate Gray'},
      {'color': 0xFF64748B, 'name': 'Cool Gray'},
      {'color': 0xFF94A3B8, 'name': 'Silver'},
      {'color': 0xFFFFFFFF, 'name': 'Pure White'},
      {'color': 0xFFDC2626, 'name': 'Crimson'},
      {'color': 0xFFEF4444, 'name': 'Bright Red'},
      {'color': 0xFFF43F5E, 'name': 'Rose'},
      {'color': 0xFFFF007F, 'name': 'Neon Pink'},
      {'color': 0xFFEC4899, 'name': 'Pink'},
      {'color': 0xFFD946EF, 'name': 'Fuchsia'},
      {'color': 0xFF8B5CF6, 'name': 'Violet'},
      {'color': 0xFF6366F1, 'name': 'Indigo'},
      {'color': 0xFF2563EB, 'name': 'Royal Blue'},
      {'color': 0xFF0284C7, 'name': 'Sky Blue'},
      {'color': 0xFF00E5FF, 'name': 'Cyan Glow'},
      {'color': 0xFF0D9488, 'name': 'Teal'},
      {'color': 0xFF10B981, 'name': 'Emerald'},
      {'color': 0xFF22C55E, 'name': 'Green'},
      {'color': 0xFF84CC16, 'name': 'Lime'},
      {'color': 0xFFEAB308, 'name': 'Yellow'},
      {'color': 0xFFF59E0B, 'name': 'Amber'},
      {'color': 0xFFFF9100, 'name': 'Orange'},
      {'color': 0xFFEA580C, 'name': 'Deep Orange'},
      {'color': 0xFFB45309, 'name': 'Bronze'},
      {'color': 0xFFA7F3D0, 'name': 'Pastel Mint'},
      {'color': 0xFFBAE6FD, 'name': 'Pastel Sky'},
      {'color': 0xFFFBCFE8, 'name': 'Pastel Pink'},
      {'color': 0xFFDDD6FE, 'name': 'Pastel Purple'},
    ];

    final HSVColor currentHsv = HSVColor.fromColor(Color(_brushColor));
    double selectedHue = currentHsv.hue;
    double selectedSat = currentHsv.saturation > 0.05 ? currentHsv.saturation : 0.9;
    double selectedVal = currentHsv.value > 0.05 ? currentHsv.value : 0.95;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final Color customLiveColor = HSVColor.fromAHSV(1.0, selectedHue, selectedSat, selectedVal).toColor();
            final int customLiveVal = customLiveColor.toARGB32();

            return Container(
              decoration: BoxDecoration(
                color: Theme.of(ctx).cardColor,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
              ),
              padding: EdgeInsets.fromLTRB(20, 16, 20, MediaQuery.of(ctx).padding.bottom + 24),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 36,
                        height: 4,
                        margin: const EdgeInsets.only(bottom: 16),
                        decoration: BoxDecoration(
                          color: isDark ? Colors.white24 : Colors.black12,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: Theme.of(ctx).colorScheme.primary.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(
                                Icons.palette_rounded,
                                color: Theme.of(ctx).colorScheme.primary,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              'Customize Brush Color',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: isDark ? Colors.white : Colors.black87,
                              ),
                            ),
                          ],
                        ),
                        IconButton(
                          icon: const Icon(Icons.close, size: 20),
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // ── Live Color Preview & Tuning Box ──
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: onBg.withValues(alpha: 0.04),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: onBg.withValues(alpha: 0.1)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Header: Preview + Hex + Brightness badge + Apply button
                          Row(
                            children: [
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 100),
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(
                                  color: customLiveColor,
                                  shape: BoxShape.circle,
                                  border: Border.all(color: onBg.withValues(alpha: 0.35), width: 2),
                                  boxShadow: [
                                    BoxShadow(
                                      color: customLiveColor.withValues(alpha: 0.5),
                                      blurRadius: 10,
                                      spreadRadius: 1.5,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Text(
                                          '#${customLiveVal.toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}',
                                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: onBg),
                                        ),
                                        const SizedBox(width: 8),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: onBg.withValues(alpha: 0.08),
                                            borderRadius: BorderRadius.circular(6),
                                          ),
                                          child: Text(
                                            '☀️ ${(selectedVal * 100).toInt()}%',
                                            style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: onBgFaded),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'Tone: ${selectedHue.toInt()}°  •  Sat: ${(selectedSat * 100).toInt()}%',
                                      style: TextStyle(fontSize: 11, color: onBgFaded, fontWeight: FontWeight.w500),
                                    ),
                                  ],
                                ),
                              ),
                              ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Theme.of(ctx).colorScheme.primary,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                  elevation: 0,
                                ),
                                onPressed: () {
                                  setState(() {
                                    _brushColor = customLiveVal;
                                    if (_activeShape != null) {
                                      _activeShape!.color = customLiveVal;
                                    }
                                  });
                                  Navigator.pop(ctx);
                                },
                                child: const Text('Apply', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                              ),
                            ],
                          ),

                          const SizedBox(height: 16),

                          // 1. Hue Slider (Rainbow Color Tone)
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: [
                                  Icon(Icons.palette_outlined, size: 14, color: onBgFaded),
                                  const SizedBox(width: 5),
                                  Text(
                                    'Color Hue (Tone)',
                                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: onBg),
                                  ),
                                ],
                              ),
                              Text(
                                '${selectedHue.toInt()}°',
                                style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: onBgFaded),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Container(
                            height: 16,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(8),
                              gradient: const LinearGradient(
                                colors: [
                                  Color(0xFFFF0000),
                                  Color(0xFFFFFF00),
                                  Color(0xFF00FF00),
                                  Color(0xFF00FFFF),
                                  Color(0xFF0000FF),
                                  Color(0xFFFF00FF),
                                  Color(0xFFFF0000),
                                ],
                              ),
                            ),
                            child: SliderTheme(
                              data: SliderThemeData(
                                trackHeight: 0,
                                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 9),
                                thumbColor: Colors.white,
                                overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
                              ),
                              child: Slider(
                                value: selectedHue,
                                min: 0.0,
                                max: 360.0,
                                onChanged: (val) {
                                  setSheetState(() {
                                    selectedHue = val;
                                  });
                                },
                              ),
                            ),
                          ),

                          const SizedBox(height: 14),

                          // 2. Brightness / Lightness Slider (Dark to Bright)
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: [
                                  Icon(Icons.wb_sunny_outlined, size: 14, color: onBgFaded),
                                  const SizedBox(width: 5),
                                  Text(
                                    'Brightness / Lightness',
                                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: onBg),
                                  ),
                                ],
                              ),
                              Text(
                                '${(selectedVal * 100).toInt()}%',
                                style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: onBgFaded),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Container(
                            height: 16,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(8),
                              gradient: LinearGradient(
                                colors: [
                                  Colors.black,
                                  HSVColor.fromAHSV(1.0, selectedHue, selectedSat, 0.5).toColor(),
                                  HSVColor.fromAHSV(1.0, selectedHue, selectedSat, 1.0).toColor(),
                                ],
                              ),
                            ),
                            child: SliderTheme(
                              data: SliderThemeData(
                                trackHeight: 0,
                                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 9),
                                thumbColor: Colors.white,
                                overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
                              ),
                              child: Slider(
                                value: selectedVal.clamp(0.0, 1.0),
                                min: 0.0,
                                max: 1.0,
                                onChanged: (val) {
                                  setSheetState(() {
                                    selectedVal = val;
                                  });
                                },
                              ),
                            ),
                          ),

                          const SizedBox(height: 14),

                          // 3. Saturation / Vibrancy Slider (Soft Pastel to Vivid)
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: [
                                  Icon(Icons.opacity_rounded, size: 14, color: onBgFaded),
                                  const SizedBox(width: 5),
                                  Text(
                                    'Saturation / Vibrancy',
                                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: onBg),
                                  ),
                                ],
                              ),
                              Text(
                                '${(selectedSat * 100).toInt()}%',
                                style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: onBgFaded),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Container(
                            height: 16,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(8),
                              gradient: LinearGradient(
                                colors: [
                                  HSVColor.fromAHSV(1.0, selectedHue, 0.0, selectedVal).toColor(),
                                  HSVColor.fromAHSV(1.0, selectedHue, 1.0, selectedVal).toColor(),
                                ],
                              ),
                            ),
                            child: SliderTheme(
                              data: SliderThemeData(
                                trackHeight: 0,
                                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 9),
                                thumbColor: Colors.white,
                                overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
                              ),
                              child: Slider(
                                value: selectedSat.clamp(0.0, 1.0),
                                min: 0.0,
                                max: 1.0,
                                onChanged: (val) {
                                  setSheetState(() {
                                    selectedSat = val;
                                  });
                                },
                              ),
                            ),
                          ),

                          const SizedBox(height: 14),

                          // 4. Quick Brightness Presets (Dark, Balanced, Bright, Vivid)
                          Row(
                            children: [
                              Text(
                                'Brightness Presets:',
                                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: onBgFaded),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    _buildBrightnessPresetPill('Dark (30%)', 0.30, selectedVal, onBg, () {
                                      setSheetState(() => selectedVal = 0.30);
                                    }),
                                    _buildBrightnessPresetPill('Medium (60%)', 0.60, selectedVal, onBg, () {
                                      setSheetState(() => selectedVal = 0.60);
                                    }),
                                    _buildBrightnessPresetPill('Bright (85%)', 0.85, selectedVal, onBg, () {
                                      setSheetState(() => selectedVal = 0.85);
                                    }),
                                    _buildBrightnessPresetPill('Vivid (100%)', 1.00, selectedVal, onBg, () {
                                      setSheetState(() => selectedVal = 1.00);
                                    }),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 16),
                    Text(
                      'Preset Swatches',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: isDark ? Colors.white70 : Colors.black54,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: extendedColors.map((item) {
                        final int colVal = item['color'] as int;
                        final bool sel = _brushColor == colVal;
                        return GestureDetector(
                          onTap: () {
                            setState(() {
                              _brushColor = colVal;
                              if (_activeShape != null) {
                                _activeShape!.color = colVal;
                              }
                            });
                            Navigator.pop(ctx);
                          },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 150),
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: Color(colVal),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: sel ? Theme.of(ctx).colorScheme.primary : (colVal == 0xFFFFFFFF ? Colors.black26 : Colors.transparent),
                                width: sel ? 3.0 : 1.0,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Color(colVal).withValues(alpha: sel ? 0.5 : 0.2),
                                  blurRadius: sel ? 8.0 : 3.0,
                                  spreadRadius: sel ? 1.0 : 0.0,
                                ),
                              ],
                            ),
                            child: sel
                                ? Icon(
                                    Icons.check,
                                    size: 18,
                                    color: ThemeData.estimateBrightnessForColor(Color(colVal)) == Brightness.dark
                                        ? Colors.white
                                        : Colors.black87,
                                  )
                                : null,
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildBrightnessPresetPill(String label, double val, double currentVal, Color onBg, VoidCallback onTap) {
    final bool isSelected = (currentVal - val).abs() < 0.08;
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: BoxDecoration(
          color: isSelected ? Theme.of(context).colorScheme.primary : onBg.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          label.split(' ').first,
          style: TextStyle(
            fontSize: 10,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
            color: isSelected ? Colors.white : onBg,
          ),
        ),
      ),
    );
  }

  void _addShapeOrIcon(String type, {double size = 100.0, int? customColor}) {
    if (_activeShape != null) {
      _commitActiveShape();
    }

    final int strokeColor = customColor ?? _brushColor;
    final bool glow = _brushType == 'neon';
    final double opacity = _brushType == 'highlight' ? 0.4 : 1.0;
    final double width = _brushWidth.clamp(2.0, 10.0);

    final RenderBox? box = _canvasKey.currentContext?.findRenderObject() as RenderBox?;
    final Size canvasSize = box?.size ?? const Size(360, 600);
    final double cx = canvasSize.width > 0 ? canvasSize.width / 2 : 180.0;
    final double cy = 200.0 + ((_strokes.length * 24) % 200);

    setState(() {
      _activeShape = ActiveShape(
        id: type,
        center: Offset(cx, cy),
        size: size,
        color: strokeColor,
        strokeWidth: width,
        isGlow: glow,
        opacity: opacity,
      );
    });
  }

  void _commitActiveShape() {
    if (_activeShape == null) return;
    _saveToUndoHistory();
    setState(() {
      _placedShapes.add(_activeShape!);
      _activeShape = null;
    });
    _onChanged();
  }

  Widget _buildActiveShapeOverlay(Color onBg, Color onBgFaded) {
    if (_activeShape == null) return const SizedBox.shrink();

    final shape = _activeShape!;
    final double boxSize = shape.size + 32;
    final double left = shape.center.dx - boxSize / 2;
    final double top = shape.center.dy - boxSize / 2;

    return Stack(
      children: [
        // 1. Live Shape Preview
        Positioned.fill(
          child: IgnorePointer(
            child: CustomPaint(
              painter: NoteDrawingPainter(
                strokes: [],
                shapes: [shape],
              ),
            ),
          ),
        ),

        // 2. Movable and Resizable Transform Box
        Positioned(
          left: left,
          top: top,
          width: boxSize,
          height: boxSize,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // Center Drag to Move Box
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onPanUpdate: (details) {
                    setState(() {
                      shape.center += details.delta;
                    });
                  },
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.85),
                        width: 1.8,
                      ),
                      color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.05),
                    ),
                  ),
                ),
              ),

              // 4 Corner Resize Handles
              Positioned(
                top: -12,
                left: -12,
                child: _buildResizeHandle(
                  onPanUpdate: (d) {
                    setState(() {
                      shape.size = (shape.size - (d.delta.dx + d.delta.dy)).clamp(30.0, 450.0);
                    });
                  },
                ),
              ),
              Positioned(
                top: -12,
                right: -12,
                child: _buildResizeHandle(
                  onPanUpdate: (d) {
                    setState(() {
                      shape.size = (shape.size + (d.delta.dx - d.delta.dy)).clamp(30.0, 450.0);
                    });
                  },
                ),
              ),
              Positioned(
                bottom: -12,
                left: -12,
                child: _buildResizeHandle(
                  onPanUpdate: (d) {
                    setState(() {
                      shape.size = (shape.size - (d.delta.dx - d.delta.dy)).clamp(30.0, 450.0);
                    });
                  },
                ),
              ),
              Positioned(
                bottom: -12,
                right: -12,
                child: _buildResizeHandle(
                  onPanUpdate: (d) {
                    setState(() {
                      shape.size = (shape.size + (d.delta.dx + d.delta.dy)).clamp(30.0, 450.0);
                    });
                  },
                ),
              ),
            ],
          ),
        ),

        // 3. Floating Controls Bar with direct - / + buttons and slider
        Positioned(
          left: shape.center.dx - 180,
          top: (top - 54).clamp(8.0, double.infinity),
          width: 360,
          child: Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: Theme.of(context).cardColor,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                  color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.4),
                  width: 1.2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.28),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Delete Button
                  GestureDetector(
                    onTap: () {
                      HapticFeedback.lightImpact();
                      setState(() {
                        _activeShape = null;
                      });
                    },
                    child: Container(
                      padding: const EdgeInsets.all(5),
                      decoration: BoxDecoration(
                        color: Colors.redAccent.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.delete_outline_rounded, size: 16, color: Colors.redAccent),
                    ),
                  ),
                  const SizedBox(width: 5),
                  // Color Dot (Recolor)
                  GestureDetector(
                    onTap: () => _showColorPickerSheet(onBg, onBgFaded),
                    child: Container(
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(
                        color: Color(shape.color),
                        shape: BoxShape.circle,
                        border: Border.all(color: onBg.withValues(alpha: 0.3), width: 1.5),
                      ),
                    ),
                  ),
                  const SizedBox(width: 5),

                  // Quick Decrease Size Button (-)
                  GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() {
                        shape.size = (shape.size - 15.0).clamp(30.0, 450.0);
                      });
                    },
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: onBg.withValues(alpha: 0.08),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(Icons.remove, size: 13, color: onBg),
                    ),
                  ),

                  // Interactive Size Slider
                  SizedBox(
                    width: 70,
                    child: SliderTheme(
                      data: SliderThemeData(
                        trackHeight: 2,
                        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                        thumbColor: Theme.of(context).colorScheme.primary,
                        activeTrackColor: Theme.of(context).colorScheme.primary,
                        inactiveTrackColor: onBg.withValues(alpha: 0.15),
                        overlayShape: const RoundSliderOverlayShape(overlayRadius: 10),
                      ),
                      child: Slider(
                        value: shape.size.clamp(30.0, 450.0),
                        min: 30.0,
                        max: 450.0,
                        onChanged: (val) {
                          setState(() {
                            shape.size = val;
                          });
                        },
                      ),
                    ),
                  ),

                  // Quick Increase Size Button (+)
                  GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() {
                        shape.size = (shape.size + 15.0).clamp(30.0, 450.0);
                      });
                    },
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: onBg.withValues(alpha: 0.08),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(Icons.add, size: 13, color: onBg),
                    ),
                  ),

                  const SizedBox(width: 5),
                  // Glow Toggle
                  GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() {
                        shape.isGlow = !shape.isGlow;
                      });
                    },
                    child: Container(
                      padding: const EdgeInsets.all(5),
                      decoration: BoxDecoration(
                        color: shape.isGlow
                            ? Colors.cyanAccent.withValues(alpha: 0.2)
                            : onBg.withValues(alpha: 0.08),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.blur_on_rounded,
                        size: 15,
                        color: shape.isGlow ? Colors.cyanAccent : onBgFaded,
                      ),
                    ),
                  ),
                  const SizedBox(width: 5),

                  // Commit / Lock Place Button
                  GestureDetector(
                    onTap: () {
                      HapticFeedback.mediumImpact();
                      _commitActiveShape();
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFF10B981),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.check_rounded, size: 13, color: Colors.white),
                          SizedBox(width: 2),
                          Text(
                            'Place',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildResizeHandle({required void Function(DragUpdateDetails) onPanUpdate}) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onPanUpdate: onPanUpdate,
      child: Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.primary,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 2.2),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.3),
              blurRadius: 5,
              spreadRadius: 1,
            ),
          ],
        ),
        child: const Icon(Icons.open_in_full_rounded, size: 12, color: Colors.white),
      ),
    );
  }

  void _showShapesAndIconsSheet(Color onBg, Color onBgFaded) {
    const List<int> presetBrushColors = [
      0xFF0F172A, // 1. Ink Black
      0xFF2563EB, // 2. Royal Blue
      0xFF00E5FF, // 3. Cyan Glow
      0xFF10B981, // 4. Emerald Green
      0xFF84CC16, // 5. Lime Green
      0xFFEAB308, // 6. Yellow
      0xFFFF9100, // 7. Orange
      0xFFEF4444, // 8. Bright Red
      0xFFFF007F, // 9. Neon Pink
    ];

    final List<Map<String, dynamic>> shapesList = [
      {'id': 'rect', 'name': 'Rectangle', 'icon': Icons.crop_square_rounded},
      {'id': 'circle', 'name': 'Circle', 'icon': Icons.circle_outlined},
      {'id': 'triangle', 'name': 'Triangle', 'icon': Icons.change_history_rounded},
      {'id': 'star', 'name': 'Star', 'icon': Icons.star_border_rounded},
      {'id': 'heart', 'name': 'Heart', 'icon': Icons.favorite_border_rounded},
      {'id': 'diamond', 'name': 'Diamond', 'icon': Icons.diamond_outlined},
      {'id': 'arrow_right', 'name': 'Arrow', 'icon': Icons.arrow_right_alt_rounded},
      {'id': 'arrow_double', 'name': 'Bi-Arrow', 'icon': Icons.compare_arrows_rounded},
      {'id': 'shield', 'name': 'Shield', 'icon': Icons.shield_outlined},
      {'id': 'cloud', 'name': 'Cloud', 'icon': Icons.cloud_outlined},
      {'id': 'bubble', 'name': 'Bubble', 'icon': Icons.chat_bubble_outline_rounded},
      {'id': 'polygon', 'name': 'Hexagon', 'icon': Icons.hexagon_outlined},
    ];

    final List<Map<String, dynamic>> iconsList = [
      {'id': 'checkmark', 'name': 'Checkmark', 'icon': Icons.check_circle_outline_rounded},
      {'id': 'cross', 'name': 'Cross', 'icon': Icons.cancel_outlined},
      {'id': 'sparkle', 'name': 'Sparkle', 'icon': Icons.auto_awesome_rounded},
      {'id': 'lightning', 'name': 'Lightning', 'icon': Icons.bolt_rounded},
      {'id': 'lightbulb', 'name': 'Idea Bulb', 'icon': Icons.lightbulb_outline_rounded},
      {'id': 'warning', 'name': 'Alert', 'icon': Icons.warning_amber_rounded},
      {'id': 'target', 'name': 'Target', 'icon': Icons.track_changes_rounded},
      {'id': 'lock', 'name': 'Lock', 'icon': Icons.lock_outline_rounded},
      {'id': 'key', 'name': 'Key', 'icon': Icons.key_rounded},
      {'id': 'pin', 'name': 'Pushpin', 'icon': Icons.push_pin_outlined},
      {'id': 'thumb_up', 'name': 'Thumbs Up', 'icon': Icons.thumb_up_alt_outlined},
      {'id': 'smile', 'name': 'Smile', 'icon': Icons.sentiment_satisfied_alt_rounded},
    ];

    int activeTab = 0; // 0: Shapes, 1: Icons
    double selectedShapeSize = 100.0;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final activeList = activeTab == 0 ? shapesList : iconsList;

            return Container(
              decoration: BoxDecoration(
                color: Theme.of(ctx).cardColor,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
              ),
              padding: EdgeInsets.fromLTRB(20, 16, 20, MediaQuery.of(ctx).padding.bottom + 20),
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(ctx).size.height * 0.78,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 14),
                      decoration: BoxDecoration(
                        color: isDark ? Colors.white24 : Colors.black12,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),

                  // Header with title, current color preview and close
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(7),
                            decoration: BoxDecoration(
                              color: Theme.of(ctx).colorScheme.primary.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(
                              Icons.category_rounded,
                              color: Theme.of(ctx).colorScheme.primary,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            'Shapes & Icons ✨',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                              color: isDark ? Colors.white : Colors.black87,
                            ),
                          ),
                        ],
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, size: 20),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),

                  const SizedBox(height: 10),

                  // ── Color Selection Strip directly in the sheet ──
                  Row(
                    children: [
                      Text(
                        'Color:',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: onBgFaded,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            ...presetBrushColors.map((colVal) {
                              final bool sel = _brushColor == colVal;
                              return GestureDetector(
                                onTap: () {
                                  setState(() {
                                    _brushColor = colVal;
                                    if (_activeShape != null) {
                                      _activeShape!.color = colVal;
                                    }
                                  });
                                  setSheetState(() {});
                                },
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 150),
                                  width: 24,
                                  height: 24,
                                  decoration: BoxDecoration(
                                    color: Color(colVal),
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: sel
                                          ? onBg
                                          : (colVal == 0xFFFFFFFF || colVal == 0xFF0F172A
                                              ? onBg.withValues(alpha: 0.25)
                                              : Colors.transparent),
                                      width: sel ? 2.2 : 0.8,
                                    ),
                                    boxShadow: [
                                      if (sel)
                                        BoxShadow(
                                          color: Color(colVal).withValues(alpha: 0.5),
                                          blurRadius: 4,
                                          spreadRadius: 1,
                                        ),
                                    ],
                                  ),
                                  child: sel
                                      ? Icon(
                                          Icons.check,
                                          size: 12,
                                          color: ThemeData.estimateBrightnessForColor(Color(colVal)) == Brightness.dark
                                              ? Colors.white
                                              : Colors.black87,
                                        )
                                      : null,
                                ),
                              );
                            }),
                            // Custom Color Button
                            Builder(
                              builder: (context) {
                                final bool isCustomSelected = !presetBrushColors.contains(_brushColor);
                                return GestureDetector(
                                  onTap: () {
                                    Navigator.pop(ctx);
                                    _showColorPickerSheet(onBg, onBgFaded);
                                  },
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 150),
                                    width: 24,
                                    height: 24,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: isCustomSelected ? Color(_brushColor) : null,
                                      gradient: isCustomSelected
                                          ? null
                                          : const SweepGradient(
                                              colors: [
                                                Colors.red,
                                                Colors.amber,
                                                Colors.green,
                                                Colors.cyan,
                                                Colors.blue,
                                                Colors.purple,
                                                Colors.pink,
                                                Colors.red,
                                              ],
                                            ),
                                      border: Border.all(
                                        color: isCustomSelected ? onBg : onBg.withValues(alpha: 0.35),
                                        width: isCustomSelected ? 2.2 : 1.0,
                                      ),
                                    ),
                                    child: Icon(
                                      isCustomSelected ? Icons.check : Icons.colorize_rounded,
                                      size: 12,
                                      color: isCustomSelected
                                          ? (ThemeData.estimateBrightnessForColor(Color(_brushColor)) == Brightness.dark
                                              ? Colors.white
                                              : Colors.black87)
                                          : Colors.white,
                                    ),
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 12),

                  // Size & Style Pill Controls
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      // Category Switcher Tab Pills
                      Container(
                        decoration: BoxDecoration(
                          color: onBg.withValues(alpha: 0.07),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        padding: const EdgeInsets.all(3),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            GestureDetector(
                              onTap: () => setSheetState(() => activeTab = 0),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                decoration: BoxDecoration(
                                  color: activeTab == 0 ? Theme.of(ctx).colorScheme.primary : Colors.transparent,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  'Shapes (12)',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: activeTab == 0 ? Colors.white : onBgFaded,
                                  ),
                                ),
                              ),
                            ),
                            GestureDetector(
                              onTap: () => setSheetState(() => activeTab = 1),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                decoration: BoxDecoration(
                                  color: activeTab == 1 ? Theme.of(ctx).colorScheme.primary : Colors.transparent,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  'Icons (12)',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: activeTab == 1 ? Colors.white : onBgFaded,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                      // Size Presets (S / M / L)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ...[
                            {'label': 'S', 'size': 60.0},
                            {'label': 'M', 'size': 100.0},
                            {'label': 'L', 'size': 160.0},
                          ].map((s) {
                            final double sz = s['size'] as double;
                            final bool sel = selectedShapeSize == sz;
                            return GestureDetector(
                              onTap: () => setSheetState(() => selectedShapeSize = sz),
                              child: Container(
                                margin: const EdgeInsets.only(left: 4),
                                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                                decoration: BoxDecoration(
                                  color: sel ? onBg.withValues(alpha: 0.18) : onBg.withValues(alpha: 0.04),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: sel ? onBg.withValues(alpha: 0.5) : Colors.transparent,
                                    width: 1,
                                  ),
                                ),
                                child: Text(
                                  s['label'] as String,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: sel ? FontWeight.bold : FontWeight.w500,
                                    color: sel ? onBg : onBgFaded,
                                  ),
                                ),
                              ),
                            );
                          }),
                        ],
                      ),
                    ],
                  ),

                  const SizedBox(height: 12),

                  // ── Shapes & Icons Grid ──
                  Expanded(
                    child: GridView.builder(
                      shrinkWrap: true,
                      physics: const BouncingScrollPhysics(),
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 4,
                        childAspectRatio: 0.95,
                        crossAxisSpacing: 10,
                        mainAxisSpacing: 10,
                      ),
                      itemCount: activeList.length,
                      itemBuilder: (context, i) {
                        final item = activeList[i];
                        final String id = item['id'] as String;
                        final String name = item['name'] as String;
                        final IconData icon = item['icon'] as IconData;

                        return GestureDetector(
                          onTap: () {
                            HapticFeedback.lightImpact();
                            _addShapeOrIcon(id, size: selectedShapeSize, customColor: _brushColor);
                            Navigator.pop(ctx);
                            if (mounted) {
                              EnhancedDialog.showSuccessSnackbar(context, 'Added $name to sketch!');
                            }
                          },
                          child: Container(
                            decoration: BoxDecoration(
                              color: onBg.withValues(alpha: 0.04),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: onBg.withValues(alpha: 0.09),
                                width: 1,
                              ),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: Color(_brushColor).withValues(alpha: 0.12),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    icon,
                                    size: 24,
                                    color: Color(_brushColor),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  name,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: onBg,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildDrawingToolbar(Color onBg, Color onBgFaded, Color dividerColor) {
    const List<int> presetBrushColors = [
      0xFF0F172A, // 1. Ink Black
      0xFF2563EB, // 2. Royal Blue
      0xFF00E5FF, // 3. Cyan Glow
      0xFF10B981, // 4. Emerald Green
      0xFF84CC16, // 5. Lime Green
      0xFFEAB308, // 6. Yellow
      0xFFFF9100, // 7. Orange
      0xFFEF4444, // 8. Bright Red
      0xFFFF007F, // 9. Neon Pink
    ];

    final List<Map<String, dynamic>> brushTypes = [
      {'type': 'solid', 'icon': Icons.edit_rounded, 'label': 'Pen'},
      {'type': 'neon', 'icon': Icons.brush_rounded, 'label': 'Neon'},
      {'type': 'highlight', 'icon': Icons.border_color_rounded, 'label': 'Marker'},
      {'type': 'eraser', 'icon': Icons.cleaning_services_rounded, 'label': 'Eraser'},
      {'type': 'shapes', 'icon': Icons.category_rounded, 'label': 'Shapes'},
    ];

    IconData getIconForType(String type) {
      if (type == 'neon') return Icons.brush_rounded;
      if (type == 'solid') return Icons.edit_rounded;
      if (type == 'highlight') return Icons.border_color_rounded;
      if (type == 'shapes') return Icons.category_rounded;
      return Icons.cleaning_services_rounded;
    }

    return Container(
      decoration: BoxDecoration(
        color: Color(_selectedColor),
        border: Border(top: BorderSide(color: dividerColor, width: 0.8)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 10,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // ── Row 1: Structured Actions Bar (Mode Toggle | Undo & Redo | Clear) ──
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // Draw / Scroll Mode Toggle Pill
              GestureDetector(
                onTap: () {
                  setState(() {
                    _isScrollEnabled = !_isScrollEnabled;
                  });
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    color: _isScrollEnabled
                        ? Colors.blueAccent.withValues(alpha: 0.18)
                        : onBg.withValues(alpha: 0.08),
                    border: Border.all(
                      color: _isScrollEnabled ? Colors.blueAccent : onBg.withValues(alpha: 0.15),
                      width: 1.2,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _isScrollEnabled ? Icons.pan_tool_rounded : Icons.edit_rounded,
                        size: 14,
                        color: _isScrollEnabled ? Colors.blueAccent : onBg,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        _isScrollEnabled ? 'Pan Mode' : 'Draw Mode',
                        style: TextStyle(
                          fontSize: 11,
                          color: _isScrollEnabled ? Colors.blueAccent : onBg,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Container(
                decoration: BoxDecoration(
                  color: onBg.withValues(alpha: 0.07),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: onBg.withValues(alpha: 0.12),
                    width: 1,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    InkWell(
                      onTap: _undoHistory.isNotEmpty ? _undoDrawing : null,
                      borderRadius: const BorderRadius.horizontal(left: Radius.circular(14)),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        child: Row(
                          children: [
                            Icon(
                              Icons.undo_rounded,
                              size: 17,
                              color: _undoHistory.isNotEmpty ? onBg : onBgFaded.withValues(alpha: 0.3),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              'Undo',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: _undoHistory.isNotEmpty ? onBg : onBgFaded.withValues(alpha: 0.3),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Container(
                      width: 1,
                      height: 16,
                      color: onBg.withValues(alpha: 0.15),
                    ),
                    // Redo Button
                    InkWell(
                      onTap: _redoHistory.isNotEmpty ? _redoDrawing : null,
                      borderRadius: const BorderRadius.horizontal(right: Radius.circular(14)),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        child: Row(
                          children: [
                            Text(
                              'Redo',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: _redoHistory.isNotEmpty ? onBg : onBgFaded.withValues(alpha: 0.3),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Icon(
                              Icons.redo_rounded,
                              size: 17,
                              color: _redoHistory.isNotEmpty ? onBg : onBgFaded.withValues(alpha: 0.3),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // Clear Canvas Action Button
              GestureDetector(
                onTap: _strokes.isNotEmpty
                    ? () {
                        showDialog(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                            title: const Text('Clear Drawing?'),
                            content: const Text('Are you sure you want to clear the entire sketch canvas?'),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(ctx),
                                child: const Text('Cancel'),
                              ),
                              ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.redAccent,
                                  foregroundColor: Colors.white,
                                ),
                                onPressed: () {
                                  Navigator.pop(ctx);
                                  _clearCanvas();
                                },
                                child: const Text('Clear All'),
                              ),
                            ],
                          ),
                        );
                      }
                    : null,
                child: Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: _strokes.isNotEmpty ? Colors.redAccent.withValues(alpha: 0.12) : onBg.withValues(alpha: 0.05),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    Icons.delete_sweep_rounded,
                    size: 18,
                    color: _strokes.isNotEmpty ? Colors.redAccent : onBgFaded.withValues(alpha: 0.3),
                  ),
                ),
              ),

              // Hide / Minimize Drawing Controller Button
              GestureDetector(
                onTap: () {
                  setState(() {
                    _toolbarVisible = false;
                  });
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  decoration: BoxDecoration(
                    color: onBg.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: onBg.withValues(alpha: 0.15),
                      width: 1,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 17,
                        color: onBg,
                      ),
                      const SizedBox(width: 2),
                      Text(
                        'Hide',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: onBg,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 8),

          // ── Row 2: Brush Type Selector (Pen, Neon, Marker, Eraser) ──
          Row(
            children: brushTypes.map((t) {
              final String type = t['type'] as String;
              final bool sel = _brushType == type;
              return Expanded(
                child: GestureDetector(
                  onTap: () {
                    if (type == 'shapes') {
                      _showShapesAndIconsSheet(onBg, onBgFaded);
                    } else {
                      setState(() {
                        _brushType = type;
                      });
                    }
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      color: sel ? onBg.withValues(alpha: 0.15) : Colors.transparent,
                      border: Border.all(
                        color: sel ? onBg.withValues(alpha: 0.5) : onBg.withValues(alpha: 0.12),
                        width: sel ? 1.4 : 0.8,
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          getIconForType(type),
                          size: 14,
                          color: sel ? onBg : onBgFaded,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          t['label'] as String,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: sel ? onBg : onBgFaded,
                            fontWeight: sel ? FontWeight.bold : FontWeight.normal,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }).toList(),
          ),

          // ── Row 3: 9 Preset Colors + 10th Custom Color Customizer (No Swapping/Scrolling) ──
          if (_brushType != 'eraser') ...[
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                ...presetBrushColors.map((colVal) {
                  final bool sel = _brushColor == colVal;
                  return GestureDetector(
                    onTap: () {
                      setState(() {
                        _brushColor = colVal;
                        if (_activeShape != null) {
                          _activeShape!.color = colVal;
                        }
                      });
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      width: 27,
                      height: 27,
                      decoration: BoxDecoration(
                        color: Color(colVal),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: sel
                              ? onBg
                              : (colVal == 0xFFFFFFFF || colVal == 0xFF0F172A
                                  ? onBg.withValues(alpha: 0.25)
                                  : Colors.transparent),
                          width: sel ? 2.5 : 0.8,
                        ),
                        boxShadow: [
                          if (sel)
                            BoxShadow(
                              color: Color(colVal).withValues(alpha: 0.5),
                              blurRadius: 5,
                              spreadRadius: 1,
                            ),
                        ],
                      ),
                      child: sel
                          ? Icon(
                              Icons.check,
                              size: 13,
                              color: ThemeData.estimateBrightnessForColor(Color(colVal)) == Brightness.dark
                                  ? Colors.white
                                  : Colors.black87,
                            )
                          : null,
                    ),
                  );
                }),
                // ── 10th Item: Color Customize Button ──
                Builder(
                  builder: (context) {
                    final bool isCustomSelected = !presetBrushColors.contains(_brushColor);
                    return GestureDetector(
                      onTap: () => _showColorPickerSheet(onBg, onBgFaded),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 150),
                        width: 27,
                        height: 27,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isCustomSelected ? Color(_brushColor) : null,
                          gradient: isCustomSelected
                              ? null
                              : const SweepGradient(
                                  colors: [
                                    Colors.red,
                                    Colors.amber,
                                    Colors.green,
                                    Colors.cyan,
                                    Colors.blue,
                                    Colors.purple,
                                    Colors.pink,
                                    Colors.red,
                                  ],
                                ),
                          border: Border.all(
                            color: isCustomSelected ? onBg : onBg.withValues(alpha: 0.35),
                            width: isCustomSelected ? 2.5 : 1.2,
                          ),
                          boxShadow: [
                            if (isCustomSelected)
                              BoxShadow(
                                color: Color(_brushColor).withValues(alpha: 0.5),
                                blurRadius: 5,
                                spreadRadius: 1,
                              ),
                          ],
                        ),
                        child: Icon(
                          isCustomSelected ? Icons.check : Icons.colorize_rounded,
                          size: 13,
                          color: isCustomSelected
                              ? (ThemeData.estimateBrightnessForColor(Color(_brushColor)) == Brightness.dark
                                  ? Colors.white
                                  : Colors.black87)
                              : Colors.white,
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ],

          const SizedBox(height: 6),

          // ── Row 4: Size Presets & Smooth Thickness Slider ──
          Row(
            children: [
              // Quick thickness presets
              ...[2.0, 5.0, 10.0, 18.0].map((size) {
                final bool sel = (_brushWidth - size).abs() < 1.5;
                return GestureDetector(
                  onTap: () {
                    setState(() {
                      _brushWidth = size;
                    });
                  },
                  child: Container(
                    margin: const EdgeInsets.only(right: 5),
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      color: sel ? onBg.withValues(alpha: 0.18) : onBg.withValues(alpha: 0.05),
                      border: Border.all(
                        color: sel ? onBg.withValues(alpha: 0.4) : Colors.transparent,
                        width: 1,
                      ),
                    ),
                    child: Text(
                      '${size.toInt()}px',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: sel ? FontWeight.bold : FontWeight.w500,
                        color: sel ? onBg : onBgFaded,
                      ),
                    ),
                  ),
                );
              }),
              const SizedBox(width: 4),
              // Slider
              Expanded(
                child: SliderTheme(
                  data: SliderThemeData(
                    activeTrackColor: onBg.withValues(alpha: 0.7),
                    inactiveTrackColor: onBg.withValues(alpha: 0.12),
                    thumbColor: onBg,
                    overlayColor: onBg.withValues(alpha: 0.1),
                    trackHeight: 2.0,
                    thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
                  ),
                  child: Slider(
                    value: _brushWidth,
                    min: 1.0,
                    max: 30.0,
                    onChanged: (val) {
                      setState(() {
                        _brushWidth = val;
                      });
                    },
                  ),
                ),
              ),
              // Live Stroke Preview Dot
              Container(
                width: 22,
                height: 22,
                alignment: Alignment.center,
                child: Container(
                  width: _brushWidth.clamp(3.0, 20.0),
                  height: _brushWidth.clamp(3.0, 20.0),
                  decoration: BoxDecoration(
                    color: _brushType == 'eraser' ? onBgFaded : Color(_brushColor),
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ─── Drawing Path Models & Serializers ──────────────────────────────────────

class DrawingPoint {
  final double x;
  final double y;

  DrawingPoint({required this.x, required this.y});

  Map<String, dynamic> toJson() => {'x': x, 'y': y};

  factory DrawingPoint.fromJson(Map<String, dynamic> json) {
    return DrawingPoint(
      x: (json['x'] as num).toDouble(),
      y: (json['y'] as num).toDouble(),
    );
  }
}

class DrawingStroke {
  final List<DrawingPoint> points;
  final int color;
  final double strokeWidth;
  final bool isGlow;
  final double opacity;

  DrawingStroke({
    required this.points,
    required this.color,
    required this.strokeWidth,
    required this.isGlow,
    required this.opacity,
  });

  Map<String, dynamic> toJson() => {
        'points': points.map((p) => p.toJson()).toList(),
        'color': color,
        'strokeWidth': strokeWidth,
        'isGlow': isGlow,
        'opacity': opacity,
      };

  factory DrawingStroke.fromJson(Map<String, dynamic> json) {
    var list = json['points'] as List;
    return DrawingStroke(
      points: list.map((p) => DrawingPoint.fromJson(p)).toList(),
      color: json['color'] as int,
      strokeWidth: (json['strokeWidth'] as num).toDouble(),
      isGlow: json['isGlow'] as bool? ?? false,
      opacity: (json['opacity'] as num?)?.toDouble() ?? 1.0,
    );
  }
}

class ActiveShape {
  final String id;
  Offset center;
  double size;
  int color;
  double strokeWidth;
  bool isGlow;
  double opacity;

  ActiveShape({
    required this.id,
    required this.center,
    required this.size,
    required this.color,
    required this.strokeWidth,
    required this.isGlow,
    required this.opacity,
  });

  ActiveShape copy() => ActiveShape(
        id: id,
        center: Offset(center.dx, center.dy),
        size: size,
        color: color,
        strokeWidth: strokeWidth,
        isGlow: isGlow,
        opacity: opacity,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'cx': center.dx,
        'cy': center.dy,
        'size': size,
        'color': color,
        'strokeWidth': strokeWidth,
        'isGlow': isGlow,
        'opacity': opacity,
      };

  factory ActiveShape.fromJson(Map<String, dynamic> json) => ActiveShape(
        id: json['id'] as String? ?? 'rect',
        center: Offset(
          (json['cx'] as num?)?.toDouble() ?? 150.0,
          (json['cy'] as num?)?.toDouble() ?? 200.0,
        ),
        size: (json['size'] as num?)?.toDouble() ?? 100.0,
        color: json['color'] as int? ?? 0xFF00E5FF,
        strokeWidth: (json['strokeWidth'] as num?)?.toDouble() ?? 3.0,
        isGlow: json['isGlow'] as bool? ?? false,
        opacity: (json['opacity'] as num?)?.toDouble() ?? 1.0,
      );
}

class _DrawingHistoryState {
  final List<DrawingStroke> strokes;
  final List<ActiveShape> shapes;

  _DrawingHistoryState({required this.strokes, required this.shapes});
}

String serializeStrokesAndShapes(List<DrawingStroke> strokes, List<ActiveShape> shapes) {
  final Map<String, dynamic> data = {
    'strokes': strokes.map((s) => s.toJson()).toList(),
    'shapes': shapes.map((s) => s.toJson()).toList(),
  };
  return jsonEncode(data);
}

String serializeStrokes(List<DrawingStroke> strokes) {
  return serializeStrokesAndShapes(strokes, []);
}

({List<DrawingStroke> strokes, List<ActiveShape> shapes}) deserializeStrokesAndShapes(String? data) {
  if (data == null || data.isEmpty) {
    return (strokes: <DrawingStroke>[], shapes: <ActiveShape>[]);
  }
  try {
    final decoded = jsonDecode(data);
    if (decoded is Map) {
      final strokesList = (decoded['strokes'] as List? ?? [])
          .map((s) => DrawingStroke.fromJson(s as Map<String, dynamic>))
          .toList();
      final shapesList = (decoded['shapes'] as List? ?? [])
          .map((s) => ActiveShape.fromJson(s as Map<String, dynamic>))
          .toList();
      return (strokes: strokesList, shapes: shapesList);
    } else if (decoded is List) {
      final strokesList = decoded
          .map((s) => DrawingStroke.fromJson(s as Map<String, dynamic>))
          .toList();
      return (strokes: strokesList, shapes: <ActiveShape>[]);
    }
  } catch (e) {
    debugPrint('Failed to deserialize strokes & shapes: $e');
  }
  return (strokes: <DrawingStroke>[], shapes: <ActiveShape>[]);
}

List<DrawingStroke> deserializeStrokes(String? data) {
  final result = deserializeStrokesAndShapes(data);
  final List<DrawingStroke> all = List.from(result.strokes);
  for (final s in result.shapes) {
    all.addAll(generateShapeStrokesForShape(s));
  }
  return all;
}

List<DrawingStroke> generateShapeStrokesForShape(ActiveShape shape) {
  final int strokeColor = shape.color;
  final bool glow = shape.isGlow;
  final double opacity = shape.opacity;
  final double width = shape.strokeWidth;
  final double cx = shape.center.dx;
  final double cy = shape.center.dy;
  final double half = shape.size / 2;

  final List<DrawingStroke> newStrokes = [];

  DrawingStroke createStroke(List<DrawingPoint> points) {
    return DrawingStroke(
      points: points,
      color: strokeColor,
      strokeWidth: width,
      isGlow: glow,
      opacity: opacity,
    );
  }

  switch (shape.id) {
    case 'rect':
      newStrokes.add(createStroke([
        DrawingPoint(x: cx - half, y: cy - half * 0.75),
        DrawingPoint(x: cx + half, y: cy - half * 0.75),
        DrawingPoint(x: cx + half, y: cy + half * 0.75),
        DrawingPoint(x: cx - half, y: cy + half * 0.75),
        DrawingPoint(x: cx - half, y: cy - half * 0.75),
      ]));
      break;

    case 'circle':
      final List<DrawingPoint> pts = [];
      const int steps = 40;
      for (int i = 0; i <= steps; i++) {
        final double theta = (i * 2 * math.pi) / steps;
        pts.add(DrawingPoint(
          x: cx + half * math.cos(theta),
          y: cy + half * math.sin(theta),
        ));
      }
      newStrokes.add(createStroke(pts));
      break;

    case 'triangle':
      newStrokes.add(createStroke([
        DrawingPoint(x: cx, y: cy - half),
        DrawingPoint(x: cx + half, y: cy + half),
        DrawingPoint(x: cx - half, y: cy + half),
        DrawingPoint(x: cx, y: cy - half),
      ]));
      break;

    case 'star':
      final List<DrawingPoint> pts = [];
      const int pointsCount = 5;
      for (int i = 0; i <= pointsCount * 2; i++) {
        final double r = (i % 2 == 0) ? half : half * 0.45;
        final double angle = -math.pi / 2 + (i * math.pi / pointsCount);
        pts.add(DrawingPoint(
          x: cx + r * math.cos(angle),
          y: cy + r * math.sin(angle),
        ));
      }
      newStrokes.add(createStroke(pts));
      break;

    case 'heart':
      final List<DrawingPoint> pts = [];
      const int steps = 48;
      final double scale = half / 17;
      for (int i = 0; i <= steps; i++) {
        final double t = (i * 2 * math.pi) / steps;
        final double x = 16 * math.pow(math.sin(t), 3).toDouble();
        final double y = -(13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t));
        pts.add(DrawingPoint(x: cx + x * scale, y: cy + y * scale));
      }
      newStrokes.add(createStroke(pts));
      break;

    case 'diamond':
      newStrokes.add(createStroke([
        DrawingPoint(x: cx, y: cy - half),
        DrawingPoint(x: cx + half * 0.8, y: cy),
        DrawingPoint(x: cx, y: cy + half),
        DrawingPoint(x: cx - half * 0.8, y: cy),
        DrawingPoint(x: cx, y: cy - half),
      ]));
      break;

    case 'arrow_right':
      newStrokes.add(createStroke([
        DrawingPoint(x: cx - half, y: cy),
        DrawingPoint(x: cx + half, y: cy),
      ]));
      newStrokes.add(createStroke([
        DrawingPoint(x: cx + half - 20, y: cy - 14),
        DrawingPoint(x: cx + half, y: cy),
        DrawingPoint(x: cx + half - 20, y: cy + 14),
      ]));
      break;

    case 'arrow_double':
      newStrokes.add(createStroke([
        DrawingPoint(x: cx - half, y: cy),
        DrawingPoint(x: cx + half, y: cy),
      ]));
      newStrokes.add(createStroke([
        DrawingPoint(x: cx + half - 18, y: cy - 12),
        DrawingPoint(x: cx + half, y: cy),
        DrawingPoint(x: cx + half - 18, y: cy + 12),
      ]));
      newStrokes.add(createStroke([
        DrawingPoint(x: cx - half + 18, y: cy - 12),
        DrawingPoint(x: cx - half, y: cy),
        DrawingPoint(x: cx - half + 18, y: cy + 12),
      ]));
      break;

    case 'shield':
      final List<DrawingPoint> pts = [
        DrawingPoint(x: cx - half * 0.8, y: cy - half * 0.7),
        DrawingPoint(x: cx + half * 0.8, y: cy - half * 0.7),
        DrawingPoint(x: cx + half * 0.8, y: cy),
        DrawingPoint(x: cx, y: cy + half * 0.8),
        DrawingPoint(x: cx - half * 0.8, y: cy),
        DrawingPoint(x: cx - half * 0.8, y: cy - half * 0.7),
      ];
      newStrokes.add(createStroke(pts));
      break;

    case 'cloud':
      final List<DrawingPoint> pts = [];
      const int steps = 36;
      for (int i = 0; i <= steps; i++) {
        final double t = (i * 2 * math.pi) / steps;
        final double r = half * (0.7 + 0.25 * math.sin(3 * t).abs() + 0.1 * math.cos(5 * t));
        pts.add(DrawingPoint(x: cx + r * math.cos(t), y: cy + r * 0.6 * math.sin(t)));
      }
      newStrokes.add(createStroke(pts));
      break;

    case 'bubble':
      newStrokes.add(createStroke([
        DrawingPoint(x: cx - half * 0.8, y: cy - half * 0.5),
        DrawingPoint(x: cx + half * 0.8, y: cy - half * 0.5),
        DrawingPoint(x: cx + half * 0.8, y: cy + half * 0.3),
        DrawingPoint(x: cx - half * 0.2, y: cy + half * 0.3),
        DrawingPoint(x: cx - half * 0.6, y: cy + half * 0.7),
        DrawingPoint(x: cx - half * 0.5, y: cy + half * 0.3),
        DrawingPoint(x: cx - half * 0.8, y: cy + half * 0.3),
        DrawingPoint(x: cx - half * 0.8, y: cy - half * 0.5),
      ]));
      break;

    case 'polygon':
      final List<DrawingPoint> pts = [];
      const int sides = 6;
      for (int i = 0; i <= sides; i++) {
        final double angle = (i * 2 * math.pi) / sides;
        pts.add(DrawingPoint(
          x: cx + half * math.cos(angle),
          y: cy + half * math.sin(angle),
        ));
      }
      newStrokes.add(createStroke(pts));
      break;

    // ── Icons & Symbols ──
    case 'checkmark':
      newStrokes.add(createStroke([
        DrawingPoint(x: cx - half * 0.6, y: cy),
        DrawingPoint(x: cx - half * 0.1, y: cy + half * 0.5),
        DrawingPoint(x: cx + half * 0.7, y: cy - half * 0.6),
      ]));
      break;

    case 'cross':
      newStrokes.add(createStroke([
        DrawingPoint(x: cx - half * 0.5, y: cy - half * 0.5),
        DrawingPoint(x: cx + half * 0.5, y: cy + half * 0.5),
      ]));
      newStrokes.add(createStroke([
        DrawingPoint(x: cx + half * 0.5, y: cy - half * 0.5),
        DrawingPoint(x: cx - half * 0.5, y: cy + half * 0.5),
      ]));
      break;

    case 'lightning':
      newStrokes.add(createStroke([
        DrawingPoint(x: cx + half * 0.1, y: cy - half * 0.8),
        DrawingPoint(x: cx - half * 0.4, y: cy),
        DrawingPoint(x: cx, y: cy),
        DrawingPoint(x: cx - half * 0.2, y: cy + half * 0.8),
        DrawingPoint(x: cx + half * 0.4, y: cy - half * 0.1),
        DrawingPoint(x: cx + half * 0.05, y: cy - half * 0.1),
        DrawingPoint(x: cx + half * 0.35, y: cy - half * 0.8),
        DrawingPoint(x: cx + half * 0.1, y: cy - half * 0.8),
      ]));
      break;

    case 'sparkle':
      newStrokes.add(createStroke([
        DrawingPoint(x: cx, y: cy - half * 0.8),
        DrawingPoint(x: cx + half * 0.15, y: cy - half * 0.15),
        DrawingPoint(x: cx + half * 0.8, y: cy),
        DrawingPoint(x: cx + half * 0.15, y: cy + half * 0.15),
        DrawingPoint(x: cx, y: cy + half * 0.8),
        DrawingPoint(x: cx - half * 0.15, y: cy + half * 0.15),
        DrawingPoint(x: cx - half * 0.8, y: cy),
        DrawingPoint(x: cx - half * 0.15, y: cy - half * 0.15),
        DrawingPoint(x: cx, y: cy - half * 0.8),
      ]));
      break;

    case 'lightbulb':
      final List<DrawingPoint> bulb = [];
      const int steps = 24;
      for (int i = 0; i <= steps; i++) {
        final double t = -math.pi * 0.8 + (i * math.pi * 1.6) / steps;
        bulb.add(DrawingPoint(x: cx + half * 0.5 * math.cos(t), y: cy - half * 0.2 + half * 0.5 * math.sin(t)));
      }
      bulb.add(DrawingPoint(x: cx + half * 0.2, y: cy + half * 0.4));
      bulb.add(DrawingPoint(x: cx - half * 0.2, y: cy + half * 0.4));
      bulb.add(bulb.first);
      newStrokes.add(createStroke(bulb));
      newStrokes.add(createStroke([
        DrawingPoint(x: cx - half * 0.15, y: cy + half * 0.55),
        DrawingPoint(x: cx + half * 0.15, y: cy + half * 0.55),
      ]));
      break;

    case 'warning':
      newStrokes.add(createStroke([
        DrawingPoint(x: cx, y: cy - half * 0.7),
        DrawingPoint(x: cx + half * 0.75, y: cy + half * 0.6),
        DrawingPoint(x: cx - half * 0.75, y: cy + half * 0.6),
        DrawingPoint(x: cx, y: cy - half * 0.7),
      ]));
      newStrokes.add(createStroke([
        DrawingPoint(x: cx, y: cy - half * 0.2),
        DrawingPoint(x: cx, y: cy + half * 0.15),
      ]));
      newStrokes.add(createStroke([
        DrawingPoint(x: cx, y: cy + half * 0.38),
        DrawingPoint(x: cx, y: cy + half * 0.42),
      ]));
      break;

    case 'target':
      final List<DrawingPoint> r1 = [];
      final List<DrawingPoint> r2 = [];
      const int steps = 30;
      for (int i = 0; i <= steps; i++) {
        final double t = (i * 2 * math.pi) / steps;
        r1.add(DrawingPoint(x: cx + half * 0.7 * math.cos(t), y: cy + half * 0.7 * math.sin(t)));
        r2.add(DrawingPoint(x: cx + half * 0.35 * math.cos(t), y: cy + half * 0.35 * math.sin(t)));
      }
      newStrokes.add(createStroke(r1));
      newStrokes.add(createStroke(r2));
      newStrokes.add(createStroke([
        DrawingPoint(x: cx - half * 0.85, y: cy),
        DrawingPoint(x: cx + half * 0.85, y: cy),
      ]));
      newStrokes.add(createStroke([
        DrawingPoint(x: cx, y: cy - half * 0.85),
        DrawingPoint(x: cx, y: cy + half * 0.85),
      ]));
      break;

    case 'lock':
      final List<DrawingPoint> shackle = [];
      const int steps = 18;
      for (int i = 0; i <= steps; i++) {
        final double t = math.pi + (i * math.pi) / steps;
        shackle.add(DrawingPoint(x: cx + half * 0.35 * math.cos(t), y: cy - half * 0.2 + half * 0.35 * math.sin(t)));
      }
      newStrokes.add(createStroke(shackle));
      newStrokes.add(createStroke([
        DrawingPoint(x: cx - half * 0.55, y: cy - half * 0.2),
        DrawingPoint(x: cx + half * 0.55, y: cy - half * 0.2),
        DrawingPoint(x: cx + half * 0.55, y: cy + half * 0.6),
        DrawingPoint(x: cx - half * 0.55, y: cy + half * 0.6),
        DrawingPoint(x: cx - half * 0.55, y: cy - half * 0.2),
      ]));
      newStrokes.add(createStroke([
        DrawingPoint(x: cx, y: cy + half * 0.05),
        DrawingPoint(x: cx, y: cy + half * 0.35),
      ]));
      break;

    case 'key':
      final List<DrawingPoint> head = [];
      const int steps = 20;
      for (int i = 0; i <= steps; i++) {
        final double t = (i * 2 * math.pi) / steps;
        head.add(DrawingPoint(x: cx - half * 0.4 + half * 0.25 * math.cos(t), y: cy + half * 0.25 * math.sin(t)));
      }
      newStrokes.add(createStroke(head));
      newStrokes.add(createStroke([
        DrawingPoint(x: cx - half * 0.15, y: cy),
        DrawingPoint(x: cx + half * 0.6, y: cy),
      ]));
      newStrokes.add(createStroke([
        DrawingPoint(x: cx + half * 0.35, y: cy),
        DrawingPoint(x: cx + half * 0.35, y: cy + half * 0.2),
      ]));
      newStrokes.add(createStroke([
        DrawingPoint(x: cx + half * 0.55, y: cy),
        DrawingPoint(x: cx + half * 0.55, y: cy + half * 0.25),
      ]));
      break;

    case 'pin':
      newStrokes.add(createStroke([
        DrawingPoint(x: cx - half * 0.35, y: cy - half * 0.5),
        DrawingPoint(x: cx + half * 0.35, y: cy - half * 0.5),
        DrawingPoint(x: cx + half * 0.2, y: cy - half * 0.1),
        DrawingPoint(x: cx + half * 0.35, y: cy + half * 0.1),
        DrawingPoint(x: cx - half * 0.35, y: cy + half * 0.1),
        DrawingPoint(x: cx - half * 0.2, y: cy - half * 0.1),
        DrawingPoint(x: cx - half * 0.35, y: cy - half * 0.5),
      ]));
      newStrokes.add(createStroke([
        DrawingPoint(x: cx, y: cy + half * 0.1),
        DrawingPoint(x: cx, y: cy + half * 0.65),
      ]));
      break;

    case 'thumb_up':
      newStrokes.add(createStroke([
        DrawingPoint(x: cx - half * 0.4, y: cy + half * 0.5),
        DrawingPoint(x: cx - half * 0.4, y: cy - half * 0.1),
        DrawingPoint(x: cx - half * 0.1, y: cy - half * 0.6),
        DrawingPoint(x: cx + half * 0.15, y: cy - half * 0.6),
        DrawingPoint(x: cx + half * 0.05, y: cy - half * 0.1),
        DrawingPoint(x: cx + half * 0.5, y: cy - half * 0.1),
        DrawingPoint(x: cx + half * 0.5, y: cy + half * 0.15),
        DrawingPoint(x: cx + half * 0.4, y: cy + half * 0.35),
        DrawingPoint(x: cx + half * 0.3, y: cy + half * 0.5),
        DrawingPoint(x: cx - half * 0.4, y: cy + half * 0.5),
      ]));
      break;

    case 'smile':
      final List<DrawingPoint> face = [];
      const int steps = 32;
      for (int i = 0; i <= steps; i++) {
        final double t = (i * 2 * math.pi) / steps;
        face.add(DrawingPoint(x: cx + half * 0.65 * math.cos(t), y: cy + half * 0.65 * math.sin(t)));
      }
      newStrokes.add(createStroke(face));
      newStrokes.add(createStroke([
        DrawingPoint(x: cx - half * 0.25, y: cy - half * 0.2),
        DrawingPoint(x: cx - half * 0.25, y: cy - half * 0.15),
      ]));
      newStrokes.add(createStroke([
        DrawingPoint(x: cx + half * 0.25, y: cy - half * 0.2),
        DrawingPoint(x: cx + half * 0.25, y: cy - half * 0.15),
      ]));
      final List<DrawingPoint> smile = [];
      const int smileSteps = 16;
      for (int i = 0; i <= smileSteps; i++) {
        final double t = (i * math.pi) / smileSteps;
        smile.add(DrawingPoint(x: cx + half * 0.35 * math.cos(t), y: cy + half * 0.1 + half * 0.25 * math.sin(t)));
      }
      newStrokes.add(createStroke(smile));
      break;
  }

  return newStrokes;
}

// ─── Drawing Painter ────────────────────────────────────────────────────────

class NoteDrawingPainter extends CustomPainter {
  final List<DrawingStroke> strokes;
  final List<ActiveShape> shapes;
  final bool scaleToFit;

  NoteDrawingPainter({
    required this.strokes,
    this.shapes = const [],
    this.scaleToFit = false,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final List<DrawingStroke> allStrokes = List.from(strokes);
    for (final shape in shapes) {
      allStrokes.addAll(generateShapeStrokesForShape(shape));
    }

    if (allStrokes.isEmpty) return;

    canvas.save();

    if (scaleToFit) {
      double minX = double.infinity;
      double maxX = double.negativeInfinity;
      double minY = double.infinity;
      double maxY = double.negativeInfinity;

      for (final stroke in allStrokes) {
        for (final pt in stroke.points) {
          if (pt.x < minX) minX = pt.x;
          if (pt.x > maxX) maxX = pt.x;
          if (pt.y < minY) minY = pt.y;
          if (pt.y > maxY) maxY = pt.y;
        }
      }

      if (maxX > minX && maxY > minY) {
        final double drawW = maxX - minX;
        final double drawH = maxY - minY;
        final double scaleX = size.width / (drawW + 40);
        final double scaleY = size.height / (drawH + 40);
        final double scale = math.min(scaleX, scaleY);

        final double dx = (size.width - drawW * scale) / 2 - minX * scale;
        final double dy = (size.height - drawH * scale) / 2 - minY * scale;

        canvas.translate(dx, dy);
        canvas.scale(scale);
      }
    }

    for (final stroke in allStrokes) {
      if (stroke.points.isEmpty) continue;

      final paint = Paint()
        ..color = Color(stroke.color).withValues(alpha: stroke.opacity)
        ..strokeWidth = stroke.strokeWidth
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke;

      if (stroke.isGlow) {
        final glowPaint = Paint()
          ..color = Color(stroke.color).withValues(alpha: stroke.opacity * 0.45)
          ..strokeWidth = stroke.strokeWidth * 3.5
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..style = PaintingStyle.stroke
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
        
        _drawStrokePath(canvas, stroke.points, glowPaint);
      }

      _drawStrokePath(canvas, stroke.points, paint);
    }

    canvas.restore();
  }

  void _drawStrokePath(Canvas canvas, List<DrawingPoint> points, Paint paint) {
    if (points.length < 2) {
      if (points.isNotEmpty) {
        canvas.drawCircle(Offset(points[0].x, points[0].y), paint.strokeWidth / 2, paint..style = PaintingStyle.fill);
      }
      return;
    }
    final path = Path();
    path.moveTo(points[0].x, points[0].y);
    for (int i = 1; i < points.length; i++) {
      path.lineTo(points[i].x, points[i].y);
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(NoteDrawingPainter old) => true;
}

// ─── Theme Painter ──────────────────────────────────────────────────────────

class NoteThemePainter extends CustomPainter {
  final String? theme;

  NoteThemePainter({required this.theme});

  @override
  void paint(Canvas canvas, Size size) {
    if (theme == null || theme!.isEmpty) return;

    switch (theme) {
      case 'cyberpunk':
        _paintCyberpunk(canvas, size);
        break;
      case 'aurora':
        _paintAurora(canvas, size);
        break;
      case 'golden':
        _paintGolden(canvas, size);
        break;
      case 'matrix':
        _paintMatrix(canvas, size);
        break;
      case 'cosmos':
        _paintCosmos(canvas, size);
        break;
    }
  }

  void _paintCyberpunk(Canvas canvas, Size size) {
    final bgPaint = Paint()
      ..shader = const LinearGradient(
        colors: [Color(0xFF0D0D1F), Color(0xFF05050F)],
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, bgPaint);

    final gridPaint = Paint()
      ..color = const Color(0xFF5D00FF).withValues(alpha: 0.12)
      ..strokeWidth = 0.8;

    const double spacing = 28.0;
    for (double x = spacing; x < size.width; x += spacing) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (double y = spacing; y < size.height; y += spacing) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final circlesPaint = Paint()
      ..color = const Color(0xFF00F0FF).withValues(alpha: 0.08)
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke;
    canvas.drawCircle(Offset(size.width, 0), 120, circlesPaint);
    canvas.drawCircle(Offset(size.width, 0), 160, circlesPaint);
    canvas.drawCircle(Offset(0, size.height), 100, circlesPaint);
  }

  void _paintAurora(Canvas canvas, Size size) {
    final bgPaint = Paint()
      ..shader = const LinearGradient(
        colors: [Color(0xFF080B1F), Color(0xFF140A28)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, bgPaint);

    final paintTeal = Paint()
      ..shader = RadialGradient(
        colors: [const Color(0xFF00E5FF).withValues(alpha: 0.18), Colors.transparent],
      ).createShader(Rect.fromCircle(center: Offset(size.width * 0.2, size.height * 0.3), radius: size.width * 0.8));

    final paintPurple = Paint()
      ..shader = RadialGradient(
        colors: [const Color(0xFF9E00FF).withValues(alpha: 0.18), Colors.transparent],
      ).createShader(Rect.fromCircle(center: Offset(size.width * 0.8, size.height * 0.7), radius: size.width * 0.9));

    canvas.drawRect(Offset.zero & size, paintTeal);
    canvas.drawRect(Offset.zero & size, paintPurple);
  }

  void _paintGolden(Canvas canvas, Size size) {
    final bgPaint = Paint()..color = const Color(0xFFFAF6EE);
    canvas.drawRect(Offset.zero & size, bgPaint);

    final curvePaint = Paint()
      ..color = const Color(0xFFD4AF37).withValues(alpha: 0.18)
      ..strokeWidth = 1.0
      ..style = PaintingStyle.stroke;

    final path = Path();
    path.moveTo(0, size.height * 0.6);
    path.quadraticBezierTo(size.width * 0.25, size.height * 0.4, size.width * 0.5, size.height * 0.65);
    path.quadraticBezierTo(size.width * 0.75, size.height * 0.9, size.width, size.height * 0.7);
    canvas.drawPath(path, curvePaint);

    final path2 = Path();
    path2.moveTo(0, size.height * 0.65);
    path2.quadraticBezierTo(size.width * 0.3, size.height * 0.45, size.width * 0.55, size.height * 0.7);
    path2.quadraticBezierTo(size.width * 0.8, size.height * 0.95, size.width, size.height * 0.75);
    canvas.drawPath(path2, curvePaint);
  }

  void _paintMatrix(Canvas canvas, Size size) {
    final bgPaint = Paint()..color = const Color(0xFF030703);
    canvas.drawRect(Offset.zero & size, bgPaint);

    final greenPaint = Paint()
      ..color = const Color(0xFF00FF41).withValues(alpha: 0.08)
      ..strokeWidth = 0.8;

    const double colSpacing = 20.0;
    for (double x = colSpacing; x < size.width; x += colSpacing) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), greenPaint);
    }
  }

  void _paintCosmos(Canvas canvas, Size size) {
    final bgPaint = Paint()
      ..shader = const LinearGradient(
        colors: [Color(0xFF020208), Color(0xFF080418)],
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, bgPaint);

    final nebulaPaint = Paint()
      ..shader = RadialGradient(
        colors: [const Color(0xFF4A0E4E).withValues(alpha: 0.22), Colors.transparent],
      ).createShader(Rect.fromCircle(center: Offset(size.width * 0.5, size.height * 0.5), radius: size.width * 0.6));
    canvas.drawRect(Offset.zero & size, nebulaPaint);

    final rng = math.Random(1337);
    final starPaint = Paint()..style = PaintingStyle.fill;

    for (int i = 0; i < 40; i++) {
      final double x = rng.nextDouble() * size.width;
      final double y = rng.nextDouble() * size.height;
      final double radius = rng.nextDouble() * 1.5 + 0.5;
      final double opacity = rng.nextDouble() * 0.6 + 0.2;
      starPaint.color = Colors.white.withValues(alpha: opacity);
      canvas.drawCircle(Offset(x, y), radius, starPaint);
    }
  }

  @override
  bool shouldRepaint(NoteThemePainter old) => old.theme != theme;
}

