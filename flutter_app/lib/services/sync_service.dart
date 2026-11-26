import 'dart:async';
import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import '../core/constants.dart';
import '../core/logger.dart';
import '../models/announcement.dart';
import '../models/campus_event.dart';
import '../network/supabase_client.dart';
import '../notifications/notification_helper.dart';
import '../repositories/base_repository.dart';
import '../repositories/repository_provider.dart';
import '../security/session_manager.dart';

const _taskName = 'jhenora_sync';

/// Entry point for Android's WorkManager background isolate.
@pragma('vm:entry-point')
void syncCallbackDispatcher() {
  Workmanager().executeTask((task, input) async {
    await SessionManager.instance.init();
    await NotificationHelper.init();
    try {
      await SyncService.runOnce();
      return true;
    } catch (e) {
      Log.e('Background sync failed', e);
      return false; // WorkManager retries with backoff.
    }
  });
}

/// Periodic check for new approved posts, status changes on the user's own posts and pending
/// approvals (admins), plus an offline-cache refresh. Ported from `SyncWorker.java`.
///
/// Android schedules it with WorkManager every 15 minutes, even while the app is closed.
/// Windows has no equivalent background scheduler, so it runs on a timer while the app is open.
abstract final class SyncService {
  static const _kLastAnnouncement = 'last_announcement_created_at';
  static const _kLastEvent = 'last_event_created_at';
  static const _kLastPendingCount = 'last_pending_count';
  static const _kUserPostsLastSync = 'user_posts_last_sync';

  static Timer? _timer;

  /// Schedules the periodic sync for this platform.
  static Future<void> schedule() async {
    if (Platform.isAndroid) {
      await Workmanager().initialize(syncCallbackDispatcher);
      await Workmanager().registerPeriodicTask(
        _taskName,
        _taskName,
        frequency: kSyncInterval,
        constraints: Constraints(networkType: NetworkType.connected),
        existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
      );
    } else {
      _timer ??= Timer.periodic(kSyncInterval, (_) => runOnce().catchError((Object e) => Log.w('Sync failed', e)));
    }
  }

  /// One full sync pass. Throws when the server can't be reached so the caller can retry.
  static Future<void> runOnce() async {
    final session = SessionManager.instance;
    if (!session.isLoggedIn) return;
    final prefs = await SharedPreferences.getInstance();
    final client = SupabaseClient.instance;

    await _checkNew(client, prefs, session.userDepartment, Tables.announcements, _kLastAnnouncement, (rows) {
      final list = rows.map(Announcement.fromJson).toList();
      return [for (final a in list) (a.id, a.title, a.createdAt)];
    }, (latest, count) {
      NotificationHelper.notifyAnnouncement(
          latest.$1, 'Campus Bulletin', count == 1 ? latest.$2 : '$count new announcements available');
    });
    await _checkNew(client, prefs, session.userDepartment, Tables.events, _kLastEvent, (rows) {
      final list = rows.map(CampusEvent.fromJson).toList();
      return [for (final e in list) (e.id, e.title, e.createdAt)];
    }, (latest, count) {
      NotificationHelper.notifyEvent(latest.$1, 'New Event', count == 1 ? latest.$2 : '$count new campus events');
    });

    if (session.canPost) await _checkOwnPostStatus(client, prefs, session.userId!);
    if (session.isAdmin) await _checkPendingApprovals(client, prefs);

    // Replace the offline copy; the kiosk keeps every approved post.
    final every = session.isLiveDisplay;
    await Repositories.announcements.syncOfflineCache(session.userDepartment, everyDepartment: every);
    await Repositories.events.syncOfflineCache(session.userDepartment, everyDepartment: every);
  }

  static Future<void> _checkNew(
    SupabaseClient client,
    SharedPreferences prefs,
    String? dept,
    String table,
    String key,
    List<(String?, String, int)> Function(List<Map<String, dynamic>>) parse,
    void Function((String?, String, int) latest, int count) notify,
  ) async {
    final filter = BaseRepository.approvedFilter(dept, 'created_at.desc');
    final rows = parse(await client.select(table, filter, range: '0-19'));
    final lastSeen = prefs.getInt(key) ?? 0;
    var newest = lastSeen;
    var newCount = 0;
    (String?, String, int)? latest;
    for (final r in rows) {
      if (r.$3 > lastSeen) {
        newCount++;
        if (latest == null || r.$3 > latest.$3) latest = r;
      }
      if (r.$3 > newest) newest = r.$3;
    }
    // The first run only records a baseline.
    if (lastSeen > 0 && newCount > 0 && latest != null) notify(latest, newCount);
    await prefs.setInt(key, newest);
  }

  static Future<void> _checkOwnPostStatus(SupabaseClient client, SharedPreferences prefs, String userId) async {
    final lastCheck = prefs.getInt(_kUserPostsLastSync) ?? 0;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (lastCheck > 0) {
      final filter = {'author_id': 'eq.$userId', 'updated_at': 'gt.$lastCheck'};
      for (final a in (await client.select(Tables.announcements, filter)).map(Announcement.fromJson)) {
        if (a.isApproved) {
          NotificationHelper.notifyPostStatus('Announcement Approved', 'Your post "${a.title}" is now live.', a.id,
              approved: true);
        } else if (a.isRejected) {
          NotificationHelper.notifyPostStatus('Announcement Rejected', 'Your post "${a.title}" was not approved.', a.id,
              approved: false);
        }
      }
      for (final e in (await client.select(Tables.events, filter)).map(CampusEvent.fromJson)) {
        if (e.isApproved) {
          NotificationHelper.notifyPostStatus('Event Approved', 'Your event "${e.title}" is now live.', e.id,
              approved: true);
        } else if (e.isRejected) {
          NotificationHelper.notifyPostStatus('Event Rejected', 'Your event "${e.title}" was not approved.', e.id,
              approved: false);
        }
      }
    }
    await prefs.setInt(_kUserPostsLastSync, now);
  }

  static Future<void> _checkPendingApprovals(SupabaseClient client, SharedPreferences prefs) async {
    final filter = {'status': 'eq.${Status.pending}', 'select': 'id'};
    final count = (await client.select(Tables.announcements, filter)).length +
        (await client.select(Tables.events, filter)).length;
    final last = prefs.getInt(_kLastPendingCount) ?? 0;
    if (count > last) {
      NotificationHelper.notifyApprovals(
          'New Approvals Pending', '$count item${count == 1 ? '' : 's'} awaiting your review.');
    }
    await prefs.setInt(_kLastPendingCount, count);
  }
}
