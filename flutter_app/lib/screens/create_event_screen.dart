import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../core/constants.dart';
import '../core/date_utils.dart';
import '../models/campus_event.dart';
import '../security/input_validation.dart';
import '../security/session_manager.dart';
import '../viewmodels/event_view_model.dart';
import '../widgets/common.dart';
import 'create_announcement_screen.dart';
import 'post_detail.dart';

/// Create or edit an event: title, description, location, poster, start/end, registration
/// link and scope (port of `CreateEventActivity`).
class CreateEventScreen extends StatefulWidget {
  const CreateEventScreen({super.key, this.editId});

  final String? editId;

  @override
  State<CreateEventScreen> createState() => _CreateEventScreenState();
}

class _CreateEventScreenState extends State<CreateEventScreen> {
  final _vm = EventViewModel();
  final _session = SessionManager.instance;
  final _title = TextEditingController();
  final _what = TextEditingController();
  final _where = TextEditingController();
  final _link = TextEditingController();
  String? _titleError, _whatError, _linkError;
  bool _departmentOnly = false;
  String? _department;
  int _start = 0, _end = 0;
  XFile? _image;
  CampusEvent? _editing;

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
    final e = _vm.loaded;
    if (e == null || !mounted) return;
    setState(() {
      _editing = e;
      _title.text = e.title;
      _what.text = e.what ?? '';
      _where.text = e.where ?? '';
      _link.text = e.registrationLink ?? '';
      _start = e.startDate;
      _end = e.endDate;
      _departmentOnly = e.visibility == PostVisibility.department;
      if (_departmentOnly && e.department != null) _department = e.department;
    });
  }

  @override
  void dispose() {
    _vm.dispose();
    for (final c in [_title, _what, _where, _link]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    final title = InputSanitizer.sanitize(_title.text);
    final what = InputSanitizer.sanitizeMultiline(_what.text);
    final link = InputSanitizer.sanitizeUrl(_link.text);
    setState(() {
      _titleError = title.isEmpty ? 'This field is required' : null;
      _whatError = what.isEmpty ? 'This field is required' : null;
      _linkError = Validation.isValidUrl(link) ? null : 'Enter a valid link';
    });
    if (_titleError != null || _whatError != null || _linkError != null) return;
    if (_start > 0 && _end > 0 && _end < _start) {
      return showSnack(context, 'The end date must be after the start date', error: true);
    }

    final e = _editing ??
        CampusEvent.draft(authorId: _session.userId, authorName: _session.userName, authorRole: _session.userRole);
    e
      ..title = title
      ..what = what
      ..where = InputSanitizer.sanitize(_where.text)
      ..registrationLink = link
      ..startDate = _start
      ..endDate = _end
      ..visibility = _departmentOnly ? PostVisibility.department : PostVisibility.general
      ..department = _departmentOnly ? (_department ?? _session.userDepartment) : (_editing?.department ?? _session.userDepartment);
    final image = _image == null ? null : await _image!.readAsBytes();
    if (await _vm.submit(e, image, isEdit: _editing != null) && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final loadingEdit = _isEdit && _editing == null;
    return MessageListener(
      viewModels: [_vm],
      child: Scaffold(
        appBar: AppBar(title: Text(_isEdit ? 'Edit Event' : 'Create Event')),
        body: loadingEdit
            ? const Center(child: CircularProgressIndicator())
            : ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
                ContentWidth(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    const FormSection('Details'),
                    TextField(
                      controller: _title,
                      maxLength: 150,
                      decoration: InputDecoration(labelText: 'Title', hintText: 'Event title', errorText: _titleError),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _what,
                      minLines: 4,
                      maxLines: 10,
                      decoration: InputDecoration(labelText: 'Description', hintText: 'Event description', errorText: _whatError),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                        controller: _where,
                        decoration: const InputDecoration(labelText: 'Venue / Location', prefixIcon: Icon(Icons.place_outlined))),
                    const FormSection('Schedule'),
                    TapField(
                      label: 'Start date',
                      value: DateUtil.formatDateTime(_start),
                      icon: Icons.play_circle_outline,
                      onTap: () async {
                        final ms = await pickDateTime(context, initialMs: _start, help: 'Start date');
                        if (ms != null) setState(() => _start = ms);
                      },
                      onClear: () => setState(() => _start = 0),
                    ),
                    const SizedBox(height: 14),
                    TapField(
                      label: 'End date',
                      value: DateUtil.formatDateTime(_end),
                      icon: Icons.stop_circle_outlined,
                      onTap: () async {
                        final ms = await pickDateTime(context, initialMs: _end > 0 ? _end : _start, help: 'End date');
                        if (ms != null) setState(() => _end = ms);
                      },
                      onClear: () => setState(() => _end = 0),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _link,
                      keyboardType: TextInputType.url,
                      decoration: InputDecoration(
                        labelText: 'Registration Link (Optional)',
                        hintText: 'https://…',
                        prefixIcon: const Icon(Icons.link),
                        errorText: _linkError,
                      ),
                    ),
                    const FormSection('Poster'),
                    ImagePickField(
                        picked: _image, existingUrl: _editing?.imageUrl, onPicked: (f) => setState(() => _image = f)),
                    const FormSection('Visibility'),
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
                        options: _session.isAdmin ? Departments.selectable : [?_session.userDepartment],
                        onChanged: (v) => setState(() => _department = v),
                      ),
                    ],
                    const SizedBox(height: 28),
                    PrimaryButton(label: _isEdit ? 'Update' : 'Submit for Approval', busy: _vm.isLoading, onPressed: _submit),
                  ]),
                ),
              ]),
      ),
    );
  }
}
