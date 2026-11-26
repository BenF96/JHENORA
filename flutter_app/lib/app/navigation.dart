import 'package:flutter/material.dart';

import '../core/constants.dart';
import '../screens/admin/admin_dashboard_screen.dart';
import '../screens/live_display_screen.dart';
import '../screens/main_shell.dart';

/// Navigation helpers shared by every screen.
abstract final class AppNav {
  static final navigatorKey = GlobalKey<NavigatorState>();

  /// Lets screens reload when the user comes back to them (Java's onResume).
  static final routeObserver = RouteObserver<ModalRoute<void>>();

  static Future<T?> push<T>(BuildContext context, Widget page) =>
      Navigator.of(context).push<T>(MaterialPageRoute(builder: (_) => page));

  /// Replaces the whole stack with [page] (Java's FLAG_ACTIVITY_CLEAR_TASK).
  static void resetTo(BuildContext context, Widget page) =>
      Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => page), (_) => false);

  /// The signed-in home for a role: admin dashboard, kiosk, or the main tabs.
  static Widget homeFor(String? role) => switch (role) {
        Roles.admin => const AdminDashboardScreen(),
        Roles.liveDisplay => const LiveDisplayScreen(),
        _ => const MainShell(),
      };
}

/// Calls [onReturn] each time a route pushed on top of this one is popped.
mixin ReloadOnReturn<T extends StatefulWidget> on State<T> implements RouteAware {
  void onReturn();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route != null) AppNav.routeObserver.subscribe(this, route);
  }

  @override
  void dispose() {
    AppNav.routeObserver.unsubscribe(this);
    super.dispose();
  }

  @override
  void didPopNext() => onReturn();

  @override
  void didPush() {}

  @override
  void didPop() {}

  @override
  void didPushNext() {}
}
