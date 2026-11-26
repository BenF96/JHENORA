import 'package:intl/intl.dart';

/// Date and time formatting, matching `utils/DateUtils.java`. Timestamps are epoch
/// milliseconds; 0 means "unset" and formats as an empty string.
abstract final class DateUtil {
  static final _date = DateFormat('MMM dd, yyyy');
  static final _dateTime = DateFormat('MMM dd, yyyy • hh:mm a');
  static final _time = DateFormat('hh:mm a');
  static final _monthYear = DateFormat('MMMM yyyy');
  static final _shortMonth = DateFormat('MMM');
  static final _shortDate = DateFormat('MMM d');

  static DateTime _at(int ms) => DateTime.fromMillisecondsSinceEpoch(ms);

  /// e.g. "Jan 01, 2026".
  static String formatDate(int ms) => ms == 0 ? '' : _date.format(_at(ms));

  /// e.g. "Jan 01, 2026 • 10:00 AM".
  static String formatDateTime(int ms) => ms == 0 ? '' : _dateTime.format(_at(ms));

  /// e.g. "10:00 AM".
  static String formatTime(int ms) => ms == 0 ? '' : _time.format(_at(ms));

  /// e.g. "January 2026".
  static String formatMonthYear(int ms) => ms == 0 ? '' : _monthYear.format(_at(ms));

  /// e.g. "Jan 5".
  static String formatShortDate(int ms) => _shortDate.format(_at(ms));

  /// "Just now", "5 minutes ago", "2 days ago", or the date once a week has passed.
  static String relativeTime(int ms, {DateTime? now}) {
    final diff = (now ?? DateTime.now()).millisecondsSinceEpoch - ms;
    if (diff < const Duration(minutes: 1).inMilliseconds) return 'Just now';
    if (diff < const Duration(hours: 1).inMilliseconds) {
      final m = diff ~/ const Duration(minutes: 1).inMilliseconds;
      return '$m ${m == 1 ? 'minute' : 'minutes'} ago';
    }
    if (diff < const Duration(days: 1).inMilliseconds) {
      final h = diff ~/ const Duration(hours: 1).inMilliseconds;
      return '$h ${h == 1 ? 'hour' : 'hours'} ago';
    }
    if (diff < const Duration(days: 7).inMilliseconds) {
      final d = diff ~/ const Duration(days: 1).inMilliseconds;
      return '$d ${d == 1 ? 'day' : 'days'} ago';
    }
    return formatDate(ms);
  }

  static String dayOfMonth(int ms) => _at(ms).day.toString();

  static String shortMonthName(int ms) => _shortMonth.format(_at(ms));

  static bool isSameDay(int a, int b) {
    final x = _at(a), y = _at(b);
    return x.year == y.year && x.month == y.month && x.day == y.day;
  }

  /// Local midnight at the start of [ms]'s day.
  static int startOfDay(int ms) {
    final d = _at(ms);
    return DateTime(d.year, d.month, d.day).millisecondsSinceEpoch;
  }

  /// Last millisecond of [ms]'s day.
  static int endOfDay(int ms) {
    final d = _at(ms);
    return DateTime(d.year, d.month, d.day, 23, 59, 59, 999).millisecondsSinceEpoch;
  }
}
