import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/navigation.dart';
import '../../core/constants.dart';
import '../../models/feed_filter.dart';
import '../../security/session_manager.dart';
import '../../utils/post_filters.dart';
import '../../viewmodels/announcement_view_model.dart';
import '../../viewmodels/event_view_model.dart';
import '../../widgets/adaptive_shell.dart';
import '../../widgets/common.dart';
import '../../widgets/post_cards.dart';
import '../announcement_detail_screen.dart';
import '../event_detail_screen.dart';
import 'admin_dashboard_screen.dart';

/// Every announcement (Bulletin) or event in any status, filtered by status, scope and search
/// in memory; long-press or right-click to delete (port of `AdminAnnouncementsFragment` /
/// `AdminEventsFragment`).
class AdminPosts extends AdminPage {
  const AdminPosts({super.key, required this.events, required super.reloadSignal});

  final bool events;

  @override
  State<AdminPosts> createState() => _AdminPostsState();
}

class _AdminPostsState extends State<AdminPosts> with AdminPageState {
  final _session = SessionManager.instance;
  String? _status;
  String _scope = FeedFilter.scopeAll;
  String _query = '';

  @override
  void reload() =>
      widget.events ? context.read<EventViewModel>().loadAll() : context.read<AnnouncementViewModel>().loadAll();

  Future<void> _delete(String id) async {
    final ok = await confirmDialog(context,
        title: 'Delete Post',
        message: 'This action cannot be undone. Delete this post?',
        confirmLabel: 'Delete',
        destructive: true);
    if (!ok || !mounted) return;
    if (widget.events) {
      final vm = context.read<EventViewModel>();
      if (await vm.delete(id, _session.userId, _session.userName)) vm.loadAll();
    } else {
      final vm = context.read<AnnouncementViewModel>();
      if (await vm.delete(id, _session.userId, _session.userName)) vm.loadAll();
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<Widget> cards;
    if (widget.events) {
      final all = context.watch<EventViewModel>().all ?? const [];
      cards = [
        for (final e in all)
          if (PostFilters.matches(e.status, e.visibility, e.department, _status, _scope) &&
              PostFilters.matchesQuery(_query, [e.title, e.authorName, e.what, e.where, e.department]))
            GestureDetector(
              onSecondaryTap: () => _delete(e.id!),
              child: EventCard(
                event: e,
                onTap: () => AppNav.push(context, EventDetailScreen(id: e.id!)),
                onLongPress: () => _delete(e.id!),
              ),
            ),
      ];
    } else {
      final all = context.watch<AnnouncementViewModel>().all ?? const [];
      cards = [
        for (final a in all)
          if (PostFilters.matches(a.status, a.visibility, a.department, _status, _scope) &&
              PostFilters.matchesQuery(_query, [a.title, a.authorName, a.what, a.where, a.department]))
            GestureDetector(
              onSecondaryTap: () => _delete(a.id!),
              child: AnnouncementCard(
                announcement: a,
                onTap: () => AppNav.push(context, AnnouncementDetailScreen(id: a.id!)),
                onLongPress: () => _delete(a.id!),
              ),
            ),
      ];
    }

    return ContentWidth(
      child: Column(children: [
        const SizedBox(height: 8),
        SearchField(hint: widget.events ? 'Search Events' : 'Search Bulletin', onChanged: (q) => setState(() => _query = q)),
        const SizedBox(height: 10),
        ChipRow(children: [
          for (final s in const [(null, 'All'), (Status.pending, 'Pending'), (Status.approved, 'Approved'), (Status.rejected, 'Rejected')])
            AppChip(label: s.$2, selected: _status == s.$1, onTap: () => setState(() => _status = s.$1)),
        ]),
        const SizedBox(height: 8),
        ChipRow(children: [
          AppChip(label: 'All', selected: _scope == FeedFilter.scopeAll, onTap: () => setState(() => _scope = FeedFilter.scopeAll)),
          AppChip(
              label: 'General',
              selected: _scope == FeedFilter.scopeGeneral,
              onTap: () => setState(() => _scope = FeedFilter.scopeGeneral)),
          for (final d in Departments.selectable)
            AppChip(label: d, selected: _scope == d, onTap: () => setState(() => _scope = d)),
        ]),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () async => reload(),
            child: cards.isEmpty
                ? ListView(children: const [EmptyState('Nothing here yet')])
                : ListView.separated(
                    padding: EdgeInsets.fromLTRB(16, 12, 16, shellBottomInset(context)),
                    itemCount: cards.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (_, i) => cards[i],
                  ),
          ),
        ),
      ]),
    );
  }
}
