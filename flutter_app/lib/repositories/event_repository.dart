import '../core/constants.dart';
import '../models/campus_event.dart';
import '../models/feed_filter.dart';
import '../network/supabase_client.dart';
import '../utils/post_filters.dart';
import 'base_repository.dart';

/// Events CRUD, approval and feeds, ported from `EventRepository.java`.
class EventRepository extends BaseRepository {
  EventRepository({super.client, super.session, super.cache});

  static const _table = Tables.events;

  Future<String> create(CampusEvent e) async {
    e.id = newId();
    try {
      await client.insert(_table, e.toJson());
    } on ApiException catch (err) {
      throw ApiException('Failed to create event: ${err.message}');
    }
    logAudit(e.authorId, e.authorName, AuditAction.create, AuditTarget.event, e.id, 'Event created: ${e.title}');
    return e.id!;
  }

  Future<void> update(CampusEvent e) async {
    try {
      await client.patch(_table, {'id': 'eq.${e.id}'}, e.toPatch());
    } on ApiException catch (err) {
      throw ApiException('Update failed: ${err.message}');
    }
    await cache.updateEvent(e);
  }

  Future<void> delete(String id, String? userId, String? userName) async {
    try {
      await client.delete(_table, {'id': 'eq.$id'});
    } on ApiException {
      throw const ApiException('Delete failed');
    }
    logAudit(userId, userName, AuditAction.delete, AuditTarget.event, id, 'Event deleted');
    await cache.removeEvent(id);
  }

  Future<void> approve(String id, String? adminId, String? adminName) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    try {
      await client.patch(_table, {'id': 'eq.$id'},
          {'status': Status.approved, 'approved_by': adminName, 'approved_at': now, 'updated_at': now});
    } on ApiException {
      throw const ApiException('Approval failed');
    }
    logAudit(adminId, adminName, AuditAction.approve, AuditTarget.event, id, 'Event approved');
  }

  Future<void> reject(String id, String? adminId, String? adminName, String reason) async {
    try {
      await client.patch(_table, {'id': 'eq.$id'}, {
        'status': Status.rejected,
        'rejection_reason': reason,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      });
    } on ApiException {
      throw const ApiException('Rejection failed');
    }
    logAudit(adminId, adminName, AuditAction.reject, AuditTarget.event, id, 'Event rejected: $reason');
    await cache.removeEvent(id);
  }

  static Map<String, String> _approvedFilter(String? dept) => BaseRepository.approvedFilter(dept, 'start_date.asc');

  static Map<String, String> _allApprovedFilter() => {'status': 'eq.${Status.approved}', 'order': 'start_date.asc'};

  List<CampusEvent> _parse(List<Map<String, dynamic>> rows) => rows.map(CampusEvent.fromJson).toList();

  /// The whole approved set visible to [userDept] (calendar, home); null when offline with
  /// nothing saved.
  Future<List<CampusEvent>?> fetchApproved(String? userDept) =>
      _fetchCaching(_approvedFilter(userDept), userDept, everyDepartment: false);

  Future<List<CampusEvent>?> fetchAllApproved() => _fetchCaching(_allApprovedFilter(), null, everyDepartment: true);

  Future<List<CampusEvent>?> _fetchCaching(Map<String, String> filter, String? dept,
      {required bool everyDepartment}) async {
    try {
      final list = _parse(await fetchAll(_table, filter));
      await cache.saveEvents(list);
      return list;
    } on ApiException {
      final saved = await cache.loadEvents(dept, everyDepartment: everyDepartment);
      return saved.isEmpty ? null : saved;
    }
  }

  Future<void> syncOfflineCache(String? userDept, {required bool everyDepartment}) async {
    final filter = everyDepartment ? _allApprovedFilter() : _approvedFilter(userDept);
    await cache.replaceEvents(_parse(await fetchAll(_table, filter, strict: true)));
  }

  /// One page of the approved events feed, narrowed and ordered on the server by [feed].
  Future<PageResult<CampusEvent>> fetchApprovedPage(String? userDept, FeedFilter feed, int offset, int limit) async {
    final filter = _approvedFilter(userDept);
    final now = DateTime.now().millisecondsSinceEpoch;
    final timeframe = <String>[];
    String order;
    if (feed.timeframe == FeedFilter.timeUpcoming) {
      // Not ended yet. end_date is 0 when unset, so a future start also counts.
      timeframe.add('or(end_date.gte.$now,start_date.gte.$now)');
      order = 'start_date.asc,id.asc';
    } else if (feed.timeframe == FeedFilter.timePast) {
      timeframe.add('or(end_date.lt.$now,end_date.is.null)');
      timeframe.add('start_date.lt.$now');
      order = 'start_date.desc,id.desc';
    } else {
      order = 'start_date.desc,id.desc';
    }
    BaseRepository.applyFeedFilter(filter, feed, timeframe, ['title', 'what', 'where_info', 'author_name']);
    filter['order'] = order;
    try {
      final page = _parse(await client.select(_table, filter, range: '$offset-${offset + limit - 1}'));
      await cache.saveEvents(page);
      return PageResult(page);
    } on ApiException {
      if (offset > 0) rethrow;
      final saved = await cache.loadEvents(userDept);
      if (saved.isEmpty) rethrow;
      return PageResult(PostFilters.filterEventFeed(saved, feed, DateTime.now().millisecondsSinceEpoch),
          fromCache: true);
    }
  }

  Future<List<CampusEvent>> fetchPending() async =>
      _parse(await fetchAll(_table, {'status': 'eq.${Status.pending}', 'order': 'created_at.asc'}));

  Future<List<CampusEvent>> fetchByAuthor(String userId) async =>
      _parse(await fetchAll(_table, {'author_id': 'eq.$userId', 'order': 'created_at.desc'}));

  Future<List<CampusEvent>> fetchEverything() async => _parse(await fetchAll(_table, {'order': 'created_at.desc'}));

  Future<CampusEvent?> fetchById(String id) async {
    try {
      final rows = await client.select(_table, {'id': 'eq.$id'});
      if (rows.isEmpty) {
        await cache.removeEvent(id);
        return null;
      }
      final e = CampusEvent.fromJson(rows.first);
      await cache.updateEvent(e);
      return e;
    } on ApiException {
      final saved = await cache.findEvent(id);
      if (saved != null) return saved;
      rethrow;
    }
  }

  /// Events overlapping the day between [dayStart] and [dayEnd].
  static List<CampusEvent> eventsOnDate(List<CampusEvent> all, int dayStart, int dayEnd) => all.where((e) {
        if (e.startDate <= 0) return false;
        final end = e.endDate > 0 ? e.endDate : e.startDate;
        return e.startDate <= dayEnd && end >= dayStart;
      }).toList();
}
