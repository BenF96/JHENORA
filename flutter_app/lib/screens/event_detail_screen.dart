import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app/navigation.dart';
import '../core/date_utils.dart';
import '../security/session_manager.dart';
import '../viewmodels/event_view_model.dart';
import '../widgets/common.dart';
import 'create_event_screen.dart';
import 'post_detail.dart';

/// One event, with its registration link and Edit/Delete for the author or an admin
/// (port of `EventDetailActivity`).
class EventDetailScreen extends StatefulWidget {
  const EventDetailScreen({super.key, required this.id});

  final String id;

  @override
  State<EventDetailScreen> createState() => _EventDetailScreenState();
}

class _EventDetailScreenState extends State<EventDetailScreen> {
  final _vm = EventViewModel();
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

  Future<void> _openLink(String link) async {
    final uri = Uri.tryParse(link.startsWith('http') ? link : 'https://$link');
    final ok = uri != null && await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) showSnack(context, 'Cannot open registration link', error: true);
  }

  @override
  Widget build(BuildContext context) {
    final e = _vm.loaded;
    String? schedule;
    if (e != null && e.startDate > 0) {
      schedule = DateUtil.formatDateTime(e.startDate);
      if (e.endDate > 0) schedule += '\nuntil ${DateUtil.formatDateTime(e.endDate)}';
    }
    return MessageListener(
      viewModels: [_vm],
      child: Scaffold(
        appBar: AppBar(title: const Text('Event')),
        body: e == null
            ? Center(
                child: _vm.isLoading
                    ? const CircularProgressIndicator()
                    : EmptyState(_vm.loadedMissing ? 'This event is no longer available.' : 'Something went wrong. Please try again.'),
              )
            : PostDetailBody(
                title: e.title,
                imageUrl: e.imageUrl,
                author: e.authorName,
                createdAt: e.createdAt,
                badges: [
                  DepartmentTag.forPost(visibility: e.visibility, department: e.department, large: true),
                  StatusBadge(e.status),
                ],
                fields: [
                  ('When', Icons.event_outlined, schedule),
                  ('What', Icons.description_outlined, e.what),
                  ('Where', Icons.place_outlined, e.where),
                  if (e.isRejected) ('Rejection reason', Icons.report_outlined, e.rejectionReason),
                ],
                footer: (e.registrationLink ?? '').isNotEmpty
                    ? FilledButton.icon(
                        onPressed: () => _openLink(e.registrationLink!),
                        icon: const Icon(Icons.open_in_new),
                        label: const Text('Register for Event'),
                      )
                    : null,
                canManage: _session.isAdmin || (_session.userId != null && _session.userId == e.authorId),
                onEdit: () async {
                  await AppNav.push(context, CreateEventScreen(editId: e.id));
                  _vm.loadOne(widget.id);
                },
                onDelete: _delete,
              ),
      ),
    );
  }
}
