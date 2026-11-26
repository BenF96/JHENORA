import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app/navigation.dart';
import '../models/campus_event.dart';
import '../models/feed_filter.dart';
import '../security/session_manager.dart';
import '../viewmodels/event_view_model.dart';
import '../widgets/common.dart';
import '../widgets/post_cards.dart';
import 'create_event_screen.dart';
import 'event_detail_screen.dart';
import 'feed_list.dart';
import 'main_shell.dart';

/// The Events feed with search, timeframe and scope filters (port of `EventFragment.java`).
class EventsTab extends ShellTab {
  const EventsTab({super.key, required super.active, required super.reloadSignal});

  @override
  State<EventsTab> createState() => _EventsTabState();
}

class _EventsTabState extends State<EventsTab> with ShellTabState {
  final _session = SessionManager.instance;

  @override
  void reload() {
    final vm = context.read<EventViewModel>();
    final f = vm.feed.filter;
    if (f.isDepartmentScope && f.scope != _session.userDepartment) vm.feed.filter = f.withScope(FeedFilter.scopeAll);
    vm.loadFeed(_session.userDepartment);
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<EventViewModel>();
    final f = vm.feed.filter;
    void set(FeedFilter nf) => vm.feed.setFilter(nf);
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: _session.canPost
          ? Padding(
              padding: const EdgeInsets.only(bottom: 84),
              child: FloatingActionButton.extended(
                onPressed: () => AppNav.push(context, const CreateEventScreen()),
                icon: const Icon(Icons.add),
                label: const Text('New Event'),
              ),
            )
          : null,
      body: FeedList<CampusEvent>(
        feed: vm.feed,
        searchHint: 'Search events…',
        emptyText: 'No upcoming events',
        onFilter: set,
        onRefresh: () => vm.loadFeed(_session.userDepartment),
        chips: [
          AppChip(
              label: 'Upcoming',
              selected: f.timeframe == FeedFilter.timeUpcoming,
              onTap: () => set(f.withTimeframe(FeedFilter.timeUpcoming))),
          AppChip(
              label: 'Past', selected: f.timeframe == FeedFilter.timePast, onTap: () => set(f.withTimeframe(FeedFilter.timePast))),
          AppChip(
              label: 'All dates',
              selected: f.timeframe == FeedFilter.timeAll,
              onTap: () => set(f.withTimeframe(FeedFilter.timeAll))),
          AppChip(label: 'All', selected: f.scope == FeedFilter.scopeAll, onTap: () => set(f.withScope(FeedFilter.scopeAll))),
          AppChip(
              label: 'General',
              selected: f.scope == FeedFilter.scopeGeneral,
              onTap: () => set(f.withScope(FeedFilter.scopeGeneral))),
          for (final d in visibleDepartmentChips(_session.userDepartment))
            AppChip(label: d, selected: f.scope == d, onTap: () => set(f.withScope(d))),
        ],
        itemBuilder: (c, e) => EventCard(event: e, onTap: () => AppNav.push(c, EventDetailScreen(id: e.id!))),
      ),
    );
  }
}
