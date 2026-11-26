import '../core/constants.dart';
import '../models/user.dart';

/// Client-side permission checks for showing or hiding actions. Row Level Security on the
/// server is the real enforcement; these only keep the UI honest.
abstract final class RoleManager {
  static bool canCreatePost(AppUser? user) =>
      user != null && user.isApproved && (user.isFaculty || user.isOrganization || user.isAdmin);

  static bool canEditPost(AppUser? user, String? postAuthorId) =>
      user != null && (user.isAdmin || (user.uid != null && user.uid == postAuthorId));

  static bool canDeletePost(AppUser? user, String? postAuthorId) => canEditPost(user, postAuthorId);

  static bool canApprove(AppUser? user) => user?.isAdmin ?? false;

  static bool canManageUsers(AppUser? user) => user?.isAdmin ?? false;

  static bool canViewAdminDashboard(AppUser? user) => user?.isAdmin ?? false;

  static bool canPostToDepartment(AppUser? user, String department) {
    if (user == null) return false;
    if (user.isAdmin) return true;
    if (user.isOrganization || user.isFaculty) {
      return department == Departments.general || department == user.department;
    }
    return false;
  }
}
