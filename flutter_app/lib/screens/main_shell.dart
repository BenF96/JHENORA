import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app/navigation.dart';
import '../viewmodels/announcement_view_model.dart';
import '../viewmodels/event_view_model.dart';
import '../widgets/adaptive_shell.dart';
import 'announcements_tab.dart';
import 'calendar_tab.dart';
import 'events_tab.dart';
import 'home_tab.dart';
import 'profile_tab.dart';

/// Home / Bulletin / Events / Calendar / Profile tabs for students, faculty and organization
/// leaders (port of `MainActivity.java`). The tabs share one announcement and one event
/// viewmodel, as the Java fragments shared activity-scoped viewmodels.
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => MainShellState();
}

/// Tabs reload when [reloadSignal] changes while they are active.
abstract class ShellTab extends StatefulWidget {
  const ShellTab({super.key, required this.active, required this.reloadSignal});

  final bool active;
  final int reloadSignal;
}

/// Calls [reload] on first build, whenever the tab becomes active, and on [reloadSignal].
mixin ShellTabState<T extends ShellTab> on State<T> {
  void reload();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) reload();
    });
  }

  @override
  void didUpdateWidget(T oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && (!oldWidget.active || oldWidget.reloadSignal != widget.reloadSignal)) reload();
  }
}

class MainShellState extends State<MainShell> with ReloadOnReturn {
  static const tabHome = 0, tabAnnouncements = 1, tabEvents = 2, tabCalendar = 3, tabProfile = 4;
  static const _titles = ['JHENORA', 'Bulletin', 'Events', 'Calendar', 'My Profile'];
  static const _destinations = [
    ShellDestination(Icons.home_outlined, Icons.home_rounded, 'Home'),
    ShellDestination(Icons.campaign_outlined, Icons.campaign, 'Bulletin'),
    ShellDestination(Icons.event_outlined, Icons.event, 'Events'),
    ShellDestination(Icons.calendar_month_outlined, Icons.calendar_month, 'Calendar'),
    ShellDestination(Icons.person_outline, Icons.person, 'Profile'),
  ];

  final _announcements = AnnouncementViewModel();
  final _events = EventViewModel();
  int _index = tabHome;
  int _reloadSignal = 0;

  /// Switches tab (used by Home's quick actions).
  void select(int index) => setState(() => _index = index);

  @override
  void onReturn() => setState(() => _reloadSignal++);

  @override
  void dispose() {
    _announcements.dispose();
    _events.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: _announcements),
          ChangeNotifierProvider.value(value: _events),
        ],
        child: AdaptiveShell(
          title: _titles[_index],
          destinations: _destinations,
          selectedIndex: _index,
          onSelected: select,
          body: IndexedStack(index: _index, children: [
            HomeTab(active: _index == tabHome, reloadSignal: _reloadSignal, onNavigate: select),
            AnnouncementsTab(active: _index == tabAnnouncements, reloadSignal: _reloadSignal),
            EventsTab(active: _index == tabEvents, reloadSignal: _reloadSignal),
            CalendarTab(active: _index == tabCalendar, reloadSignal: _reloadSignal),
            ProfileTab(active: _index == tabProfile, reloadSignal: _reloadSignal),
          ]),
        ),
      );
}
