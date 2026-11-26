import 'package:flutter/material.dart';

import '../core/constants.dart';
import '../models/user.dart';
import '../security/input_validation.dart';
import '../viewmodels/profile_view_model.dart';
import '../widgets/common.dart';

/// Edit name, department and role-specific fields (port of `EditProfileActivity`).
class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key, required this.user});

  final AppUser user;

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _vm = ProfileViewModel();
  late final AppUser _u = widget.user;
  late final _first = TextEditingController(text: _u.firstName);
  late final _middle = TextEditingController(text: _u.middleName);
  late final _last = TextEditingController(text: _u.lastName);
  late final _block = TextEditingController(text: _u.block);
  late final _address = TextEditingController(text: _u.address);
  late final _profession = TextEditingController(text: _u.profession);
  late final _orgName = TextEditingController(text: _u.organizationName);
  late final _orgDesc = TextEditingController(text: _u.organizationDescription);
  late String? _department = _u.department;
  late String? _year = _u.yearLevel;

  @override
  void initState() {
    super.initState();
    _vm.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _vm.dispose();
    for (final c in [_first, _middle, _last, _block, _address, _profession, _orgName, _orgDesc]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    String? problem;
    if (InputSanitizer.sanitizeName(_first.text).isEmpty) problem = 'First name is required';
    if (InputSanitizer.sanitizeName(_last.text).isEmpty) problem ??= 'Last name is required';
    if (_department == null && !_u.isAdmin) problem ??= 'Department is required';
    if (_u.isStudent && _year == null) problem ??= 'Year level is required';
    if (_u.isFaculty && _profession.text.trim().isEmpty) problem ??= 'Profession is required';
    if (_u.isOrganization && _orgName.text.trim().isEmpty) problem ??= 'Organization name is required';
    if (problem != null) return showSnack(context, problem, error: true);

    // Edit a copy so a failed save doesn't leave the profile screen showing unsaved values.
    final updated = AppUser(
      uid: _u.uid,
      email: _u.email,
      role: _u.role,
      status: _u.status,
      createdAt: _u.createdAt,
      profileImageUrl: _u.profileImageUrl,
      organizationId: _u.organizationId,
      organizationName: _u.organizationName,
      organizationDescription: _u.organizationDescription,
      yearLevel: _u.yearLevel,
      block: _u.block,
      address: _u.address,
      profession: _u.profession,
      firstName: InputSanitizer.sanitizeName(_first.text),
      middleName: InputSanitizer.sanitizeName(_middle.text),
      lastName: InputSanitizer.sanitizeName(_last.text),
      department: _department,
    );
    if (_u.isStudent) {
      updated
        ..yearLevel = _year
        ..block = InputSanitizer.sanitize(_block.text)
        ..address = InputSanitizer.sanitize(_address.text);
    } else if (_u.isFaculty) {
      updated.profession = InputSanitizer.sanitize(_profession.text);
    } else if (_u.isOrganization) {
      updated
        ..organizationName = InputSanitizer.sanitize(_orgName.text)
        ..organizationDescription = InputSanitizer.sanitizeMultiline(_orgDesc.text);
    }
    if (await _vm.save(updated) && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => MessageListener(
        viewModels: [_vm],
        child: Scaffold(
          appBar: AppBar(title: const Text('Edit Profile')),
          body: ListView(padding: const EdgeInsets.all(16), children: [
            ContentWidth(
              maxWidth: 560,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                TextField(controller: _first, decoration: const InputDecoration(labelText: 'First Name')),
                const SizedBox(height: 14),
                TextField(controller: _middle, decoration: const InputDecoration(labelText: 'Middle Name (Optional)')),
                const SizedBox(height: 14),
                TextField(controller: _last, decoration: const InputDecoration(labelText: 'Last Name')),
                const SizedBox(height: 14),
                StringDropdown(
                  label: 'Department',
                  icon: Icons.apartment_outlined,
                  value: _department,
                  options: Departments.selectable,
                  onChanged: (v) => setState(() => _department = v),
                ),
                if (_u.isStudent) ...[
                  const SizedBox(height: 14),
                  StringDropdown(
                      label: 'Year Level', value: _year, options: kYearLevels, onChanged: (v) => setState(() => _year = v)),
                  const SizedBox(height: 14),
                  TextField(controller: _block, decoration: const InputDecoration(labelText: 'Block')),
                  const SizedBox(height: 14),
                  TextField(controller: _address, decoration: const InputDecoration(labelText: 'Address')),
                ],
                if (_u.isFaculty) ...[
                  const SizedBox(height: 14),
                  TextField(controller: _profession, decoration: const InputDecoration(labelText: 'Profession / Designation')),
                ],
                if (_u.isOrganization) ...[
                  const SizedBox(height: 14),
                  TextField(controller: _orgName, decoration: const InputDecoration(labelText: 'Organization Name')),
                  const SizedBox(height: 14),
                  TextField(
                      controller: _orgDesc,
                      minLines: 2,
                      maxLines: 5,
                      decoration: const InputDecoration(labelText: 'Organization Description')),
                ],
                const SizedBox(height: 28),
                PrimaryButton(label: 'Save', busy: _vm.isLoading, onPressed: _save),
              ]),
            ),
          ]),
        ),
      );
}
