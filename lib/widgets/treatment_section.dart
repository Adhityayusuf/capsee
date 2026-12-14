import 'package:flutter/material.dart';

import '../core/app_text.dart';
import '../core/app_theme.dart';
import '../models/treatment_recommendation.dart';
import 'ui_kit.dart';

/// Seksi "Rekomendasi Penanganan" yang dikelompokkan berdasarkan kategori
/// (`budidaya`, `mekanis`, `hayati`, `organik`, `kimia`, `lainnya`).
///
/// Dipakai bersama pada halaman rekomendasi pasca-scan dan detail riwayat scan.
class TreatmentRecommendationSection extends StatefulWidget {
  final List<TreatmentPoint> treatments;
  final String? fallbackText;

  const TreatmentRecommendationSection({
    super.key,
    required this.treatments,
    this.fallbackText,
  });

  @override
  State<TreatmentRecommendationSection> createState() =>
      _TreatmentRecommendationSectionState();
}

class _TreatmentRecommendationSectionState
    extends State<TreatmentRecommendationSection> {
  int _selectedJenis = 0;

  String _normalizeJenis(String raw) {
    final normalized = raw.trim().toLowerCase();
    return treatmentJenisOrder.contains(normalized) ? normalized : 'lainnya';
  }

  List<String> get _jenisTabs {
    final present = widget.treatments
        .map((t) => _normalizeJenis(t.jenis))
        .toSet();
    return [
      for (final j in treatmentJenisOrder)
        if (present.contains(j)) j,
    ];
  }

  List<TreatmentPoint> _pointsFor(String jenis) {
    final indexed = widget.treatments
        .asMap()
        .entries
        .where((e) => _normalizeJenis(e.value.jenis) == jenis)
        .toList()
      ..sort((a, b) {
        final cmp = a.value.urutan.compareTo(b.value.urutan);
        return cmp != 0 ? cmp : a.key.compareTo(b.key);
      });
    return [for (final e in indexed) e.value];
  }

  @override
  Widget build(BuildContext context) {
    final fallback = (widget.fallbackText ?? '').trim();
    if (widget.treatments.isEmpty && fallback.isEmpty) {
      return const SizedBox.shrink();
    }

    final tabs = _jenisTabs;
    final selected = tabs.isEmpty
        ? 0
        : _selectedJenis.clamp(0, tabs.length - 1).toInt();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          icon: Icons.medical_services_outlined,
          title: 'Rekomendasi Penanganan',
          subtitle: widget.treatments.isNotEmpty
              ? '${widget.treatments.length} langkah'
              : null,
        ),
        const SizedBox(height: 12),
        if (widget.treatments.isNotEmpty && tabs.isNotEmpty) ...[
          if (tabs.length > 1) ...[
            _buildJenisTabs(tabs, selected),
            const SizedBox(height: 12),
          ],
          _buildPointListCard(_pointsFor(tabs[selected])),
        ] else
          CapseeCard(
            padding: const EdgeInsets.all(AppSpace.tile),
            child: Text(fallback, style: AppText.body(context)),
          ),
      ],
    );
  }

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
          TreatmentNumberBadge(number: number),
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
}

/// Badge nomor bulat untuk langkah gejala, penanganan, dan tindakan.
class TreatmentNumberBadge extends StatelessWidget {
  final int number;

  const TreatmentNumberBadge({super.key, required this.number});

  @override
  Widget build(BuildContext context) {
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
}
