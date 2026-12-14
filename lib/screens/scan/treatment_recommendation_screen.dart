import 'package:flutter/material.dart';

import '../../core/app_theme.dart';
import '../../core/app_text.dart';
import '../../core/dashboard_style.dart';
import '../../models/treatment_recommendation.dart';
import '../../widgets/dashboard_header.dart';
import '../../widgets/ui_kit.dart';

/// Halaman rekomendasi penanganan.
///
/// Semua isi halaman ini diambil dari database (tabel `penanganan`,
/// `deskripsi`, dan `langkah_tindakan`) lewat parameter constructor —
/// tidak ada lagi data dummy di dalam file ini.
class TreatmentRecommendationScreen extends StatefulWidget {
  /// Ringkasan diagnosis. Opsional; bagian kartu diagnosa tidak ditampilkan
  /// jika null.
  final DiagnosisSummary? diagnosis;

  /// Fallback teks penanganan bila daftar poin kosong.
  final String? treatmentText;

  /// Fallback deskripsi/gejala bila daftar poin kosong.
  final String? descriptionText;

  /// Poin penanganan dari tabel `penanganan` (per langkah).
  final List<TreatmentPoint> treatments;

  /// Poin deskripsi/gejala dari tabel `deskripsi`.
  final List<DescriptionPoint> descriptionPoints;

  /// Langkah tindakan dari tabel `langkah_tindakan`.
  final List<ActionStep> actionSteps;

  const TreatmentRecommendationScreen({
    super.key,
    this.diagnosis,
    this.treatmentText,
    this.descriptionText,
    this.treatments = const [],
    this.descriptionPoints = const [],
    this.actionSteps = const [],
  });

  @override
  State<TreatmentRecommendationScreen> createState() =>
      _TreatmentRecommendationScreenState();
}

class _TreatmentRecommendationScreenState
    extends State<TreatmentRecommendationScreen> {
  int _selectedJenis = 0;

  /// Kelas `jenis` yang benar-benar ada pada data, sesuai urutan tampilan.
  List<String> get _jenisTabs {
    final present = widget.treatments.map((t) => t.jenis).toSet();
    return [
      for (final j in treatmentJenisOrder)
        if (present.contains(j)) j,
    ];
  }

  List<TreatmentPoint> _pointsFor(String jenis) {
    final list = widget.treatments.where((t) => t.jenis == jenis).toList()
      ..sort((a, b) => a.urutan.compareTo(b.urutan));
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final tabs = _jenisTabs;
    final selected = tabs.isEmpty
        ? 0
        : _selectedJenis.clamp(0, tabs.length - 1).toInt();

    return Scaffold(
      backgroundColor: dashboardBackgroundColor(context),
      appBar: _buildAppBar(),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpace.page,
          12,
          AppSpace.page,
          24,
        ),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.diagnosis != null) ...[
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Row(
                        children: [
                          Icon(
                            Icons.qr_code_2_rounded,
                            size: 14,
                            color: p.icon,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'ID Diagnosa ${widget.diagnosis!.diagnosisId}',
                            style: AppText.caption(
                              context,
                            ).copyWith(fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                    _buildDiagnosisCard(),
                    const SizedBox(height: AppSpace.gapMd),
                    _buildSeverityCard(),
                  ],
                  if (!_hasAnyContent)
                    Padding(
                      padding: const EdgeInsets.only(top: 48),
                      child: CapseeCard(
                        padding: const EdgeInsets.all(AppSpace.tile),
                        child: Column(
                          children: [
                            Icon(
                              Icons.medical_services_outlined,
                              size: 36,
                              color: p.icon,
                            ),
                            const SizedBox(height: 10),
                            Text(
                              'Belum ada data rekomendasi',
                              style: AppText.subtitle(context),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Data penanganan akan muncul di sini setelah '
                              'hasil scan diproses.',
                              textAlign: TextAlign.center,
                              style: AppText.bodySm(
                                context,
                                color: p.subtitle,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  _buildDescriptionSection(),
                  if (_hasTreatmentContent) ...[
                    const SizedBox(height: 22),
                    _buildTreatmentSection(tabs, selected),
                  ],
                  if (widget.actionSteps.isNotEmpty) ...[
                    const SizedBox(height: 22),
                    _buildActionStepsSection(),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  bool get _hasTreatmentContent =>
      widget.treatments.isNotEmpty ||
      (widget.treatmentText ?? '').trim().isNotEmpty;

  bool get _hasAnyContent =>
      widget.diagnosis != null ||
      _hasTreatmentContent ||
      widget.descriptionPoints.isNotEmpty ||
      (widget.descriptionText ?? '').trim().isNotEmpty ||
      widget.actionSteps.isNotEmpty;

  // ---------------------------------------------------------------
  // App bar
  // ---------------------------------------------------------------
  PreferredSizeWidget _buildAppBar() {
    final p = context.palette;
    return PreferredSize(
      preferredSize: Size.fromHeight(capseeHeaderHeight(context)),
      child: SafeArea(
        bottom: false,
        child: DashboardHeader(
          title: 'Rekomendasi Penanganan',
          onBack: () => Navigator.of(context).pop(),
          actions: [
            DashboardHeaderAction(
              tooltip: 'Bagikan rekomendasi',
              icon: Icons.ios_share_rounded,
              onPressed: () {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Bagikan rekomendasi belum dibuat'),
                  ),
                );
              },
              backgroundColor: p.surfaceAlt,
              foregroundColor: p.accent,
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------
  // Kartu ringkasan diagnosis
  // ---------------------------------------------------------------
  Widget _buildDiagnosisCard() {
    final p = context.palette;
    final d = widget.diagnosis!;
    return CapseeCard(
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: p.surfaceAlt,
              borderRadius: BorderRadius.circular(AppSpace.radiusTile),
            ),
            child: Icon(Icons.eco_outlined, size: 26, color: p.icon),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        d.plantName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.body(
                          context,
                          color: p.subtitle,
                        ).copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                    StatusBadge(label: d.statusLabel, kind: BadgeKind.warning),
                  ],
                ),
                const SizedBox(height: 4),
                Text(d.diseaseName, style: AppText.title(context)),
                if (d.latinName.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    d.latinName,
                    style: AppText.bodySm(
                      context,
                      color: p.subtitle,
                    ).copyWith(fontStyle: FontStyle.italic),
                  ),
                ],
                const SizedBox(height: 6),
                Text(d.dateTime, style: AppText.caption(context)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------
  // Kartu tingkat keparahan
  // ---------------------------------------------------------------
  Widget _buildSeverityCard() {
    final p = context.palette;
    final d = widget.diagnosis!;
    return CapseeCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: const BoxDecoration(
                  color: Color(0xFFFEF3C7),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.warning_amber_rounded,
                  size: 16,
                  color: Color(0xFFB45309),
                ),
              ),
              const SizedBox(width: 10),
              Text('Tingkat Keparahan', style: AppText.caption(context)),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            d.severityLabel,
            style: AppText.subtitle(
              context,
              color: p.title,
            ).copyWith(fontSize: 12.5, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(AppSpace.radiusPill),
            child: LinearProgressIndicator(
              value: d.severityProgress.clamp(0, 1),
              minHeight: 6,
              backgroundColor: p.surfaceAlt,
              valueColor: const AlwaysStoppedAnimation(Color(0xFFB45309)),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------
  // Seksi "Ciri-Ciri Gejala" (tabel `deskripsi`)
  // ---------------------------------------------------------------
  Widget _buildDescriptionSection() {
    final p = context.palette;
    final points = [...widget.descriptionPoints]
      ..sort((a, b) => a.urutan.compareTo(b.urutan));
    final fallback = (widget.descriptionText ?? '').trim();

    if (points.isEmpty && fallback.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.diagnosis != null) const SizedBox(height: 22),
        const SectionHeader(
          icon: Icons.description_outlined,
          title: 'Ciri-Ciri Gejala',
          trailing: StatusBadge(label: 'Database', kind: BadgeKind.success),
        ),
        const SizedBox(height: 12),
        if (points.isNotEmpty)
          CapseeCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (var i = 0; i < points.length; i++) ...[
                  _buildPointTile(
                    number: i + 1,
                    title: points[i].judul,
                    body: points[i].isi,
                  ),
                  if (i != points.length - 1)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      child: Divider(height: 1, color: p.border),
                    ),
                ],
              ],
            ),
          )
        else
          CapseeCard(
            padding: const EdgeInsets.all(AppSpace.tile),
            child: Text(fallback, style: AppText.body(context)),
          ),
      ],
    );
  }

  // ---------------------------------------------------------------
  // Seksi "Rekomendasi Penanganan" (tabel `penanganan`)
  // ---------------------------------------------------------------
  Widget _buildTreatmentSection(List<String> tabs, int selected) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          icon: Icons.medical_services_outlined,
          title: 'Rekomendasi Penanganan',
          subtitle: '${widget.treatments.length} langkah dari database',
          trailing: const StatusBadge(label: 'Database', kind: BadgeKind.success),
        ),
        const SizedBox(height: 12),
        if (widget.treatments.isNotEmpty) ...[
          if (tabs.length > 1) ...[
            _buildJenisTabs(tabs, selected),
            const SizedBox(height: 12),
          ],
          _buildPointListCard(_pointsFor(tabs[selected])),
        ] else
          CapseeCard(
            padding: const EdgeInsets.all(AppSpace.tile),
            child: Text(
              (widget.treatmentText ?? '').trim(),
              style: AppText.body(context),
            ),
          ),
      ],
    );
  }

  /// Tab pilihan jenis penanganan (Budidaya / Mekanis / Hayati / ...).
  Widget _buildJenisTabs(List<String> tabs, int selected) {
    final p = context.palette;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (var i = 0; i < tabs.length; i++)
          GestureDetector(
            onTap: () => setState(() => _selectedJenis = i),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: selected == i ? p.primary : p.surface,
                borderRadius: BorderRadius.circular(AppSpace.radiusPill),
                border: Border.all(
                  color: selected == i ? p.primary : p.border,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    treatmentJenisIcon(tabs[i]),
                    size: 15,
                    color: selected == i ? p.onPrimary : p.accent,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '${treatmentJenisLabel(tabs[i])} '
                    '(${_pointsFor(tabs[i]).length})',
                    style: AppText.caption(
                      context,
                      color: selected == i ? p.onPrimary : p.title,
                    ).copyWith(fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  /// Daftar poin penanganan untuk satu jenis.
  Widget _buildPointListCard(List<TreatmentPoint> points) {
    final p = context.palette;
    if (points.isEmpty) {
      return CapseeCard(
        padding: const EdgeInsets.all(AppSpace.tile),
        child: Text(
          'Belum ada langkah penanganan untuk kategori ini.',
          style: AppText.bodySm(context, color: p.subtitle),
        ),
      );
    }
    return CapseeCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (var i = 0; i < points.length; i++) ...[
            _buildTreatmentPointTile(points[i], i + 1),
            if (i != points.length - 1)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Divider(height: 1, color: p.border),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildTreatmentPointTile(TreatmentPoint point, int number) {
    final p = context.palette;
    final title = point.judul.isNotEmpty ? point.judul : point.namaProduk;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _numberBadge(number),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: AppText.body(
                          context,
                          color: p.title,
                        ).copyWith(fontWeight: FontWeight.w800),
                      ),
                    ),
                    if (point.direkomendasikan) ...[
                      const SizedBox(width: 8),
                      const StatusBadge(
                        label: 'Utama',
                        kind: BadgeKind.success,
                      ),
                    ],
                  ],
                ),
                if (point.isi.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(point.isi, style: AppText.bodySm(context)),
                ],
                if (point.hasMeta) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      if (point.dosis.isNotEmpty)
                        _metaChip(Icons.science_outlined, 'Dosis', point.dosis),
                      if (point.waktuAplikasi.isNotEmpty)
                        _metaChip(
                          Icons.schedule_rounded,
                          'Waktu',
                          point.waktuAplikasi,
                        ),
                      if (point.frekuensi.isNotEmpty)
                        _metaChip(
                          Icons.repeat_rounded,
                          'Frekuensi',
                          point.frekuensi,
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _metaChip(IconData icon, String label, String value) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: p.surfaceAlt,
        borderRadius: BorderRadius.circular(AppSpace.radiusPill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: p.accent),
          const SizedBox(width: 4),
          Text(
            '$label: $value',
            style: AppText.micro(context, color: p.title),
          ),
        ],
      ),
    );
  }

  Widget _numberBadge(int number) {
    final p = context.palette;
    return Container(
      width: 30,
      height: 30,
      decoration: BoxDecoration(
        color: p.accentSoft,
        shape: BoxShape.circle,
      ),
      child: Center(
        child: Text(
          '$number',
          style: AppText.caption(
            context,
            color: p.onAccentSoft,
          ).copyWith(fontWeight: FontWeight.w800),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------
  // Seksi "Langkah Tindakan" (tabel `langkah_tindakan`)
  // ---------------------------------------------------------------
  Widget _buildActionStepsSection() {
    final p = context.palette;
    final steps = [...widget.actionSteps]
      ..sort((a, b) => a.urutan.compareTo(b.urutan));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(
          icon: Icons.flag_rounded,
          title: 'Langkah Tindakan',
        ),
        const SizedBox(height: 8),
        CapseeCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (var i = 0; i < steps.length; i++) ...[
                _buildPointTile(
                  number: i + 1,
                  title: steps[i].judul,
                  body: steps[i].isi,
                ),
                if (i != steps.length - 1)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Divider(height: 1, color: p.border),
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  /// Tile bernomor generik (dipakai seksi gejala & langkah tindakan).
  Widget _buildPointTile({
    required int number,
    required String title,
    required String body,
  }) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _numberBadge(number),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (title.isNotEmpty)
                  Text(
                    title,
                    style: AppText.body(
                      context,
                      color: p.title,
                    ).copyWith(fontWeight: FontWeight.w800),
                  ),
                if (body.isNotEmpty) ...[
                  if (title.isNotEmpty) const SizedBox(height: 4),
                  Text(body, style: AppText.bodySm(context)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
