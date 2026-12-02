import 'dart:typed_data';
import 'inference_result.dart';
import 'model_config.dart';
import 'model_loader.dart';
import 'yolo_detector.dart';

/// Menjalankan inferensi model deteksi buah (YOLOv5n).
///
/// Output tensor YOLOv5n: [1, 6300, 9]
/// Format setiap baris: [cx, cy, w, h, obj_conf, cls0, cls1, cls2, cls3]
/// Semua nilai dalam rentang 0–1 (relatif terhadap input 320×320).
class FruitDetector {
  final YoloDetector _yolo = YoloDetector(
    getInterpreter: ModelLoader.getFruitInterpreter,
    inputSize: ModelConfig.fruitInputSize,
    numClasses: ModelConfig.fruitNumClasses,
    labels: ModelConfig.fruitLabels,
    minObjectConfidence: ModelConfig.fruitMinObjectConfidence,
    confidenceThreshold: ModelConfig.fruitConfidenceThreshold,
  );

  /// Jalankan inferensi model buah.
  ///
  /// Throws [Exception] jika model gagal dimuat atau terjadi error.
  Future<FruitInferenceResult> detect(Uint8List imageBytes) =>
      _yolo.detect(imageBytes);
}
