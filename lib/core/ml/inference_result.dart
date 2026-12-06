/// Data class satu deteksi objek dari model YOLOv5n (daun maupun buah).
class YoloDetection {
  /// Label kelas terdeteksi.
  final String className;

  /// Indeks kelas.
  final int classIndex;

  /// Confidence total (objectness * class confidence).
  final double confidence;

  /// Confidence dalam persen (0–100).
  double get confidencePercent => confidence * 100;

  /// Bounding box dalam koordinat piksel gambar asli: [left, top, right, bottom].
  final BoxRect boundingBox;

  /// True jika objek sehat.
  bool get isHealthy => className.toLowerCase().contains('healthy');

  /// True jika confidence memenuhi threshold.
  final bool isHighConfidence;

  const YoloDetection({
    required this.className,
    required this.classIndex,
    required this.confidence,
    required this.boundingBox,
    required this.isHighConfidence,
  });

  @override
  String toString() =>
      'YoloDetection(class=$className, conf=${(confidence * 100).toStringAsFixed(1)}%, box=$boundingBox)';
}

/// Alias untuk deteksi daun (YOLOv5n).
typedef LeafDetection = YoloDetection;

/// Alias untuk deteksi buah (YOLOv5n).
typedef FruitDetection = YoloDetection;

/// Bounding box sederhana dalam koordinat piksel.
///
/// Namanya sengaja bukan `Rect` agar tidak bentrok dengan `Rect` dari
/// `dart:ui` yang dipakai painter Flutter.
class BoxRect {
  final double left;
  final double top;
  final double right;
  final double bottom;

  const BoxRect(this.left, this.top, this.right, this.bottom);

  double get width => right - left;
  double get height => bottom - top;
  double get centerX => (left + right) / 2;
  double get centerY => (top + bottom) / 2;

  @override
  String toString() =>
      'BoxRect(l=${left.toStringAsFixed(1)}, t=${top.toStringAsFixed(1)}, r=${right.toStringAsFixed(1)}, b=${bottom.toStringAsFixed(1)})';
}

/// Hasil inferensi model deteksi objek YOLOv5n (daun maupun buah).
class YoloInferenceResult {
  /// Daftar deteksi setelah NMS.
  final List<YoloDetection> detections;

  /// Lebar gambar asli (setelah orientasi EXIF diterapkan).
  final double imageWidth;

  /// Tinggi gambar asli (setelah orientasi EXIF diterapkan).
  final double imageHeight;

  /// True jika tidak ada deteksi sama sekali setelah NMS.
  bool get isEmpty => detections.isEmpty;

  /// True jika semua deteksi sehat (tidak ada penyakit terdeteksi).
  ///
  /// Deteksi penyakit berconfidence rendah tetap dianggap temuan agar
  /// rekomendasi penanganan tidak hilang; UI menandainya "Perlu Cek".
  bool get isHealthy =>
      detections.isNotEmpty && detections.every((d) => d.isHealthy);

  /// True jika semua deteksi berkeyakinan tinggi.
  bool get allHighConfidence =>
      detections.isNotEmpty && detections.every((d) => d.isHighConfidence);

  /// True jika ada deteksi berkeyakinan rendah.
  bool get hasLowConfidence =>
      detections.any((d) => !d.isHighConfidence);

  /// Deteksi dengan confidence tertinggi, atau null bila kosong.
  YoloDetection? get topDetection => detections.isEmpty
      ? null
      : detections.reduce((a, b) => a.confidence >= b.confidence ? a : b);

  /// Jumlah deteksi per kelas.
  Map<String, int> get countByClass {
    final map = <String, int>{};
    for (final d in detections) {
      map[d.className] = (map[d.className] ?? 0) + 1;
    }
    return map;
  }

  const YoloInferenceResult({
    required this.detections,
    this.imageWidth = 0,
    this.imageHeight = 0,
  });

  @override
  String toString() => 'YoloResult(${detections.length} detections)';
}

/// Alias untuk hasil inferensi model daun (YOLOv5n).
typedef LeafInferenceResult = YoloInferenceResult;

/// Alias untuk hasil inferensi model buah (YOLOv5n).
typedef FruitInferenceResult = YoloInferenceResult;

/// Enum status validasi dan inference untuk UI.
enum ScanStatus {
  /// Belum ada gambar.
  idle,

  /// Sedang memvalidasi kualitas gambar.
  validatingImage,

  /// Gambar tidak memenuhi kualitas teknis.
  imageTechnicallyInvalid,

  /// Sedang memvalidasi apakah objek cabai.
  validatingObject,

  /// Objek bukan cabai (atau validasi gagal/tidak tersedia).
  invalidObject,

  /// Sedang menjalankan inference model utama.
  inferring,

  /// Inference berhasil dengan confidence tinggi.
  resultHighConfidence,

  /// Inference berhasil tetapi confidence rendah.
  resultLowConfidence,

  /// Inference selesai tetapi tidak ada deteksi.
  noDetection,

  /// Error tidak terduga saat inference.
  error,
}

/// Status validasi kualitas gambar.
class ImageValidationResult {
  final bool isValid;
  final String? reason;

  const ImageValidationResult.valid() : isValid = true, reason = null;
  const ImageValidationResult.invalid(String this.reason) : isValid = false;
}
