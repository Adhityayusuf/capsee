import 'dart:typed_data';
import 'inference_result.dart';
import 'model_config.dart';
import 'model_loader.dart';
import 'yolo_detector.dart';

/// Menjalankan inferensi model deteksi daun (YOLOv5n).
///
/// Output tensor YOLOv5n: [1, 6300, 11]
/// Format setiap baris: [cx, cy, w, h, obj_conf, cls0..cls5]
/// Semua nilai dalam rentang 0–1 (relatif terhadap input 320×320).
class LeafDetector {
  final YoloDetector _yolo = YoloDetector(
    getInterpreter: ModelLoader.getLeafInterpreter,
    inputSize: ModelConfig.leafInputSize,
    numClasses: ModelConfig.leafNumClasses,
    labels: ModelConfig.leafLabels,
    minObjectConfidence: ModelConfig.leafMinObjectConfidence,
    confidenceThreshold: ModelConfig.leafConfidenceThreshold,
  );

  /// Jalankan inferensi model daun.
  ///
  /// Throws [Exception] jika model gagal dimuat atau terjadi error.
  Future<LeafInferenceResult> detect(Uint8List imageBytes) =>
      _yolo.detect(imageBytes);
}
