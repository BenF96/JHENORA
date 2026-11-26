import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants.dart';
import '../core/logger.dart';
import '../models/department.dart';
import '../network/supabase_client.dart';
import 'base_repository.dart';

/// Reads departments and manages their logos, ported from `DepartmentRepository.java`.
///
/// Also keeps an app-wide department → logo URL lookup ([logos]) so any label carrying only a
/// department name can show its logo. The lookup is persisted (logo URLs are public links)
/// so logos show immediately at startup and offline.
class DepartmentRepository extends BaseRepository {
  DepartmentRepository({super.client, super.session, super.cache});

  static const _prefsKey = 'logos_by_department';

  /// Upper-cased department name and code → logo URL. Listeners rebuild when it changes.
  final ValueNotifier<Map<String, String>> logos = ValueNotifier(const {});

  /// Loads the saved lookup.
  Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final json = prefs.getString(_prefsKey);
      if (json != null) logos.value = Map<String, String>.from(jsonDecode(json) as Map);
    } catch (e) {
      Log.w('Discarding unreadable department logo cache', e);
    }
  }

  /// Logo URL for a department name or code (case-insensitive), or null when it has none.
  String? logoUrl(String? department) {
    if (department == null || department.isEmpty) return null;
    return logos.value[department.trim().toUpperCase()];
  }

  /// Every department ordered by code; refreshes the logo lookup.
  Future<List<Department>> fetchDepartments() async {
    final rows = await client.select(Tables.departments, {'order': 'code.asc'});
    final list = rows.map(Department.fromJson).toList();
    await _cacheLogos(list);
    return list;
  }

  /// Background refresh of the logo lookup; failures are only logged.
  Future<void> refreshLogoCache() async {
    try {
      await fetchDepartments();
    } on ApiException catch (e) {
      Log.w('Department logo refresh failed', e);
    }
  }

  /// Sets or clears (with null) a department's logo.
  Future<void> updateLogo(String departmentId, String? logoUrl) async {
    try {
      await client.patch(Tables.departments, {'id': 'eq.$departmentId'}, {'logo_url': logoUrl ?? ''});
    } on ApiException {
      throw const ApiException('Failed to update department logo');
    }
    logAudit(session.userId, session.userName, AuditAction.update, AuditTarget.department, departmentId,
        logoUrl != null ? 'Department logo updated' : 'Department logo removed');
  }

  Future<void> _cacheLogos(List<Department> departments) async {
    final map = <String, String>{};
    for (final d in departments) {
      if (!d.hasLogo) continue;
      if (d.name != null) map[d.name!.trim().toUpperCase()] = d.logoUrl!;
      if (d.code != null) map[d.code!.trim().toUpperCase()] = d.logoUrl!;
    }
    if (mapEquals(map, logos.value)) return;
    logos.value = Map.unmodifiable(map);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, jsonEncode(map));
    } catch (_) {}
  }
}
