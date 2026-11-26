import 'package:campusmate/models/announcement.dart';
import 'package:campusmate/models/campus_event.dart';
import 'package:campusmate/utils/live_display_rules.dart';
import 'package:flutter_test/flutter_test.dart';

int at(int day, [int hour = 0, int minute = 0, int second = 0]) =>
    DateTime(2026, 11, day, hour, minute, second).millisecondsSinceEpoch;

void main() {
  group('announcements', () {
    test('with a date: shown all that day, gone the next', () {
      final a = Announcement(title: 'Payout', eventDate: at(20, 9), createdAt: at(1));
      expect(LiveDisplayRules.isAnnouncementLive(a, at(20, 9)), isTrue, reason: 'at its start time');
      expect(LiveDisplayRules.isAnnouncementLive(a, at(20, 23, 59, 59)), isTrue, reason: 'last second of its day');
      expect(LiveDisplayRules.isAnnouncementLive(a, at(21)), isFalse, reason: 'the next day');
    });

    test('without a date: gone 7 days after posting', () {
      final a = Announcement(title: 'Notice', createdAt: at(1, 12));
      expect(LiveDisplayRules.isAnnouncementLive(a, at(8, 12)), isTrue);
      expect(LiveDisplayRules.isAnnouncementLive(a, at(8, 12, 0, 1)), isFalse);
    });
  });

  group('events', () {
    test('with an end date: gone right after it ends', () {
      final e = CampusEvent(title: 'Fair', startDate: at(20, 8), endDate: at(22, 17));
      expect(LiveDisplayRules.isEventLive(e, at(21)), isTrue, reason: 'ongoing');
      expect(LiveDisplayRules.isEventLive(e, at(22, 17)), isTrue);
      expect(LiveDisplayRules.isEventLive(e, at(22, 17, 0, 1)), isFalse);
    });

    test('with only a start date: gone after its start day (no longer shown forever)', () {
      final e = CampusEvent(title: 'Seminar', startDate: at(20, 13));
      expect(LiveDisplayRules.isEventLive(e, at(18)), isTrue, reason: 'upcoming');
      expect(LiveDisplayRules.isEventLive(e, at(20, 23, 59, 59)), isTrue);
      expect(LiveDisplayRules.isEventLive(e, at(21)), isFalse);
    });

    test('with no dates: gone 7 days after posting', () {
      final e = CampusEvent(title: 'TBA', createdAt: at(1));
      expect(LiveDisplayRules.isEventLive(e, at(5)), isTrue);
      expect(LiveDisplayRules.isEventLive(e, at(9)), isFalse);
    });
  });
}
