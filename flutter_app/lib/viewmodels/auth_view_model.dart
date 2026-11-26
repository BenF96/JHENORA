import '../models/user.dart';
import '../repositories/repository_provider.dart';
import '../security/session_manager.dart';
import '../services/realtime_service.dart';
import 'base_view_model.dart';

/// Login, registration and logout, ported from `AuthViewModel.java`.
class AuthViewModel extends BaseViewModel {
  final SessionManager session = SessionManager.instance;

  /// Signs in. On success the session is saved and the realtime connection starts. On
  /// failure [errors] receives a `LoginError` code.
  Future<AppUser?> login(String email, String password) async {
    isLoading = true;
    try {
      final user = await Repositories.users.login(email, password);
      session.saveSession(user);
      await session.flush();
      RealtimeService.instance.start();
      isLoading = false;
      return user;
    } catch (e) {
      showError(e);
      return null;
    }
  }

  /// Registers a student or faculty account ([user.role] must be set). Returns success.
  Future<bool> register(String email, String password, AppUser user) =>
      run(() => Repositories.users.register(email, password, user));

  Future<void> logout() async {
    RealtimeService.instance.stop();
    await Repositories.users.logout();
  }
}
