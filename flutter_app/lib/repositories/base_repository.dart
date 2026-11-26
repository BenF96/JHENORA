import 'package:uuid/uuid.dart';

import '../core/constants.dart';
import '../database/offline_cache.dart';
import '../models/feed_filter.dart';
import '../network/supabase_client.dart';
import '../security/session_manager.dart';

/// One page of an infinite-scroll feed.
class PageResult<T> {
  final List<T> items;

  /// True when the server was unreachable and [items] is every matching saved post instead of
  /// one page (there is nothing more to page through until a reload succeeds).
  final bool fromCache;

  const PageResult(this.items, {this.fromCache = false});
}

/// Audit-log actions and targets (match the `audit_logs` check constraints).
abstract final class AuditAction {
  static const create = 'create';
  static const update = 'update';
  static const delete = 'delete';
  static const approve = 'approve';
  static const reject = 'reject';
  static const login = 'login';
  static const logout = 'logout';
}

abstract final class AuditTarget {
  static const announcement = 'announcement';
  static const event = 'event';
  static const user = 'user';
  static const organization = 'organization';
  static const department = 'department';
}

/// Shared plumbing for repositories, ported from `BaseRepository.java`.
abstract class BaseRepository {
  BaseRepository({SupabaseClient? client, SessionManager? session, OfflineCache? cache})
      : client = client ?? SupabaseClient.instance,
        session = session ?? SessionManager.instance,
        cache = cache ?? OfflineCache.instance;

  final SupabaseClient client;
  final SessionManager session;
  final OfflineCache cache;
  static const _uuid = Uuid();

  String newId() => _uuid.v4();

  /// Records an action in `audit_logs`. Never fails the caller.
  void logAudit(String? userId, String? userEmail, String action, String targetType, String? targetId,
      String details) {
    client.insert(Tables.auditLogs, {
      'id': newId(),
      'user_id': userId,
      'user_email': userEmail,
      'action': action,
      'target_type': targetType,
      'target_id': targetId,
      'details': details,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
    }..removeWhere((_, v) => v == null)).catchError((_) {});
  }

  /// Adds a feed's scope and search (plus caller-specific [extra] conditions) to a PostgREST
  /// filter map, ANDed through one `and=(...)` parameter that also absorbs an existing
  /// audience `or=(...)`, so the scope's conditions can't overwrite the audience rule's keys.
  static void applyFeedFilter(Map<String, String> filter, FeedFilter feed, List<String> extra,
      List<String> searchColumns) {
    final conditions = <String>[];
    final audience = filter.remove('or');
    if (audience != null) conditions.add('or$audience');

    if (feed.scope == FeedFilter.scopeGeneral) {
      conditions.add('visibility.eq.${PostVisibility.general}');
    } else if (feed.isDepartmentScope) {
      // General posts also carry their author's department, so match on scope as well.
      conditions.add('visibility.eq.department');
      conditions.add('department.eq.${quoteFilterValue(feed.scope)}');
    }

    final search = sanitizeSearch(feed.query);
    if (search.isNotEmpty && searchColumns.isNotEmpty) {
      final pattern = quoteFilterValue('*$search*');
      conditions.add('or(${searchColumns.map((c) => '$c.ilike.$pattern').join(',')})');
    }

    conditions.addAll(extra);
    if (conditions.isNotEmpty) filter['and'] = '(${conditions.join(',')})';
  }

  /// Strips quote, backslash and wildcard characters so typed text matches literally.
  static String sanitizeSearch(String query) =>
      query.replaceAll(RegExp(r'["\\*%]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();

  /// Double-quotes a value so PostgREST's reserved characters (`,.:()` and spaces) are literal.
  static String quoteFilterValue(String value) =>
      '"${value.replaceAll(r'\', r'\\').replaceAll('"', r'\"')}"';

  /// The audience rule for approved posts: General, plus [userDept]'s department posts.
  static Map<String, String> approvedFilter(String? userDept, String order) => {
        'status': 'eq.${Status.approved}',
        if (userDept != null && userDept.isNotEmpty)
          'or': '(visibility.eq.general,department.eq.$userDept)'
        else
          'visibility': 'eq.general',
        // An explicit order keeps chunk/page offsets stable across requests.
        'order': order,
      };

  /// Loads a whole result set [kBulkFetchChunkSize] rows at a time instead of one unbounded
  /// request. With [strict], any failed chunk fails the call (for replacing saved data);
  /// otherwise rows fetched before a failure are kept.
  Future<List<Map<String, dynamic>>> fetchAll(String table, Map<String, String> filter,
      {bool strict = false}) async {
    const chunk = kBulkFetchChunkSize;
    final all = <Map<String, dynamic>>[];
    for (var offset = 0;; offset += chunk) {
      try {
        final page = await client.select(table, filter, range: '$offset-${offset + chunk - 1}');
        all.addAll(page);
        if (page.length < chunk) return all;
      } on ApiException {
        if (strict || all.isEmpty) rethrow;
        return all;
      }
    }
  }
}
