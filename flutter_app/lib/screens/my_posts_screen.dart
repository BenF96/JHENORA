import 'package:flutter/material.dart';

import '../app/navigation.dart';
import '../security/session_manager.dart';
import '../viewmodels/announcement_view_model.dart';
import '../viewmodels/event_view_model.dart';
import '../widgets/common.dart';
import '../widgets/post_cards.dart';
import 'announcement_detail_screen.dart';
import 'event_detail_screen.dart';

/// The signed-in author's announcements (Post History) or events (My Events), in any status
/// (port of `PostHistoryActivity` / `MyEventsActivity`).
class MyPostsScreen extends StatefulWidget {
  const MyPostsScreen({super.key, required this.events});

  final bool events;

  @override
  State<MyPostsScreen> createState() => _MyPostsScreenState();
}

class _MyPostsScreenState extends State<MyPostsScreen> with ReloadOnReturn {
  final _announcements = AnnouncementViewModel();
  final _eventsVm = EventViewModel();
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _announcements.addListener(_rebuild);
    _eventsVm.addListener(_rebuild);
    _load();
  }

  void _rebuild() => setState(() {});

  Future<void> _load() async {
    final uid = SessionManager.instance.userId;
    if (uid == null) return;
    widget.events ? await _eventsVm.loadMine(uid) : await _announcements.loadMine(uid);
    if (mounted) setState(() => _loaded = true);
  }

  @override
  void onReturn() => _load();

  @override
  void dispose() {
    _announcements.dispose();
    _eventsVm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.events ? _eventsVm.mine.length : _announcements.mine.length;
    return MessageListener(
      viewModels: [_announcements, _eventsVm],
      child: Scaffold(
        appBar: AppBar(title: Text(widget.events ? 'My Events' : 'Post History')),
        body: !_loaded
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: _load,
                child: count == 0
                    ? ListView(children: [EmptyState(widget.events ? 'No events yet' : 'No posts yet')])
                    : ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: count,
                        separatorBuilder: (_, _) => const SizedBox(height: 12),
                        itemBuilder: (c, i) => ContentWidth(
                          child: widget.events
                              ? EventCard(
                                  event: _eventsVm.mine[i],
                                  onTap: () => AppNav.push(c, EventDetailScreen(id: _eventsVm.mine[i].id!)))
                              : AnnouncementCard(
                                  announcement: _announcements.mine[i],
                                  onTap: () => AppNav.push(c, AnnouncementDetailScreen(id: _announcements.mine[i].id!))),
                        ),
                      ),
              ),
      ),
    );
  }
}
