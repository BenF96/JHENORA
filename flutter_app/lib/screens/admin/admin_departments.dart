import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../models/department.dart';
import '../../viewmodels/admin_view_model.dart';
import '../../widgets/adaptive_shell.dart';
import '../../widgets/common.dart';
import 'admin_dashboard_screen.dart';

/// Departments with logo upload, change and removal (port of `AdminDepartmentsFragment`).
class AdminDepartments extends AdminPage {
  const AdminDepartments({super.key, required super.reloadSignal});

  @override
  State<AdminDepartments> createState() => _AdminDepartmentsState();
}

class _AdminDepartmentsState extends State<AdminDepartments> with AdminPageState {
  String _query = '';

  @override
  void reload() => context.read<AdminViewModel>().loadDepartments();

  Future<void> _logo(Department d) async {
    final admin = context.read<AdminViewModel>();
    if (admin.uploadingDepartmentId != null) return;
    if (d.hasLogo) {
      final choice = await chooseDialog(context, '${d.code} logo', ['Upload new logo', 'Remove logo']);
      if (choice == null) return;
      if (choice == 1) return admin.removeDepartmentLogo(d);
    }
    try {
      final file = await ImagePicker().pickImage(source: ImageSource.gallery);
      if (file != null) await admin.uploadDepartmentLogo(d, await file.readAsBytes());
    } catch (_) {
      if (mounted) showSnack(context, 'Could not open the photo picker', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final admin = context.watch<AdminViewModel>();
    final all = admin.departments;
    final q = _query.toLowerCase().trim();
    final list = (all ?? const <Department>[])
        .where((d) =>
            q.isEmpty ||
            (d.name ?? '').toLowerCase().contains(q) ||
            (d.code ?? '').toLowerCase().contains(q) ||
            (d.description ?? '').toLowerCase().contains(q))
        .toList();
    return ContentWidth(
      child: Column(children: [
        const SizedBox(height: 8),
        SearchField(hint: 'Search departments', onChanged: (v) => setState(() => _query = v)),
        Expanded(
          child: RefreshIndicator(
            onRefresh: admin.loadDepartments,
            child: all == null
                ? ListView(children: const [
                    EmptyState("Couldn't load departments. Pull down to retry.", icon: Icons.wifi_off),
                  ])
                : ListView.separated(
                    padding: EdgeInsets.fromLTRB(16, 12, 16, shellBottomInset(context)),
                    itemCount: list.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (_, i) {
                      final d = list[i];
                      final uploading = admin.uploadingDepartmentId == d.id;
                      final badge = Container(
                        width: 64,
                        height: 64,
                        alignment: Alignment.center,
                        decoration: const BoxDecoration(gradient: AppColors.brandGradient, shape: BoxShape.circle),
                        child: Text(d.code ?? '',
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13)),
                      );
                      return PaperCard(
                        child: Row(children: [
                          Semantics(
                            button: true,
                            label: 'Department logo. Tap to upload or change.',
                            child: InkWell(
                              customBorder: const CircleBorder(),
                              onTap: admin.uploadingDepartmentId == null ? () => _logo(d) : null,
                              child: Stack(clipBehavior: Clip.none, children: [
                                d.hasLogo
                                    ? ClipOval(child: NetImage(d.logoUrl!, width: 64, height: 64, radius: 32))
                                    : badge,
                                Positioned(
                                  right: -2,
                                  bottom: -2,
                                  child: uploading
                                      ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4))
                                      : Container(
                                          padding: const EdgeInsets.all(4),
                                          decoration: BoxDecoration(
                                              color: Colors.white, shape: BoxShape.circle, boxShadow: kSoftShadow),
                                          child: const Icon(Icons.edit, size: 14, color: AppColors.primary),
                                        ),
                                ),
                              ]),
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(d.name ?? '', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                              Text(d.description ?? '', style: const TextStyle(color: AppColors.textSecondary)),
                            ]),
                          ),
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
