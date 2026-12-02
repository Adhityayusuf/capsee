import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../core/ml/inference_result.dart';
import '../../core/ml/model_config.dart';
import 'yolo_scan_result_view.dart';

/// Halaman hasil inferensi model deteksi buah (YOLOv5n).
class ScanBuahResultScreen extends StatelessWidget {
  final Uint8List imageBytes;
  final FruitInferenceResult result;
  final double imageWidth;
  final double imageHeight;
  final VoidCallback onScanUlang;
  final Future<bool> Function() onSimpan;

  const ScanBuahResultScreen({
    super.key,
    required this.imageBytes,
    required this.result,
    required this.imageWidth,
    required this.imageHeight,
    required this.onScanUlang,
    required this.onSimpan,
  });

  @override
  Widget build(BuildContext context) {
    return YoloScanResultView(
      screenTitle: 'Hasil Scan Buah',
      plantPartLabel: 'buah cabai',
      diagnosisPlantName: 'Tanaman Cabai (Buah)',
      modelDisplayName: 'YOLOv5n (Deteksi Buah)',
      availableLabels: ModelConfig.fruitLabels,
      inputSize: ModelConfig.fruitInputSize,
      confidenceThreshold: ModelConfig.fruitConfidenceThreshold,
      imageBytes: imageBytes,
      result: result,
      imageWidth: imageWidth,
      imageHeight: imageHeight,
      onScanUlang: onScanUlang,
      onSimpan: onSimpan,
    );
  }
}
