import '../core/constants.dart';
import '../core/date_utils.dart';
import '../models/announcement.dart';
import '../models/campus_event.dart';

/// The Live Display's "time bomb": when a post stops being shown. Every post expires, so the
/// kiosk never keeps advertising something that is over.
abstract final class LiveDisplayRules {
  /// When [a] leaves the display (epoch ms):
  /// * with a date: at the end of that day, so it stays up while it is happening;
  /// * without one: [kLiveDisplayAnnouncementMaxAge] after it was posted.
  static int announcementExpiry(Announcement a) => a.eventDate > 0
      ? DateUtil.endOfDay(a.eventDate)
      : a.createdAt + kLiveDisplayAnnouncementMaxAge.inMilliseconds;

  /// When [e] leaves the display (epoch ms):
  /// * with an end date: right when it ends;
  /// * with only a start date: at the end of the start day;
  /// * with neither: [kLiveDisplayAnnouncementMaxAge] after it was posted.
  static int eventExpiry(CampusEvent e) {
    if (e.endDate > 0) return e.endDate;
    if (e.startDate > 0) return DateUtil.endOfDay(e.startDate);
    return e.createdAt + kLiveDisplayAnnouncementMaxAge.inMilliseconds;
  }

  static bool isAnnouncementLive(Announcement a, int now) => now <= announcementExpiry(a);

  static bool isEventLive(CampusEvent e, int now) => now <= eventExpiry(e);
}
