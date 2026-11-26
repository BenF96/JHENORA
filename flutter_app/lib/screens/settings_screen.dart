import 'package:flutter/material.dart';

import '../core/constants.dart';
import '../security/session_manager.dart';
import '../widgets/common.dart';

/// Notification toggles. The Java app had the layout (`activity_settings.xml`) and the stored
/// preferences but no screen wired to them; this is that screen.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _session = SessionManager.instance;

  Widget _toggle(String key, String title, String subtitle) => SwitchListTile(
        title: Text(title),
        subtitle: Text(subtitle),
        value: _session.isNotificationEnabled(key),
        onChanged: (v) => setState(() => _session.setNotificationEnabled(key, v)),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Notification Settings')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          ContentWidth(
            maxWidth: 560,
            child: PaperCard(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(children: [
                _toggle(PrefKeys.notifAnnouncements, 'Announcements', 'New announcements posted for you'),
                _toggle(PrefKeys.notifEvents, 'Events', 'New events posted for you'),
                if (_session.isAdmin) _toggle(PrefKeys.notifApprovals, 'Approvals', 'Items awaiting your review'),
              ]),
            ),
          ),
        ]),
      );
}
