import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../core/constants.dart';
import '../core/logger.dart';
import '../models/user.dart';

/// The signed-in user's session and tokens, kept in encrypted storage (Android Keystore-backed
/// on Android, DPAPI-encrypted on Windows), mirroring `SessionManager.java`.
///
/// Values are loaded into memory once by [init] so reads are synchronous; writes update memory
/// immediately and persist in order in the background.
class SessionManager {
  SessionManager._();

  static final SessionManager instance = SessionManager._();

  static const _storage = FlutterSecureStorage();

  final Map<String, String> _values = {};
  Future<void> _pendingWrites = Future.value();

  /// Called on logout, after the session is cleared (the offline cache hooks in here).
  final List<Future<void> Function()> _onCleared = [];

  /// Loads the stored session. Safe to call again (e.g. in a background isolate).
  Future<void> init() async {
    try {
      final all = await _storage.readAll();
      _values
        ..clear()
        ..addAll(all);
    } catch (e) {
      Log.e('Could not read secure storage; starting signed out', e);
      _values.clear();
    }
  }

  /// Re-reads only the tokens, in case another isolate (the Android background sync) refreshed
  /// them since [init].
  Future<void> reloadTokens() async {
    try {
      for (final key in [PrefKeys.accessToken, PrefKeys.refreshToken]) {
        final v = await _storage.read(key: key);
        if (v == null) {
          _values.remove(key);
        } else {
          _values[key] = v;
        }
      }
    } catch (e) {
      Log.w('Could not reload tokens', e);
    }
  }

  void addClearListener(Future<void> Function() listener) => _onCleared.add(listener);

  void _put(String key, String? value) {
    if (value == null) {
      _values.remove(key);
    } else {
      _values[key] = value;
    }
    _pendingWrites = _pendingWrites.then((_) async {
      try {
        if (value == null) {
          await _storage.delete(key: key);
        } else {
          await _storage.write(key: key, value: value);
        }
      } catch (e) {
        Log.w('Secure storage write failed for $key', e);
      }
    });
  }

  /// Waits until every write so far has reached storage.
  Future<void> flush() => _pendingWrites;

  /// Saves the user's id, role, email, name, department and organization.
  void saveSession(AppUser user) {
    _put(PrefKeys.userId, user.uid);
    _put(PrefKeys.userRole, user.role);
    _put(PrefKeys.userEmail, user.email);
    _put(PrefKeys.userName, user.fullName);
    _put(PrefKeys.userDept, user.department);
    _put(PrefKeys.userOrgId, user.organizationId);
  }

  void saveTokens(String? accessToken, String? refreshToken) {
    _put(PrefKeys.accessToken, accessToken);
    _put(PrefKeys.refreshToken, refreshToken);
  }

  void saveRememberMe(bool remember, String email) {
    _put(PrefKeys.rememberMe, remember.toString());
    if (remember) _put(PrefKeys.userEmail, email);
  }

  bool get isRememberMe => _values[PrefKeys.rememberMe] == 'true';
  String get savedEmail => _values[PrefKeys.userEmail] ?? '';

  /// Clears the session and the offline copy of posts. Keeps the remembered email if
  /// "Remember me" is on.
  Future<void> clearSession() async {
    final email = savedEmail;
    final remember = isRememberMe;
    final notif = {
      for (final k in [PrefKeys.notifAnnouncements, PrefKeys.notifEvents, PrefKeys.notifApprovals])
        if (_values.containsKey(k)) k: _values[k]!,
    };
    for (final key in _values.keys.toList()) {
      _put(key, null);
    }
    if (remember) {
      _put(PrefKeys.rememberMe, 'true');
      _put(PrefKeys.userEmail, email);
    }
    notif.forEach(_put);
    await flush();
    for (final listener in _onCleared) {
      await listener();
    }
  }

  String? get accessToken => _values[PrefKeys.accessToken];
  String? get refreshToken => _values[PrefKeys.refreshToken];
  bool get isLoggedIn => _values[PrefKeys.userId] != null;
  String? get userId => _values[PrefKeys.userId];
  String? get userRole => _values[PrefKeys.userRole];
  String? get userEmail => _values[PrefKeys.userEmail];
  String? get userName => _values[PrefKeys.userName];

  /// Null when unset or empty (e.g. a demoted organization leader).
  String? get userDepartment {
    final d = _values[PrefKeys.userDept];
    return d == null || d.isEmpty ? null : d;
  }

  String? get userOrganizationId => _values[PrefKeys.userOrgId];

  bool get isAdmin => userRole == Roles.admin;
  bool get isStudent => userRole == Roles.student;
  bool get isFaculty => userRole == Roles.faculty;
  bool get isOrganization => userRole == Roles.organization;
  bool get isLiveDisplay => userRole == Roles.liveDisplay;
  bool get canPost => isFaculty || isOrganization || isAdmin;

  /// Notification toggles; on by default.
  bool isNotificationEnabled(String key) => _values[key] != 'false';

  void setNotificationEnabled(String key, bool enabled) => _put(key, enabled.toString());
}
