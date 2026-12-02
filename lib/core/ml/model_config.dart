/// Konfigurasi model TFLite CAPSEE.
///
/// Semua path asset, dimensi input, label kelas, dan threshold dapat
/// disesuaikan di sini tanpa mengubah logika inference.
class ModelConfig {
  ModelConfig._();

  // ──────────────────────────────────────────────────────────────────────────
  // Model Deteksi Daun – YOLOv5n
  // ──────────────────────────────────────────────────────────────────────────

  /// Path asset model daun (YOLOv5n).
  static const String leafModelPath = 'assets/models/yolov5n-daun.tflite';

  /// Ukuran input citra model daun [H, W].
  static const int leafInputSize = 320;

  /// Label kelas output model daun (urutan sesuai training YOLOv5n).
  static const List<String> leafLabels = [
    'Bacterial Spot',       // 0
    'Cercospora',           // 1
    'Healthy Leaf',         // 2
    'Leaf Curl',            // 3
    'Nutrition Deficiency', // 4
    'White Spot',           // 5
  ];

  /// Jumlah kelas output model daun.
  static const int leafNumClasses = 6;

  /// Threshold confidence deteksi daun (objectness * class conf).
  static double leafConfidenceThreshold = 0.60;

  /// Confidence minimal agar deteksi daun diproses (sebelum NMS).
  /// Deteksi di bawah 60% (0.60) ditolak karena dianggap bukan daun cabai.
  static double leafMinObjectConfidence = 0.60;

  // ──────────────────────────────────────────────────────────────────────────
  // Model Deteksi Buah – YOLOv5n
  // ──────────────────────────────────────────────────────────────────────────

  /// Path asset model buah (YOLOv5n).
  static const String fruitModelPath = 'assets/models/yolov5n.tflite';

  /// Ukuran input citra model buah [H, W].
  static const int fruitInputSize = 320;

  /// Label kelas output model buah (urutan sesuai training).
  static const List<String> fruitLabels = [
    'Anthracnose',   // 0
    'Fruit Fly',     // 1
    'Fruit Rot',     // 2
    'Healthy Fruit', // 3
  ];

  /// Jumlah kelas output model buah.
  static const int fruitNumClasses = 4;

  /// Jumlah anchor output YOLOv5n (shape [1, 6300, 5 + numClasses]).
  static const int yoloAnchors = 6300;

  /// Threshold confidence deteksi buah (objectness * class conf).
  static double fruitConfidenceThreshold = 0.60;

  /// Threshold IoU untuk Non-Maximum Suppression.
  static double nmsIouThreshold = 0.45;

  /// Confidence minimal agar deteksi buah diproses (sebelum NMS).
  /// Deteksi di bawah 60% (0.60) ditolak karena dianggap bukan buah cabai.
  static double fruitMinObjectConfidence = 0.60;

  // ──────────────────────────────────────────────────────────────────────────
  // Validasi kualitas gambar
  // ──────────────────────────────────────────────────────────────────────────

  /// Resolusi minimum yang dapat diterima (piksel, sisi terpendek).
  static const int minImageDimension = 100;

  /// Threshold kegelapan (mean piksel 0–255). Di bawah ini = terlalu gelap.
  static const double minBrightness = 20.0;

  /// Threshold kecerahan berlebih. Di atas ini = terlalu terang / overexposed.
  static const double maxBrightness = 240.0;

  /// Threshold Laplacian variance untuk blur. Di bawah ini = gambar buram.
  static const double minBlurVariance = 50.0;

  // ──────────────────────────────────────────────────────────────────────────
  // Gerbang plausibilitas objek (EKSPERIMENTAL)
  // ──────────────────────────────────────────────────────────────────────────

  /// Aktifkan gerbang heuristik: tolak gambar bila confidence tertinggi
  /// model utama berada di bawah [chiliPlausibilityMinConfidence].
  ///
  /// Ini BUKAN model validasi objek cabai. Belum ada model khusus
  /// cabai/bukan-cabai di project, sehingga gerbang ini sengaja
  /// dinonaktifkan secara default agar tidak menolak gambar valid.
  /// Aktifkan hanya setelah diuji dengan data nyata.
  static bool chiliPlausibilityGateEnabled = false;

  /// Confidence minimum agar gambar dianggap masih plausibel sebagai cabai.
  static double chiliPlausibilityMinConfidence = 0.20;
}
