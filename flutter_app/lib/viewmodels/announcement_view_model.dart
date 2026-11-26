import 'dart:typed_data';

import '../core/constants.dart';
import '../models/announcement.dart';
import '../network/supabase_storage.dart';
import '../repositories/repository_provider.dart';
import 'base_view_model.dart';
import 'paged_feed.dart';

/// Announcement feeds, details, CRUD and approval, ported from `AnnouncementViewModel.java`.
class AnnouncementViewModel extends BaseViewModel {
  late final feed = PagedFeed<Announcement>(Repositories.announcements.fetchApprovedPage, notify);

  /// The whole approved-and-visible set (Home preview, Calendar, Quick Stats).
  List<Announcement>? approved = [];
  List<Announcement> pending = [];
  List<Announcement> mine = [];

  /// Every announcement in any status (admin Bulletin, Statistics).
  List<Announcement>? all = [];
  Announcement? loaded;
  bool loadedMissing = false;

  Future<void> loadFeed(String? dept) => feed.reload(dept);

  Future<void> loadApproved(String? dept) async {
    approved = await Repositories.announcements.fetchApproved(dept);
    notify();
  }

  Future<void> loadPending() async {
    try {
      pending = await Repositories.announcements.fetchPending();
    } catch (e) {
      showError(e);
    }
    notify();
  }

  Future<void> loadMine(String userId) async {
    try {
      mine = await Repositories.announcements.fetchByAuthor(userId);
    } catch (e) {
      showError(e);
    }
    notify();
  }

  Future<void> loadAll() async {
    try {
      all = await Repositories.announcements.fetchEverything();
    } catch (_) {
      all = null;
    }
    notify();
  }

  Future<void> loadOne(String id) => run(() async {
        loaded = await Repositories.announcements.fetchById(id);
        loadedMissing = loaded == null;
      });

  /// Uploads [image] if given, then creates or updates [a]. If the upload fails the post is
  /// still saved without it, as in the Java app.
  Future<bool> submit(Announcement a, Uint8List? image, {required bool isEdit}) => run(() async {
        if (image != null) {
          try {
            a.imageUrl = await SupabaseStorage.instance.uploadImage(image, StorageFolders.announcements);
          } catch (_) {
            showMessage('Image upload failed, submitting without image');
          }
        }
        if (isEdit) {
          await Repositories.announcements.update(a);
        } else {
          await Repositories.announcements.create(a);
        }
      }, success: isEdit ? 'Announcement updated' : 'Announcement submitted for approval');

  Future<bool> delete(String id, String? userId, String? userName) =>
      run(() => Repositories.announcements.delete(id, userId, userName), success: 'Announcement deleted');

  Future<bool> approve(String id, String? adminId, String? adminName) =>
      run(() => Repositories.announcements.approve(id, adminId, adminName), success: 'Announcement approved');

  Future<bool> reject(String id, String? adminId, String? adminName, String reason) =>
      run(() => Repositories.announcements.reject(id, adminId, adminName, reason), success: 'Announcement rejected');
}
