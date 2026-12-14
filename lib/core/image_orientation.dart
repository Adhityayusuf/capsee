import 'dart:isolate';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Menerapkan orientasi EXIF ke piksel gambar sehingga pratinjau lokal dan
/// hasil unggahan ke server selalu tegak sesuai aslinya.
Future<Uint8List> normalizeImageOrientation(Uint8List bytes) {
  return Isolate.run(() => normalizeImageOrientationSync(bytes));
}

/// Versi sinkron dari [normalizeImageOrientation] untuk dijalankan di isolate.
Uint8List normalizeImageOrientationSync(Uint8List bytes) {
  final jpgExif = img.decodeJpgExif(bytes);
  if (jpgExif != null) {
    final orientation = jpgExif.imageIfd.orientation;
    if (!jpgExif.imageIfd.hasOrientation ||
        orientation == null ||
        orientation == 1) {
      return bytes;
    }

    final decoded = img.decodeImage(bytes);
    if (decoded == null) return bytes;

    final baked = img.bakeOrientation(decoded);
    baked.exif = img.ExifData();
    return Uint8List.fromList(img.encodeJpg(baked, quality: 90));
  }

  final decoded = img.decodeImage(bytes);
  if (decoded == null) return bytes;

  final orientation = decoded.exif.imageIfd.orientation;
  if (!decoded.exif.imageIfd.hasOrientation ||
      orientation == null ||
      orientation == 1) {
    return bytes;
  }

  final baked = img.bakeOrientation(decoded);
  baked.exif = img.ExifData();
  return Uint8List.fromList(img.encodeJpg(baked, quality: 90));
}
