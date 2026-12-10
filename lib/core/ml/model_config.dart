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
    'Bacterial Spot', // 0
    'Cercospora', // 1
    'Healthy Leaf', // 2
    'Leaf Curl', // 3
    'Nutrition Deficiency', // 4
    'White Spot', // 5
  ];

  /// Jumlah kelas output model daun.
  static const int leafNumClasses = 6;

  /// Threshold confidence "tinggi" untuk deteksi daun (objectness * class conf).
  /// Deteksi di bawah nilai ini tetap ditampilkan, tetapi diberi tanda ⚠.
  static double leafConfidenceThreshold = 0.50;

  /// Confidence minimal objectness agar kandidat daun diproses (sebelum NMS).
  /// Sengaja rendah; ambang total dipisah di [minDetectionConfidence].
  static double leafMinObjectConfidence = 0.25;

  // ──────────────────────────────────────────────────────────────────────────
  // Model Deteksi Buah – YOLOv5n
  // ──────────────────────────────────────────────────────────────────────────

  /// Path asset model buah (YOLOv5n).
  static const String fruitModelPath = 'assets/models/yolov5n.tflite';

  /// Ukuran input citra model buah [H, W].
  static const int fruitInputSize = 320;

  /// Label kelas output model buah (urutan sesuai training).
  static const List<String> fruitLabels = [
    'Anthracnose', // 0
    'Fruit Fly', // 1
    'Fruit Rot', // 2
    'Healthy Fruit', // 3
  ];

  /// Jumlah kelas output model buah.
  static const int fruitNumClasses = 4;

  /// Jumlah anchor output YOLOv5n (shape [1, 6300, 5 + numClasses]).
  static const int yoloAnchors = 6300;

  /// Threshold confidence "tinggi" untuk deteksi buah (objectness * class conf).
  /// Deteksi di bawah nilai ini tetap ditampilkan, tetapi diberi tanda ⚠.
  static double fruitConfidenceThreshold = 0.50;

  /// Threshold IoU NMS dinaikkan agar objek sekelas yang berdekatan
  /// tetap dipertahankan saat memindai beberapa objek cabai sekaligus.
  static double nmsIouThreshold = 0.55;

  /// Confidence minimal objectness agar kandidat buah diproses (sebelum NMS).
  /// Sengaja rendah; ambang total dipisah di [minDetectionConfidence].
  static double fruitMinObjectConfidence = 0.25;

  // ──────────────────────────────────────────────────────────────────────────
  // Ambang keputusan
  // ──────────────────────────────────────────────────────────────────────────

  /// Confidence total minimal (objectness × class) agar sebuah deteksi
  /// ditampilkan. Diturunkan agar beberapa objek cabai yang berdekatan
  /// tetap terdeteksi meski confidence masing-masing sedikit lebih rendah.
  static const double minDetectionConfidence = 0.20;

  /// Confidence minimal agar auto-deteksi bagian tanaman memilih sebuah model.
  ///
  /// Diturunkan untuk pemindaian dengan beberapa objek cabai yang berdekatan,
  /// agar model tetap dipilih ketika confidence hasil deteksi sedikit tersebar.
  static const double autoDetectMinConfidence = 0.25;

  /// Confidence minimal agar sebuah penyakit dianggap diagnosis utama.
  /// Deteksi penyakit di bawah ambang ini hanya ditampilkan sebagai saran.
  static const double diagnosisConfidenceThreshold = 0.40;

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
