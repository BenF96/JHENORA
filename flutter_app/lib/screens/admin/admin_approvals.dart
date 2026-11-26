import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/navigation.dart';
import '../../core/date_utils.dart';
import '../../core/theme.dart';
import '../../models/announcement.dart';
import '../../models/campus_event.dart';
import '../../models/user.dart';
import '../../security/session_manager.dart';
import '../../viewmodels/admin_view_model.dart';
import '../../viewmodels/announcement_view_model.dart';
import '../../viewmodels/event_view_model.dart';
import '../../widgets/adaptive_shell.dart';
import '../../widgets/common.dart';
import '../announcement_detail_screen.dart';
import '../event_detail_screen.dart';
import 'admin_dashboard_screen.dart';

/// Pending announcements, events and user accounts in one list, oldest first, with
/// approve/reject (port of `AdminApprovalsFragment`).
class AdminApprovals extends AdminPage {
  const AdminApprovals({super.key, required super.reloadSignal});

  @override
  State<AdminApprovals> createState() => _AdminApprovalsState();
}

class _AdminApprovalsState extends State<AdminApprovals> with AdminPageState {
  final _session = SessionManager.instance;
  String _query = '';

  @override
  void reload() {
    context.read<AnnouncementViewModel>().loadPending();
    context.read<EventViewModel>().loadPending();
    context.read<AdminViewModel>().loadPendingUsers();
  }

  bool _matches(String title, String? author) {
    final q = _query.toLowerCase().trim();
    return q.isEmpty || title.toLowerCase().contains(q) || (author ?? '').toLowerCase().contains(q);
  }

  Future<void> _approve(Object item) async {
    final isUser = item is AppUser;
    final ok = await confirmDialog(context,
        title: isUser ? 'Approve User' : 'Approve Post',
        message: isUser
            ? 'Approve this account? The user will be able to sign in and use the app.'
            : 'Approve this post and make it visible to users?',
        confirmLabel: 'Approve');
    if (!ok || !mounted) return;
    switch (item) {
      case AppUser u:
        await context.read<AdminViewModel>().approveUser(u.uid!);
      case CampusEvent e:
        final vm = context.read<EventViewModel>();
        if (await vm.approve(e.id!, _session.userId, _session.userName)) vm.loadPending();
      case Announcement a:
        final vm = context.read<AnnouncementViewModel>();
        if (await vm.approve(a.id!, _session.userId, _session.userName)) vm.loadPending();
    }
  }

  Future<void> _reject(Object item) async {
    if (item is AppUser) {
      final ok = await confirmDialog(context,
          title: 'Reject User',
          message: 'Reject this account? The user will not be granted access.',
          confirmLabel: 'Reject',
          destructive: true);
      if (ok && mounted) await context.read<AdminViewModel>().rejectUser(item.uid!);
      return;
    }
    final reason = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Reject Post'),
        content: TextField(
          controller: reason,
          autofocus: true,
          minLines: 2,
          maxLines: 4,
          decoration: const InputDecoration(labelText: 'Reason (shown to the author)'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Reject'),
          ),
        ],
      ),
    );
    final text = reason.text.trim();
    reason.dispose();
    if (ok != true || !mounted) return;
    if (item is CampusEvent) {
      final vm = context.read<EventViewModel>();
      if (await vm.reject(item.id!, _session.userId, _session.userName, text)) vm.loadPending();
    } else if (item is Announcement) {
      final vm = context.read<AnnouncementViewModel>();
      if (await vm.reject(item.id!, _session.userId, _session.userName, text)) vm.loadPending();
    }
  }

  @override
  Widget build(BuildContext context) {
    final announcements = context.watch<AnnouncementViewModel>().pending;
    final events = context.watch<EventViewModel>().pending;
    final users = context.watch<AdminViewModel>().pendingUsers;
    final items = <(Object, int)>[
      for (final a in announcements)
        if (_matches(a.title, a.authorName)) (a, a.createdAt),
      for (final e in events)
        if (_matches(e.title, e.authorName)) (e, e.createdAt),
      for (final u in users)
        if (_matches(u.fullName, u.email)) (u, u.createdAt),
    ]..sort((a, b) => a.$2.compareTo(b.$2));

    return ContentWidth(
      maxWidth: 900,
      child: Column(children: [
        const SizedBox(height: 8),
        SearchField(hint: 'Search pending items', onChanged: (q) => setState(() => _query = q)),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () async => reload(),
            child: items.isEmpty
                ? ListView(children: const [EmptyState('No pending items to review', icon: Icons.task_alt)])
                : ListView.separated(
                    padding: EdgeInsets.fromLTRB(16, 12, 16, shellBottomInset(context)),
                    itemCount: items.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (_, i) => _ApprovalCard(
                      item: items[i].$1,
                      onApprove: () => _approve(items[i].$1),
                      onReject: () => _reject(items[i].$1),
                    ),
                  ),
          ),
        ),
      ]),
    );
  }
}

class _ApprovalCard extends StatelessWidget {
  const _ApprovalCard({required this.item, required this.onApprove, required this.onReject});

  final Object item;
  final VoidCallback onApprove;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    final (type, color, title, author, created, image, tag) = switch (item) {
      AppUser u => ('User', AppColors.roleAdmin, u.displayName, u.email, u.createdAt, null,
          DepartmentTag(label: u.department ?? '')),
      CampusEvent e => ('Event', AppColors.success, e.title, e.authorName, e.createdAt, e.imageUrl,
          DepartmentTag.forPost(visibility: e.visibility, department: e.department)),
      Announcement a => ('Announcement', AppColors.primary, a.title, a.authorName, a.createdAt, a.imageUrl,
          DepartmentTag.forPost(visibility: a.visibility, department: a.department)),
      _ => throw ArgumentError('Unsupported approval item'),
    };
    final role = item is AppUser ? (item as AppUser).role : null;
    return PaperCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Wrap(spacing: 6, runSpacing: 4, children: [
                Pill(type, color: Colors.white, background: color),
                if (role != null) Pill(role, color: AppColors.textSecondary, background: AppColors.surfaceVariant),
                tag,
              ]),
              const SizedBox(height: 8),
              Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text('${author ?? ''}  •  ${DateUtil.relativeTime(created)}',
                  style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
            ]),
          ),
          if ((image ?? '').isNotEmpty) ...[const SizedBox(width: 10), NetImage(image!, width: 64, height: 64)],
        ]),
        const SizedBox(height: 12),
        Row(children: [
          if (item is! AppUser)
            TextButton.icon(
              onPressed: () => AppNav.push(
                  context,
                  item is CampusEvent
                      ? EventDetailScreen(id: (item as CampusEvent).id!)
                      : AnnouncementDetailScreen(id: (item as Announcement).id!)),
              icon: const Icon(Icons.visibility_outlined, size: 18),
              label: const Text('View'),
            ),
          const Spacer(),
          OutlinedButton(
            style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 40),
                foregroundColor: AppColors.danger,
                side: const BorderSide(color: AppColors.dangerLight)),
            onPressed: onReject,
            child: const Text('Reject'),
          ),
          const SizedBox(width: 8),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 40), backgroundColor: AppColors.success),
            onPressed: onApprove,
            child: const Text('Approve'),
          ),
        ]),
      ]),
    );
  }
}
