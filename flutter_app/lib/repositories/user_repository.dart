import 'dart:convert';

import '../core/constants.dart';
import '../core/logger.dart';
import '../models/user.dart';
import '../network/supabase_client.dart';
import '../security/input_validation.dart';
import 'base_repository.dart';

/// Login failure codes the login screen maps to messages.
abstract final class LoginError {
  static const invalidCredentials = 'invalid_credentials';
  static const accountPending = 'account_pending';
  static const accountRejected = 'account_rejected';
  static const networkError = 'network_error';
  static const serverError = 'server_error';
}

/// Auth, profiles and admin user management, ported from `UserRepository.java`.
class UserRepository extends BaseRepository {
  UserRepository({super.client, super.session, super.cache});

  // --- Authentication ---

  /// Signs up with Supabase Auth, then inserts the profile row as the new user (the
  /// `users_insert_self` policy requires auth.uid() = uid). Every account starts pending.
  Future<void> register(String email, String password, AppUser profile) async {
    final cleanEmail = InputSanitizer.sanitizeEmail(email);
    session.saveTokens(null, null);

    Map<String, dynamic> auth;
    try {
      final r = await client.send('POST', 'auth/v1/signup',
          jsonBody: {'email': cleanEmail, 'password': password}, authenticated: false);
      auth = jsonDecode(r.body) as Map<String, dynamic>;
    } on ApiException catch (e) {
      if (e.statusCode == 422 || e.body.toLowerCase().contains('already registered')) {
        throw const ApiException('Email address is already registered');
      }
      throw ApiException('Registration failed: ${e.message}', statusCode: e.statusCode);
    }

    final access = auth['access_token'] as String?;
    if (access == null || access.isEmpty) {
      // Email confirmation is on, so sign-up returned no session to insert the profile with.
      throw const ApiException(
          'Registration failed: no session returned. Turn off "Confirm email" in Supabase Auth.');
    }
    final uid = ((auth['user'] as Map?)?['id'] ?? auth['id']) as String;
    session.saveTokens(access, auth['refresh_token'] as String?);

    try {
      await client.insert(Tables.users, {
        'uid': uid,
        'email': cleanEmail,
        'role': profile.role,
        'first_name': profile.firstName,
        'middle_name': profile.middleName,
        'last_name': profile.lastName,
        'department': profile.department,
        'status': Status.pending,
        'email_verified': false,
        'created_at': DateTime.now().millisecondsSinceEpoch,
        'block': profile.block,
        'year_level': profile.yearLevel,
        'address': profile.address,
        'profession': profile.profession,
      }..removeWhere((_, v) => v == null));
      logAudit(uid, cleanEmail, AuditAction.create, AuditTarget.user, uid, 'User registered');
    } on ApiException catch (e) {
      Log.e('Profile insert failed', e);
      throw ApiException('Registration failed: ${e.message}');
    } finally {
      // Registration never signs the user in: the account still needs admin approval.
      session.saveTokens(null, null);
    }
  }

  /// Signs in and loads the profile. Throws [ApiException] whose message is a [LoginError] code.
  Future<AppUser> login(String email, String password) async {
    final cleanEmail = InputSanitizer.sanitizeEmail(email);
    session.saveTokens(null, null);

    Map<String, dynamic> auth;
    try {
      final r = await client.send('POST', 'auth/v1/token',
          query: {'grant_type': 'password'},
          jsonBody: {'email': cleanEmail, 'password': password},
          authenticated: false);
      auth = jsonDecode(r.body) as Map<String, dynamic>;
    } on ApiException catch (e) {
      throw ApiException(e.isNetworkError ? LoginError.networkError : LoginError.invalidCredentials);
    }
    final access = auth['access_token'] as String?;
    if (access == null || access.isEmpty) throw const ApiException(LoginError.invalidCredentials);
    final uid = ((auth['user'] as Map?)?['id'] ?? auth['id']) as String;
    session.saveTokens(access, auth['refresh_token'] as String?);

    AppUser user;
    try {
      final rows = await client.select(Tables.users, {'uid': 'eq.$uid'});
      if (rows.isEmpty) throw const ApiException(LoginError.serverError);
      user = AppUser.fromJson(rows.first);
    } on ApiException catch (e) {
      session.saveTokens(null, null);
      throw ApiException(e.isNetworkError ? LoginError.networkError : LoginError.serverError);
    }

    String? refusal;
    if (user.status == Status.rejected) {
      refusal = LoginError.accountRejected;
    } else if (!user.isAdmin && !user.isApproved && !user.isLiveDisplay) {
      // Admins are allowed unless explicitly rejected; Live Display accounts are created approved.
      refusal = LoginError.accountPending;
    }
    if (refusal != null) {
      session.saveTokens(null, null);
      throw ApiException(refusal);
    }
    logAudit(uid, cleanEmail, AuditAction.login, AuditTarget.user, uid, 'User logged in');
    return user;
  }

  /// Sends the recovery email (a 6-digit code with the OTP template). Supabase no-ops for
  /// unknown addresses, so the response never reveals whether an email is registered.
  Future<void> sendPasswordResetOtp(String email) async {
    await client.send('POST', 'auth/v1/recover',
        jsonBody: {'email': InputSanitizer.sanitizeEmail(email)}, authenticated: false);
  }

  /// Verifies the recovery code and keeps the short-lived session for [resetPassword].
  Future<void> verifyPasswordResetOtp(String email, String otp) async {
    try {
      final r = await client.send('POST', 'auth/v1/verify',
          jsonBody: {'email': InputSanitizer.sanitizeEmail(email), 'token': otp.trim(), 'type': 'recovery'},
          authenticated: false);
      final auth = jsonDecode(r.body) as Map<String, dynamic>;
      final access = auth['access_token'] as String?;
      if (access == null || access.isEmpty) throw const ApiException('Invalid or expired code');
      session.saveTokens(access, auth['refresh_token'] as String?);
    } on ApiException {
      throw const ApiException('Invalid or expired code');
    }
  }

  /// Sets the new password with the recovery session, then ends that session. On failure the
  /// session is kept so the user can try a different password.
  Future<void> resetPassword(String newPassword) async {
    await client.send('PUT', 'auth/v1/user', jsonBody: {'password': newPassword});
    await client.signOut();
    await session.clearSession();
  }

  /// Logs the action, revokes the server session and clears local data.
  Future<void> logout() async {
    final uid = session.userId;
    if (uid != null) {
      logAudit(uid, session.userEmail, AuditAction.logout, AuditTarget.user, uid, 'User logged out');
    }
    await client.signOut();
    await session.clearSession();
  }

  // --- Profile ---

  /// Throws `user_not_found` when there is no profile row.
  Future<AppUser> fetchUserProfile(String uid) async {
    final rows = await client.select(Tables.users, {'uid': 'eq.$uid'});
    if (rows.isEmpty) throw const ApiException('user_not_found');
    return AppUser.fromJson(rows.first);
  }

  Future<void> updateUserProfile(AppUser user) =>
      client.patch(Tables.users, {'uid': 'eq.${user.uid}'}, user.toProfilePatch());

  /// Sets or clears (with null) only the profile photo column.
  Future<void> updateProfileImageUrl(String uid, String? url) => client.patch(Tables.users, {'uid': 'eq.$uid'},
      {'profile_image_url': url ?? '', 'updated_at': DateTime.now().millisecondsSinceEpoch});

  Future<void> updateUserStatus(String uid, String status) =>
      updateUserFields({'uid': 'eq.$uid'}, {'status': status});

  Future<void> updateUserFields(Map<String, String> filter, Map<String, Object?> fields) async {
    try {
      await client.patch(Tables.users, filter, fields);
    } on ApiException catch (e) {
      throw ApiException('Update failed: ${e.message}', statusCode: e.statusCode);
    }
  }

  // --- Admin ---

  /// Creates a `live_display` login through the create-display-account Edge Function, which
  /// holds the service-role key, so the admin stays signed in as themselves.
  Future<void> createDisplayAccount(String email, String password, String label) async {
    try {
      final body = await client.invokeFunction('create-display-account',
          {'email': InputSanitizer.sanitizeEmail(email), 'password': password, 'full_name': label});
      if (body['success'] != true) {
        throw ApiException(body['error'] as String? ?? 'Failed to create display account');
      }
    } on ApiException catch (e) {
      throw ApiException(_functionError(e, 'Failed to create display account'));
    }
  }

  /// Permanently deletes an account through the delete-user Edge Function. The database
  /// cascades the profile and the user's posts; the function refuses admins and the caller.
  Future<void> deleteUser(String uid) async {
    try {
      final body = await client.invokeFunction('delete-user', {'uid': uid});
      if (body['success'] != true) throw ApiException(body['error'] as String? ?? 'Failed to delete user');
    } on ApiException catch (e) {
      if (e.statusCode == 404) {
        throw const ApiException("Delete service isn't deployed (supabase/functions/delete-user)");
      }
      throw ApiException(_functionError(e, 'Failed to delete user'));
    }
  }

  static String _functionError(ApiException e, String fallback) {
    try {
      final json = jsonDecode(e.body);
      if (json is Map && json['error'] is String && (json['error'] as String).isNotEmpty) {
        return json['error'] as String;
      }
    } catch (_) {}
    return e.body.isEmpty ? e.message : fallback;
  }

  Future<List<AppUser>> fetchAllUsers() async =>
      (await fetchAll(Tables.users, {'order': 'created_at.asc'})).map(AppUser.fromJson).toList();

  Future<List<AppUser>> fetchPendingUsers() async =>
      (await fetchAll(Tables.users, {'status': 'eq.${Status.pending}', 'order': 'created_at.asc'}))
          .map(AppUser.fromJson)
          .toList();
}
