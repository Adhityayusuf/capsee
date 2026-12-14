import 'dart:io';

import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';

/// Pengganti galeri Android untuk test scan.
///
/// Galeri/photo picker berbeda di tiap merek HP, sehingga sulit diotomasi
/// dengan stabil. Yang diuji di sini adalah alur Capsee setelah foto dipilih
/// (crop, validasi kualitas, inferensi model, hasil, simpan), jadi pemilihan
/// foto diganti dengan file uji yang sudah dikirim ke HP oleh runner.
class FakeGalleryPicker extends ImagePickerPlatform {
  FakeGalleryPicker(this.path);

  final String path;

  static ImagePickerPlatform? _asli;

  /// Pasang pengganti. Dipanggil setelah aplikasi menyala agar tidak
  /// tertimpa registrasi plugin bawaan.
  static void pasang(String path) {
    if (!File(path).existsSync()) {
      throw StateError('Gambar uji tidak ada di HP: $path');
    }
    _asli ??= ImagePickerPlatform.instance;
    ImagePickerPlatform.instance = FakeGalleryPicker(path);
  }

  static void lepas() {
    final asli = _asli;
    if (asli != null) ImagePickerPlatform.instance = asli;
    _asli = null;
  }

  @override
  Future<XFile?> getImageFromSource({
    required ImageSource source,
    ImagePickerOptions options = const ImagePickerOptions(),
  }) async => XFile(path);
}
