import 'dart:typed_data';

import '../models/user.dart';
import '../network/supabase_storage.dart';
import '../repositories/repository_provider.dart';
import '../security/session_manager.dart';
import 'base_view_model.dart';

/// The signed-in user's profile and photo, ported from `ProfileViewModel.java`.
class ProfileViewModel extends BaseViewModel {
  final SessionManager session = SessionManager.instance;

  AppUser? user;

  /// A photo upload or removal is running (separate from [isLoading], which background
  /// reloads also toggle).
  bool photoBusy = false;

  /// Set when the profile row is gone (deleted account); the UI signs the user out.
  bool profileMissing = false;

  Future<void> load() async {
    final uid = session.userId;
    if (uid == null) return;
    isLoading = true;
    try {
      user = await Repositories.users.fetchUserProfile(uid);
      isLoading = false;
    } catch (e) {
      if (e.toString() == 'user_not_found') profileMissing = true;
      showError(e);
    }
  }

  Future<bool> save(AppUser updated) => run(() async {
        await Repositories.users.updateUserProfile(updated);
        session.saveSession(updated);
        user = updated;
      }, success: 'Profile updated');

  /// Uploads a new photo, points the profile at it, then deletes the one it replaced.
  Future<void> updatePhoto(Uint8List bytes) async {
    final uid = session.userId;
    if (uid == null || photoBusy) return;
    _setBusy(true);
    String url;
    try {
      url = await SupabaseStorage.instance.uploadProfilePhoto(bytes, uid);
    } catch (e) {
      _setBusy(false);
      showError('Photo upload failed: $e');
      return;
    }
    await _savePhotoUrl(uid, url, 'Profile photo updated');
  }

  Future<void> removePhoto() async {
    final uid = session.userId;
    if (uid == null || photoBusy) return;
    _setBusy(true);
    await _savePhotoUrl(uid, null, 'Profile photo removed');
  }

  Future<void> _savePhotoUrl(String uid, String? newUrl, String successText) async {
    final previous = user?.profileImageUrl;
    try {
      await Repositories.users.updateProfileImageUrl(uid, newUrl);
      if (previous != null && previous.isNotEmpty && previous != newUrl) {
        SupabaseStorage.instance.deleteByPublicUrl(previous);
      }
      user?.profileImageUrl = newUrl;
      _setBusy(false);
      showMessage(successText);
    } catch (e) {
      // The profile still points at the old photo, so the new upload is the orphan.
      if (newUrl != null) SupabaseStorage.instance.deleteByPublicUrl(newUrl);
      _setBusy(false);
      showError("Couldn't save your photo: $e");
    }
  }

  void _setBusy(bool v) {
    photoBusy = v;
    notify();
  }
}
