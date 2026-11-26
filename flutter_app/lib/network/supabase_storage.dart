import 'dart:typed_data';

import 'package:uuid/uuid.dart';

import '../core/constants.dart';
import '../utils/image_processing.dart';
import 'supabase_client.dart';

/// Uploads to the `campusmate` storage bucket, ported from `SupabaseStorage.java`.
class SupabaseStorage {
  SupabaseStorage(this._client);

  static final SupabaseStorage instance = SupabaseStorage(SupabaseClient.instance);

  final SupabaseClient _client;
  static const _uuid = Uuid();

  static String get _publicPrefix => '$kSupabaseUrl/storage/v1/object/public/$kStorageBucket/';

  /// Compresses [bytes] and uploads them as a JPEG under [folder]. Returns the public URL.
  Future<String> uploadImage(Uint8List bytes, String folder) async {
    final jpeg = await ImageProcessing.compressPhoto(bytes);
    if (jpeg == null) throw const ApiException('Failed to read or process the selected image');
    return _upload(jpeg, '$folder/${_uuid.v4()}.jpg', 'image/jpeg');
  }

  /// Trims and squares a logo, then uploads it as PNG under [folder].
  Future<String> uploadLogo(Uint8List bytes, String folder) async {
    final png = await ImageProcessing.processLogo(bytes);
    if (png == null) throw const ApiException('Failed to read or process the selected image');
    return _upload(png, '$folder/${_uuid.v4()}.png', 'image/png');
  }

  /// Uploads [uid]'s profile photo to `profiles/<uid>/<random>.jpg`. Storage policies only let
  /// a user write inside their own folder; a fresh name per upload busts image caches.
  Future<String> uploadProfilePhoto(Uint8List bytes, String uid) async {
    final jpeg = await ImageProcessing.compressPhoto(bytes);
    if (jpeg == null) throw const ApiException('Failed to read or process the selected image');
    return _upload(jpeg, '${StorageFolders.profiles}/$uid/${_uuid.v4()}.jpg', 'image/jpeg');
  }

  /// Best-effort removal of a file by its public URL; failures are ignored (an orphan is harmless).
  Future<void> deleteByPublicUrl(String? publicUrl) async {
    if (publicUrl == null || !publicUrl.startsWith(_publicPrefix)) return;
    final path = publicUrl.substring(_publicPrefix.length);
    try {
      await _client.send('DELETE', 'storage/v1/object/$kStorageBucket/$path');
    } catch (_) {}
  }

  Future<String> _upload(Uint8List bytes, String path, String contentType) async {
    await _client.send('POST', 'storage/v1/object/$kStorageBucket/$path',
        bytes: bytes, contentType: contentType, headers: {'x-upsert': 'true'});
    return '$_publicPrefix$path';
  }
}
