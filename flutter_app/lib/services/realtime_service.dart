import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:web_socket_channel/web_socket_channel.dart';

import '../core/constants.dart';
import '../core/logger.dart';
import '../notifications/notification_helper.dart';
import '../security/session_manager.dart';

/// Keeps a Supabase Realtime (Phoenix websocket) connection open while the app runs, so an
/// author is notified the moment an admin approves or rejects their post. Ported from
/// `RealtimeService.java`.
///
/// The Java app ran this inside an Android foreground service. Here it lives in the app
/// process; when the app is closed, the periodic background sync (see `SyncService`) covers
/// approvals instead, within its 15-minute interval.
class RealtimeService {
  RealtimeService._();

  static final RealtimeService instance = RealtimeService._();

  static const _heartbeatInterval = Duration(seconds: 25);
  static const _reconnectBase = Duration(seconds: 3);
  static const _reconnectMax = Duration(seconds: 60);

  final SessionManager _session = SessionManager.instance;
  WebSocketChannel? _channel;
  StreamSubscription? _sub;
  Timer? _heartbeat;
  Timer? _reconnect;
  int _attempt = 0;
  bool _running = false;

  void start() {
    if (_running || !_session.isLoggedIn) return;
    _running = true;
    _connect();
  }

  void stop() {
    _running = false;
    _reconnect?.cancel();
    _heartbeat?.cancel();
    _sub?.cancel();
    _channel?.sink.close(1000);
    _channel = null;
  }

  Future<void> _connect() async {
    _reconnect?.cancel();
    final userId = _session.userId;
    if (!_running || userId == null) return stop();

    final wsBase = kSupabaseUrl.replaceFirst(RegExp('^http'), 'ws');
    final uri = Uri.parse('$wsBase/realtime/v1/websocket?apikey=$kSupabaseAnonKey&vsn=1.0.0');
    try {
      final channel = WebSocketChannel.connect(uri);
      await channel.ready;
      _channel = channel;
      _attempt = 0;
      _sub = channel.stream.listen(_handleMessage, onDone: _scheduleReconnect, onError: (_) => _scheduleReconnect());
      _join(userId);
      _heartbeat?.cancel();
      _heartbeat = Timer.periodic(_heartbeatInterval, (_) {
        _channel?.sink.add(jsonEncode({'topic': 'phoenix', 'event': 'heartbeat', 'payload': {}, 'ref': 'hb'}));
      });
    } catch (e) {
      Log.w('Realtime connect failed', e);
      _scheduleReconnect();
    }
  }

  /// One channel with two postgres_changes subscriptions, both filtered server-side to this
  /// user's own rows. The user's JWT is sent so RLS lets the rows through.
  void _join(String userId) {
    final token = _session.accessToken;
    _channel?.sink.add(jsonEncode({
      'topic': 'realtime:public:post-status-$userId',
      'event': 'phx_join',
      'payload': {
        'config': {
          'postgres_changes': [
            for (final table in [Tables.announcements, Tables.events])
              {'event': 'UPDATE', 'schema': 'public', 'table': table, 'filter': 'author_id=eq.$userId'},
          ],
        },
        'access_token': ?token,
      },
      'ref': '1',
    }));
  }

  void _scheduleReconnect() {
    _heartbeat?.cancel();
    _sub?.cancel();
    _channel = null;
    if (!_running || !_session.isLoggedIn) return stop();
    _attempt++;
    final ms = min(_reconnectBase.inMilliseconds * (1 << min(_attempt, 5)), _reconnectMax.inMilliseconds);
    _reconnect?.cancel();
    _reconnect = Timer(Duration(milliseconds: ms), _connect);
  }

  void _handleMessage(dynamic text) {
    try {
      final root = jsonDecode(text as String) as Map<String, dynamic>;
      if (root['event'] != 'postgres_changes') return;
      final data = (root['payload'] as Map?)?['data'] as Map?;
      final row = data?['record'] ?? data?['new'];
      if (data == null || row is! Map) return;
      final status = row['status'] as String?;
      final authorId = row['author_id'] as String?;
      if (status == null || authorId == null || authorId != _session.userId) return;

      final isEvent = data['table'] == Tables.events;
      final id = row['id'] as String?;
      final title = row['title'] as String? ?? '';
      final kind = isEvent ? 'event' : 'post';
      if (status == Status.approved) {
        NotificationHelper.notifyPostStatus(isEvent ? 'Event Approved' : 'Announcement Approved',
            'Your $kind "$title" is now live.', id,
            approved: true);
      } else if (status == Status.rejected) {
        final reason = row['rejection_reason'] as String?;
        NotificationHelper.notifyPostStatus(isEvent ? 'Event Rejected' : 'Announcement Rejected',
            'Your $kind "$title" was not approved.${reason != null && reason.isNotEmpty ? ' Reason: $reason' : ''}', id,
            approved: false);
      }
    } catch (e) {
      Log.w('Failed to parse realtime message', e);
    }
  }
}
