import '../repositories/repository_provider.dart';
import 'base_view_model.dart';

/// The three-step email OTP password reset, ported from `ForgotPasswordViewModel.java`.
class ForgotPasswordViewModel extends BaseViewModel {
  Future<bool> sendOtp(String email) => run(() => Repositories.users.sendPasswordResetOtp(email));

  Future<bool> verifyOtp(String email, String otp) => run(() => Repositories.users.verifyPasswordResetOtp(email, otp));

  Future<bool> resetPassword(String newPassword) => run(() => Repositories.users.resetPassword(newPassword));
}
