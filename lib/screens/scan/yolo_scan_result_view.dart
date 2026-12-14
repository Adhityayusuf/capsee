import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../core/app_text.dart';
import '../../core/app_theme.dart';
import '../../core/ml/disease_data.dart';
import '../../core/ml/inference_result.dart';
import '../../models/treatment_recommendation.dart';
import '../../widgets/popup_notifikasi.dart';
import '../../widgets/ui_kit.dart';
import 'treatment_recommendation_screen.dart';

/// Tampilan hasil inferensi bersama untuk model deteksi YOLOv5n (daun & buah).
///
/// Menampilkan:
/// - Gambar dengan bounding box overlay.
/// - Ringkasan jumlah deteksi.
/// - Peringatan saat tidak ada deteksi.
/// - Daftar deteksi berdasarkan kelas sehat atau penyakit.
/// - Deskripsi penyakit dari database & tombol rekomendasi penanganan.
/// - Jumlah deteksi per kelas.
class YoloScanResultView extends StatefulWidget {
  final String screenTitle;
  final String plantPartLabel;
  final String diagnosisPlantName;
  final double confidenceThreshold;

  final Uint8List imageBytes;
  final YoloInferenceResult result;
  final double? imageWidth;
  final double? imageHeight;
  final VoidCallback onScanUlang;
  final Future<bool> Function() onSimpan;

  const YoloScanResultView({
    super.key,
    required this.screenTitle,
    required this.plantPartLabel,
    required this.diagnosisPlantName,
    required this.confidenceThreshold,
    required this.imageBytes,
    required this.result,
    this.imageWidth,
    this.imageHeight,
    required this.onScanUlang,
    required this.onSimpan,
  });

  @override
  State<YoloScanResultView> createState() => _YoloScanResultViewState();
}

class _YoloScanResultViewState extends State<YoloScanResultView> {
  bool _isSaving = false;
  bool _isSaved = false;
  bool _allowPop = false;

  double get _origWidth => widget.imageWidth ?? widget.result.imageWidth;
  double get _origHeight => widget.imageHeight ?? widget.result.imageHeight;

  Future<bool> _simpan() async {
    if (_isSaved) {
      await showInfoPopup(context, 'Data hasil scan ini sudah tersimpan.');
      return true;
    }
    if (_isSaving) return false;

    setState(() => _isSaving = true);
    try {
      final saved = await widget.onSimpan();
      if (!mounted || !saved) return false;
      setState(() => _isSaved = true);
      await showSuccessPopup(context, 'Hasil scan disimpan ke riwayat.');
      return true;
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _keluar({VoidCallback? setelahKeluar}) async {
    if (_isSaving) return;
    if (_isSaved) {
      _allowPop = true;
      Navigator.of(context).pop();
      setelahKeluar?.call();
      return;
    }

    final pilihan = await showDialog<_PilihanKeluarScan>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Simpan hasil scan?'),
        content: const Text(
          'Hasil scan belum tersimpan. Simpan ke riwayat sebelum keluar?',
        ),
        actions: [
          TextButton(
            onPressed: () =>
                Navigator.pop(dialogContext, _PilihanKeluarScan.batal),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () =>
                Navigator.pop(dialogContext, _PilihanKeluarScan.buang),
            child: const Text('Jangan Simpan'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogContext, _PilihanKeluarScan.simpan),
            child: const Text('Simpan'),
          ),
        ],
      ),
    );

    if (!mounted || pilihan == null || pilihan == _PilihanKeluarScan.batal) {
      return;
    }
    if (pilihan == _PilihanKeluarScan.simpan && !await _simpan()) return;
    if (!mounted) return;

    _allowPop = true;
    Navigator.of(context).pop();
    setelahKeluar?.call();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return PopScope(
      canPop: _isSaved || _allowPop,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_keluar());
      },
      child: Scaffold(
        backgroundColor: p.background,
        appBar: AppBar(
          backgroundColor: p.surface,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          leading: IconButton(
            icon: Icon(Icons.arrow_back_rounded, color: p.title),
            onPressed: _keluar,
          ),
          title: Text(widget.screenTitle, style: AppText.headline(context)),
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpace.page,
            AppSpace.gapMd,
            AppSpace.page,
            32,
          ),
          children: [
            _buildImageWithBoxes(context, p),
            const SizedBox(height: AppSpace.gapMd),
            _buildSummaryCard(context, p),
            if (widget.result.isEmpty) ...[
              const SizedBox(height: AppSpace.gapMd),
              _buildNoDetectionCard(context, p),
            ] else ...[
              const SizedBox(height: AppSpace.gapMd),
              _buildDetectionList(context, p),
              if (!widget.result.isHealthy) ...[
                const SizedBox(height: AppSpace.gapMd),
                _buildTreatmentCard(context, p),
              ],
              const SizedBox(height: AppSpace.gapMd),
              _buildCountByClassCard(context, p),
            ],
            const SizedBox(height: AppSpace.gapLg),
            _buildActions(context, p),
          ],
        ),
      ),
    );
  }

  // ── Gambar dengan bounding box ────────────────────────────────────────────

  Widget _buildImageWithBoxes(BuildContext context, AppPalette p) {
    return CapseeCard(
      padding: EdgeInsets.zero,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppSpace.radiusCard),
        child: AspectRatio(
          aspectRatio: 4 / 3,
          child: LayoutBuilder(
            builder: (ctx, constraints) {
              final displayW = constraints.maxWidth;
              final displayH = constraints.maxHeight;
              return Stack(
                fit: StackFit.expand,
                children: [
                  Image.memory(widget.imageBytes, fit: BoxFit.contain),
                  if (widget.result.detections.isNotEmpty)
                    CustomPaint(
                      painter: _YoloBoundingBoxPainter(
                        detections: widget.result.detections,
                        origWidth: _origWidth,
                        origHeight: _origHeight,
                        displayWidth: displayW,
                        displayHeight: displayH,
                      ),
                    ),
                  Positioned(
                    top: 10,
                    left: 10,
                    child: StatusBadge(
                      label: widget.result.isEmpty
                          ? 'Tidak Terdeteksi'
                          : '${widget.result.detections.length} Deteksi',
                      kind: widget.result.isEmpty
                          ? BadgeKind.warning
                          : BadgeKind.success,
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  // ── Ringkasan hasil ───────────────────────────────────────────────────────

  Widget _buildSummaryCard(BuildContext context, AppPalette p) {
    final totalDetections = widget.result.detections.length;

    return CapseeCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                widget.result.isEmpty
                    ? Icons.search_off_rounded
                    : Icons.document_scanner_rounded,
                color: widget.result.isEmpty ? p.error : p.accent,
                size: 22,
              ),
              const SizedBox(width: 8),
              Text('Ringkasan Deteksi', style: AppText.subtitle(context)),
            ],
          ),
          const SizedBox(height: AppSpace.gapMd),
          _summaryMetric(
            context,
            p,
            label: 'Total Deteksi',
            value: '$totalDetections',
            color: p.accent,
            icon: Icons.layers_rounded,
          ),
        ],
      ),
    );
  }

  Widget _summaryMetric(
    BuildContext context,
    AppPalette p, {
    required String label,
    required String value,
    required Color color,
    required IconData icon,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .10),
        borderRadius: BorderRadius.circular(AppSpace.radiusTile),
      ),
      child: Column(
        children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(height: 4),
          Text(value, style: AppText.title(context, color: color)),
          Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 2,
            style: AppText.micro(context),
          ),
        ],
      ),
    );
  }

  // ── Tidak ada deteksi ─────────────────────────────────────────────────────

  Widget _buildNoDetectionCard(BuildContext context, AppPalette p) {
    return Container(
      padding: const EdgeInsets.all(AppSpace.card),
      decoration: BoxDecoration(
        color: p.error.withValues(alpha: .08),
        borderRadius: BorderRadius.circular(AppSpace.radiusCard),
        border: Border.all(color: p.error.withValues(alpha: .25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.search_off_rounded, color: p.error, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Belum ditemukan objek ${widget.plantPartLabel} yang dapat dikenali. '
              'Silakan ambil gambar ulang dengan fokus yang lebih jelas '
              'pada ${widget.plantPartLabel}.',
              style: AppText.body(context, color: p.error),
            ),
          ),
        ],
      ),
    );
  }

  // ── Daftar deteksi ────────────────────────────────────────────────────────

  Widget _buildDetectionList(BuildContext context, AppPalette p) {
    return CapseeCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(
            icon: Icons.list_alt_rounded,
            title: 'Daftar Deteksi',
            subtitle: '${widget.result.detections.length} objek terdeteksi',
          ),
          const SizedBox(height: AppSpace.gapMd),
          for (int i = 0; i < widget.result.detections.length; i++)
            _detectionItem(context, p, i + 1, widget.result.detections[i]),
        ],
      ),
    );
  }

  Widget _detectionItem(
    BuildContext context,
    AppPalette p,
    int index,
    YoloDetection detection,
  ) {
    final isHealthy = detection.isHealthy;
    final accentColor = isHealthy ? p.accent : p.error;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(AppSpace.tile),
      decoration: BoxDecoration(
        color: p.surfaceAlt,
        borderRadius: BorderRadius.circular(AppSpace.radiusTile),
      ),
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: .15),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Center(
              child: Text(
                '$index',
                style: AppText.caption(
                  context,
                  color: accentColor,
                ).copyWith(fontWeight: FontWeight.w800),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(detection.className, style: AppText.subtitle(context)),
              ],
            ),
          ),
          StatusBadge(
            label: isHealthy ? 'Sehat' : 'Penyakit',
            kind: isHealthy ? BadgeKind.success : BadgeKind.error,
          ),
        ],
      ),
    );
  }

  // ── Jumlah per kelas ──────────────────────────────────────────────────────

  Widget _buildCountByClassCard(BuildContext context, AppPalette p) {
    final counts = widget.result.countByClass;
    return CapseeCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeader(
            icon: Icons.bar_chart_rounded,
            title: 'Jumlah Deteksi per Kelas',
          ),
          const SizedBox(height: AppSpace.gapMd),
          for (final entry in counts.entries) ...[
            _classCountRow(context, p, entry.key, entry.value),
            const SizedBox(height: 6),
          ],
        ],
      ),
    );
  }

  Widget _classCountRow(
    BuildContext context,
    AppPalette p,
    String className,
    int count,
  ) {
    final isHealthy = className.toLowerCase().contains('healthy');
    return Row(
      children: [
        Icon(
          isHealthy ? Icons.check_circle_rounded : Icons.circle,
          size: 14,
          color: isHealthy ? p.accent : p.error,
        ),
        const SizedBox(width: 8),
        Expanded(child: Text(className, style: AppText.body(context))),
        StatusBadge(
          label: '$count objek',
          kind: isHealthy ? BadgeKind.success : BadgeKind.error,
        ),
      ],
    );
  }

  // ── Deskripsi Penyakit & Tombol Rekomendasi Penanganan (dari Database) ───

  Widget _buildTreatmentCard(BuildContext context, AppPalette p) {
    final diseaseClasses = widget.result.detections
        .map((d) => d.className)
        .where((name) => !name.toLowerCase().contains('healthy'))
        .toSet()
        .toList();

    if (diseaseClasses.isEmpty) return const SizedBox.shrink();

    return Column(
      children: [
        for (final cls in diseaseClasses) ...[
          FutureBuilder<DiseaseInfo?>(
            future: fetchDiseaseInfo(cls),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return CapseeCard(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpace.card),
                    child: Row(
                      children: [
                        const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Memuat data penyakit $cls...',
                            style: AppText.caption(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }

              final info = snapshot.data;
              if (info == null) return const SizedBox.shrink();

              final nama = info.name;
              final namaLatin = info.latinName ?? '';
              final deskripsi = info.description;
              final penanganan = info.treatment;

              return CapseeCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SectionHeader(
                      icon: Icons.description_outlined,
                      title: 'Deskripsi Penyakit',
                      subtitle: nama,
                    ),
                    const SizedBox(height: AppSpace.gapMd),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(AppSpace.tile),
                      decoration: BoxDecoration(
                        color: p.error.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(
                          AppSpace.radiusTile,
                        ),
                        border: Border.all(
                          color: p.error.withValues(alpha: 0.2),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            nama,
                            style: AppText.subtitle(context, color: p.error),
                          ),
                          if (namaLatin.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              namaLatin,
                              style: AppText.caption(context).copyWith(
                                fontStyle: FontStyle.italic,
                                color: p.subtitle,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (deskripsi.isNotEmpty) ...[
                      const SizedBox(height: AppSpace.gapMd),
                      Text(
                        'Ciri-Ciri Gejala:',
                        style: AppText.caption(
                          context,
                        ).copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 6),
                      Text(deskripsi, style: AppText.body(context)),
                    ],
                    const SizedBox(height: AppSpace.gapMd),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: p.primary,
                          foregroundColor: p.onPrimary,
                        ),
                        onPressed: () {
                          final topConf = widget.result.detections.isNotEmpty
                              ? (widget.result.detections
                                            .map((d) => d.confidence)
                                            .reduce(math.max) *
                                        100)
                                    .toInt()
                              : 85;
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => TreatmentRecommendationScreen(
                                diagnosis: DiagnosisSummary(
                                  diagnosisId:
                                      '#CPS-${DateTime.now().millisecondsSinceEpoch % 10000}',
                                  plantName: widget.diagnosisPlantName,
                                  statusLabel: 'Penyakit Terdeteksi',
                                  diseaseName: nama,
                                  latinName: namaLatin,
                                  dateTime: 'Hari ini',
                                  severityLabel: 'Perlu Penanganan',
                                  severityProgress: 0.65,
                                  aiAccuracyPercent: topConf,
                                ),
                                treatmentText: penanganan,
                                descriptionText: deskripsi,
                                treatments: info.treatments,
                                descriptionPoints: info.descriptionPoints,
                                actionSteps: info.actionSteps,
                              ),
                            ),
                          );
                        },
                        icon: const Icon(
                          Icons.medical_services_outlined,
                          size: 20,
                        ),
                        label: const Text('Rekomendasi Penanganan'),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: AppSpace.gapSm),
        ],
      ],
    );
  }

  // ── Tombol aksi ───────────────────────────────────────────────────────────

  Widget _buildActions(BuildContext context, AppPalette p) {
    return Column(
      children: [
        SizedBox(
          width: double.infinity,
          height: 50,
          child: FilledButton(
            onPressed: _isSaving ? null : _simpan,
            child: _isSaving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(_isSaved ? 'Sudah Disimpan' : 'Simpan ke Riwayat'),
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          height: 50,
          child: OutlinedButton.icon(
            onPressed: () => _keluar(setelahKeluar: widget.onScanUlang),
            label: const Text('Scan Ulang'),
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          height: 50,
          child: OutlinedButton.icon(
            onPressed: _keluar,

            label: const Text('Kembali ke Lahan'),
          ),
        ),
      ],
    );
  }
}

enum _PilihanKeluarScan { batal, buang, simpan }

// ────────────────────────────────────────────────────────────────────────────
// Painter bounding box
// ────────────────────────────────────────────────────────────────────────────

class _YoloBoundingBoxPainter extends CustomPainter {
  final List<YoloDetection> detections;
  final double origWidth;
  final double origHeight;
  final double displayWidth;
  final double displayHeight;

  const _YoloBoundingBoxPainter({
    required this.detections,
    required this.origWidth,
    required this.origHeight,
    required this.displayWidth,
    required this.displayHeight,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (origWidth <= 0 || origHeight <= 0) return;

    // Hitung skala dan offset untuk mode BoxFit.contain
    final scaleX = displayWidth / origWidth;
    final scaleY = displayHeight / origHeight;
    final scale = scaleX < scaleY ? scaleX : scaleY;
    final offsetX = (displayWidth - origWidth * scale) / 2;
    final offsetY = (displayHeight - origHeight * scale) / 2;

    for (final detection in detections) {
      final box = detection.boundingBox;
      final isHealthy = detection.isHealthy;

      // Konversi ke koordinat display
      final left = box.left * scale + offsetX;
      final top = box.top * scale + offsetY;
      final right = box.right * scale + offsetX;
      final bottom = box.bottom * scale + offsetY;
      final rect = ui.Rect.fromLTRB(left, top, right, bottom);

      // Warna bounding box
      final color = isHealthy
          ? const Color(0xFF16A34A)
          : const Color(0xFFDC2626);

      // Gambar border box
      final boxPaint = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5;
      canvas.drawRect(rect, boxPaint);

      // Background label
      const labelPadH = 4.0;
      const labelPadV = 2.0;
      final label = detection.className;

      final tp = TextPainter(
        text: TextSpan(
          text: label,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 10,
            fontWeight: FontWeight.w700,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

      final labelRect = ui.Rect.fromLTWH(
        left,
        top - tp.height - labelPadV * 2,
        tp.width + labelPadH * 2,
        tp.height + labelPadV * 2,
      );

      final labelBg = Paint()..color = color;
      canvas.drawRect(labelRect, labelBg);
      tp.paint(canvas, Offset(left + labelPadH, top - tp.height - labelPadV));
    }
  }

  @override
  bool shouldRepaint(covariant _YoloBoundingBoxPainter old) =>
      old.detections != detections;
}
