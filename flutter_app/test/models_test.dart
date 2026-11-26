import 'package:campusmate/core/constants.dart';
import 'package:campusmate/core/date_utils.dart';
import 'package:campusmate/models/announcement.dart';
import 'package:campusmate/models/campus_event.dart';
import 'package:campusmate/models/organization.dart';
import 'package:campusmate/models/user.dart';
import 'package:campusmate/security/input_validation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Announcement', () {
    test('status, priority and visibility helpers (port of AnnouncementTest)', () {
      final a = Announcement.draft(authorId: 'u1');
      expect(a.isPending, isTrue);
      expect(a.isGeneralVisibility, isTrue);
      a.status = Status.approved;
      a.priority = Priority.urgent;
      expect(a.isApproved && !a.isPending && a.isUrgent, isTrue);
      a.visibility = PostVisibility.department;
      expect(a.isGeneralVisibility, isFalse);
    });

    test('JSON maps when_info/where_info and omits nulls', () {
      final a = Announcement.fromJson({
        'id': 'x',
        'title': 'T',
        'when_info': 'Monday',
        'where_info': 'Gym',
        'event_date': null,
        'created_at': 5.0,
      });
      expect(a.when, 'Monday');
      expect(a.where, 'Gym');
      expect(a.eventDate, 0);
      expect(a.createdAt, 5);
      final json = a.toJson();
      expect(json.containsKey('image_url'), isFalse);
      expect(json['where_info'], 'Gym');
    });
  });

  test('CampusEvent timing', () {
    final now = DateTime.now().millisecondsSinceEpoch;
    expect(CampusEvent(title: 'e', startDate: now + 100000).isUpcoming, isTrue);
    expect(CampusEvent(title: 'e', startDate: now - 1000, endDate: now + 1000).isOngoing, isTrue);
    expect(CampusEvent(title: 'e', startDate: now - 2000, endDate: now - 1000).isPast, isTrue);
    expect(CampusEvent(title: 'e', startDate: now - 2000).isPast, isFalse, reason: 'no end date is never past');
  });

  test('AppUser full name skips empty parts', () {
    expect(AppUser(firstName: 'Juan', middleName: '', lastName: 'Cruz').fullName, 'Juan Cruz');
    expect(AppUser(email: 'a@b.c').displayName, 'a@b.c');
  });

  test('Organization patch clears a removed leader with null, not ""', () {
    final o = Organization(name: 'CS Society', leaderId: '');
    final patch = o.toPatch();
    expect(patch.containsKey('leader_id'), isTrue);
    expect(patch['leader_id'], isNull);
  });

  group('DateUtil (port of DateUtilsTest)', () {
    final oct25 = DateTime(2023, 10, 25, 14, 30).millisecondsSinceEpoch;

    test('formats dates', () => expect(DateUtil.formatDate(oct25), 'Oct 25, 2023'));

    test('same day and start of day', () {
      expect(DateUtil.isSameDay(oct25, DateTime(2023, 10, 25, 1).millisecondsSinceEpoch), isTrue);
      expect(DateUtil.isSameDay(oct25, DateTime(2023, 10, 26).millisecondsSinceEpoch), isFalse);
      expect(DateTime.fromMillisecondsSinceEpoch(DateUtil.startOfDay(oct25)), DateTime(2023, 10, 25));
    });

    test('relative time', () {
      final now = DateTime(2023, 10, 25, 12);
      expect(DateUtil.relativeTime(now.millisecondsSinceEpoch, now: now), 'Just now');
      expect(DateUtil.relativeTime(now.subtract(const Duration(minutes: 1)).millisecondsSinceEpoch, now: now), '1 minute ago');
      expect(DateUtil.relativeTime(now.subtract(const Duration(hours: 3)).millisecondsSinceEpoch, now: now), '3 hours ago');
      expect(DateUtil.relativeTime(now.subtract(const Duration(days: 9)).millisecondsSinceEpoch, now: now), 'Oct 16, 2023');
    });

    test('unset is empty', () => expect(DateUtil.formatDateTime(0), ''));
  });

  group('input validation', () {
    test('sanitize strips tags and quotes', () {
      expect(InputSanitizer.sanitize('  <b>Hi</b> "there" '), 'Hi there');
      expect(InputSanitizer.sanitizeName("O'Brien-Lee 3rd"), "O'Brien-Lee rd");
      expect(InputSanitizer.sanitizeEmail('  A@B.Edu '), 'a@b.edu');
    });

    test('email, password and url rules', () {
      expect(Validation.isValidEmail('student@rsu.edu.ph'), isTrue);
      expect(Validation.isValidEmail('nope'), isFalse);
      expect(Validation.isValidPassword('1234567'), isFalse);
      expect(Validation.isValidPassword('12345678'), isTrue);
      expect(Validation.isValidUrl(''), isTrue);
      expect(Validation.isValidUrl('https://forms.gle/abc'), isTrue);
      expect(Validation.isValidUrl('not a link'), isFalse);
    });
  });
}
