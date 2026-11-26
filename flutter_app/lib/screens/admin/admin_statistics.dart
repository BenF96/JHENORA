import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants.dart';
import '../../core/theme.dart';
import '../../viewmodels/admin_view_model.dart';
import '../../viewmodels/announcement_view_model.dart';
import '../../viewmodels/event_view_model.dart';
import '../../widgets/adaptive_shell.dart';
import '../../widgets/bar_chart.dart';
import '../../widgets/common.dart';
import 'admin_dashboard_screen.dart';

/// User and content counts with bar charts (port of `AdminStatisticsFragment`).
class AdminStatistics extends AdminPage {
  const AdminStatistics({super.key, required super.reloadSignal});

  @override
  State<AdminStatistics> createState() => _AdminStatisticsState();
}

class _AdminStatisticsState extends State<AdminStatistics> with AdminPageState {
  @override
  void reload() {
    context.read<AdminViewModel>()
      ..loadAllUsers()
      ..loadOrganizations();
    context.read<AnnouncementViewModel>().loadAll();
    context.read<EventViewModel>().loadAll();
  }

  @override
  Widget build(BuildContext context) {
    final admin = context.watch<AdminViewModel>();
    final announcements = context.watch<AnnouncementViewModel>().all ?? const [];
    final events = context.watch<EventViewModel>().all ?? const [];
    int pendingPosts = announcements.where((a) => a.status == Status.pending).length +
        events.where((e) => e.status == Status.pending).length;

    Widget tile(String label, int value, IconData icon, Color color) => PaperCard(
          child: Row(children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
              child: Icon(icon, color: color),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('$value', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
                Text(label, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
              ]),
            ),
          ]),
        );

    return RefreshIndicator(
      onRefresh: () async => reload(),
      child: ListView(padding: EdgeInsets.fromLTRB(16, 8, 16, shellBottomInset(context)), children: [
        ContentWidth(
          maxWidth: 1000,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            LayoutBuilder(builder: (context, c) {
              final cols = c.maxWidth >= 700 ? 4 : 2;
              final w = (c.maxWidth - 12 * (cols - 1)) / cols;
              return Wrap(spacing: 12, runSpacing: 12, children: [
                for (final t in [
                  tile('Total Users', admin.totalUsers, Icons.group_outlined, AppColors.primary),
                  tile('Faculty', admin.totalFaculty, Icons.school_outlined, AppColors.roleFaculty),
                  tile('Students', admin.totalStudents, Icons.backpack_outlined, AppColors.roleStudent),
                  tile('Organizations', admin.totalOrganizations, Icons.diversity_3_outlined, AppColors.roleOrganization),
                  tile('Pending Users', admin.pendingCount, Icons.hourglass_top, AppColors.warning),
                  tile('Pending Posts', pendingPosts, Icons.fact_check_outlined, AppColors.warning),
                  tile('Announcements', announcements.length, Icons.campaign_outlined, AppColors.primary),
                  tile('Events', events.length, Icons.event_outlined, AppColors.success),
                ])
                  SizedBox(width: w, child: t),
              ]);
            }),
            const SectionHeader('Users by role'),
            PaperCard(
              child: BarChart(entries: [
                BarEntry('Faculty', admin.totalFaculty, AppColors.roleFaculty),
                BarEntry('Students', admin.totalStudents, AppColors.roleStudent),
                BarEntry('Orgs', admin.totalOrganizations, AppColors.roleOrganization),
              ]),
            ),
            const SectionHeader('Content'),
            PaperCard(
              child: BarChart(entries: [
                BarEntry('Announcements', announcements.length, AppColors.primary),
                BarEntry('Events', events.length, AppColors.success),
              ]),
            ),
          ]),
        ),
      ]),
    );
  }
}
