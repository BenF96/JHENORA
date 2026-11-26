import 'dart:io';

import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import 'app/navigation.dart';
import 'core/logger.dart';
import 'core/theme.dart';
import 'database/offline_cache.dart';
import 'notifications/notification_helper.dart';
import 'repositories/repository_provider.dart';
import 'screens/announcement_detail_screen.dart';
import 'screens/event_detail_screen.dart';
import 'screens/splash_screen.dart';
import 'security/session_manager.dart';
import 'services/network_monitor.dart';
import 'services/realtime_service.dart';
import 'services/sync_service.dart';

/// App startup, the counterpart of `JhenoraApp.java`: loads the session, department logos,
/// notifications and background sync, then shows the splash screen.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (Platform.isWindows) {
    await windowManager.ensureInitialized();
    await windowManager.waitUntilReadyToShow(
      const WindowOptions(
        title: 'JHENORA',
        size: Size(1280, 800),
        minimumSize: Size(420, 640),
        center: true,
      ),
      () async {
        await windowManager.show();
        await windowManager.focus();
      },
    );
  }

  final session = SessionManager.instance;
  await session.init();
  // One user's department posts must never show for the next user.
  session.addClearListener(OfflineCache.instance.clear);

  await Repositories.departments.init();
  Repositories.departments.refreshLogoCache();
  NetworkMonitor.instance.start();
  await NotificationHelper.init();
  NotificationHelper.onTap = _openNotification;

  try {
    await SyncService.schedule();
  } catch (e) {
    Log.w('Could not schedule background sync', e);
  }
  if (session.isLoggedIn) RealtimeService.instance.start();

  runApp(const JhenoraApp());

  final launch = await NotificationHelper.launchTarget();
  if (launch != null) Future.delayed(const Duration(seconds: 3), () => _openNotification(launch));
}

void _openNotification(NotificationTarget target) {
  final nav = AppNav.navigatorKey.currentState;
  if (nav == null || !SessionManager.instance.isLoggedIn) return;
  final id = target.id;
  switch (target.type) {
    case 'announcement' when id != null && id.isNotEmpty:
      nav.push(MaterialPageRoute(builder: (_) => AnnouncementDetailScreen(id: id)));
    case 'event' when id != null && id.isNotEmpty:
      nav.push(MaterialPageRoute(builder: (_) => EventDetailScreen(id: id)));
    default:
      break; // Approvals and status updates open the app's home, which is already showing.
  }
}

class JhenoraApp extends StatelessWidget {
  const JhenoraApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'JHENORA',
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(),
        navigatorKey: AppNav.navigatorKey,
        navigatorObservers: [AppNav.routeObserver],
        home: const SplashScreen(),
      );
}
