import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../core/ml/inference_result.dart';
import '../../core/ml/model_config.dart';
import 'yolo_scan_result_view.dart';

/// Halaman hasil inferensi model deteksi daun (YOLOv5n).
class ScanDaunResultScreen extends StatelessWidget {
  final Uint8List imageBytes;
  final LeafInferenceResult result;
  final double? imageWidth;
  final double? imageHeight;
  final VoidCallback onScanUlang;
  final Future<bool> Function() onSimpan;

  const ScanDaunResultScreen({
    super.key,
    required this.imageBytes,
    required this.result,
    this.imageWidth,
    this.imageHeight,
    required this.onScanUlang,
    required this.onSimpan,
  });

  @override
  Widget build(BuildContext context) {
    return YoloScanResultView(
      screenTitle: 'Hasil Scan Daun',
      plantPartLabel: 'daun cabai',
      diagnosisPlantName: 'Tanaman Cabai (Daun)',
      modelDisplayName: 'YOLOv5n (Deteksi Daun)',
      availableLabels: ModelConfig.leafLabels,
      inputSize: ModelConfig.leafInputSize,
      confidenceThreshold: ModelConfig.leafConfidenceThreshold,
      imageBytes: imageBytes,
      result: result,
      imageWidth: imageWidth,
      imageHeight: imageHeight,
      onScanUlang: onScanUlang,
      onSimpan: onSimpan,
    );
  }
}
