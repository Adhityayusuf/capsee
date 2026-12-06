import 'inference_result.dart';

/// Implementasi Non-Maximum Suppression untuk output YOLOv5.
///
/// Menghilangkan bounding box duplikat yang mendeteksi objek yang sama
/// berdasarkan IoU (Intersection over Union) threshold.
class NonMaxSuppression {
  const NonMaxSuppression();

  /// Jalankan NMS pada list [detections].
  ///
  /// [iouThreshold]: IoU di atas ini dianggap duplikat (default 0.45).
  List<YoloDetection> run(
    List<YoloDetection> detections, {
    double iouThreshold = 0.45,
  }) {
    if (detections.isEmpty) return const [];

    // Urutkan berdasarkan confidence (tertinggi dulu)
    final sorted = List<YoloDetection>.from(detections)
      ..sort((a, b) => b.confidence.compareTo(a.confidence));

    final kept = <YoloDetection>[];

    for (final candidate in sorted) {
      bool shouldKeep = true;
      for (final kept_ in kept) {
        final iou = _iou(candidate.boundingBox, kept_.boundingBox);
        if (iou <= iouThreshold) continue;

        // NMS per kelas: dua objek berbeda yang berdekatan tetap dipertahankan.
        if (candidate.classIndex == kept_.classIndex) {
          shouldKeep = false;
          break;
        }

        // Kotak yang hampir identik tetapi beda kelas adalah duplikat
        // (model ragu antar kelas). Simpan yang confidence-nya lebih tinggi.
        if (iou >= 0.80) {
          shouldKeep = false;
          break;
        }
      }
      if (shouldKeep) kept.add(candidate);
    }

    return kept;
  }

  /// Hitung IoU (Intersection over Union) dua bounding box.
  double _iou(BoxRect a, BoxRect b) {
    final interLeft = a.left > b.left ? a.left : b.left;
    final interTop = a.top > b.top ? a.top : b.top;
    final interRight = a.right < b.right ? a.right : b.right;
    final interBottom = a.bottom < b.bottom ? a.bottom : b.bottom;

    final interW = interRight - interLeft;
    final interH = interBottom - interTop;

    if (interW <= 0 || interH <= 0) return 0.0;

    final interArea = interW * interH;
    final areaA = a.width * a.height;
    final areaB = b.width * b.height;
    final unionArea = areaA + areaB - interArea;

    return unionArea <= 0 ? 0.0 : (interArea / unionArea).clamp(0.0, 1.0);
  }
}
