import 'dart:typed_data';
import 'package:tflite_flutter/tflite_flutter.dart';
import 'image_preprocessor.dart';
import 'inference_result.dart';
import 'model_config.dart';
import 'non_max_suppression.dart';

/// Mesin inferensi generik untuk model deteksi objek YOLOv5n (daun & buah).
///
/// Output tensor YOLOv5n: [1, 6300, 5 + numClasses]
/// Format setiap baris: [cx, cy, w, h, obj_conf, cls0, cls1, ...]
/// Semua nilai dalam rentang 0–1 (relatif terhadap input letterboxed).
class YoloDetector {
  final Future<Interpreter> Function() getInterpreter;
  final int inputSize;
  final int numClasses;
  final List<String> labels;
  final double minObjectConfidence;
  final double minDetectionConfidence;
  final double confidenceThreshold;
  final int numAnchors;
  final double nmsIouThreshold;

  final _preprocessor = const ImagePreprocessor();
  final _nms = const NonMaxSuppression();

  YoloDetector({
    required this.getInterpreter,
    required this.inputSize,
    required this.numClasses,
    required this.labels,
    required this.minObjectConfidence,
    this.minDetectionConfidence = ModelConfig.minDetectionConfidence,
    required this.confidenceThreshold,
    this.numAnchors = ModelConfig.yoloAnchors,
    double? nmsIouThreshold,
  }) : nmsIouThreshold = nmsIouThreshold ?? ModelConfig.nmsIouThreshold;

  /// Jalankan inferensi YOLOv5n pada [imageBytes].
  Future<YoloInferenceResult> detect(Uint8List imageBytes) async {
    // 1. Letterbox preprocessing sesuai inputSize model
    final letterbox = LetterboxInfo();
    final input = _preprocessor.preprocessForYolo(
      imageBytes,
      letterbox,
      targetSize: inputSize,
    );

    // 2. Siapkan tensor input [1, inputSize, inputSize, 3]
    final inputTensor = input.reshape([1, inputSize, inputSize, 3]);

    // 3. Siapkan tensor output [1, numAnchors, 5 + numClasses]
    final numOutputFields = 5 + numClasses;
    final outputTensor = List.generate(
      1,
      (_) => List.generate(
        numAnchors,
        (_) => List<double>.filled(numOutputFields, 0.0),
      ),
    );

    // 4. Load interpreter dan jalankan inference
    final interpreter = await getInterpreter();
    interpreter.run(inputTensor, outputTensor);

    // 5. Decode output
    final rawDetections = _decodeOutput(
      outputTensor[0],
      letterbox,
    );

    // 6. Jalankan NMS
    final filtered = _nms.run(
      rawDetections,
      iouThreshold: nmsIouThreshold,
    );

    return YoloInferenceResult(
      detections: filtered,
      imageWidth: letterbox.origWidth,
      imageHeight: letterbox.origHeight,
    );
  }

  /// Decode output YOLO [6300, 5 + numClasses] menjadi list [YoloDetection].
  List<YoloDetection> _decodeOutput(
    List<List<double>> rawOutput,
    LetterboxInfo letterbox,
  ) {
    final detections = <YoloDetection>[];
    final minRowLength = 5 + numClasses;

    for (final row in rawOutput) {
      if (row.length < minRowLength) continue;

      final cx = row[0];
      final cy = row[1];
      final bw = row[2];
      final bh = row[3];
      final objConf = row[4];

      // Filter awal berdasarkan objectness
      if (objConf < minObjectConfidence) continue;

      // Ambil class scores [5 .. 5 + numClasses - 1]
      int topClassIdx = 0;
      double topClassConf = row[5];
      for (int c = 1; c < numClasses; c++) {
        final cs = row[5 + c];
        if (cs > topClassConf) {
          topClassConf = cs;
          topClassIdx = c;
        }
      }

      // Total confidence = objectness × class confidence.
      // Filter total memakai ambang terpisah yang lebih rendah dari
      // "confidence tinggi" agar deteksi valid tidak ikut terbuang.
      final totalConf = objConf * topClassConf;
      if (totalConf < minDetectionConfidence) continue;

      // Konversi ke koordinat piksel gambar asli
      final coords = letterbox.toOriginalCoords(cx, cy, bw, bh);
      final box = BoxRect(coords[0], coords[1], coords[2], coords[3]);

      // Filter box degeneratif
      if (box.width <= 0 || box.height <= 0) continue;

      final className =
          topClassIdx < labels.length ? labels[topClassIdx] : 'Unknown';

      detections.add(
        YoloDetection(
          className: className,
          classIndex: topClassIdx,
          confidence: totalConf,
          boundingBox: box,
          isHighConfidence: totalConf >= confidenceThreshold,
        ),
      );
    }

    return detections;
  }
}
