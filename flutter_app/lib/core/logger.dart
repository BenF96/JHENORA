import 'package:flutter/foundation.dart';

/// Minimal logger in the spirit of Timber: prints in debug builds only, so release builds never
/// write request details or user data to the device log.
abstract final class Log {
  static void d(String message) {
    if (kDebugMode) debugPrint('[JHENORA] $message');
  }

  static void w(String message, [Object? error]) {
    if (kDebugMode) debugPrint('[JHENORA][W] $message${error != null ? ': $error' : ''}');
  }

  static void e(String message, [Object? error, StackTrace? stack]) {
    if (kDebugMode) {
      debugPrint('[JHENORA][E] $message${error != null ? ': $error' : ''}');
      if (stack != null) debugPrint(stack.toString());
    }
  }
}
