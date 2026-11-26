import '../core/constants.dart';
import '../core/one_time.dart';

/// A row of the `users` profile table. `uid` matches the Supabase Auth user id.
class AppUser {
  String? uid;
  String? email;
  String? role;
  String? firstName;
  String? middleName;
  String? lastName;
  String? department;
  String? profileImageUrl;
  String? status;
  bool emailVerified;
  int createdAt;
  int? updatedAt;
  String? block;
  String? yearLevel;
  String? address;
  String? profession;
  String? organizationName;
  String? organizationDescription;
  String? organizationId;

  AppUser({
    this.uid,
    this.email,
    this.role,
    this.firstName,
    this.middleName,
    this.lastName,
    this.department,
    this.profileImageUrl,
    this.status,
    this.emailVerified = false,
    this.createdAt = 0,
    this.updatedAt,
    this.block,
    this.yearLevel,
    this.address,
    this.profession,
    this.organizationName,
    this.organizationDescription,
    this.organizationId,
  });

  /// First, middle and last name joined, skipping empty parts.
  String get fullName => [firstName, middleName, lastName]
      .where((p) => p != null && p.trim().isNotEmpty)
      .map((p) => p!.trim())
      .join(' ');

  /// Full name, or the email when there is no name.
  String get displayName => fullName.isNotEmpty ? fullName : (email ?? 'User');

  bool get isAdmin => role == Roles.admin;
  bool get isFaculty => role == Roles.faculty;
  bool get isStudent => role == Roles.student;
  bool get isOrganization => role == Roles.organization;
  bool get isLiveDisplay => role == Roles.liveDisplay;
  bool get isApproved => status == Status.approved;
  bool get isPending => status == Status.pending;
  bool get canPost => isFaculty || isOrganization || isAdmin;

  factory AppUser.fromJson(Map<String, dynamic> j) => AppUser(
        uid: asString(j['uid']),
        email: asString(j['email']),
        role: asString(j['role']),
        firstName: asString(j['first_name']),
        middleName: asString(j['middle_name']),
        lastName: asString(j['last_name']),
        department: asString(j['department']),
        profileImageUrl: asString(j['profile_image_url']),
        status: asString(j['status']),
        emailVerified: j['email_verified'] == true,
        createdAt: asInt(j['created_at']),
        updatedAt: j['updated_at'] == null ? null : asInt(j['updated_at']),
        block: asString(j['block']),
        yearLevel: asString(j['year_level']),
        address: asString(j['address']),
        profession: asString(j['profession']),
        organizationName: asString(j['organization_name']),
        organizationDescription: asString(j['organization_description']),
        organizationId: asString(j['organization_id']),
      );

  /// Profile fields a user edit sends (same set as `buildUserPatch` in the Java app).
  /// Role and status are sent unchanged; the database trigger rejects changing them unless
  /// the caller is an admin.
  Map<String, Object?> toProfilePatch() => withoutNulls({
        'first_name': firstName,
        'last_name': lastName,
        'middle_name': middleName,
        'department': department,
        'profile_image_url': profileImageUrl,
        'role': role,
        'status': status,
        'block': block,
        'year_level': yearLevel,
        'address': address,
        'profession': profession,
        'organization_name': organizationName,
        'organization_description': organizationDescription,
        'organization_id': organizationId,
        'created_at': createdAt,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      });
}
