import '../utils/live_display_rules.dart';
import '../models/announcement.dart';
import '../models/campus_event.dart';
import '../repositories/repository_provider.dart';
import 'base_view_model.dart';

/// Content for the campus-wide Live Display kiosk, ported from `LiveDisplayViewModel.java`.
class LiveDisplayViewModel extends BaseViewModel {
  List<Announcement> announcements = [];
  List<CampusEvent> events = [];

  /// Reloads every approved post, General and department-scoped alike, plus department logos
  /// (the kiosk runs for days, so it picks up logo changes on each refresh).
  Future<void> load() async {
    final a = await Repositories.announcements.fetchAllApproved();
    final e = await Repositories.events.fetchAllApproved();
    if (a != null) announcements = a;
    if (e != null) events = e;
    Repositories.departments.refreshLogoCache();
    notify();
  }

  /// Announcements that haven't expired yet (see [LiveDisplayRules]). Checked before every
  /// slide, so a post drops out as soon as it expires.
  List<Announcement> get liveAnnouncements {
    final now = DateTime.now().millisecondsSinceEpoch;
    return announcements.where((a) => LiveDisplayRules.isAnnouncementLive(a, now)).toList();
  }

  /// Events that haven't expired yet (see [LiveDisplayRules]).
  List<CampusEvent> get liveEvents {
    final now = DateTime.now().millisecondsSinceEpoch;
    return events.where((e) => LiveDisplayRules.isEventLive(e, now)).toList();
  }
}
