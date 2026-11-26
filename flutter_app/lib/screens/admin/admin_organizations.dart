import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants.dart';
import '../../core/theme.dart';
import '../../models/organization.dart';
import '../../models/user.dart';
import '../../viewmodels/admin_view_model.dart';
import '../../widgets/adaptive_shell.dart';
import '../../widgets/common.dart';
import 'admin_dashboard_screen.dart';

/// Create, edit, approve and delete organizations and assign their student leader
/// (port of `AdminOrganizationsFragment`).
class AdminOrganizations extends AdminPage {
  const AdminOrganizations({super.key, required super.reloadSignal});

  @override
  State<AdminOrganizations> createState() => _AdminOrganizationsState();
}

class _AdminOrganizationsState extends State<AdminOrganizations> with AdminPageState {
  String _query = '';

  @override
  void reload() {
    context.read<AdminViewModel>()
      ..loadOrganizations()
      ..loadAllUsers();
  }

  Future<void> _edit([Organization? org]) async {
    final admin = context.read<AdminViewModel>();
    final result = await showDialog<_OrgFormResult>(
      context: context,
      builder: (_) => _OrgDialog(org: org, students: admin.students),
    );
    if (result == null) return;
    if (org == null) {
      await admin.createOrganization(
          Organization(name: result.name, description: result.description, department: result.department),
          result.leader!);
    } else {
      org
        ..name = result.name
        ..description = result.description
        ..department = result.department;
      final keep = result.keepLeader;
      await admin.updateOrganization(
          org, keep ? org.leaderId : result.leader?.uid, keep ? org.leaderName : result.leader?.fullName);
    }
  }

  Future<void> _menu(Organization org, String action) async {
    final admin = context.read<AdminViewModel>();
    switch (action) {
      case 'edit':
        await _edit(org);
      case 'remove_leader':
        if (await confirmDialog(context,
            title: 'Remove Leader',
            message: 'Remove ${org.leaderName} as the leader of ${org.name}?',
            confirmLabel: 'Remove')) {
          await admin.updateOrganization(org, null, null);
        }
      case 'delete':
        if (await confirmDialog(context,
            title: 'Delete Organization',
            message: 'Are you sure you want to delete ${org.name}?',
            confirmLabel: 'Delete',
            destructive: true)) {
          await admin.deleteOrganization(org.id!);
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    final admin = context.watch<AdminViewModel>();
    final q = _query.toLowerCase().trim();
    final orgs = admin.organizations
        .where((o) =>
            q.isEmpty ||
            o.name.toLowerCase().contains(q) ||
            (o.leaderName ?? '').toLowerCase().contains(q) ||
            (o.department ?? '').toLowerCase().contains(q))
        .toList();
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: Padding(
        padding: EdgeInsets.only(bottom: shellBottomInset(context) - 16),
        child: FloatingActionButton.extended(
          onPressed: admin.isLoading ? null : () => _edit(),
          icon: const Icon(Icons.add),
          label: const Text('New Organization'),
        ),
      ),
      body: ContentWidth(
        maxWidth: 900,
        child: Column(children: [
          const SizedBox(height: 8),
          SearchField(hint: 'Search organizations', onChanged: (v) => setState(() => _query = v)),
          if (admin.isLoading) const Padding(padding: EdgeInsets.only(top: 8), child: LinearProgressIndicator(minHeight: 2)),
          Expanded(
            child: RefreshIndicator(
              onRefresh: admin.loadOrganizations,
              child: orgs.isEmpty
                  ? ListView(children: const [EmptyState('No organizations yet', icon: Icons.diversity_3_outlined)])
                  : ListView.separated(
                      padding: EdgeInsets.fromLTRB(16, 12, 16, shellBottomInset(context) + 60),
                      itemCount: orgs.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (_, i) {
                        final o = orgs[i];
                        return PaperCard(
                          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Wrap(spacing: 6, children: [
                                  StatusBadge(o.status),
                                  if ((o.department ?? '').isNotEmpty) DepartmentTag(label: o.department!),
                                ]),
                                const SizedBox(height: 8),
                                Text(o.name, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                                if ((o.description ?? '').isNotEmpty)
                                  Text(o.description!, style: const TextStyle(color: AppColors.textSecondary)),
                                const SizedBox(height: 6),
                                Text(
                                    (o.leaderName ?? '').isNotEmpty ? 'Leader: ${o.leaderName}' : 'No leader assigned',
                                    style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                                if (!o.isApproved) ...[
                                  const SizedBox(height: 8),
                                  FilledButton(
                                    style: FilledButton.styleFrom(minimumSize: const Size(0, 38)),
                                    onPressed: () => admin.approveOrganization(o.id!),
                                    child: const Text('Approve Organization'),
                                  ),
                                ],
                              ]),
                            ),
                            PopupMenuButton<String>(
                              tooltip: 'Options',
                              onSelected: (a) => _menu(o, a),
                              itemBuilder: (_) => [
                                const PopupMenuItem(value: 'edit', child: Text('Edit')),
                                if (o.hasLeader) const PopupMenuItem(value: 'remove_leader', child: Text('Remove Leader')),
                                const PopupMenuItem(value: 'delete', child: Text('Delete')),
                              ],
                            ),
                          ]),
                        );
                      },
                    ),
            ),
          ),
        ]),
      ),
    );
  }
}

class _OrgFormResult {
  final String name;
  final String description;
  final String department;
  final AppUser? leader;

  /// Edit only: the current leader isn't in the student list (they were promoted) and the
  /// admin left the field untouched.
  final bool keepLeader;
  const _OrgFormResult(this.name, this.description, this.department, this.leader, {this.keepLeader = false});
}

class _OrgDialog extends StatefulWidget {
  const _OrgDialog({required this.org, required this.students});

  final Organization? org;
  final List<AppUser> students;

  @override
  State<_OrgDialog> createState() => _OrgDialogState();
}

class _OrgDialogState extends State<_OrgDialog> {
  static const _noLeader = '';
  late final _name = TextEditingController(text: widget.org?.name);
  late final _desc = TextEditingController(text: widget.org?.description);
  late String? _dept = widget.org?.department;

  /// Selected student uid, [_noLeader], or null for "untouched".
  String? _leaderUid;

  bool get _isEdit => widget.org != null;
  bool get _leaderMissingFromList =>
      _isEdit && widget.org!.hasLeader && !widget.students.any((s) => s.uid == widget.org!.leaderId);

  @override
  void initState() {
    super.initState();
    if (_isEdit) {
      final o = widget.org!;
      if (!o.hasLeader) {
        _leaderUid = _noLeader;
      } else if (!_leaderMissingFromList) {
        _leaderUid = o.leaderId;
      }
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _desc.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _name.text.trim();
    if (name.isEmpty) return showSnack(context, 'Name required', error: true);
    if (_dept == null) return showSnack(context, 'Department required', error: true);
    final keep = _leaderUid == null && _leaderMissingFromList;
    AppUser? leader;
    if (!keep && _leaderUid != null && _leaderUid != _noLeader) {
      leader = widget.students.firstWhere((s) => s.uid == _leaderUid);
    }
    if (!_isEdit && leader == null) {
      return showSnack(
          context,
          widget.students.isEmpty
              ? 'No student accounts found. Register a student account first.'
              : 'Please select a student to lead this organization',
          error: true);
    }
    if (_isEdit && !keep && _leaderUid == null) {
      return showSnack(context, 'Please select a student, or "No leader" to remove the leader', error: true);
    }
    Navigator.pop(context, _OrgFormResult(name, _desc.text.trim(), _dept!, leader, keepLeader: keep));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(_isEdit ? 'Edit Organization' : 'New Organization'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: _name, decoration: const InputDecoration(labelText: 'Organization name')),
              const SizedBox(height: 12),
              TextField(
                  controller: _desc, minLines: 2, maxLines: 4, decoration: const InputDecoration(labelText: 'Description')),
              const SizedBox(height: 12),
              StringDropdown(
                label: 'Department',
                value: _dept,
                options: Departments.selectable,
                onChanged: (v) => setState(() => _dept = v),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _leaderUid,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: 'Leader (student)',
                  helperText: _leaderMissingFromList && _leaderUid == null
                      ? 'Currently assigned: ${widget.org!.leaderName}. Pick a student to reassign.'
                      : null,
                  helperMaxLines: 2,
                ),
                items: [
                  if (_isEdit) const DropdownMenuItem(value: _noLeader, child: Text('— No leader —')),
                  for (final s in widget.students)
                    DropdownMenuItem(value: s.uid, child: Text('${s.fullName} (${s.email})', overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (v) => setState(() => _leaderUid = v),
              ),
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
            onPressed: _submit,
            child: Text(_isEdit ? 'Update' : 'Create'),
          ),
        ],
      );
}
