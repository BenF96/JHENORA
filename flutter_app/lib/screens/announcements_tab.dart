import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app/navigation.dart';
import '../models/announcement.dart';
import '../models/feed_filter.dart';
import '../security/session_manager.dart';
import '../viewmodels/announcement_view_model.dart';
import '../widgets/common.dart';
import '../widgets/post_cards.dart';
import 'announcement_detail_screen.dart';
import 'create_announcement_screen.dart';
import 'feed_list.dart';
import 'main_shell.dart';

/// The Bulletin feed with search, scope/sort/urgent filters and a post button
/// (port of `AnnouncementFragment.java`).
class AnnouncementsTab extends ShellTab {
  const AnnouncementsTab({super.key, required super.active, required super.reloadSignal});

  @override
  State<AnnouncementsTab> createState() => _AnnouncementsTabState();
}

class _AnnouncementsTabState extends State<AnnouncementsTab> with ShellTabState {
  final _session = SessionManager.instance;

  @override
  void reload() {
    final vm = context.read<AnnouncementViewModel>();
    final f = vm.feed.filter;
    // Only the user's own department chip exists; drop a stale department scope.
    if (f.isDepartmentScope && f.scope != _session.userDepartment) vm.feed.filter = f.withScope(FeedFilter.scopeAll);
    vm.loadFeed(_session.userDepartment);
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<AnnouncementViewModel>();
    final f = vm.feed.filter;
    void set(FeedFilter nf) => vm.feed.setFilter(nf);
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: _session.canPost
          ? Padding(
              padding: const EdgeInsets.only(bottom: 84),
              child: FloatingActionButton.extended(
                onPressed: () => AppNav.push(context, const CreateAnnouncementScreen()),
                icon: const Icon(Icons.add),
                label: const Text('New Post'),
              ),
            )
          : null,
      body: FeedList<Announcement>(
        feed: vm.feed,
        searchHint: 'Search announcements…',
        emptyText: 'No announcements yet',
        onFilter: set,
        onRefresh: () => vm.loadFeed(_session.userDepartment),
        chips: [
          AppChip(label: 'All', selected: f.scope == FeedFilter.scopeAll, onTap: () => set(f.withScope(FeedFilter.scopeAll))),
          AppChip(
              label: 'General',
              selected: f.scope == FeedFilter.scopeGeneral,
              onTap: () => set(f.withScope(FeedFilter.scopeGeneral))),
          for (final d in visibleDepartmentChips(_session.userDepartment))
            AppChip(label: d, selected: f.scope == d, onTap: () => set(f.withScope(d))),
          AppChip(
              label: 'Newest', selected: f.sort == FeedFilter.sortNewest, onTap: () => set(f.withSort(FeedFilter.sortNewest))),
          AppChip(
              label: 'Oldest', selected: f.sort == FeedFilter.sortOldest, onTap: () => set(f.withSort(FeedFilter.sortOldest))),
          AppChip(
              label: 'Urgent',
              icon: Icons.priority_high,
              selected: f.urgentOnly,
              onTap: () => set(f.withUrgentOnly(!f.urgentOnly))),
        ],
        itemBuilder: (c, a) => AnnouncementCard(
          announcement: a,
          showStatus: false,
          onTap: () => AppNav.push(c, AnnouncementDetailScreen(id: a.id!)),
        ),
      ),
    );
  }
}
