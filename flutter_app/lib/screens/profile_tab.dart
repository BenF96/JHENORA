import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../app/navigation.dart';
import '../core/theme.dart';
import '../viewmodels/auth_view_model.dart';
import '../viewmodels/profile_view_model.dart';
import '../widgets/adaptive_shell.dart';
import '../widgets/common.dart';
import 'edit_profile_screen.dart';
import 'login_screen.dart';
import 'main_shell.dart';
import 'my_posts_screen.dart';
import 'settings_screen.dart';
import 'welcome_screen.dart';

const _appVersion = '2.0.0 (build 13)';

/// Profile card, photo change, post history, settings and logout (port of `ProfileFragment`).
/// Also used as the admin dashboard's Profile page.
class ProfileTab extends ShellTab {
  const ProfileTab({super.key, required super.active, required super.reloadSignal});

  @override
  State<ProfileTab> createState() => _ProfileTabState();
}

class _ProfileTabState extends State<ProfileTab> with ShellTabState {
  final _vm = ProfileViewModel();

  @override
  void initState() {
    super.initState();
    _vm.addListener(_changed);
  }

  void _changed() {
    if (_vm.profileMissing && mounted) {
      _vm.profileMissing = false;
      _handleMissingProfile();
    }
    if (mounted) setState(() {});
  }

  Future<void> _handleMissingProfile() async {
    showSnack(context, 'Session expired or profile deleted. Please sign in again.', error: true);
    await AuthViewModel().logout();
    if (mounted) AppNav.resetTo(context, const WelcomeScreen());
  }

  @override
  void reload() => _vm.load();

  @override
  void dispose() {
    _vm.dispose();
    super.dispose();
  }

  Future<void> _photoOptions() async {
    if (_vm.photoBusy) return;
    final picker = ImagePicker();
    final canCamera = picker.supportsImageSource(ImageSource.camera);
    final hasPhoto = (_vm.user?.profileImageUrl ?? '').isNotEmpty;
    final options = ['Choose from gallery', if (canCamera) 'Take a photo', if (hasPhoto) 'Remove photo'];
    final choice = await chooseDialog(context, 'Profile photo', options);
    if (choice == null) return;
    final label = options[choice];
    if (label == 'Remove photo') return _vm.removePhoto();
    try {
      final file = await picker.pickImage(source: label == 'Take a photo' ? ImageSource.camera : ImageSource.gallery);
      if (file != null) await _vm.updatePhoto(await file.readAsBytes());
    } catch (_) {
      if (mounted) showSnack(context, 'No camera or photo picker available', error: true);
    }
  }

  Future<void> _logout() async {
    final ok = await confirmDialog(context,
        title: 'Logout', message: 'Are you sure you want to logout?', confirmLabel: 'Logout', destructive: true);
    if (!ok) return;
    await AuthViewModel().logout();
    if (mounted) AppNav.resetTo(context, const LoginScreen());
  }

  @override
  Widget build(BuildContext context) {
    final user = _vm.user;
    String cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1).replaceAll('_', ' ');
    final subtitle = user == null
        ? null
        : user.isStudent
            ? '${user.yearLevel ?? ''} - ${user.block ?? ''}'
            : user.isFaculty
                ? user.profession
                : user.isOrganization
                    ? user.organizationName
                    : null;

    return MessageListener(
      viewModels: [_vm],
      child: RefreshIndicator(
        onRefresh: _vm.load,
        child: ListView(padding: EdgeInsets.fromLTRB(16, 8, 16, shellBottomInset(context)), children: [
          ContentWidth(
            maxWidth: 560,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              PaperCard(
                padding: const EdgeInsets.all(24),
                child: Column(children: [
                  Stack(clipBehavior: Clip.none, children: [
                    GestureDetector(
                      onTap: _photoOptions,
                      child: Semantics(
                        button: true,
                        label: 'Change profile photo',
                        child: UserAvatar(name: user?.fullName, email: user?.email, photoUrl: user?.profileImageUrl, size: 96),
                      ),
                    ),
                    Positioned(
                      right: -4,
                      bottom: -4,
                      child: _vm.photoBusy
                          ? const SizedBox(width: 32, height: 32, child: CircularProgressIndicator(strokeWidth: 2.4))
                          : IconButton.filled(
                              tooltip: 'Change profile photo',
                              iconSize: 18,
                              onPressed: _photoOptions,
                              icon: const Icon(Icons.photo_camera_outlined),
                            ),
                    ),
                  ]),
                  const SizedBox(height: 14),
                  Text(user?.fullName ?? '',
                      textAlign: TextAlign.center, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(user?.email ?? '', style: const TextStyle(color: AppColors.textSecondary)),
                  if (subtitle != null && subtitle.trim().isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(subtitle, style: const TextStyle(color: AppColors.textSecondary)),
                  ],
                  if (user?.isAdmin ?? false) ...[
                    const SizedBox(height: 8),
                    const Pill('Administrator', color: AppColors.roleAdmin, background: AppColors.roleAdminLight),
                  ],
                  const SizedBox(height: 16),
                  OutlinedButton.icon(
                    onPressed: user == null
                        ? null
                        : () async {
                            await AppNav.push(context, EditProfileScreen(user: user));
                            _vm.load();
                          },
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    label: const Text('Edit Profile'),
                  ),
                ]),
              ),
              const SizedBox(height: 16),
              PaperCard(
                padding: EdgeInsets.zero,
                child: Column(children: [
                  if ((user?.role ?? '').isNotEmpty)
                    ListTile(leading: const Icon(Icons.badge_outlined), title: const Text('Role'), trailing: Text(cap(user!.role!))),
                  if ((user?.department ?? '').isNotEmpty)
                    ListTile(
                      leading: const Icon(Icons.apartment_outlined),
                      title: const Text('Department'),
                      trailing: DepartmentTag(label: user!.department!),
                    ),
                ]),
              ),
              if (user?.canPost ?? false) ...[
                const SizedBox(height: 16),
                PaperCard(
                  padding: EdgeInsets.zero,
                  child: Column(children: [
                    ListTile(
                      leading: const Icon(Icons.history),
                      title: const Text('Post History'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => AppNav.push(context, const MyPostsScreen(events: false)),
                    ),
                    const Divider(indent: 16, endIndent: 16),
                    ListTile(
                      leading: const Icon(Icons.event_note_outlined),
                      title: const Text('My Events'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => AppNav.push(context, const MyPostsScreen(events: true)),
                    ),
                  ]),
                ),
              ],
              const SizedBox(height: 16),
              PaperCard(
                padding: EdgeInsets.zero,
                child: Column(children: [
                  ListTile(
                    leading: const Icon(Icons.notifications_outlined),
                    title: const Text('Notification Settings'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => AppNav.push(context, const SettingsScreen()),
                  ),
                  const Divider(indent: 16, endIndent: 16),
                  ListTile(
                    leading: const Icon(Icons.logout, color: AppColors.danger),
                    title: const Text('Logout', style: TextStyle(color: AppColors.danger, fontWeight: FontWeight.w600)),
                    onTap: _logout,
                  ),
                ]),
              ),
              const SizedBox(height: 16),
              const Text('Version $_appVersion', textAlign: TextAlign.center, style: TextStyle(color: AppColors.textHint)),
            ]),
          ),
        ]),
      ),
    );
  }
}
