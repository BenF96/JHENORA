/// Client-side input sanitizing and validation, matching `InputSanitizer.java` and
/// `ValidationUtils.java`. The server enforces its own rules (RLS and check constraints); these
/// keep obviously bad input from being sent at all.
library;

final _tags = RegExp(r'<[^>]*>');
final _unsafeChars = RegExp('[<>"\']');
final _email = RegExp(r"^[a-zA-Z0-9+._%\-]{1,256}@[a-zA-Z0-9][a-zA-Z0-9\-]{0,64}(\.[a-zA-Z0-9][a-zA-Z0-9\-]{0,25})+$");
final _webUrl = RegExp(r'^(https?://)?([\w\-]+\.)+[a-zA-Z]{2,}(:\d+)?(/\S*)?$');

abstract final class InputSanitizer {
  /// Trims and strips HTML-like tags and quote/angle characters.
  static String sanitize(String? input) =>
      (input ?? '').trim().replaceAll(_tags, '').replaceAll(_unsafeChars, '');

  /// Like [sanitize] but keeps newlines (it never removed them anyway; kept for intent).
  static String sanitizeMultiline(String? input) => sanitize(input);

  /// Letters, spaces, hyphens and apostrophes only.
  static String sanitizeName(String? input) =>
      (input ?? '').trim().replaceAll(RegExp(r"[^a-zA-Z\s\-']"), '');

  /// Trimmed and lowercased.
  static String sanitizeEmail(String? input) => (input ?? '').trim().toLowerCase();

  static String sanitizeUrl(String? input) => (input ?? '').trim();

  static String limit(String? input, int maxChars) {
    final s = input ?? '';
    return s.length > maxChars ? s.substring(0, maxChars) : s;
  }
}

abstract final class Validation {
  static bool isValidEmail(String? email) =>
      email != null && email.trim().isNotEmpty && _email.hasMatch(email.trim());

  /// At least 8 characters (Supabase may enforce a stricter policy server-side).
  static bool isValidPassword(String? password) => password != null && password.length >= 8;

  static bool passwordsMatch(String? password, String? confirm) => password != null && password == confirm;

  static bool isNotEmpty(String? value) => value != null && value.trim().isNotEmpty;

  /// Empty is valid (the field is optional); otherwise it must look like a web URL.
  static bool isValidUrl(String? url) => url == null || url.trim().isEmpty || _webUrl.hasMatch(url.trim());

  static bool isValidName(String? name) => name != null && name.trim().length >= 2;
}
