import 'announcement_repository.dart';
import 'department_repository.dart';
import 'event_repository.dart';
import 'organization_repository.dart';
import 'user_repository.dart';

/// Manual dependency injection: one instance of each repository, shared by every viewmodel
/// (the Flutter counterpart of `RepositoryProvider.java`). Tests can swap in fakes with [override].
class Repositories {
  Repositories._();

  static UserRepository users = UserRepository();
  static AnnouncementRepository announcements = AnnouncementRepository();
  static EventRepository events = EventRepository();
  static OrganizationRepository organizations = OrganizationRepository();
  static DepartmentRepository departments = DepartmentRepository();

  static void override({
    UserRepository? users,
    AnnouncementRepository? announcements,
    EventRepository? events,
    OrganizationRepository? organizations,
    DepartmentRepository? departments,
  }) {
    if (users != null) Repositories.users = users;
    if (announcements != null) Repositories.announcements = announcements;
    if (events != null) Repositories.events = events;
    if (organizations != null) Repositories.organizations = organizations;
    if (departments != null) Repositories.departments = departments;
  }
}
