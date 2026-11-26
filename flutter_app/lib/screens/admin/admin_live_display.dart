import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../app/navigation.dart';
import '../../core/date_utils.dart';
import '../../core/theme.dart';
import '../../models/user.dart';
import '../../security/input_validation.dart';
import '../../viewmodels/admin_view_model.dart';
import '../../widgets/adaptive_shell.dart';
import '../../widgets/common.dart';
import '../live_display_screen.dart';
import 'admin_dashboard_screen.dart';

/// Live Display kiosk accounts: preview the display, create and delete accounts
/// (port of `AdminLiveDisplayFragment`).
class AdminLiveDisplay extends AdminPage {
  const AdminLiveDisplay({super.key, required super.reloadSignal});

  @override
  State<AdminLiveDisplay> createState() => _AdminLiveDisplayState();
}

class _AdminLiveDisplayState extends State<AdminLiveDisplay> with AdminPageState {
  @override
  void reload() => context.read<AdminViewModel>().loadAllUsers();

  Future<void> _create() async {
    final admin = context.read<AdminViewModel>();
    final label = TextEditingController(), email = TextEditingController(), password = TextEditingController();
    final submitted = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('New Display Account'),
        content: SizedBox(
          width: 400,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: label, decoration: const InputDecoration(labelText: 'Label (e.g. Main Lobby TV)')),
            const SizedBox(height: 12),
            TextField(controller: email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'Email')),
            const SizedBox(height: 12),
            PasswordField(controller: password, label: 'Password'),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
            onPressed: () {
              if (label.text.trim().isEmpty) return showSnack(c, 'Label is required', error: true);
              if (!Validation.isValidEmail(email.text)) return showSnack(c, 'A valid email is required', error: true);
              if (!Validation.isValidPassword(password.text)) {
                return showSnack(c, 'Password must be at least 8 characters', error: true);
              }
              Navigator.pop(c, true);
            },
            child: const Text('Create'),
          ),
        ],
      ),
    );
    final l = label.text.trim(), e = InputSanitizer.sanitizeEmail(email.text), p = password.text;
    for (final ctl in [label, email, password]) {
      ctl.dispose();
    }
    if (submitted != true) return;
    if (await admin.createDisplayAccount(e, p, l) && mounted) _showCredentials(l, e, p);
  }

  void _showCredentials(String label, String email, String password) {
    final text = 'Label: $label\nEmail: $email\nPassword: $password';
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (c) => AlertDialog(
        title: const Text('Display Account Created'),
        content: SelectableText("$text\n\nSave these now. The password can't be shown again."),
        actions: [
          TextButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: text));
              showSnack(c, 'Copied');
            },
            child: const Text('Copy'),
          ),
          FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
              onPressed: () => Navigator.pop(c),
              child: const Text('Done')),
        ],
      ),
    );
  }

  Future<void> _delete(AppUser account) async {
    final name = account.displayName;
    final ok = await confirmDialog(context,
        title: 'Delete $name?',
        message: 'This permanently removes the display account $name. Any screen signed in with it will stop '
            "showing announcements and events. This can't be undone.",
        confirmLabel: 'Delete',
        destructive: true);
    if (ok && mounted) await context.read<AdminViewModel>().deleteUser(account);
  }

  @override
  Widget build(BuildContext context) {
    final admin = context.watch<AdminViewModel>();
    final accounts = admin.displayAccounts;
    return ListView(padding: EdgeInsets.fromLTRB(16, 8, 16, shellBottomInset(context)), children: [
      ContentWidth(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(gradient: AppColors.brandGradient, borderRadius: BorderRadius.circular(AppDimens.cornerXl)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Campus signage',
                  style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              const Text('Sign a TV or PC in with a display account to show approved posts full screen.',
                  style: TextStyle(color: Colors.white70)),
              const SizedBox(height: 14),
              // Wraps onto a second line on narrow phones instead of overflowing.
              Wrap(spacing: 10, runSpacing: 10, children: [
                FilledButton.tonalIcon(
                  onPressed: () => AppNav.push(context, const LiveDisplayScreen()),
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('Preview Display'),
                ),
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: AppColors.primary),
                  onPressed: admin.isLoading ? null : _create,
                  icon: const Icon(Icons.add),
                  label: const Text('New Account'),
                ),
              ]),
            ]),
          ),
          const SectionHeader('Display accounts'),
          if (accounts.isEmpty)
            const EmptyState('No display accounts yet', icon: Icons.tv_off_outlined)
          else
            for (final a in accounts)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: PaperCard(
                  padding: const EdgeInsets.all(12),
                  child: Row(children: [
                    const Icon(Icons.tv_outlined, color: AppColors.primary),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(a.displayName, style: const TextStyle(fontWeight: FontWeight.w700)),
                        Text(a.email ?? '', style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                        Text('Created ${DateUtil.formatDate(a.createdAt)}',
                            style: const TextStyle(fontSize: 11, color: AppColors.textHint)),
                      ]),
                    ),
                    IconButton(
                      tooltip: 'Delete display account',
                      icon: const Icon(Icons.delete_outline, color: AppColors.danger),
                      onPressed: () => _delete(a),
                    ),
                  ]),
                ),
              ),
        ]),
      ),
    ]);
  }
}
