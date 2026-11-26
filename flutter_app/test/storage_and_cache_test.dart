import 'dart:io';
import 'dart:typed_data';

import 'package:campusmate/core/constants.dart';
import 'package:campusmate/database/offline_cache.dart';
import 'package:campusmate/models/announcement.dart';
import 'package:campusmate/utils/image_processing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

void main() {
  group('ImageProcessing (port of SupabaseStorageLogoTest)', () {
    test('logo: white margins trimmed, padded square, artwork reaches the edge', () {
      // 300x200 white image with a 100x50 red block in the middle.
      final src = img.Image(width: 300, height: 200, numChannels: 4);
      img.fill(src, color: img.ColorRgba8(255, 255, 255, 255));
      img.fillRect(src, x1: 100, y1: 75, x2: 199, y2: 124, color: img.ColorRgba8(220, 0, 0, 255));
      final out = ImageProcessing.squareLogo(src, 512);
      expect(out.width, 512);
      expect(out.height, 512);
      // The longer side (width) of the trimmed artwork spans the canvas.
      expect(out.getPixel(2, 256).r, greaterThan(200));
      expect(out.getPixel(2, 256).g, lessThan(40));
      // Padding uses the logo's own (white) background.
      final corner = out.getPixel(0, 0);
      expect([corner.r, corner.g, corner.b], [255, 255, 255]);
    });

    test('logo: transparent background stays transparent', () {
      final src = img.Image(width: 100, height: 100, numChannels: 4);
      img.fillRect(src, x1: 30, y1: 45, x2: 69, y2: 54, color: img.ColorRgba8(0, 0, 255, 255)); // 40x10, wide
      final out = ImageProcessing.squareLogo(src, 64);
      expect(out.getPixel(0, 0).a, 0);
      expect(out.getPixel(32, 32).b, greaterThan(200));
    });

    test('photo: downscaled to the max dimension and re-encoded as JPEG', () {
      final big = img.Image(width: 3000, height: 1500);
      final bytes = Uint8List.fromList(img.encodePng(big));
      final jpeg = ImageProcessing.compressPhotoSync(bytes)!;
      final decoded = img.decodeJpg(jpeg)!;
      expect(decoded.width, kMaxImageDimension);
      expect(decoded.height, kMaxImageDimension ~/ 2);
    });

    test('photo: unreadable bytes give null', () {
      expect(ImageProcessing.compressPhotoSync(Uint8List.fromList([1, 2, 3])), isNull);
    });
  });

  group('OfflineCache', () {
    late Directory dir;
    final cache = OfflineCache.instance;

    setUpAll(() {
      dir = Directory.systemTemp.createTempSync('jhenora_cache_test');
      cache.useDirectory(dir);
    });

    tearDownAll(() => dir.deleteSync(recursive: true));

    Announcement a(String id, String status, String visibility, String? dept, int created) => Announcement(
        id: id, title: id, status: status, visibility: visibility, department: dept, createdAt: created);

    test('keeps approved posts only and scopes them by department', () async {
      await cache.clear();
      await cache.saveAnnouncements([
        a('gen', Status.approved, PostVisibility.general, 'EDUC', 1),
        a('bsit', Status.approved, PostVisibility.department, 'BSIT', 3),
        a('educ', Status.approved, PostVisibility.department, 'EDUC', 2),
        a('pending', Status.pending, PostVisibility.general, null, 4),
      ]);
      expect((await cache.loadAnnouncements('BSIT')).map((x) => x.id), ['bsit', 'gen']);
      expect((await cache.loadAnnouncements(null)).map((x) => x.id), ['gen']);
      expect((await cache.loadAnnouncements(null, everyDepartment: true)).length, 3);
    });

    test('an update to a non-approved status removes the saved copy', () async {
      final post = (await cache.findAnnouncement('bsit'))!;
      post.status = Status.rejected;
      await cache.updateAnnouncement(post);
      expect(await cache.findAnnouncement('bsit'), isNull);
    });

    test('clear empties everything', () async {
      await cache.clear();
      expect(await cache.loadAnnouncements(null, everyDepartment: true), isEmpty);
    });
  });
}
