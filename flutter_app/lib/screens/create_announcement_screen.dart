import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../core/constants.dart';
import '../core/date_utils.dart';
import '../models/announcement.dart';
import '../security/input_validation.dart';
import '../security/session_manager.dart';
import '../viewmodels/announcement_view_model.dart';
import '../widgets/common.dart';
import 'post_detail.dart';

/// Create or edit an announcement: title, description, date & time, location, extra info,
/// image, priority and scope (port of `CreateAnnouncementActivity`).
class CreateAnnouncementScreen extends StatefulWidget {
  const CreateAnnouncementScreen({super.key, this.editId});

  /// The announcement to edit; null to create a new one.
  final String? editId;

  @override
  State<CreateAnnouncementScreen> createState() => _CreateAnnouncementScreenState();
}

class _CreateAnnouncementScreenState extends State<CreateAnnouncementScreen> {
  static const _priorities = {'Normal': Priority.normal, 'High': Priority.high, 'Urgent': Priority.urgent};

  final _vm = AnnouncementViewModel();
  final _session = SessionManager.instance;
  final _title = TextEditingController();
  final _what = TextEditingController();
  final _where = TextEditingController();
  final _additional = TextEditingController();
  String? _titleError, _whatError;
  String _priority = Priority.normal;
  bool _departmentOnly = false;
  String? _department;
  int _eventDate = 0;
  String? _legacyWhen;
  XFile? _image;
  Announcement? _editing;

  bool get _isEdit => widget.editId != null;

  @override
  void initState() {
    super.initState();
    _department = _session.userDepartment;
    _vm.addListener(() => setState(() {}));
    if (_isEdit) _load();
  }

  Future<void> _load() async {
    await _vm.loadOne(widget.editId!);
    final a = _vm.loaded;
    if (a == null || !mounted) return;
    setState(() {
      _editing = a;
      _title.text = a.title;
      _what.text = a.what ?? '';
      _where.text = a.where ?? '';
      _additional.text = a.additionalInfo ?? '';
      _priority = a.priority;
      _departmentOnly = a.visibility == PostVisibility.department;
      if (_departmentOnly && a.department != null) _department = a.department;
      _eventDate = a.eventDate;
      // A row from before event_date existed keeps its free-text value until a date is picked.
      if (a.eventDate == 0) _legacyWhen = a.when;
    });
  }

  @override
  void dispose() {
    _vm.dispose();
    for (final c in [_title, _what, _where, _additional]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    final title = InputSanitizer.sanitize(_title.text);
    final what = InputSanitizer.sanitizeMultiline(_what.text);
    setState(() {
      _titleError = title.isEmpty ? 'This field is required' : null;
      _whatError = what.isEmpty ? 'This field is required' : null;
    });
    if (title.isEmpty || what.isEmpty) return;

    final a = _editing ??
        Announcement.draft(authorId: _session.userId, authorName: _session.userName, authorRole: _session.userRole);
    a
      ..title = title
      ..what = what
      ..eventDate = _eventDate
      ..when = _eventDate > 0 ? DateUtil.formatDateTime(_eventDate) : _legacyWhen
      ..where = InputSanitizer.sanitize(_where.text)
      ..additionalInfo = InputSanitizer.sanitizeMultiline(_additional.text)
      ..priority = _priority
      ..visibility = _departmentOnly ? PostVisibility.department : PostVisibility.general
      ..department = _departmentOnly ? (_department ?? _session.userDepartment) : (_editing?.department ?? _session.userDepartment);
    final image = _image == null ? null : await _image!.readAsBytes();
    if (await _vm.submit(a, image, isEdit: _editing != null) && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final loadingEdit = _isEdit && _editing == null;
    return MessageListener(
      viewModels: [_vm],
      child: Scaffold(
        appBar: AppBar(title: Text(_isEdit ? 'Edit Announcement' : 'Create Announcement')),
        body: loadingEdit
            ? const Center(child: CircularProgressIndicator())
            : ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
                ContentWidth(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    const _Section('Details'),
                    TextField(
                      controller: _title,
                      maxLength: 150,
                      decoration: InputDecoration(labelText: 'Title', hintText: 'Announcement title', errorText: _titleError),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _what,
                      minLines: 4,
                      maxLines: 10,
                      decoration: InputDecoration(
                          labelText: 'Description', hintText: 'Describe what this is about', errorText: _whatError),
                    ),
                    const SizedBox(height: 14),
                    TapField(
                      label: 'Date & time',
                      value: _eventDate > 0 ? DateUtil.formatDateTime(_eventDate) : (_legacyWhen ?? ''),
                      onTap: () async {
                        final ms = await pickDateTime(context, initialMs: _eventDate, help: 'Date & time');
                        if (ms != null) setState(() => _eventDate = ms);
                      },
                      onClear: () => setState(() {
                        _eventDate = 0;
                        _legacyWhen = null;
                      }),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                        controller: _where,
                        decoration: const InputDecoration(labelText: 'Location', prefixIcon: Icon(Icons.place_outlined))),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _additional,
                      minLines: 2,
                      maxLines: 6,
                      decoration: const InputDecoration(labelText: 'Additional Information'),
                    ),
                    const _Section('Attachment'),
                    ImagePickField(
                        picked: _image, existingUrl: _editing?.imageUrl, onPicked: (f) => setState(() => _image = f)),
                    const _Section('Visibility & Priority'),
                    StringDropdown(
                      label: 'Priority',
                      icon: Icons.flag_outlined,
                      value: _priorities.entries.firstWhere((e) => e.value == _priority).key,
                      options: _priorities.keys.toList(),
                      onChanged: (v) => setState(() => _priority = _priorities[v] ?? Priority.normal),
                    ),
                    const SizedBox(height: 14),
                    StringDropdown(
                      label: 'Visibility',
                      icon: Icons.visibility_outlined,
                      value: _departmentOnly ? 'Department Only' : 'General',
                      options: const ['General', 'Department Only'],
                      onChanged: (v) => setState(() => _departmentOnly = v == 'Department Only'),
                    ),
                    if (_departmentOnly) ...[
                      const SizedBox(height: 14),
                      StringDropdown(
                        label: 'Department',
                        icon: Icons.apartment_outlined,
                        value: _department,
                        options: _session.isAdmin
                            ? Departments.selectable
                            : [?_session.userDepartment],
                        onChanged: (v) => setState(() => _department = v),
                      ),
                    ],
                    const SizedBox(height: 28),
                    PrimaryButton(
                      label: _isEdit ? 'Update' : 'Submit for Approval',
                      busy: _vm.isLoading,
                      onPressed: _submit,
                    ),
                  ]),
                ),
              ]),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 20, 4, 10),
        child: Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
      );
}

/// Section heading for post forms (shared with the event form).
class FormSection extends _Section {
  const FormSection(super.title, {super.key});
}
