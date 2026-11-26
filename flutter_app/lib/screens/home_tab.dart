import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app/navigation.dart';
import '../core/constants.dart';
import '../core/theme.dart';
import '../security/session_manager.dart';
import '../viewmodels/announcement_view_model.dart';
import '../viewmodels/event_view_model.dart';
import '../widgets/adaptive_shell.dart';
import '../widgets/common.dart';
import '../widgets/post_cards.dart';
import 'announcement_detail_screen.dart';
import 'create_announcement_screen.dart';
import 'create_event_screen.dart';
import 'event_detail_screen.dart';
import 'main_shell.dart';

/// Greeting, quick actions, and previews of the latest announcements and events
/// (port of `HomeFragment.java`).
class HomeTab extends ShellTab {
  const HomeTab({super.key, required super.active, required super.reloadSignal, required this.onNavigate});

  final ValueChanged<int> onNavigate;

  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<HomeTab> with ShellTabState {
  final _session = SessionManager.instance;

  @override
  void reload() {
    final dept = _session.userDepartment;
    context.read<AnnouncementViewModel>().loadApproved(dept);
    context.read<EventViewModel>().loadApproved(dept);
  }

  String get _greeting {
    final h = DateTime.now().hour;
    return h < 12 ? 'Good morning' : (h < 18 ? 'Good afternoon' : 'Good evening');
  }

  @override
  Widget build(BuildContext context) {
    final announcements = context.watch<AnnouncementViewModel>().approved;
    final events = context.watch<EventViewModel>().approved;
    final now = DateTime.now().millisecondsSinceEpoch;
    final upcoming = events?.where((e) => e.endDate >= now || e.startDate >= now).toList();
    final canPost = _session.canPost;
    final firstName = (_session.userName ?? '').split(' ').first;

    return RefreshIndicator(
      onRefresh: () async => reload(),
      child: ListView(padding: EdgeInsets.only(bottom: shellBottomInset(context)), children: [
        ContentWidth(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Container(
              margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppDimens.cornerXl),
                image: const DecorationImage(
                  image: AssetImage('assets/images/header_campus.jpg'),
                  fit: BoxFit.cover,
                  // Brand-tinted scrim keeps the greeting readable over the photo.
                  colorFilter: ColorFilter.mode(Color(0x9900237A), BlendMode.srcATop),
                ),
              ),
              child: Container(
                padding: const EdgeInsets.all(4),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('$_greeting${firstName.isNotEmpty ? ', $firstName' : ''}',
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          shadows: [Shadow(color: Colors.black54, blurRadius: 8)])),
                  const SizedBox(height: 4),
                  Text(_session.userDepartment ?? 'Romblon State University',
                      style: const TextStyle(color: Colors.white, shadows: [Shadow(color: Colors.black54, blurRadius: 8)])),
                ]),
              ),
            ),
            const SectionHeader('Quick Actions'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(children: [
                if (canPost)
                  _QuickAction(Icons.campaign_outlined, 'Announce', primary: true,
                      onTap: () => AppNav.push(context, const CreateAnnouncementScreen())),
                if (canPost)
                  _QuickAction(Icons.event_available_outlined, 'Event',
                      onTap: () => AppNav.push(context, const CreateEventScreen())),
                _QuickAction(Icons.calendar_month_outlined, 'Calendar',
                    onTap: () => widget.onNavigate(MainShellState.tabCalendar)),
                _QuickAction(Icons.insights_outlined, 'Quick Stats', onTap: () => _showQuickStats(context)),
              ]),
            ),
            SectionHeader('Latest Announcements', onSeeAll: () => widget.onNavigate(MainShellState.tabAnnouncements)),
            if (announcements != null && announcements.isEmpty)
              const EmptyState('No announcements yet', icon: Icons.campaign_outlined)
            else
              for (final a in (announcements ?? const []).take(kHomePreviewCount))
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: AnnouncementCard(
                    announcement: a,
                    showStatus: false,
                    onTap: () => AppNav.push(context, AnnouncementDetailScreen(id: a.id!)),
                  ),
                ),
            SectionHeader('Upcoming Events', onSeeAll: () => widget.onNavigate(MainShellState.tabEvents)),
            if (upcoming != null && upcoming.isEmpty)
              const EmptyState('No upcoming events', icon: Icons.event_outlined)
            else
              for (final e in (upcoming ?? const []).take(kHomePreviewCount))
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: EventCard(event: e, onTap: () => AppNav.push(context, EventDetailScreen(id: e.id!))),
                ),
          ]),
        ),
      ]),
    );
  }

  void _showQuickStats(BuildContext context) {
    final announcementsVm = context.read<AnnouncementViewModel>();
    final eventsVm = context.read<EventViewModel>();
    final uid = _session.userId;
    if (_session.canPost && uid != null) {
      announcementsVm.loadMine(uid);
      eventsVm.loadMine(uid);
    }
    showDialog(
      context: context,
      builder: (_) => MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: announcementsVm),
          ChangeNotifierProvider.value(value: eventsVm),
        ],
        child: Builder(builder: (c) {
          final a = c.watch<AnnouncementViewModel>();
          final e = c.watch<EventViewModel>();
          final now = DateTime.now().millisecondsSinceEpoch;
          final upcoming = (e.approved ?? const []).where((x) => x.startDate >= now).length;
          final mine = [
            ...a.mine.map((x) => x.status),
            ...e.mine.map((x) => x.status),
          ];
          int count(String s) => mine.where((x) => x == s).length;
          return AlertDialog(
            title: const Text('Quick Stats'),
            content: SizedBox(
              width: 360,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                _StatRow('Department', _session.userDepartment ?? 'General'),
                _StatRow('Announcements', '${a.approved?.length ?? 0}'),
                _StatRow('Upcoming Events', '$upcoming'),
                if (_session.canPost) ...[
                  const Divider(height: 24),
                  const Align(
                      alignment: Alignment.centerLeft,
                      child: Text('My Posts', style: TextStyle(fontWeight: FontWeight.w700))),
                  const SizedBox(height: 8),
                  _StatRow('Pending', '${count(Status.pending)}', color: AppColors.warning),
                  _StatRow('Approved', '${count(Status.approved)}', color: AppColors.success),
                  _StatRow('Rejected', '${count(Status.rejected)}', color: AppColors.danger),
                ],
              ]),
            ),
            actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('Close'))],
          );
        }),
      ),
    );
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction(this.icon, this.label, {required this.onTap, this.primary = false});

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: PaperCard(
            onTap: onTap,
            color: primary ? AppColors.primary : null,
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
            child: Column(children: [
              Icon(icon, color: primary ? Colors.white : AppColors.primary),
              const SizedBox(height: 6),
              Text(label,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: primary ? Colors.white : AppColors.textPrimary)),
            ]),
          ),
        ),
      );
}

class _StatRow extends StatelessWidget {
  const _StatRow(this.label, this.value, {this.color});

  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(children: [
          Expanded(child: Text(label, style: const TextStyle(color: AppColors.textSecondary))),
          Text(value, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: color ?? AppColors.textPrimary)),
        ]),
      );
}
