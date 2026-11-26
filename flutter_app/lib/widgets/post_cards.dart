import 'package:flutter/material.dart';

import '../core/date_utils.dart';
import '../core/theme.dart';
import '../models/announcement.dart';
import '../models/campus_event.dart';
import 'common.dart';

/// Feed card for an announcement (port of `item_announcement.xml`).
class AnnouncementCard extends StatelessWidget {
  const AnnouncementCard({super.key, required this.announcement, this.onTap, this.onLongPress, this.showStatus = true});

  final Announcement announcement;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool showStatus;

  @override
  Widget build(BuildContext context) {
    final a = announcement;
    final accent = a.isUrgent ? AppColors.danger : (a.isHighPriority ? AppColors.warning : Colors.transparent);
    return PaperCard(
      onTap: onTap,
      onLongPress: onLongPress,
      padding: EdgeInsets.zero,
      child: IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            width: 4,
            decoration: BoxDecoration(
              color: accent,
              borderRadius: const BorderRadius.horizontal(left: Radius.circular(AppDimens.cornerLg)),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                      DepartmentTag.forPost(visibility: a.visibility, department: a.department),
                      PriorityBadge(a.priority),
                      if (showStatus) StatusBadge(a.status),
                    ]),
                    const SizedBox(height: 8),
                    Text(a.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
                    if ((a.what ?? '').isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(a.what!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13, color: AppColors.textSecondary, height: 1.35)),
                    ],
                    const SizedBox(height: 8),
                    Row(children: [
                      Flexible(
                        child: Text(a.authorName ?? '',
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 11, color: AppColors.textSecondary, fontWeight: FontWeight.w600)),
                      ),
                      const Text('  •  ', style: TextStyle(fontSize: 11, color: AppColors.textHint)),
                      Text(DateUtil.relativeTime(a.createdAt), style: const TextStyle(fontSize: 11, color: AppColors.textHint)),
                    ]),
                  ]),
                ),
                if ((a.imageUrl ?? '').isNotEmpty) ...[
                  const SizedBox(width: 12),
                  NetImage(a.imageUrl!, width: 72, height: 72),
                ],
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Feed card for an event (port of `item_event.xml`): a date tile, details and a status label.
class EventCard extends StatelessWidget {
  const EventCard({super.key, required this.event, this.onTap, this.onLongPress});

  final CampusEvent event;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  (String, Color) _statusLabel() {
    final e = event;
    if (e.isApproved) {
      if (e.isUpcoming) return ('Upcoming', AppColors.success);
      if (e.isOngoing) return ('Ongoing', AppColors.primary);
      return ('Past', AppColors.textSecondary);
    }
    if (e.isRejected) return ('Rejected', AppColors.danger);
    return ('Pending', AppColors.warning);
  }

  @override
  Widget build(BuildContext context) {
    final e = event;
    final (label, color) = _statusLabel();
    return PaperCard(
      onTap: onTap,
      onLongPress: onLongPress,
      padding: const EdgeInsets.all(12),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 58,
          height: 64,
          decoration: BoxDecoration(gradient: AppColors.brandGradient, borderRadius: BorderRadius.circular(14)),
          alignment: Alignment.center,
          child: e.startDate > 0
              ? Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(DateUtil.dayOfMonth(e.startDate),
                      style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w700, height: 1)),
                  const SizedBox(height: 2),
                  Text(DateUtil.shortMonthName(e.startDate).toUpperCase(),
                      style: const TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w700)),
                ])
              : const Icon(Icons.event_outlined, color: Colors.white),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              DepartmentTag.forPost(visibility: e.visibility, department: e.department),
              const Spacer(),
              Text(label, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700)),
            ]),
            const SizedBox(height: 6),
            Text(e.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
            if ((e.where ?? '').isNotEmpty) ...[
              const SizedBox(height: 4),
              Row(children: [
                const Icon(Icons.place_outlined, size: 14, color: AppColors.textSecondary),
                const SizedBox(width: 3),
                Expanded(
                    child: Text(e.where!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12, color: AppColors.textSecondary))),
              ]),
            ],
            const SizedBox(height: 4),
            Text(e.authorName ?? '', style: const TextStyle(fontSize: 11, color: AppColors.textHint)),
          ]),
        ),
        if ((e.imageUrl ?? '').isNotEmpty) ...[
          const SizedBox(width: 10),
          NetImage(e.imageUrl!, width: 64, height: 64),
        ],
      ]),
    );
  }
}
