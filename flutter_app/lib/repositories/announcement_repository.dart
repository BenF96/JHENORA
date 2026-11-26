import '../core/constants.dart';
import '../models/announcement.dart';
import '../models/feed_filter.dart';
import '../network/supabase_client.dart';
import '../utils/post_filters.dart';
import 'base_repository.dart';

/// Announcements CRUD, approval and feeds, ported from `AnnouncementRepository.java`.
/// Approved rows it fetches are saved to the offline cache, and reads fall back to it offline.
class AnnouncementRepository extends BaseRepository {
  AnnouncementRepository({super.client, super.session, super.cache});

  static const _table = Tables.announcements;

  /// Inserts [a] with a new id and returns it.
  Future<String> create(Announcement a) async {
    a.id = newId();
    try {
      await client.insert(_table, a.toJson());
    } on ApiException catch (e) {
      throw ApiException('Failed to create announcement: ${e.message}');
    }
    logAudit(a.authorId, a.authorName, AuditAction.create, AuditTarget.announcement, a.id,
        'Announcement created: ${a.title}');
    return a.id!;
  }

  Future<void> update(Announcement a) async {
    a.updatedAt = DateTime.now().millisecondsSinceEpoch;
    try {
      await client.patch(_table, {'id': 'eq.${a.id}'}, a.toPatch());
    } on ApiException catch (e) {
      throw ApiException('Update failed: ${e.message}');
    }
    await cache.updateAnnouncement(a);
  }

  Future<void> delete(String id, String? userId, String? userName) async {
    try {
      await client.delete(_table, {'id': 'eq.$id'});
    } on ApiException {
      throw const ApiException('Delete failed');
    }
    logAudit(userId, userName, AuditAction.delete, AuditTarget.announcement, id, 'Announcement deleted');
    await cache.removeAnnouncement(id);
  }

  Future<void> approve(String id, String? adminId, String? adminName) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    try {
      await client.patch(_table, {'id': 'eq.$id'},
          {'status': Status.approved, 'approved_by': adminName, 'approved_at': now, 'updated_at': now});
    } on ApiException {
      throw const ApiException('Approval failed');
    }
    logAudit(adminId, adminName, AuditAction.approve, AuditTarget.announcement, id, 'Announcement approved');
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
    logAudit(adminId, adminName, AuditAction.reject, AuditTarget.announcement, id, 'Announcement rejected: $reason');
    await cache.removeAnnouncement(id);
  }

  // --- Queries ---

  static Map<String, String> _approvedFilter(String? dept) => BaseRepository.approvedFilter(dept, 'created_at.desc');

  static Map<String, String> _allApprovedFilter() => {'status': 'eq.${Status.approved}', 'order': 'created_at.desc'};

  List<Announcement> _parse(List<Map<String, dynamic>> rows) => rows.map(Announcement.fromJson).toList();

  /// The whole approved set visible to [userDept] (home preview, calendar, stats); falls back
  /// to the saved copy. Returns null when offline with nothing saved.
  Future<List<Announcement>?> fetchApproved(String? userDept) =>
      _fetchCaching(_approvedFilter(userDept), userDept, everyDepartment: false);

  /// Every approved announcement regardless of department, for the campus-wide Live Display.
  Future<List<Announcement>?> fetchAllApproved() => _fetchCaching(_allApprovedFilter(), null, everyDepartment: true);

  Future<List<Announcement>?> _fetchCaching(Map<String, String> filter, String? dept,
      {required bool everyDepartment}) async {
    try {
      final list = _parse(await fetchAll(_table, filter));
      await cache.saveAnnouncements(list);
      return list;
    } on ApiException {
      final saved = await cache.loadAnnouncements(dept, everyDepartment: everyDepartment);
      return saved.isEmpty ? null : saved;
    }
  }

  /// Replaces the offline copy with the current server set. Throws if any part fails, leaving
  /// the copy as it was. For the background sync.
  Future<void> syncOfflineCache(String? userDept, {required bool everyDepartment}) async {
    final filter = everyDepartment ? _allApprovedFilter() : _approvedFilter(userDept);
    await cache.replaceAnnouncements(_parse(await fetchAll(_table, filter, strict: true)));
  }

  /// One page of the approved feed, narrowed and ordered on the server by [feed].
  Future<PageResult<Announcement>> fetchApprovedPage(String? userDept, FeedFilter feed, int offset, int limit) async {
    final filter = _approvedFilter(userDept);
    BaseRepository.applyFeedFilter(filter, feed, [], ['title', 'what', 'where_info', 'author_name']);
    if (feed.urgentOnly) filter['priority'] = 'eq.${Priority.urgent}';
    // id breaks created_at ties so page offsets stay stable.
    filter['order'] = feed.sort == FeedFilter.sortOldest ? 'created_at.asc,id.asc' : 'created_at.desc,id.desc';
    try {
      final page = _parse(await client.select(_table, filter, range: '$offset-${offset + limit - 1}'));
      await cache.saveAnnouncements(page);
      return PageResult(page);
    } on ApiException {
      // Offline: the first page becomes every saved match; later pages just fail.
      if (offset > 0) rethrow;
      final saved = await cache.loadAnnouncements(userDept);
      if (saved.isEmpty) rethrow;
      return PageResult(PostFilters.filterAnnouncementFeed(saved, feed), fromCache: true);
    }
  }

  Future<List<Announcement>> fetchPending() async =>
      _parse(await fetchAll(_table, {'status': 'eq.${Status.pending}', 'order': 'created_at.asc'}));

  Future<List<Announcement>> fetchByAuthor(String userId) async =>
      _parse(await fetchAll(_table, {'author_id': 'eq.$userId', 'order': 'created_at.desc'}));

  /// Every announcement in any status (admin).
  Future<List<Announcement>> fetchEverything() async => _parse(await fetchAll(_table, {'order': 'created_at.desc'}));

  /// One announcement, or null if it no longer exists; falls back to the saved copy offline.
  Future<Announcement?> fetchById(String id) async {
    try {
      final rows = await client.select(_table, {'id': 'eq.$id'});
      if (rows.isEmpty) {
        await cache.removeAnnouncement(id);
        return null;
      }
      final a = Announcement.fromJson(rows.first);
      await cache.updateAnnouncement(a);
      return a;
    } on ApiException {
      final saved = await cache.findAnnouncement(id);
      if (saved != null) return saved;
      rethrow;
    }
  }
}
