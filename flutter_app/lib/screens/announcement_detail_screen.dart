import 'package:flutter/material.dart';

import '../app/navigation.dart';
import '../core/date_utils.dart';
import '../core/theme.dart';
import '../security/session_manager.dart';
import '../viewmodels/announcement_view_model.dart';
import '../widgets/common.dart';
import 'create_announcement_screen.dart';
import 'post_detail.dart';

/// One announcement, with Edit/Delete for its author or an admin (port of `AnnouncementDetailActivity`).
class AnnouncementDetailScreen extends StatefulWidget {
  const AnnouncementDetailScreen({super.key, required this.id});

  final String id;

  @override
  State<AnnouncementDetailScreen> createState() => _AnnouncementDetailScreenState();
}

class _AnnouncementDetailScreenState extends State<AnnouncementDetailScreen> {
  final _vm = AnnouncementViewModel();
  final _session = SessionManager.instance;

  @override
  void initState() {
    super.initState();
    _vm.addListener(() => setState(() {}));
    _vm.loadOne(widget.id);
  }

  @override
  void dispose() {
    _vm.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    final ok = await confirmDialog(context,
        title: 'Delete Post',
        message: 'This action cannot be undone. Delete this post?',
        confirmLabel: 'Delete',
        destructive: true);
    if (!ok) return;
    if (await _vm.delete(widget.id, _session.userId, _session.userName) && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final a = _vm.loaded;
    return MessageListener(
      viewModels: [_vm],
      child: Scaffold(
        appBar: AppBar(title: const Text('Announcement')),
        body: a == null
            ? Center(
                child: _vm.isLoading
                    ? const CircularProgressIndicator()
                    : EmptyState(_vm.loadedMissing ? 'This post is no longer available.' : 'Something went wrong. Please try again.'),
              )
            : PostDetailBody(
                title: a.title,
                imageUrl: a.imageUrl,
                author: a.authorName,
                createdAt: a.createdAt,
                badges: [
                  DepartmentTag.forPost(visibility: a.visibility, department: a.department, large: true),
                  PriorityBadge(a.priority),
                  StatusBadge(a.status),
                ],
                fields: [
                  ('What', Icons.description_outlined, a.what),
                  ('When', Icons.schedule, a.eventDate > 0 ? DateUtil.formatDateTime(a.eventDate) : a.when),
                  ('Where', Icons.place_outlined, a.where),
                  ('Additional Information', Icons.info_outline, a.additionalInfo),
                  if (a.isRejected) ('Rejection reason', Icons.report_outlined, a.rejectionReason),
                ],
                footer: a.approvedBy != null
                    ? Text('Approved by ${a.approvedBy}', style: const TextStyle(color: AppColors.success))
                    : null,
                canManage: _session.isAdmin || (_session.userId != null && _session.userId == a.authorId),
                onEdit: () async {
                  await AppNav.push(context, CreateAnnouncementScreen(editId: a.id));
                  _vm.loadOne(widget.id);
                },
                onDelete: _delete,
              ),
      ),
    );
  }
}
