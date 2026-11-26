import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../core/constants.dart';
import '../core/logger.dart';
import '../models/announcement.dart';
import '../models/campus_event.dart';

/// Saved copy of the approved announcements and events the signed-in user can see, so feeds,
/// the calendar and detail screens work offline. Replaces the Java app's Room table.
///
/// Stored as one JSON file per kind in the app support directory (works the same on Android
/// and Windows with no native database). Repositories write approved posts here as they fetch
/// them; the background sync replaces the whole set; logout clears it.
class OfflineCache {
  OfflineCache._();

  static final OfflineCache instance = OfflineCache._();

  static const _announcements = 'announcement';
  static const _events = 'event';

  final Map<String, Map<String, Map<String, dynamic>>> _data = {_announcements: {}, _events: {}};
  Future<void>? _loading;
  Future<void> _writes = Future.value();
  Directory? _dirOverride;

  /// Points the cache at [dir] (tests).
  void useDirectory(Directory dir) => _dirOverride = dir;

  Future<File> _file(String kind) async {
    final dir = _dirOverride ?? await getApplicationSupportDirectory();
    return File('${dir.path}${Platform.pathSeparator}offline_$kind.json');
  }

  Future<void> _ensureLoaded() => _loading ??= _load();

  Future<void> _load() async {
    for (final kind in [_announcements, _events]) {
      try {
        final f = await _file(kind);
        if (!await f.exists()) continue;
        final decoded = jsonDecode(await f.readAsString());
        if (decoded is Map) {
          _data[kind] = {
            for (final e in decoded.entries)
              if (e.value is Map) e.key as String: Map<String, dynamic>.from(e.value as Map),
          };
        }
      } catch (e) {
        // A broken cache must look like an empty one, not crash.
        Log.w('Discarding unreadable offline cache ($kind)', e);
        _data[kind] = {};
      }
    }
  }

  void _persist(String kind) {
    final snapshot = jsonEncode(_data[kind]);
    _writes = _writes.then((_) async {
      try {
        final f = await _file(kind);
        await f.parent.create(recursive: true);
        await f.writeAsString(snapshot, flush: true);
      } catch (e) {
        Log.w('Offline cache write failed ($kind)', e);
      }
    });
  }

  // --- Announcements ---

  /// Saves the approved announcements in [items]; others are ignored.
  Future<void> saveAnnouncements(List<Announcement> items) async {
    await _ensureLoaded();
    var changed = false;
    for (final a in items) {
      if (a.id == null || !a.isApproved) continue;
      _data[_announcements]![a.id!] = a.toJson();
      changed = true;
    }
    if (changed) _persist(_announcements);
  }

  /// Keeps one announcement's saved copy current: saved if approved, removed otherwise.
  Future<void> updateAnnouncement(Announcement a) =>
      a.isApproved ? saveAnnouncements([a]) : removeAnnouncement(a.id);

  Future<void> removeAnnouncement(String? id) => _remove(_announcements, id);

  /// Makes [items] the complete saved set.
  Future<void> replaceAnnouncements(List<Announcement> items) async {
    await _ensureLoaded();
    _data[_announcements] = {
      for (final a in items)
        if (a.id != null && a.isApproved) a.id!: a.toJson(),
    };
    _persist(_announcements);
  }

  /// Saved announcements visible to [department], newest first; every one when [everyDepartment].
  Future<List<Announcement>> loadAnnouncements(String? department, {bool everyDepartment = false}) async {
    await _ensureLoaded();
    final list = _visible(_announcements, department, everyDepartment).map(Announcement.fromJson).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  Future<Announcement?> findAnnouncement(String id) async {
    await _ensureLoaded();
    final row = _data[_announcements]![id];
    return row == null ? null : Announcement.fromJson(row);
  }

  // --- Events ---

  Future<void> saveEvents(List<CampusEvent> items) async {
    await _ensureLoaded();
    var changed = false;
    for (final e in items) {
      if (e.id == null || !e.isApproved) continue;
      _data[_events]![e.id!] = e.toJson();
      changed = true;
    }
    if (changed) _persist(_events);
  }

  Future<void> updateEvent(CampusEvent e) => e.isApproved ? saveEvents([e]) : removeEvent(e.id);

  Future<void> removeEvent(String? id) => _remove(_events, id);

  Future<void> replaceEvents(List<CampusEvent> items) async {
    await _ensureLoaded();
    _data[_events] = {
      for (final e in items)
        if (e.id != null && e.isApproved) e.id!: e.toJson(),
    };
    _persist(_events);
  }

  /// Saved events visible to [department], earliest start first.
  Future<List<CampusEvent>> loadEvents(String? department, {bool everyDepartment = false}) async {
    await _ensureLoaded();
    final list = _visible(_events, department, everyDepartment).map(CampusEvent.fromJson).toList()
      ..sort((a, b) => a.startDate.compareTo(b.startDate));
    return list;
  }

  Future<CampusEvent?> findEvent(String id) async {
    await _ensureLoaded();
    final row = _data[_events]![id];
    return row == null ? null : CampusEvent.fromJson(row);
  }

  // --- Housekeeping ---

  /// Deletes every saved post. Called on logout so the next user never sees them.
  Future<void> clear() async {
    await _ensureLoaded();
    _data[_announcements] = {};
    _data[_events] = {};
    _persist(_announcements);
    _persist(_events);
    await _writes;
  }

  Future<void> _remove(String kind, String? id) async {
    if (id == null) return;
    await _ensureLoaded();
    if (_data[kind]!.remove(id) != null) _persist(kind);
  }

  Iterable<Map<String, dynamic>> _visible(String kind, String? department, bool everyDepartment) {
    final rows = _data[kind]!.values;
    if (everyDepartment) return rows;
    final dept = department != null && department.isNotEmpty ? department : null;
    return rows.where((r) =>
        r['visibility'] == PostVisibility.general || (dept != null && r['department'] == dept));
  }
}
