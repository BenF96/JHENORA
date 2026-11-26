import 'package:flutter/foundation.dart';

import '../core/one_time.dart';
import '../network/supabase_client.dart';

/// Shared viewmodel state: a loading flag plus one-time error and success messages, like
/// `BaseViewModel.java`. Safe against async results arriving after the screen is gone.
abstract class BaseViewModel extends ChangeNotifier {
  bool _loading = false;
  bool _disposed = false;

  /// One-time error messages for a snackbar.
  final errors = MessageChannel();

  /// One-time success messages for a snackbar or toast.
  final messages = MessageChannel();

  bool get isLoading => _loading;
  bool get isDisposed => _disposed;

  set isLoading(bool value) {
    if (_loading == value) return;
    _loading = value;
    notify();
  }

  /// [notifyListeners] that is a no-op once disposed.
  void notify() {
    if (!_disposed) notifyListeners();
  }

  void showError(Object error) {
    _loading = false;
    errors.send(error is ApiException ? error.message : error.toString());
    notify();
  }

  void showMessage(String message) => messages.send(message);

  /// Runs [action] with the loading flag set, reporting any failure through [errors].
  /// Returns whether it succeeded.
  Future<bool> run(Future<void> Function() action, {String? success}) async {
    isLoading = true;
    try {
      await action();
      isLoading = false;
      if (success != null) showMessage(success);
      return true;
    } catch (e) {
      showError(e);
      return false;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    errors.close();
    messages.close();
    super.dispose();
  }
}
