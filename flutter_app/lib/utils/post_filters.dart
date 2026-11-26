import '../core/constants.dart';
import '../models/announcement.dart';
import '../models/campus_event.dart';
import '../models/feed_filter.dart';

/// Client-side matching for lists held in memory (admin lists, the offline copy). Mirrors the
/// server-side feed rules so a filter means the same thing online and offline.
abstract final class PostFilters {
  /// [statusFilter] null means any status. A department [scope] matches department-scoped
  /// posts only, since General posts also carry their author's department.
  static bool matches(String? status, String? visibility, String? department, String? statusFilter, String scope) {
    if (statusFilter != null && statusFilter != status) return false;
    final general = visibility == PostVisibility.general;
    if (scope == FeedFilter.scopeAll) return true;
    if (scope == FeedFilter.scopeGeneral) return general;
    return !general && scope.toLowerCase() == (department ?? '').toLowerCase();
  }

  /// True when [query] is blank or appears case-insensitively in any of [fields].
  static bool matchesQuery(String? query, List<String?> fields) {
    final q = (query ?? '').trim().toLowerCase();
    if (q.isEmpty) return true;
    return fields.any((f) => f != null && f.toLowerCase().contains(q));
  }

  static int _compareIds(String? a, String? b) {
    if (a == null) return b == null ? 0 : -1;
    if (b == null) return 1;
    return a.compareTo(b);
  }

  /// Scope, search, urgent-only and sort, as the server applies them.
  static List<Announcement> filterAnnouncementFeed(List<Announcement> all, FeedFilter feed) {
    final result = all
        .where((a) =>
            matches(null, a.visibility, a.department, null, feed.scope) &&
            (!feed.urgentOnly || a.isUrgent) &&
            matchesQuery(feed.query, [a.title, a.what, a.where, a.authorName]))
        .toList();
    int oldestFirst(Announcement a, Announcement b) {
      final c = a.createdAt.compareTo(b.createdAt);
      return c != 0 ? c : _compareIds(a.id, b.id);
    }

    result.sort(feed.sort == FeedFilter.sortOldest ? oldestFirst : (a, b) => oldestFirst(b, a));
    return result;
  }

  /// Scope, search and timeframe. An unset end date counts as "no end", so such an event is
  /// upcoming only if it hasn't started.
  static List<CampusEvent> filterEventFeed(List<CampusEvent> all, FeedFilter feed, int now) {
    final upcoming = feed.timeframe == FeedFilter.timeUpcoming;
    final past = feed.timeframe == FeedFilter.timePast;
    final result = all.where((e) {
      if (!matches(null, e.visibility, e.department, null, feed.scope)) return false;
      if (!matchesQuery(feed.query, [e.title, e.what, e.where, e.authorName])) return false;
      if (upcoming && e.endDate < now && e.startDate < now) return false;
      if (past && (e.endDate >= now || e.startDate >= now)) return false;
      return true;
    }).toList();
    int earliestFirst(CampusEvent a, CampusEvent b) {
      final c = a.startDate.compareTo(b.startDate);
      return c != 0 ? c : _compareIds(a.id, b.id);
    }

    result.sort(upcoming ? earliestFirst : (a, b) => earliestFirst(b, a));
    return result;
  }
}
