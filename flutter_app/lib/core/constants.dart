/// App-wide constants: Supabase configuration, table and storage names, roles, statuses,
/// paging sizes and Live Display timings. Mirrors `utils/Constants.java` from the Java app so
/// both clients talk to the same backend in the same way.
library;

/// Supabase project URL. The anon key below is safe to ship: access is enforced by Row Level
/// Security. Never put the service-role key in the app.
const String kSupabaseUrl = 'https://fqctgkwgfkdjiamtyevt.supabase.co';
const String kSupabaseAnonKey =
    'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImZxY3Rna3dnZmtkamlhbXR5ZXZ0Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3ODc0MzA5MjYsImV4cCI6MjEwMzAwNjkyNn0.MgOeImTovCxwxOWgjbn5VE9Y3oTWUzDKPCwmp7dn9TI';

/// The main storage bucket.
const String kStorageBucket = 'campusmate';

/// Table names.
abstract final class Tables {
  static const users = 'users';
  static const announcements = 'announcements';
  static const events = 'events';
  static const organizations = 'organizations';
  static const departments = 'departments';
  static const auditLogs = 'audit_logs';
}

/// Folders inside [kStorageBucket].
abstract final class StorageFolders {
  static const announcements = 'announcements';
  static const events = 'events';
  static const profiles = 'profiles';
  static const organizations = 'organizations';
  static const departments = 'departments';
}

/// Department codes.
abstract final class Departments {
  static const bsit = 'BSIT';
  static const btled = 'BTLED';
  static const educ = 'EDUC';
  static const general = 'General';

  /// Departments a user can belong to or a post can be scoped to.
  static const selectable = [bsit, btled, educ];
}

/// User roles.
abstract final class Roles {
  static const admin = 'admin';
  static const faculty = 'faculty';
  static const student = 'student';
  static const organization = 'organization';
  static const liveDisplay = 'live_display';
}

/// Approval status shared by users, posts and organizations.
abstract final class Status {
  static const pending = 'pending';
  static const approved = 'approved';
  static const rejected = 'rejected';
  static const archived = 'archived';
}

/// Announcement priority.
abstract final class Priority {
  static const normal = 'normal';
  static const high = 'high';
  static const urgent = 'urgent';
}

/// Post visibility. (Not `Visibility`, which would clash with Flutter's widget.)
abstract final class PostVisibility {
  static const general = 'general';
  static const department = 'department';
}

/// Year levels a student can register with (matches the `year_level` check constraint).
const List<String> kYearLevels = ['1st Year', '2nd Year', '3rd Year', '4th Year'];

/// Preference keys, stored in encrypted storage by `SessionManager`.
abstract final class PrefKeys {
  static const userId = 'user_id';
  static const userRole = 'user_role';
  static const userEmail = 'user_email';
  static const userName = 'user_name';
  static const userDept = 'user_department';
  static const userOrgId = 'user_organization_id';
  static const rememberMe = 'remember_me';
  static const accessToken = 'access_token';
  static const refreshToken = 'refresh_token';
  static const notifAnnouncements = 'notif_announcements';
  static const notifEvents = 'notif_events';
  static const notifApprovals = 'notif_approvals';
}

/// Page size for infinite-scroll feeds (Announcements, Events).
const int kPageSize = 20;

/// Rows per request when a repository needs a whole table (stats, live display, admin lists),
/// walked in chunks instead of one unbounded request.
const int kBulkFetchChunkSize = 200;

/// Items shown in each Home preview list.
const int kHomePreviewCount = 5;

/// Image upload settings.
const int kImageQuality = 80;
const int kMaxImageDimension = 1080;

/// Live Display timings. A card stays up at least [kLiveDisplaySlideInterval]; a card whose
/// description overflows stays up long enough to auto-scroll through it.
const Duration kLiveDisplaySlideInterval = Duration(milliseconds: 8000);
const Duration kLiveDisplayRefreshInterval = Duration(milliseconds: 60000);

/// "Time bomb" for announcements without an event date: they drop out of the Live Display
/// rotation this long after being posted.
const Duration kLiveDisplayAnnouncementMaxAge = Duration(days: 7);
const double kLiveDisplayScrollDpPerSec = 24;
const Duration kLiveDisplayScrollHoldTop = Duration(milliseconds: 1500);
const Duration kLiveDisplayScrollHoldBottom = Duration(milliseconds: 2000);

/// How often new posts and status changes are polled in the background.
const Duration kSyncInterval = Duration(minutes: 15);
