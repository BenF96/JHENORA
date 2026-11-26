import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/constants.dart';
import '../core/logger.dart';
import '../security/session_manager.dart';

/// A request that Supabase rejected, or that never reached it.
class ApiException implements Exception {
  /// HTTP status, or null for a network failure.
  final int? statusCode;
  final String message;

  /// The raw response body, for callers that inspect it (e.g. "already registered").
  final String body;

  const ApiException(this.message, {this.statusCode, this.body = ''});

  bool get isNetworkError => statusCode == null;

  @override
  String toString() => message;
}

/// HTTP client for Supabase REST (PostgREST), Auth, Storage and Edge Functions. Port of the
/// OkHttp setup in `SupabaseManager.java`:
///
/// * every request carries the anon `apikey` and either the user's JWT or the anon key;
/// * a 401 triggers one refresh-token exchange and a single retry, shared by concurrent
///   requests so the refresh token is used once;
/// * error bodies are reduced to Supabase's human-readable message.
class SupabaseClient {
  SupabaseClient(this._session, {http.Client? httpClient}) : _http = httpClient ?? http.Client();

  static final SupabaseClient instance = SupabaseClient(SessionManager.instance);

  final SessionManager _session;
  final http.Client _http;
  Future<bool>? _refreshing;

  static const _timeout = Duration(seconds: 30);

  /// Builds a URL with query values percent-encoded (spaces as %20, never '+'), matching how
  /// Retrofit encoded PostgREST filters.
  static Uri buildUri(String path, [Map<String, String>? query]) {
    final base = '$kSupabaseUrl/$path';
    if (query == null || query.isEmpty) return Uri.parse(base);
    final qs = query.entries
        .map((e) => '${Uri.encodeQueryComponent(e.key).replaceAll('+', '%20')}='
            '${Uri.encodeComponent(e.value)}')
        .join('&');
    return Uri.parse('$base?$qs');
  }

  Map<String, String> _headers({Map<String, String>? extra, String contentType = 'application/json'}) {
    final token = _session.accessToken;
    return {
      'apikey': kSupabaseAnonKey,
      'Authorization': 'Bearer ${token ?? kSupabaseAnonKey}',
      'Content-Type': contentType,
      ...?extra,
    };
  }

  /// Sends a request with the session's credentials, refreshing the session once on a 401.
  /// Returns the response on 2xx and throws [ApiException] otherwise.
  Future<http.Response> send(
    String method,
    String path, {
    Map<String, String>? query,
    Object? jsonBody,
    List<int>? bytes,
    String contentType = 'application/json',
    Map<String, String>? headers,
    bool authenticated = true,
  }) async {
    final uri = buildUri(path, query);
    Future<http.Response> attempt() async {
      final request = http.Request(method, uri)
        ..headers.addAll(authenticated
            ? _headers(extra: headers, contentType: contentType)
            : {'apikey': kSupabaseAnonKey, 'Content-Type': contentType, ...?headers});
      if (bytes != null) {
        request.bodyBytes = bytes;
      } else if (jsonBody != null) {
        request.body = jsonEncode(jsonBody);
      }
      final streamed = await _http.send(request).timeout(_timeout);
      return http.Response.fromStream(streamed);
    }

    http.Response response;
    try {
      final tokenUsed = _session.accessToken;
      response = await attempt();
      if (response.statusCode == 401 && authenticated && await _refreshAfter401(tokenUsed)) {
        response = await attempt();
      }
    } on TimeoutException {
      throw const ApiException('The request timed out. Check your connection.');
    } catch (e) {
      if (e is ApiException) rethrow;
      Log.w('Network failure on $method $path', e);
      throw ApiException('Network error: $e');
    }

    if (response.statusCode >= 200 && response.statusCode < 300) return response;
    throw ApiException(extractErrorMessage(response.statusCode, response.body),
        statusCode: response.statusCode, body: response.body);
  }

  /// Exchanges the refresh token for a new session. Returns whether the retry is worth trying.
  Future<bool> _refreshAfter401(String? tokenUsed) async {
    // Another request (or the background sync isolate) may have refreshed already.
    await _session.reloadTokens();
    final current = _session.accessToken;
    if (current != null && current != tokenUsed) return true;

    return _refreshing ??= _doRefresh().whenComplete(() => _refreshing = null);
  }

  Future<bool> _doRefresh() async {
    final refreshToken = _session.refreshToken;
    if (refreshToken == null || refreshToken.isEmpty) return false;
    try {
      final r = await _http
          .post(buildUri('auth/v1/token', {'grant_type': 'refresh_token'}),
              headers: {'apikey': kSupabaseAnonKey, 'Content-Type': 'application/json'},
              body: jsonEncode({'refresh_token': refreshToken}))
          .timeout(_timeout);
      if (r.statusCode < 200 || r.statusCode >= 300) {
        _session.saveTokens(null, null);
        return false;
      }
      final json = jsonDecode(r.body) as Map<String, dynamic>;
      final access = json['access_token'] as String?;
      if (access == null || access.isEmpty) {
        _session.saveTokens(null, null);
        return false;
      }
      _session.saveTokens(access, json['refresh_token'] as String?);
      await _session.flush();
      return true;
    } catch (e) {
      Log.w('Token refresh failed', e);
      return false;
    }
  }

  /// Pulls Supabase's reason out of an error body: GoTrue uses `msg`/`error_description`/
  /// `error`, PostgREST uses `message`. Falls back to the HTTP code.
  static String extractErrorMessage(int code, String body) {
    final fallback = 'Request failed: $code';
    if (body.isEmpty) return fallback;
    try {
      final json = jsonDecode(body);
      if (json is Map) {
        for (final key in ['msg', 'error_description', 'message', 'error']) {
          final v = json[key];
          if (v is String && v.isNotEmpty) return v;
        }
      }
    } catch (_) {}
    return fallback;
  }

  // --- PostgREST helpers -----------------------------------------------------------------

  /// GET rows from [table]. [range] is PostgREST's "from-to" row range, e.g. "0-19".
  Future<List<Map<String, dynamic>>> select(String table, Map<String, String> filters, {String? range}) async {
    final r = await send('GET', 'rest/v1/$table',
        query: filters, headers: range != null ? {'Range': range} : null);
    final decoded = jsonDecode(r.body);
    return decoded is List ? decoded.cast<Map<String, dynamic>>() : const [];
  }

  Future<void> insert(String table, Map<String, Object?> row) =>
      send('POST', 'rest/v1/$table', jsonBody: row, headers: {'Prefer': 'return=minimal'});

  Future<void> patch(String table, Map<String, String> filters, Map<String, Object?> fields) =>
      send('PATCH', 'rest/v1/$table', query: filters, jsonBody: fields, headers: {'Prefer': 'return=minimal'});

  Future<void> delete(String table, Map<String, String> filters) =>
      send('DELETE', 'rest/v1/$table', query: filters);

  /// Calls an Edge Function and returns its JSON body.
  Future<Map<String, dynamic>> invokeFunction(String name, Map<String, Object?> body) async {
    final r = await send('POST', 'functions/v1/$name', jsonBody: body);
    final decoded = r.body.isEmpty ? null : jsonDecode(r.body);
    return decoded is Map<String, dynamic> ? decoded : const {};
  }

  /// Signs the request out of Supabase Auth (revokes the refresh token). Best effort.
  Future<void> signOut() async {
    try {
      await send('POST', 'auth/v1/logout');
    } catch (_) {}
  }
}
