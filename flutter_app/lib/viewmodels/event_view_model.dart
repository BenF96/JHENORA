import 'dart:typed_data';

import '../core/constants.dart';
import '../models/campus_event.dart';
import '../network/supabase_storage.dart';
import '../repositories/repository_provider.dart';
import 'base_view_model.dart';
import 'paged_feed.dart';

/// Event feeds, details, CRUD and approval, ported from `EventViewModel.java`.
class EventViewModel extends BaseViewModel {
  late final feed = PagedFeed<CampusEvent>(Repositories.events.fetchApprovedPage, notify);

  /// The whole approved set (Calendar marks arbitrary dates, Home preview).
  List<CampusEvent>? approved = [];
  List<CampusEvent> pending = [];
  List<CampusEvent> mine = [];
  List<CampusEvent>? all = [];
  CampusEvent? loaded;
  bool loadedMissing = false;

  Future<void> loadFeed(String? dept) => feed.reload(dept);

  Future<void> loadApproved(String? dept) async {
    approved = await Repositories.events.fetchApproved(dept);
    notify();
  }

  Future<void> loadPending() async {
    try {
      pending = await Repositories.events.fetchPending();
    } catch (e) {
      showError(e);
    }
    notify();
  }

  Future<void> loadMine(String userId) async {
    try {
      mine = await Repositories.events.fetchByAuthor(userId);
    } catch (e) {
      showError(e);
    }
    notify();
  }

  Future<void> loadAll() async {
    try {
      all = await Repositories.events.fetchEverything();
    } catch (_) {
      all = null;
    }
    notify();
  }

  Future<void> loadOne(String id) => run(() async {
        loaded = await Repositories.events.fetchById(id);
        loadedMissing = loaded == null;
      });

  Future<bool> submit(CampusEvent e, Uint8List? image, {required bool isEdit}) => run(() async {
        if (image != null) {
          try {
            e.imageUrl = await SupabaseStorage.instance.uploadImage(image, StorageFolders.events);
          } catch (_) {
            showMessage('Image upload failed, submitting without image');
          }
        }
        if (isEdit) {
          await Repositories.events.update(e);
        } else {
          await Repositories.events.create(e);
        }
      }, success: isEdit ? 'Event updated' : 'Event submitted for approval');

  Future<bool> delete(String id, String? userId, String? userName) =>
      run(() => Repositories.events.delete(id, userId, userName), success: 'Event deleted');

  Future<bool> approve(String id, String? adminId, String? adminName) =>
      run(() => Repositories.events.approve(id, adminId, adminName), success: 'Event approved');

  Future<bool> reject(String id, String? adminId, String? adminName, String reason) =>
      run(() => Repositories.events.reject(id, adminId, adminName, reason), success: 'Event rejected');
}
