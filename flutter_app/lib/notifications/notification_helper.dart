import 'dart:io';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../core/constants.dart';
import '../core/logger.dart';
import '../security/session_manager.dart';

/// What a tapped notification should open.
class NotificationTarget {
  final String type; // 'announcement', 'event', 'approvals', 'home'
  final String? id;
  const NotificationTarget(this.type, [this.id]);

  static NotificationTarget? parse(String? payload) {
    if (payload == null || payload.isEmpty) return null;
    final i = payload.indexOf(':');
    return i < 0 ? NotificationTarget(payload) : NotificationTarget(payload.substring(0, i), payload.substring(i + 1));
  }
}

/// Local notifications on Android (channels as in the Java app) and Windows (toasts), ported
/// from `NotificationHelper.java`.
abstract final class NotificationHelper {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;

  /// Handles notification taps; set by the app once its navigator exists.
  static void Function(NotificationTarget target)? onTap;

  static const _channelAnnouncements = 'channel_announcements';
  static const _channelEvents = 'channel_events';
  static const _channelApprovals = 'channel_approvals';
  static const _channelUpdates = 'channel_updates';

  static const _idAnnouncement = 1001;
  static const _idEvent = 1002;
  static const _idApproval = 1003;

  /// Initializes the plugin and Android channels. Safe to call in a background isolate.
  static Future<void> init() async {
    if (_ready || !(Platform.isAndroid || Platform.isWindows)) return;
    try {
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          windows: WindowsInitializationSettings(
            appName: 'JHENORA',
            appUserModelId: 'RomblonStateUniversity.JHENORA',
            guid: '6f1c2b8e-3d4a-4c5e-9b7f-2a1d0e9c8b47',
          ),
        ),
        onDidReceiveNotificationResponse: (r) {
          final target = NotificationTarget.parse(r.payload);
          if (target != null) onTap?.call(target);
        },
      );
      final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      if (android != null) {
        for (final c in [
          (_channelAnnouncements, 'Announcements', 'New announcements posted to JHENORA'),
          (_channelEvents, 'Events', 'New events posted to JHENORA'),
          (_channelApprovals, 'Approvals', 'Items awaiting admin approval'),
          (_channelUpdates, 'Updates', 'General JHENORA updates'),
        ]) {
          await android.createNotificationChannel(AndroidNotificationChannel(c.$1, c.$2, description: c.$3));
        }
      }
      _ready = true;
    } catch (e) {
      Log.w('Notifications unavailable', e);
    }
  }

  /// The notification that launched the app, if any.
  static Future<NotificationTarget?> launchTarget() async {
    try {
      final details = await _plugin.getNotificationAppLaunchDetails();
      if (details?.didNotificationLaunchApp ?? false) {
        return NotificationTarget.parse(details!.notificationResponse?.payload);
      }
    } catch (_) {}
    return null;
  }

  /// Asks for POST_NOTIFICATIONS on Android 13+. No-op elsewhere.
  static Future<void> requestPermission() async {
    if (!Platform.isAndroid) return;
    try {
      await _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
    } catch (_) {}
  }

  static bool _enabled(String key) => SessionManager.instance.isNotificationEnabled(key);

  static Future<void> notifyAnnouncement(String? id, String title, String body) async {
    if (!_enabled(PrefKeys.notifAnnouncements)) return;
    await _show(_channelAnnouncements, 'Announcements', _idAnnouncement, title, body, 'announcement:${id ?? ''}');
  }

  static Future<void> notifyEvent(String? id, String title, String body) async {
    if (!_enabled(PrefKeys.notifEvents)) return;
    await _show(_channelEvents, 'Events', _idEvent, title, body, 'event:${id ?? ''}');
  }

  static Future<void> notifyApprovals(String title, String body) async {
    if (!_enabled(PrefKeys.notifApprovals)) return;
    await _show(_channelApprovals, 'Approvals', _idApproval, title, body, 'approvals');
  }

  /// Keyed by [postId] so different posts get their own notification.
  static Future<void> notifyPostStatus(String title, String body, String? postId, {required bool approved}) =>
      _show(_channelUpdates, 'Updates', _postNotificationId(postId, approved ? 2001 : 2002), title, body, 'home');

  static int _postNotificationId(String? postId, int fallback) =>
      postId == null || postId.isEmpty ? fallback : 2000000 + (postId.hashCode % 1000000).abs();

  static Future<void> _show(String channelId, String channelName, int id, String title, String body,
      String payload) async {
    await init();
    if (!_ready) return;
    try {
      await _plugin.show(
        id: id,
        title: title,
        body: body,
        payload: payload,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(channelId, channelName, autoCancel: true),
          windows: const WindowsNotificationDetails(),
        ),
      );
    } catch (e) {
      Log.w('Could not show notification', e);
    }
  }
}
