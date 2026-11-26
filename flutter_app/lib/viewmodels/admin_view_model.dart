import 'dart:typed_data';

import '../core/constants.dart';
import '../models/department.dart';
import '../models/organization.dart';
import '../models/user.dart';
import '../network/supabase_storage.dart';
import '../repositories/repository_provider.dart';
import 'base_view_model.dart';

/// Admin dashboard state: users, approvals, organizations, departments and display accounts.
/// Ported from `AdminViewModel.java`; one instance is shared by every admin tab.
class AdminViewModel extends BaseViewModel {
  List<AppUser> allUsers = [];
  List<AppUser> pendingUsers = [];
  List<Organization> organizations = [];

  /// Null after a failed load, so the UI can show an error instead of an empty list.
  List<Department>? departments = [];

  /// Department whose logo is uploading, or null when idle.
  String? uploadingDepartmentId;

  int get totalUsers => allUsers.length;
  int get totalFaculty => allUsers.where((u) => u.isFaculty).length;
  int get totalStudents => allUsers.where((u) => u.isStudent).length;
  int get pendingCount => allUsers.where((u) => u.isPending).length;
  int get totalOrganizations => organizations.length;
  List<AppUser> get displayAccounts => allUsers.where((u) => u.isLiveDisplay).toList();
  List<AppUser> get students => allUsers.where((u) => u.isStudent).toList();

  Future<void> loadAllUsers() async {
    try {
      allUsers = await Repositories.users.fetchAllUsers();
      notify();
    } catch (_) {}
  }

  Future<void> loadPendingUsers() async {
    try {
      pendingUsers = await Repositories.users.fetchPendingUsers();
      notify();
    } catch (_) {}
  }

  Future<void> loadOrganizations() async {
    try {
      organizations = await Repositories.organizations.fetchAllOrganizations();
      notify();
    } catch (_) {}
  }

  Future<void> loadDepartments() async {
    try {
      departments = await Repositories.departments.fetchDepartments();
    } catch (_) {
      departments = null;
    }
    notify();
  }

  Future<void> loadAll() => Future.wait([loadAllUsers(), loadPendingUsers(), loadOrganizations()]);

  Future<bool> createDisplayAccount(String email, String password, String label) => run(() async {
        await Repositories.users.createDisplayAccount(email, password, label);
        await loadAllUsers();
      }, success: 'Display account created');

  Future<bool> approveUser(String uid) => run(() async {
        await Repositories.users.updateUserStatus(uid, Status.approved);
        await Future.wait([loadAllUsers(), loadPendingUsers()]);
      }, success: 'User approved');

  Future<bool> rejectUser(String uid) => run(() async {
        await Repositories.users.updateUserStatus(uid, Status.rejected);
        await Future.wait([loadAllUsers(), loadPendingUsers()]);
      }, success: 'User rejected');

  /// Permanently deletes a non-admin account and everything they posted.
  Future<bool> deleteUser(AppUser user) => run(() async {
        await Repositories.users.deleteUser(user.uid!);
        await Future.wait([loadAllUsers(), loadPendingUsers(), loadOrganizations()]);
      }, success: '${user.displayName} deleted');

  // --- Organizations ---

  Future<bool> approveOrganization(String id) => run(() async {
        await Repositories.organizations.approve(id);
        await loadOrganizations();
      }, success: 'Organization approved');

  Future<bool> deleteOrganization(String id) => run(() async {
        await Repositories.organizations.delete(id);
        await loadOrganizations();
      }, success: 'Organization deleted');

  /// Creates an approved organization led by [leader].
  Future<void> createOrganization(Organization org, AppUser leader) async {
    isLoading = true;
    org
      ..status = Status.approved
      ..leaderId = leader.uid
      ..leaderName = leader.fullName
      ..createdAt = DateTime.now().millisecondsSinceEpoch;
    try {
      await Repositories.organizations.create(org);
    } catch (e) {
      showError(e);
      return;
    }
    await _assignLeaderThen(org, leader.uid, null, 'created');
  }

  /// Saves [org] with a new leader ([leaderId] null removes the current one).
  Future<void> updateOrganization(Organization org, String? leaderId, String? leaderName) async {
    isLoading = true;
    final previousLeaderId = org.leaderId;
    org
      ..leaderId = leaderId
      ..leaderName = leaderName ?? '';
    try {
      await Repositories.organizations.update(org);
    } catch (e) {
      showError(e);
      return;
    }
    await _assignLeaderThen(org, leaderId, previousLeaderId, 'updated');
  }

  /// Promotes the leader to the 'organization' role in the organization's department and, if
  /// the leader changed, demotes the previous one back to 'student'.
  Future<void> _assignLeaderThen(Organization org, String? leaderId, String? previousLeaderId, String verb) async {
    final leaderChanged = previousLeaderId != null && previousLeaderId.isNotEmpty && previousLeaderId != leaderId;
    if (leaderId == null) {
      if (leaderChanged) await _unlinkLeader(previousLeaderId);
      await loadOrganizations();
      isLoading = false;
      showMessage('Organization $verb');
      return;
    }
    try {
      await Repositories.users.updateUserFields({
        'uid': 'eq.$leaderId'
      }, {
        'organization_name': org.name,
        'organization_id': org.id,
        'status': Status.approved,
        'role': Roles.organization,
        // department references departments(name), so clear it with null, never "".
        'department': org.department,
      });
      if (leaderChanged) await _unlinkLeader(previousLeaderId);
      await Future.wait([loadOrganizations(), loadAllUsers()]);
      isLoading = false;
      showMessage('Organization $verb and student assigned');
    } catch (e) {
      await loadOrganizations();
      showError('Org $verb, but failed to assign student: $e');
    }
  }

  /// Clears a former leader's organization link, role and department. Best effort.
  Future<void> _unlinkLeader(String uid) async {
    try {
      await Repositories.users.updateUserFields({
        'uid': 'eq.$uid'
      }, {
        'organization_name': '',
        'organization_id': '',
        'role': Roles.student,
        'department': null,
      });
    } catch (_) {}
  }

  // --- Department logos ---

  Future<void> uploadDepartmentLogo(Department department, Uint8List bytes) async {
    _setUploading(department.id);
    String url;
    try {
      url = await SupabaseStorage.instance.uploadLogo(bytes, StorageFolders.departments);
    } catch (e) {
      _setUploading(null);
      showError('Logo upload failed: $e');
      return;
    }
    await _saveLogo(department, url, 'Logo updated for ${department.code}');
  }

  Future<void> removeDepartmentLogo(Department department) async {
    _setUploading(department.id);
    await _saveLogo(department, null, 'Logo removed from ${department.code}');
  }

  Future<void> _saveLogo(Department department, String? logoUrl, String successText) async {
    final previous = department.logoUrl;
    try {
      await Repositories.departments.updateLogo(department.id!, logoUrl);
      if (previous != null && previous.isNotEmpty && previous != logoUrl) {
        SupabaseStorage.instance.deleteByPublicUrl(previous);
      }
      _setUploading(null);
      showMessage(successText);
      await loadDepartments();
    } catch (e) {
      // The row still points at the old logo, so the new upload is the orphan.
      if (logoUrl != null) SupabaseStorage.instance.deleteByPublicUrl(logoUrl);
      _setUploading(null);
      showError(e);
    }
  }

  void _setUploading(String? id) {
    uploadingDepartmentId = id;
    notify();
  }

  /// Approved and rejected users matching [role] and [dept] (empty for any) whose name, email
  /// or department contains [query]. Pending accounts are handled on the Approvals page.
  List<AppUser> filterUsers(String role, String dept, String query) {
    final q = query.toLowerCase().trim();
    return allUsers.where((u) {
      if (u.isPending) return false;
      if (role.isNotEmpty && role != u.role) return false;
      if (dept.isNotEmpty && dept.toLowerCase() != (u.department ?? '').toLowerCase()) return false;
      if (q.isEmpty) return true;
      return u.fullName.toLowerCase().contains(q) ||
          (u.email ?? '').toLowerCase().contains(q) ||
          (u.department ?? '').toLowerCase().contains(q);
    }).toList();
  }
}
