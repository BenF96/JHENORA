// Port of PostFiltersFeedTest.java: the offline feed filter must mean the same as the server's.
import 'package:campusmate/core/constants.dart';
import 'package:campusmate/models/announcement.dart';
import 'package:campusmate/models/campus_event.dart';
import 'package:campusmate/models/feed_filter.dart';
import 'package:campusmate/utils/post_filters.dart';
import 'package:flutter_test/flutter_test.dart';

Announcement ann(String id, int createdAt,
        {String visibility = PostVisibility.general, String? dept, String priority = Priority.normal, String title = 't'}) =>
    Announcement(id: id, title: title, createdAt: createdAt, visibility: visibility, department: dept, priority: priority);

CampusEvent ev(String id, int start, int end, {String visibility = PostVisibility.general, String? dept}) =>
    CampusEvent(id: id, title: id, startDate: start, endDate: end, visibility: visibility, department: dept);

void main() {
  final announcements = [
    ann('a1', 100, dept: 'BSIT', title: 'Enrollment'),
    ann('a2', 300, visibility: PostVisibility.department, dept: 'BSIT', title: 'Lab schedule'),
    ann('a3', 200, dept: 'EDUC', priority: Priority.urgent, title: 'Typhoon suspension'),
  ];
  List<String?> ids(Iterable<dynamic> list) => list.map((x) => x.id as String?).toList();

  group('announcement feed', () {
    test('defaults to newest first', () {
      expect(ids(PostFilters.filterAnnouncementFeed(announcements, FeedFilter.defaults)), ['a2', 'a3', 'a1']);
    });

    test('can sort oldest first', () {
      expect(ids(PostFilters.filterAnnouncementFeed(announcements, FeedFilter.defaults.withSort(FeedFilter.sortOldest))),
          ['a1', 'a3', 'a2']);
    });

    test('department scope excludes General posts from that department', () {
      expect(ids(PostFilters.filterAnnouncementFeed(announcements, FeedFilter.defaults.withScope('BSIT'))), ['a2']);
    });

    test('general scope, urgent-only and search combine', () {
      final f = FeedFilter.defaults.withScope(FeedFilter.scopeGeneral).withUrgentOnly(true).withQuery('  typhoon ');
      expect(ids(PostFilters.filterAnnouncementFeed(announcements, f)), ['a3']);
    });
  });

  group('event feed', () {
    const now = 1000;
    final events = [
      ev('past', 100, 200),
      ev('ongoing', 900, 1100),
      ev('soon', 1200, 1300),
      ev('later', 2000, 0),
      ev('startedNoEnd', 950, 0),
    ];

    test('upcoming is not-ended-yet, soonest first', () {
      expect(ids(PostFilters.filterEventFeed(events, FeedFilter.defaults, now)), ['ongoing', 'soon', 'later']);
    });

    test('past includes started events with no end, latest first', () {
      expect(ids(PostFilters.filterEventFeed(events, FeedFilter.defaults.withTimeframe(FeedFilter.timePast), now)),
          ['startedNoEnd', 'past']);
    });

    test('all timeframes, latest start first', () {
      expect(ids(PostFilters.filterEventFeed(events, FeedFilter.defaults.withTimeframe(FeedFilter.timeAll), now)),
          ['later', 'soon', 'startedNoEnd', 'ongoing', 'past']);
    });
  });

  test('matches() treats a department scope as department-visibility only', () {
    expect(PostFilters.matches(Status.approved, PostVisibility.general, 'BSIT', null, 'BSIT'), isFalse);
    expect(PostFilters.matches(Status.approved, PostVisibility.department, 'bsit', null, 'BSIT'), isTrue);
    expect(PostFilters.matches(Status.pending, PostVisibility.department, 'BSIT', Status.approved, 'BSIT'), isFalse);
  });
}
