import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:personalcloud/widgets/enhanced_dialogs.dart';
import 'package:personalcloud/widgets/note_background_painter.dart';
import 'package:intl/intl.dart';
import 'package:personalcloud/models/note_model.dart';
import 'package:personalcloud/models/important_date_model.dart';
import 'package:personalcloud/services/auth_service.dart';
import 'package:personalcloud/services/firestore_service.dart';
import 'package:personalcloud/services/notification_service.dart';
import 'package:table_calendar/table_calendar.dart';

class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key});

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
    _tabController = TabController(length: 3, vsync: this);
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
      return Scaffold(body: Center(child: CircularProgressIndicator()));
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
              Padding(
                padding: EdgeInsets.all(16.0),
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
                            offset: Offset(0, 4),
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
                    SizedBox(width: 16),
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
              // Custom Tab Bar
              Container(
                margin: EdgeInsets.symmetric(horizontal: 16),
                decoration: BoxDecoration(
                  color: Theme.of(context).cardColor,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.1),
                      blurRadius: 10,
                      offset: Offset(0, 4),
                    ),
                  ],
                ),
                child: TabBar(
                  controller: _tabController,
                  indicator: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Colors.blueAccent, Colors.blue.shade600],
                    ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  labelColor: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                  unselectedLabelColor: Colors.grey[600],
                  labelStyle: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                  unselectedLabelStyle: TextStyle(
                    fontWeight: FontWeight.w500,
                    fontSize: 14,
                  ),
                  indicatorSize: TabBarIndicatorSize.tab,
                  dividerColor: Colors.transparent,
                  padding: EdgeInsets.all(4),
                  tabs: const [
                    Tab(text: 'Calendar'),
                    Tab(text: 'Notes'),
                    Tab(text: 'Dates'),
                  ],
                ),
              ),
              SizedBox(height: 16),
              // Tab Content
              Expanded(
                child: TabBarView(
                  controller: _tabController,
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
      floatingActionButton: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [Colors.blueAccent, Colors.blue.shade600],
          ),
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.blueAccent.withValues(alpha: 0.1),
              blurRadius: 12,
              offset: Offset(0, 6),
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
          child: Icon(Icons.add, size: 28),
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
    MaterialPageRoute(
      builder: (context) => _NoteEditor(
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
          return Center(child: CircularProgressIndicator());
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
          slivers: [
            SliverToBoxAdapter(
              child: Column(
                children: [
                  // Calendar Widget
                  Container(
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
                  SizedBox(height: 16),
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

                    return Dismissible(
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
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _notesStream = widget.firestoreService.getNotes(widget.userId, isArchived: false);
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
                    Icons.note_alt,
                    color: _isDarkColor(Color(note.color))
                        ? (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87)
                        : Colors.black54,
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

  Widget _buildNoteCard(BuildContext context, String userId, NoteModel note) {
    final Color cardBg = Color(note.color);
    final bool isArtTheme = note.theme != null && note.theme!.isNotEmpty;
    final bool dark = isArtTheme
        ? (note.theme != 'golden')
        : _isDarkColor(cardBg);
    final Color textColor = dark ? (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87) : Colors.black87;
    final Color subTextColor = dark ? (Theme.of(context).brightness == Brightness.dark ? Colors.white60 : Colors.black54) : Colors.black54;
    final Color borderColor = dark
        ? (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.08)
        : Colors.black.withValues(alpha: 0.06);

    // Word count badge
    final int wordCount = note.content.trim().isEmpty
        ? 0
        : note.content.trim().split(RegExp(r'\s+')).length;

    return GestureDetector(
      onTap: () => _showAddNoteDialog(context, userId, widget.firestoreService, noteToEdit: note),
      onLongPress: () => _showNoteOptions(context, userId, note),
      child: AnimatedContainer(
        duration: Duration(milliseconds: 200),
        margin: EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(
          color: isArtTheme ? Colors.transparent : cardBg,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: note.isPinned ? Colors.amber.withValues(alpha: 0.6) : borderColor, width: note.isPinned ? 1.5 : 1),
          boxShadow: [
            BoxShadow(
              color: note.isPinned
                  ? Colors.amber.withValues(alpha: 0.15)
                  : Colors.black.withValues(alpha: dark ? 0.18 : 0.07),
              blurRadius: 12,
              offset: Offset(0, 4),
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
              if (note.drawingData != null && note.drawingData!.isNotEmpty)
                Positioned.fill(
                  child: CustomPaint(
                    painter: NoteDrawingPainter(
                      strokes: deserializeStrokes(note.drawingData),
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
                      Text(
                        note.content,
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.55,
                          color: textColor.withValues(alpha: 0.82),
                        ),
                        maxLines: 9,
                        overflow: TextOverflow.ellipsis,
                      ),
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
          return Center(child: CircularProgressIndicator());
        }
        if (!snapshot.hasData || snapshot.data!.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.lightbulb_outline,
                  size: 64,
                  color: Colors.orange.withValues(alpha: 0.1),
                ),
                SizedBox(height: 16),
                Text(
                  'No Notes Saved Yet',
                  style: TextStyle(
                    fontSize: 18,
                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white60 : Colors.black54),
                    fontWeight: FontWeight.w500,
                  ),
                ),
                SizedBox(height: 8),
                Text(
                  'Tap + to add a new note',
                  style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white60 : Colors.black54)),
                ),
              ],
            ),
          );
        }

        final allNotes = snapshot.data!;

        // Collect all unique tags for filter chips
        final Set<String> allTagsSet = {};
        for (final n in allNotes) {
          allTagsSet.addAll(n.tags);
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
            // Search Bar & Tag Filters Header
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
              child: Container(
                decoration: BoxDecoration(
                  color: Theme.of(context).cardColor,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white10 : Colors.black12),
                  ),
                ),
                child: TextField(
                  controller: _searchController,
                  onChanged: (val) => setState(() => _searchQuery = val.trim()),
                  style: const TextStyle(fontSize: 14),
                  decoration: InputDecoration(
                    hintText: 'Search notes & tags...',
                    hintStyle: TextStyle(
                      fontSize: 13,
                      color: (Theme.of(context).brightness == Brightness.dark ? Colors.white38 : Colors.black38),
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
                        color: _selectedTag == null ? Colors.white : Colors.white70,
                      ),
                      backgroundColor: Colors.transparent,
                      selectedColor: Colors.blueAccent.withValues(alpha: 0.6),
                      onSelected: (_) => setState(() => _selectedTag = null),
                    ),
                    const SizedBox(width: 6),
                    ...availableTags.map((tag) => Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: FilterChip(
                        selected: _selectedTag == tag,
                        label: Text(tag.startsWith('#') ? tag : '#$tag'),
                        labelStyle: TextStyle(
                          fontSize: 12,
                          color: _selectedTag == tag ? Colors.white : Colors.white70,
                        ),
                        backgroundColor: Colors.transparent,
                        selectedColor: Colors.blueAccent.withValues(alpha: 0.6),
                        onSelected: (sel) => setState(() => _selectedTag = sel ? tag : null),
                      ),
                    )),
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
                  : SingleChildScrollView(
                      padding: const EdgeInsets.all(8),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              children: [
                                for (int i = 0; i < filteredNotes.length; i += 2)
                                  _buildNoteCard(context, widget.userId, filteredNotes[i]),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              children: [
                                for (int i = 1; i < filteredNotes.length; i += 2)
                                  _buildNoteCard(context, widget.userId, filteredNotes[i]),
                              ],
                            ),
                          ),
                        ],
                      ),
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

            return Dismissible(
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
            );
          },
        );
      },
    );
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
  late TextEditingController _contentController;
  late int _selectedColor;
  late int _selectedPattern;
  late bool _isPinned;
  late List<String> _tags;
  String? _currentNoteId;
  DateTime? _dateAdded;
  bool _isSaving = false;
  bool _justSaved = false;
  Timer? _debounce;
  Timer? _savedFlagTimer;
  late AnimationController _saveAnim;

  bool _allowPop = false;

  // ── Futuristic Drawing State ──
  bool _isDrawingMode = false;
  bool _isScrollEnabled = false;
  List<DrawingStroke> _strokes = [];
  int _brushColor = 0xFF00E5FF; // Default Cyan Glow
  double _brushWidth = 4.0;
  String _brushType = 'neon'; // neon, solid, highlight, eraser
  
  final List<List<DrawingStroke>> _undoHistory = [];
  final List<List<DrawingStroke>> _redoHistory = [];
  final GlobalKey _canvasKey = GlobalKey();
  String _selectedTheme = '';
  bool _toolbarVisible = true;

  // ── Curated muted-dark palette (no neons) ────────────────────────────────
  static final List<Map<String, dynamic>> _palette = [
    {'color': 0xFF1C1C2E, 'label': 'Midnight'},
    {'color': 0xFF1A2233, 'label': 'Navy'},
    {'color': 0xFF1E2A1E, 'label': 'Forest'},
    {'color': 0xFF2A1E1E, 'label': 'Mahogany'},
    {'color': 0xFF221E2A, 'label': 'Plum'},
    {'color': 0xFF1E2226, 'label': 'Slate'},
    {'color': 0xFF252518, 'label': 'Olive'},
    {'color': 0xFF26201A, 'label': 'Walnut'},
    {'color': 0xFF2C2C2C, 'label': 'Graphite'},
    {'color': 0xFFF5F0E8, 'label': 'Parchment'},
    {'color': 0xFFF0F4F8, 'label': 'Frost'},
    {'color': 0xFFFFFDF5, 'label': 'Cream'},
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

  @override
  void initState() {
    super.initState();
    _titleController =
        TextEditingController(text: widget.noteToEdit?.title ?? '');
    _contentController =
        TextEditingController(text: widget.noteToEdit?.content ?? '');
    _selectedColor = widget.noteToEdit?.color ?? 0xFF1C1C2E;
    _selectedPattern = widget.noteToEdit?.pattern ?? 0;
    _isPinned = widget.noteToEdit?.isPinned ?? false;
    _tags = List<String>.from(widget.noteToEdit?.tags ?? []);
    _currentNoteId = widget.noteToEdit?.id;
    _dateAdded = widget.noteToEdit?.dateAdded;
    _selectedTheme = widget.noteToEdit?.theme ?? '';
    _strokes = deserializeStrokes(widget.noteToEdit?.drawingData);

    _saveAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );

    _titleController.addListener(_onChanged);
    _contentController.addListener(_onChanged);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _savedFlagTimer?.cancel();
    _saveAnim.dispose();
    _titleController.dispose();
    _contentController.dispose();
    super.dispose();
  }

  void _insertChecklist() {
    final text = _contentController.text;
    final selection = _contentController.selection;
    final start = selection.start >= 0 ? selection.start : text.length;
    const prefix = '- [ ] ';
    final newText = text.replaceRange(start, start, prefix);
    _contentController.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(offset: start + prefix.length),
    );
    _onChanged();
  }

  void _showAddTagDialog() {
    final tagCtrl = TextEditingController();
    final List<String> presetTags = ['Work', 'Personal', 'Ideas', 'Vault', 'Important', 'Todo'];
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Add Tag'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: tagCtrl,
              decoration: const InputDecoration(
                hintText: 'e.g. #Work or #Recipes',
                prefixText: '#',
              ),
              autofocus: true,
            ),
            const SizedBox(height: 12),
            const Text('Preset Tags:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              children: presetTags.map((p) => ActionChip(
                label: Text('#$p'),
                onPressed: () {
                  if (!_tags.contains(p)) {
                    setState(() => _tags.add(p));
                    _onChanged();
                  }
                  Navigator.pop(ctx);
                },
              )).toList(),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              final val = tagCtrl.text.trim().replaceAll('#', '');
              if (val.isNotEmpty && !_tags.contains(val)) {
                setState(() => _tags.add(val));
                _onChanged();
              }
              Navigator.pop(ctx);
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
  }

  void _saveToUndoHistory() {
    final copy = _strokes.map((s) => DrawingStroke(
      points: List.from(s.points),
      color: s.color,
      strokeWidth: s.strokeWidth,
      isGlow: s.isGlow,
      opacity: s.opacity,
    )).toList();
    _undoHistory.add(copy);
    if (_undoHistory.length > 30) {
      _undoHistory.removeAt(0);
    }
    _redoHistory.clear();
  }

  void _startStroke(Offset localPos) {
    if (_brushType == 'eraser') {
      _eraseAt(localPos);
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
    if (toRemove.isNotEmpty) {
      setState(() {
        if (!modified) {
          _saveToUndoHistory();
          modified = true;
        }
        _strokes.removeWhere((s) => toRemove.contains(s));
      });
      _onChanged();
    }
  }

  void _undo() {
    if (_undoHistory.isEmpty) return;
    setState(() {
      final copy = _strokes.map((s) => DrawingStroke(
        points: List.from(s.points),
        color: s.color,
        strokeWidth: s.strokeWidth,
        isGlow: s.isGlow,
        opacity: s.opacity,
      )).toList();
      _redoHistory.add(copy);
      _strokes = _undoHistory.removeLast();
    });
    _onChanged();
  }

  void _redo() {
    if (_redoHistory.isEmpty) return;
    setState(() {
      final copy = _strokes.map((s) => DrawingStroke(
        points: List.from(s.points),
        color: s.color,
        strokeWidth: s.strokeWidth,
        isGlow: s.isGlow,
        opacity: s.opacity,
      )).toList();
      _undoHistory.add(copy);
      _strokes = _redoHistory.removeLast();
    });
    _onChanged();
  }

  void _clearCanvas() {
    if (_strokes.isEmpty) return;
    setState(() {
      _saveToUndoHistory();
      _strokes.clear();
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
    if (_titleController.text.trim().isEmpty &&
        _contentController.text.trim().isEmpty &&
        _strokes.isEmpty) {
      if (mounted) setState(() => _isSaving = false);
      return;
    }
    final note = NoteModel(
      id: _currentNoteId ?? '',
      title: _titleController.text.trim(),
      content: _contentController.text.trim(),
      dateAdded: _dateAdded ?? DateTime.now(),
      color: _selectedColor,
      isPinned: _isPinned,
      tags: _tags,
      pattern: _selectedPattern,
      drawingData: serializeStrokes(_strokes),
      theme: _selectedTheme,
    );
    if (_currentNoteId == null) {
      final id = await widget.firestoreService.addNote(widget.userId, note);
      if (mounted) {
        setState(() {
          _currentNoteId = id;
          _dateAdded = note.dateAdded;
        });
      }
    } else {
      await widget.firestoreService.updateNote(widget.userId, note);
    }
    if (mounted) {
      setState(() {
        _isSaving = false;
        _justSaved = true;
      });
      _saveAnim.forward(from: 0);
      _savedFlagTimer?.cancel();
      _savedFlagTimer =
          Timer(const Duration(seconds: 2), () {
        if (mounted) setState(() => _justSaved = false);
      });
    }
  }

  // ── Metadata helpers ────────────────────────────────────────────────────
  int get _wordCount {
    final t = _contentController.text.trim();
    return t.isEmpty ? 0 : t.split(RegExp(r'\s+')).length;
  }

  int get _charCount => _contentController.text.length;

  String get _readTime {
    final mins = (_wordCount / 200).ceil();
    return mins <= 1 ? '< 1 min' : '$mins min read';
  }

  @override
  @override
  Widget build(BuildContext context) {
    final Color bgColor = Color(_selectedColor);
    final bool isArtTheme = _selectedTheme.isNotEmpty;
    final bool dark = isArtTheme
        ? (_selectedTheme != 'golden')
        : ThemeData.estimateBrightnessForColor(bgColor) == Brightness.dark;
    final Color onBg = dark ? (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87) : Colors.black87;
    final Color onBgFaded = dark
        ? (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.45)
        : Colors.black.withValues(alpha: 0.35);
    final Color dividerColor = dark
        ? (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.08)
        : Colors.black.withValues(alpha: 0.07);

    return PopScope(
      canPop: _allowPop,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        await _saveNote();
        if (context.mounted) {
          setState(() {
            _allowPop = true;
          });
          Navigator.pop(context, result);
        }
      },
      child: Scaffold(
        backgroundColor: isArtTheme ? Colors.transparent : bgColor,
        body: Stack(
          children: [
            // ── Art theme background ──
            if (isArtTheme)
              Positioned.fill(
                child: CustomPaint(
                  painter: NoteThemePainter(theme: _selectedTheme),
                ),
              ),

            // ── Background pattern canvas ──
            if (_selectedPattern != 0 && !isArtTheme)
              Positioned.fill(
                child: CustomPaint(
                  painter: NoteBackgroundPainter(
                    pattern: _selectedPattern,
                    lineColor: onBg,
                  ),
                ),
              ),

            // ── Main content column ──
            SafeArea(
              child: Column(
                children: [
                  // ── Top bar ──
                  _buildTopBar(onBg, onBgFaded),

                  // ── Editor area ──
                  Expanded(
                    child: GestureDetector(
                      onTap: () {
                        setState(() {
                          _toolbarVisible = !_toolbarVisible;
                        });
                      },
                      behavior: HitTestBehavior.translucent,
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
                            if (_strokes.isNotEmpty)
                              Positioned.fill(
                                child: IgnorePointer(
                                  child: CustomPaint(
                                    painter: NoteDrawingPainter(strokes: _strokes),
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
                                      painter: NoteDrawingPainter(strokes: _strokes),
                                    ),
                                  ),
                                ),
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
                                  // Metadata HUD
                                  _buildMetaHud(onBgFaded),
                                  const SizedBox(height: 12),
                                  // Content field
                                  TextField(
                                    controller: _contentController,
                                    textCapitalization: TextCapitalization.sentences,
                                    style: TextStyle(
                                      fontSize: 16.5,
                                      color: onBg.withValues(alpha: 0.88),
                                      height: 1.65,
                                      letterSpacing: 0.1,
                                    ),
                                    decoration: InputDecoration(
                                      hintText: 'Start writing…',
                                      border: InputBorder.none,
                                      hintStyle: TextStyle(color: onBgFaded),
                                    ),
                                    maxLines: null,
                                    autofocus: widget.noteToEdit == null,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  ),

                  // ── Bottom toolbar (collapsible) ──
                  AnimatedSize(
                    duration: const Duration(milliseconds: 280),
                    curve: Curves.easeInOutCubic,
                    alignment: Alignment.bottomCenter,
                    child: SizedBox(
                      height: _toolbarVisible ? null : 0,
                      child: _isDrawingMode
                          ? _buildDrawingToolbar(onBg, onBgFaded, dividerColor)
                          : _buildBottomToolbar(onBg, onBgFaded, dividerColor),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Top bar ───────────────────────────────────────────────────────────────
  Widget _buildTopBar(Color onBg, Color onBgFaded) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Row(
        children: [
          IconButton(
            icon: Icon(Icons.arrow_back_ios_new_rounded,
                color: onBg, size: 20),
            onPressed: () {
              Navigator.pop(context);
            },
          ),
          const Spacer(),
          IconButton(
            icon: Icon(
              _isPinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
              color: _isPinned ? Colors.amberAccent : onBg,
              size: 22,
            ),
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
          IconButton(
            icon: Icon(
              Icons.checklist_rounded,
              color: onBg,
              size: 22,
            ),
            onPressed: _insertChecklist,
          ),
          IconButton(
            icon: Icon(
              Icons.label_outlined,
              color: onBg,
              size: 22,
            ),
            onPressed: _showAddTagDialog,
          ),
          IconButton(
            icon: Icon(
              _isDrawingMode ? Icons.keyboard_rounded : Icons.gesture_rounded,
              color: onBg,
              size: 24,
            ),
            onPressed: () {
              if (!_isDrawingMode) {
                FocusScope.of(context).unfocus();
              }
              setState(() {
                _isDrawingMode = !_isDrawingMode;
              });
              if (_isDrawingMode && context.mounted) {
                EnhancedDialog.showSuccessSnackbar(context, 'Draw Mode Active: Sketch on screen!');
              }
            },
          ),
          const SizedBox(width: 8),
          // Save status indicator
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 300),
            child: _isSaving
                ? Row(
                    key: const ValueKey('saving'),
                    children: [
                      SizedBox(
                        width: 12,
                        height: 12,
                        child: CircularProgressIndicator(
                          strokeWidth: 1.5,
                          color: onBgFaded,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text('Saving',
                          style: TextStyle(
                              fontSize: 12, color: onBgFaded)),
                    ],
                  )
                : _justSaved
                    ? Row(
                        key: const ValueKey('saved'),
                        children: [
                          Icon(Icons.cloud_done_outlined,
                              size: 14, color: onBgFaded),
                          const SizedBox(width: 4),
                          Text('Saved',
                              style: TextStyle(
                                  fontSize: 12, color: onBgFaded)),
                        ],
                      )
                    : const SizedBox.shrink(key: ValueKey('idle')),
          ),
          const SizedBox(width: 8),
        ],
      ),
    );
  }

  // ── Metadata HUD ─────────────────────────────────────────────────────────
  Widget _buildMetaHud(Color onBgFaded) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ValueListenableBuilder(
          valueListenable: _contentController,
          builder: (context, value, child) {
            if (_wordCount == 0 && _tags.isEmpty) return const SizedBox.shrink();
            return Padding(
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
                ],
              ),
            );
          },
        ),
        if (_tags.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 4),
            child: Wrap(
              spacing: 6,
              runSpacing: 4,
              children: _tags.map((tag) => Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: onBgFaded.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: onBgFaded.withValues(alpha: 0.25), width: 0.8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      tag.startsWith('#') ? tag : '#$tag',
                      style: TextStyle(fontSize: 11, color: onBgFaded, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(width: 4),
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

  // ── Bottom toolbar ────────────────────────────────────────────────────────
  Widget _buildBottomToolbar(
      Color onBg, Color onBgFaded, Color dividerColor) {
    return Container(
      decoration: BoxDecoration(
        color: Color(_selectedColor),
        border: Border(
            top: BorderSide(color: dividerColor, width: 0.8)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // ── Color row ────────────────────────────────────────────────
          SizedBox(
            height: 56,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding:
                  EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              itemCount: _palette.length,
              itemBuilder: (context, i) {
                final int colorVal = _palette[i]['color'] as int;
                final bool sel = _selectedColor == colorVal;
                return GestureDetector(
                  onTap: () {
                    setState(() => _selectedColor = colorVal);
                    _onChanged();
                  },
                  child: AnimatedContainer(
                    duration: Duration(milliseconds: 180),
                    width: sel ? 38 : 30,
                    height: sel ? 38 : 30,
                    margin: EdgeInsets.symmetric(horizontal: 5),
                    decoration: BoxDecoration(
                      color: Color(colorVal),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: sel
                            ? onBg.withValues(alpha: 0.7)
                            : onBg.withValues(alpha: 0.15),
                        width: sel ? 2.5 : 1,
                      ),
                      boxShadow: sel
                          ? [
                              BoxShadow(
                                color: Color(colorVal)
                                    .withValues(alpha: 0.5),
                                blurRadius: 8,
                                spreadRadius: 1,
                              )
                            ]
                          : [],
                    ),
                    child: sel
                        ? Icon(
                            Icons.check,
                            size: 16,
                            color: ThemeData.estimateBrightnessForColor(
                                          Color(colorVal)) ==
                                      Brightness.dark
                                ? (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87)
                                : Colors.black54,
                          )
                        : null,
                  ),
                );
              },
            ),
          ),

          // ── Theme Selector Row ──
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              children: _themes.map((t) {
                final String themeId = t['id'] as String;
                final bool sel = (themeId == 'none' && _selectedTheme.isEmpty) || _selectedTheme == themeId;
                return GestureDetector(
                  onTap: () {
                    setState(() {
                      _selectedTheme = themeId == 'none' ? '' : themeId;
                    });
                    _onChanged();
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    margin: const EdgeInsets.only(right: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      color: sel ? onBg.withValues(alpha: 0.15) : Colors.transparent,
                      border: Border.all(
                        color: sel ? onBg.withValues(alpha: 0.45) : onBg.withValues(alpha: 0.12),
                        width: sel ? 1.2 : 0.8,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(t['icon'] as IconData, size: 14, color: sel ? onBg : onBgFaded),
                        const SizedBox(width: 6),
                        Text(
                          t['label'] as String,
                          style: TextStyle(
                            fontSize: 11,
                            color: sel ? onBg : onBgFaded,
                            fontWeight: sel ? FontWeight.w600 : FontWeight.normal,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ),

          // ── Pattern row ──────────────────────────────────────────────
          SizedBox(
            height: 52,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.fromLTRB(16, 6, 16, 10),
              children: _patterns.map((p) {
                final int idx = p['index'] as int;
                final bool sel = _selectedPattern == idx;
                return GestureDetector(
                  onTap: () {
                    setState(() => _selectedPattern = idx);
                    _onChanged();
                  },
                  child: AnimatedContainer(
                    duration: Duration(milliseconds: 180),
                    margin: EdgeInsets.only(right: 8),
                    padding: EdgeInsets.symmetric(
                        horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      color: sel
                          ? onBg.withValues(alpha: 0.12)
                          : Colors.transparent,
                      border: Border.all(
                        color: sel
                            ? onBg.withValues(alpha: 0.45)
                            : onBg.withValues(alpha: 0.12),
                        width: sel ? 1.2 : 0.8,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          p['icon'] as IconData,
                          size: 14,
                          color: sel ? onBg : onBgFaded,
                        ),
                        SizedBox(width: 5),
                        Text(
                          p['label'] as String,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: sel ? onBg : onBgFaded,
                            fontWeight: sel
                                ? FontWeight.w600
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

          SizedBox(height: 4),
        ],
      ),
    );
  }

  Widget _buildDrawingToolbar(Color onBg, Color onBgFaded, Color dividerColor) {
    final List<Map<String, dynamic>> brushColors = [
      {'color': 0xFF00E5FF, 'name': 'Cyan'},
      {'color': 0xFFFF007F, 'name': 'Pink'},
      {'color': 0xFF39FF14, 'name': 'Lime'},
      {'color': 0xFFFF9100, 'name': 'Amber'},
      {'color': 0xFFB000FF, 'name': 'Purple'},
      {'color': 0xFFF0F4F8, 'name': 'White'},
    ];

    final List<Map<String, dynamic>> brushTypes = [
      {'type': 'neon', 'icon': Icons.brush_rounded, 'label': 'Neon'},
      {'type': 'solid', 'icon': Icons.edit_rounded, 'label': 'Pen'},
      {'type': 'highlight', 'icon': Icons.border_color_rounded, 'label': 'Marker'},
      {'type': 'eraser', 'icon': Icons.cleaning_services_rounded, 'label': 'Eraser'},
    ];

    IconData getIconForType(String type) {
      if (type == 'neon') return Icons.brush_rounded;
      if (type == 'solid') return Icons.edit_rounded;
      if (type == 'highlight') return Icons.border_color_rounded;
      return Icons.cleaning_services_rounded;
    }

    return Container(
      decoration: BoxDecoration(
        color: Color(_selectedColor),
        border: Border(top: BorderSide(color: dividerColor, width: 0.8)),
      ),
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                GestureDetector(
                  onTap: () {
                    setState(() {
                      _isScrollEnabled = !_isScrollEnabled;
                    });
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    margin: const EdgeInsets.only(right: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      color: _isScrollEnabled
                          ? Colors.blueAccent.withValues(alpha: 0.2)
                          : Colors.transparent,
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
                        const SizedBox(width: 6),
                        Text(
                          _isScrollEnabled ? 'Scroll Mode' : 'Pen Mode',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: _isScrollEnabled ? Colors.blueAccent : onBg,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Container(
                  margin: const EdgeInsets.only(top: 8, bottom: 8, right: 12, left: 4),
                  width: 1,
                  color: dividerColor,
                ),
                ...brushTypes.map((t) {
                  final String type = t['type'] as String;
                  final bool sel = _brushType == type;
                  return GestureDetector(
                    onTap: () {
                      setState(() {
                        _brushType = type;
                      });
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      margin: const EdgeInsets.only(right: 8),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(20),
                        color: sel ? onBg.withValues(alpha: 0.15) : Colors.transparent,
                        border: Border.all(
                          color: sel ? onBg.withValues(alpha: 0.45) : onBg.withValues(alpha: 0.12),
                          width: sel ? 1.2 : 0.8,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(getIconForType(type), size: 14, color: sel ? onBg : onBgFaded),
                          const SizedBox(width: 6),
                          Text(
                            t['label'] as String,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: sel ? onBg : onBgFaded,
                              fontWeight: sel ? FontWeight.w600 : FontWeight.normal,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }),
                const SizedBox(width: 16),
                IconButton(
                  icon: Icon(Icons.undo_rounded, color: _undoHistory.isNotEmpty ? onBg : onBgFaded, size: 18),
                  onPressed: _undoHistory.isNotEmpty ? _undo : null,
                ),
                IconButton(
                  icon: Icon(Icons.redo_rounded, color: _redoHistory.isNotEmpty ? onBg : onBgFaded, size: 18),
                  onPressed: _redoHistory.isNotEmpty ? _redo : null,
                ),
                IconButton(
                  icon: Icon(Icons.delete_sweep_rounded, color: _strokes.isNotEmpty ? Colors.redAccent : onBgFaded, size: 18),
                  onPressed: _strokes.isNotEmpty ? _clearCanvas : null,
                ),
              ],
            ),
          ),

          if (_brushType != 'eraser')
            SizedBox(
              height: 40,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                itemCount: brushColors.length,
                itemBuilder: (context, i) {
                  final int colVal = brushColors[i]['color'] as int;
                  final bool sel = _brushColor == colVal;
                  return GestureDetector(
                    onTap: () {
                      setState(() {
                        _brushColor = colVal;
                      });
                    },
                    child: Container(
                      width: 28,
                      height: 28,
                      margin: const EdgeInsets.symmetric(horizontal: 6),
                      decoration: BoxDecoration(
                        color: Color(colVal),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: sel ? onBg : Colors.transparent,
                          width: 2.0,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Color(colVal).withValues(alpha: 0.4),
                            blurRadius: sel ? 8 : 2,
                            spreadRadius: sel ? 1 : 0,
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),

          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(
              children: [
                Icon(Icons.line_weight_rounded, size: 16, color: onBgFaded),
                const SizedBox(width: 8),
                Expanded(
                  child: SliderTheme(
                    data: SliderThemeData(
                      activeTrackColor: onBg.withValues(alpha: 0.6),
                      inactiveTrackColor: onBg.withValues(alpha: 0.15),
                      thumbColor: onBg,
                      overlayColor: onBg.withValues(alpha: 0.1),
                      trackHeight: 2.0,
                      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                    ),
                    child: Slider(
                      value: _brushWidth,
                      min: 1.0,
                      max: 25.0,
                      onChanged: (val) {
                        setState(() {
                          _brushWidth = val;
                        });
                      },
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${_brushWidth.toInt()}px',
                  style: TextStyle(fontSize: 11, color: onBgFaded, fontWeight: FontWeight.bold),
                ),
              ],
            ),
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

String serializeStrokes(List<DrawingStroke> strokes) {
  return jsonEncode(strokes.map((s) => s.toJson()).toList());
}

List<DrawingStroke> deserializeStrokes(String? data) {
  if (data == null || data.isEmpty) return [];
  try {
    var list = jsonDecode(data) as List;
    return list.map((s) => DrawingStroke.fromJson(s)).toList();
  } catch (e) {
    debugPrint('Failed to deserialize strokes: $e');
    return [];
  }
}

// ─── Drawing Painter ────────────────────────────────────────────────────────

class NoteDrawingPainter extends CustomPainter {
  final List<DrawingStroke> strokes;
  final bool scaleToFit;

  NoteDrawingPainter({required this.strokes, this.scaleToFit = false});

  @override
  void paint(Canvas canvas, Size size) {
    if (strokes.isEmpty) return;

    canvas.save();

    if (scaleToFit) {
      double minX = double.infinity;
      double maxX = double.negativeInfinity;
      double minY = double.infinity;
      double maxY = double.negativeInfinity;

      for (final stroke in strokes) {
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

    for (final stroke in strokes) {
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

