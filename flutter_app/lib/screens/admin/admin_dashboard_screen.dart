import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/navigation.dart';
import '../../core/theme.dart';
import '../../viewmodels/admin_view_model.dart';
import '../../viewmodels/announcement_view_model.dart';
import '../../viewmodels/event_view_model.dart';
import '../../widgets/adaptive_shell.dart';
import '../../widgets/common.dart';
import '../profile_tab.dart';
import 'admin_approvals.dart';
import 'admin_departments.dart';
import 'admin_live_display.dart';
import 'admin_organizations.dart';
import 'admin_posts.dart';
import 'admin_statistics.dart';
import 'admin_users.dart';

/// An admin dashboard module.
class AdminModule {
  final String title;
  final String subtitle;
  final IconData icon;
  const AdminModule(this.title, this.subtitle, this.icon);
}

const adminModules = [
  AdminModule('Statistics', 'Users and content at a glance', Icons.insights_outlined),
  AdminModule('Approvals', 'Review submissions', Icons.fact_check_outlined),
  AdminModule('Users', 'Verify and manage accounts', Icons.group_outlined),
  AdminModule('Orgs', 'Organizations and leaders', Icons.diversity_3_outlined),
  AdminModule('Bulletin Board', 'Manage campus announcements', Icons.campaign_outlined),
  AdminModule('Events', 'Manage campus events', Icons.event_outlined),
  AdminModule('Depts', 'Department logos', Icons.apartment_outlined),
  AdminModule('Live Display', 'Manage signage kiosk accounts', Icons.tv_outlined),
];

/// Admin home: a module grid plus Stats / Approvals / Home / Users / Profile navigation
/// (port of `AdminDashboardActivity`). Every module shares one [AdminViewModel], and success
/// and error messages from it are shown here once.
class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> with ReloadOnReturn {
  static const _home = -1, _profile = -2;
  static const _destinations = [
    ShellDestination(Icons.insights_outlined, Icons.insights, 'Stats'),
    ShellDestination(Icons.fact_check_outlined, Icons.fact_check, 'Approvals'),
    ShellDestination(Icons.dashboard_outlined, Icons.dashboard, 'Home'),
    ShellDestination(Icons.group_outlined, Icons.group, 'Users'),
    ShellDestination(Icons.person_outline, Icons.person, 'Profile'),
  ];

  final _admin = AdminViewModel();
  final _announcements = AnnouncementViewModel();
  final _events = EventViewModel();
  int _page = _home;
  int _reloadSignal = 0;

  @override
  void initState() {
    super.initState();
    _admin.loadAll();
  }

  @override
  void onReturn() => setState(() => _reloadSignal++);

  @override
  void dispose() {
    _admin.dispose();
    _announcements.dispose();
    _events.dispose();
    super.dispose();
  }

  int? get _navIndex => switch (_page) {
        0 => 0,
        1 => 1,
        _home => 2,
        2 => 3,
        _profile => 4,
        _ => null, // modules reached only from the grid light no nav item
      };

  void _onNav(int i) => setState(() => _page = [0, 1, _home, 2, _profile][i]);

  Widget _body() => switch (_page) {
        _home => _ModuleGrid(onOpen: (i) => setState(() => _page = i)),
        _profile => ProfileTab(active: true, reloadSignal: _reloadSignal),
        0 => AdminStatistics(reloadSignal: _reloadSignal),
        1 => AdminApprovals(reloadSignal: _reloadSignal),
        2 => AdminUsers(reloadSignal: _reloadSignal),
        3 => AdminOrganizations(reloadSignal: _reloadSignal),
        4 => AdminPosts(events: false, reloadSignal: _reloadSignal),
        5 => AdminPosts(events: true, reloadSignal: _reloadSignal),
        6 => AdminDepartments(reloadSignal: _reloadSignal),
        _ => AdminLiveDisplay(reloadSignal: _reloadSignal),
      };

  @override
  Widget build(BuildContext context) => MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: _admin),
          ChangeNotifierProvider.value(value: _announcements),
          ChangeNotifierProvider.value(value: _events),
        ],
        child: MessageListener(
          viewModels: [_admin, _announcements, _events],
          child: PopScope(
            canPop: _page == _home,
            onPopInvokedWithResult: (didPop, _) {
              if (!didPop) setState(() => _page = _home);
            },
            child: AdaptiveShell(
              title: switch (_page) { _home => 'JHENORA', _profile => 'My Profile', _ => adminModules[_page].title },
              destinations: _destinations,
              selectedIndex: _navIndex,
              onSelected: _onNav,
              body: KeyedSubtree(key: ValueKey(_page), child: _body()),
            ),
          ),
        ),
      );
}

class _ModuleGrid extends StatelessWidget {
  const _ModuleGrid({required this.onOpen});

  final ValueChanged<int> onOpen;

  @override
  Widget build(BuildContext context) {
    final admin = context.watch<AdminViewModel>();
    final badges = {1: admin.pendingUsers.length};
    return LayoutBuilder(builder: (context, c) {
      final columns = c.maxWidth >= 1100 ? 4 : (c.maxWidth >= 700 ? 3 : 2);
      return ListView(padding: EdgeInsets.fromLTRB(16, 8, 16, shellBottomInset(context)), children: [
        ContentWidth(
          maxWidth: 1100,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(gradient: AppColors.brandGradient, borderRadius: BorderRadius.circular(AppDimens.cornerXl)),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('Dashboard', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 4),
                    Text('${admin.totalUsers} users · ${admin.pendingCount} pending verification',
                        style: const TextStyle(color: Colors.white70)),
                  ]),
                ),
                const Icon(Icons.admin_panel_settings_outlined, color: Colors.white, size: 40),
              ]),
            ),
            const SizedBox(height: 16),
            GridView.count(
              crossAxisCount: columns,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 1.25,
              children: [
                for (var i = 0; i < adminModules.length; i++)
                  PaperCard(
                    onTap: () => onOpen(i),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                              color: i == 0 ? AppColors.primary : AppColors.primaryLight,
                              borderRadius: BorderRadius.circular(12)),
                          child: Icon(adminModules[i].icon, color: i == 0 ? Colors.white : AppColors.primary),
                        ),
                        const Spacer(),
                        if ((badges[i] ?? 0) > 0)
                          Badge(label: Text('${badges[i]}'), backgroundColor: AppColors.calendarBadge),
                      ]),
                      const Spacer(),
                      Text(adminModules[i].title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 2),
                      Text(adminModules[i].subtitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                    ]),
                  ),
              ],
            ),
          ]),
        ),
      ]);
    });
  }
}

/// Base for admin module pages: reloads on first build and whenever [reloadSignal] changes.
abstract class AdminPage extends StatefulWidget {
  const AdminPage({super.key, required this.reloadSignal});

  final int reloadSignal;
}

mixin AdminPageState<T extends AdminPage> on State<T> {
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
    if (oldWidget.reloadSignal != widget.reloadSignal) reload();
  }
}
