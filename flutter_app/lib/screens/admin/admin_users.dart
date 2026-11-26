import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants.dart';
import '../../core/date_utils.dart';
import '../../core/theme.dart';
import '../../models/user.dart';
import '../../security/session_manager.dart';
import '../../viewmodels/admin_view_model.dart';
import '../../widgets/adaptive_shell.dart';
import '../../widgets/common.dart';
import 'admin_dashboard_screen.dart';

/// Browse verified accounts by role and department, view details and delete non-admins
/// (port of `AdminUsersFragment`). Pending accounts live on the Approvals page.
class AdminUsers extends AdminPage {
  const AdminUsers({super.key, required super.reloadSignal});

  @override
  State<AdminUsers> createState() => _AdminUsersState();
}

class _AdminUsersState extends State<AdminUsers> with AdminPageState {
  String _role = '', _dept = '', _query = '';

  static const _roles = {
    '': 'All',
    Roles.student: 'Students',
    Roles.faculty: 'Faculty',
    Roles.organization: 'Orgs',
    Roles.admin: 'Admins',
    Roles.liveDisplay: 'Display',
  };

  @override
  void reload() => context.read<AdminViewModel>().loadAllUsers();

  Future<void> _showUser(AppUser u) async {
    final admin = context.read<AdminViewModel>();
    final isSelf = u.uid == SessionManager.instance.userId;
    final canDelete = !u.isAdmin && !isSelf;
    final delete = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(u.displayName),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          if ((u.profileImageUrl ?? '').isNotEmpty)
            Center(child: UserAvatar(name: u.fullName, email: u.email, photoUrl: u.profileImageUrl, size: 96)),
          const SizedBox(height: 12),
          SelectableText(u.email ?? ''),
          if (u.role != null) Text('Role: ${u.role}'),
          if ((u.department ?? '').isNotEmpty) Text('Department: ${u.department}'),
          if (u.isStudent && u.yearLevel != null) Text('${u.yearLevel}${(u.block ?? '').isNotEmpty ? ' - ${u.block}' : ''}'),
          if (u.isFaculty && (u.profession ?? '').isNotEmpty) Text(u.profession!),
          if (u.isOrganization && (u.organizationName ?? '').isNotEmpty) Text('Leads ${u.organizationName}'),
          Text('Joined ${DateUtil.formatDate(u.createdAt)}', style: const TextStyle(color: AppColors.textSecondary)),
        ]),
        actions: [
          if (canDelete)
            TextButton(
              style: TextButton.styleFrom(foregroundColor: AppColors.danger),
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Delete user'),
            ),
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Close')),
        ],
      ),
    );
    if (delete != true || !mounted) return;
    final ok = await confirmDialog(context,
        title: 'Delete ${u.displayName}?',
        message: 'This permanently removes their login and profile, along with every announcement and event they '
            "posted. If they lead an organization, it will be left without a leader. This can't be undone.",
        confirmLabel: 'Delete user',
        destructive: true);
    if (ok) await admin.deleteUser(u);
  }

  @override
  Widget build(BuildContext context) {
    final admin = context.watch<AdminViewModel>();
    final users = admin.filterUsers(_role, _dept, _query);
    return ContentWidth(
      maxWidth: 900,
      child: Column(children: [
        const SizedBox(height: 8),
        SearchField(hint: 'Search users', onChanged: (q) => setState(() => _query = q)),
        const SizedBox(height: 10),
        ChipRow(children: [
          for (final r in _roles.entries) AppChip(label: r.value, selected: _role == r.key, onTap: () => setState(() => _role = r.key)),
        ]),
        const SizedBox(height: 8),
        ChipRow(children: [
          AppChip(label: 'All departments', selected: _dept.isEmpty, onTap: () => setState(() => _dept = '')),
          for (final d in Departments.selectable) AppChip(label: d, selected: _dept == d, onTap: () => setState(() => _dept = d)),
        ]),
        Expanded(
          child: RefreshIndicator(
            onRefresh: admin.loadAllUsers,
            child: users.isEmpty
                ? ListView(children: const [EmptyState('No users match', icon: Icons.person_search_outlined)])
                : ListView.separated(
                    padding: EdgeInsets.fromLTRB(16, 12, 16, shellBottomInset(context)),
                    itemCount: users.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (_, i) {
                      final u = users[i];
                      return PaperCard(
                        onTap: () => _showUser(u),
                        padding: const EdgeInsets.all(12),
                        child: Row(children: [
                          UserAvatar(name: u.fullName, email: u.email, photoUrl: u.profileImageUrl),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(u.displayName, style: const TextStyle(fontWeight: FontWeight.w700)),
                              Text(u.email ?? '',
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                              const SizedBox(height: 6),
                              Wrap(spacing: 6, runSpacing: 4, children: [
                                if (u.role != null)
                                  Pill(u.role![0].toUpperCase() + u.role!.substring(1),
                                      color: AppColors.textSecondary, background: AppColors.surfaceVariant),
                                if ((u.department ?? '').isNotEmpty) DepartmentTag(label: u.department!),
                                StatusBadge(u.status),
                              ]),
                            ]),
                          ),
                          Text(DateUtil.formatDate(u.createdAt), style: const TextStyle(fontSize: 11, color: AppColors.textHint)),
                        ]),
                      );
                    },
                  ),
          ),
        ),
      ]),
    );
  }
}
