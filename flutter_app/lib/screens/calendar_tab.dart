import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app/navigation.dart';
import '../core/date_utils.dart';
import '../core/theme.dart';
import '../models/announcement.dart';
import '../models/campus_event.dart';
import '../security/session_manager.dart';
import '../viewmodels/announcement_view_model.dart';
import '../viewmodels/event_view_model.dart';
import '../widgets/adaptive_shell.dart';
import '../widgets/common.dart';
import 'announcement_detail_screen.dart';
import 'event_detail_screen.dart';
import 'main_shell.dart';

/// An item on the agenda: an event (by start) or an announcement (by its event date, else when
/// it was posted). Port of `CalendarAgendaItem.java`.
class AgendaItem {
  final bool isEvent;
  final String id;
  final String title;
  final String subtitle;
  final String? authorName;
  final int day;
  final int sortKey;

  const AgendaItem(this.isEvent, this.id, this.title, this.subtitle, this.authorName, this.day, this.sortKey);

  factory AgendaItem.fromEvent(CampusEvent e) {
    final start = DateUtil.formatTime(e.startDate), end = DateUtil.formatTime(e.endDate);
    return AgendaItem(true, e.id!, e.title, start.isNotEmpty && end.isNotEmpty ? '$start – $end' : start,
        e.authorName, DateUtil.startOfDay(e.startDate), e.startDate);
  }

  factory AgendaItem.fromAnnouncement(Announcement a) {
    final hasDate = a.eventDate > 0;
    final when = hasDate ? a.eventDate : a.createdAt;
    final subtitle = hasDate
        ? DateUtil.formatTime(a.eventDate)
        : ((a.when ?? '').trim().isNotEmpty ? a.when! : 'Posted ${DateUtil.formatTime(a.createdAt)}');
    return AgendaItem(false, a.id!, a.title, subtitle, a.authorName, DateUtil.startOfDay(when), when);
  }
}

/// Two-week date strip with per-day counts and that day's agenda (port of `CalendarFragment`),
/// plus a month picker for jumping to any date.
class CalendarTab extends ShellTab {
  const CalendarTab({super.key, required super.active, required super.reloadSignal});

  @override
  State<CalendarTab> createState() => _CalendarTabState();
}

class _CalendarTabState extends State<CalendarTab> with ShellTabState {
  static const _visibleDays = 14;
  DateTime _stripStart = DateUtils.dateOnly(DateTime.now());
  DateTime _selected = DateUtils.dateOnly(DateTime.now());

  @override
  void reload() {
    final dept = SessionManager.instance.userDepartment;
    context.read<EventViewModel>().loadApproved(dept);
    // The full approved set (not the feed's current page), so every dated post shows.
    context.read<AnnouncementViewModel>().loadApproved(dept);
  }

  String _label(DateTime day) {
    final today = DateUtils.dateOnly(DateTime.now());
    if (day == today) return 'Today';
    if (day == today.add(const Duration(days: 1))) return 'Tomorrow';
    return DateUtil.formatShortDate(day.millisecondsSinceEpoch);
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selected,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked == null) return;
    setState(() {
      _selected = DateUtils.dateOnly(picked);
      _stripStart = _selected;
    });
  }

  @override
  Widget build(BuildContext context) {
    final events = context.watch<EventViewModel>().approved ?? const [];
    final announcements = context.watch<AnnouncementViewModel>().approved ?? const [];
    final items = [
      for (final e in events)
        if (e.startDate > 0 && e.id != null) AgendaItem.fromEvent(e),
      for (final a in announcements)
        if (a.id != null) AgendaItem.fromAnnouncement(a),
    ];
    int countOn(DateTime d) => items.where((i) => i.day == d.millisecondsSinceEpoch).length;
    final dayItems = items.where((i) => i.day == _selected.millisecondsSinceEpoch).toList()
      ..sort((a, b) => a.sortKey.compareTo(b.sortKey));

    return ContentWidth(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 8, 4),
          child: Row(children: [
            Expanded(
              child: Text(DateUtil.formatMonthYear(_selected.millisecondsSinceEpoch),
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
            ),
            IconButton(tooltip: 'Pick a date', icon: const Icon(Icons.calendar_month_outlined), onPressed: _pickDate),
            if (_stripStart != DateUtils.dateOnly(DateTime.now()))
              TextButton(
                onPressed: () => setState(() {
                  _stripStart = _selected = DateUtils.dateOnly(DateTime.now());
                }),
                child: const Text('Today'),
              ),
          ]),
        ),
        SizedBox(
          height: 64,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: _visibleDays,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (_, i) {
              final day = DateUtils.addDaysToDate(_stripStart, i);
              final selected = day == _selected;
              final count = countOn(day);
              return Center(
                child: Badge(
                  isLabelVisible: count > 0,
                  backgroundColor: AppColors.calendarBadge,
                  label: Text(count > 9 ? '9+' : '$count'),
                  child: AppChip(label: _label(day), selected: selected, onTap: () => setState(() => _selected = day)),
                ),
              );
            },
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () async => reload(),
            child: dayItems.isEmpty
                ? ListView(children: const [EmptyState('Nothing on this date', icon: Icons.event_busy_outlined)])
                : ListView.separated(
                    padding: EdgeInsets.fromLTRB(16, 12, 16, shellBottomInset(context)),
                    itemCount: dayItems.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (c, i) => _AgendaCard(
                      item: dayItems[i],
                      color: AppColors.calendarPastels[i % AppColors.calendarPastels.length],
                    ),
                  ),
          ),
        ),
      ]),
    );
  }
}

class _AgendaCard extends StatelessWidget {
  const _AgendaCard({required this.item, required this.color});

  final AgendaItem item;
  final Color color;

  @override
  Widget build(BuildContext context) => Material(
        color: color,
        borderRadius: BorderRadius.circular(AppDimens.cornerLg),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppDimens.cornerLg),
          onTap: () => AppNav.push(
              context, item.isEvent ? EventDetailScreen(id: item.id) : AnnouncementDetailScreen(id: item.id)),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(children: [
              Icon(item.isEvent ? Icons.event_outlined : Icons.campaign_outlined, color: AppColors.calendarOnPastel),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(item.title,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.calendarOnPastel)),
                  const SizedBox(height: 4),
                  Text(item.subtitle, style: const TextStyle(color: AppColors.calendarOnPastelVariant)),
                ]),
              ),
              Container(
                width: 36,
                height: 36,
                alignment: Alignment.center,
                decoration: const BoxDecoration(color: Color(0xCCFFFFFF), shape: BoxShape.circle),
                child: Text(initialsOf(item.authorName),
                    style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.calendarOnPastel)),
              ),
            ]),
          ),
        ),
      );
}
