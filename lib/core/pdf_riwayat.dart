import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../models/activity_log.dart';

// ─────────────────────────────────────────────────────────
// DOKUMEN PDF — RIWAYAT AKTIVITAS LAHAN
// ─────────────────────────────────────────────────────────

/// Warna kategori pada PDF — meniru warna [ActivityCategory] di layar
/// supaya petani mengenali jenis aktivitas dari warnanya.
PdfColor pdfWarnaKategori(ActivityCategory kategori) {
  switch (kategori) {
    case ActivityCategory.scan:
      return const PdfColor.fromInt(0xFF15803D); // hijau Capsee
    case ActivityCategory.irrigation:
      return const PdfColor.fromInt(0xFF1D4ED8); // biru (air)
    case ActivityCategory.alert:
      return const PdfColor.fromInt(0xFFDC2626); // merah (bahaya)
    case ActivityCategory.fertilizer:
      return const PdfColor.fromInt(0xFF16A34A); // hijau muda (pupuk)
    case ActivityCategory.other:
      return const PdfColor.fromInt(0xFF475569); // abu (lainnya)
  }
}

/// Bangun dokumen PDF kronologi aktivitas lahan yang rapi dan mudah
/// dibaca petani:
/// - kepala berwarna (merek Capsee, judul, nama & lokasi lahan),
/// - ringkasan jumlah aktivitas per jenis,
/// - daftar aktivitas dikelompokkan per tanggal dengan kartu berwarna,
/// - footer nomor halaman.
///
/// Semua teks memakai karakter yang pasti tersedia di font bawaan PDF
/// (tanpa emoji / simbol khusus) agar tidak muncul kotak aneh.
pw.Document buildRiwayatAktivitasPdf({
  required List<ActivityLog> logs,
  required String namaLahan,
  required String lokasiLahan,
  required DateTime waktuEkspor,
}) {
  final doc = pw.Document(
    title: 'Riwayat Aktivitas Lahan - $namaLahan',
    author: 'Capsee',
  );

  String dua(int n) => n.toString().padLeft(2, '0');
  final tanggalEkspor =
      '${dua(waktuEkspor.day)}/${dua(waktuEkspor.month)}/${waktuEkspor.year}';
  final jamEkspor = '${dua(waktuEkspor.hour)}:${dua(waktuEkspor.minute)}';

  const hijau = PdfColor.fromInt(0xFF15803D);
  const hijauTua = PdfColor.fromInt(0xFF166534);
  const hijauMuda = PdfColor.fromInt(0xFFDCFCE7);
  const hijauPupuk = PdfColor.fromInt(0xFF16A34A);
  const biru = PdfColor.fromInt(0xFF1D4ED8);
  const abu = PdfColor.fromInt(0xFF475569);
  const teksGelap = PdfColor.fromInt(0xFF1F2937);
  const teksAbu = PdfColor.fromInt(0xFF64748B);
  const latarKartu = PdfColor.fromInt(0xFFF8FAFC);
  const garis = PdfColor.fromInt(0xFFE2E8F0);

  const bulan = [
    'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun',
    'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des',
  ];

  // Waktu tersimpan sebagai "14 Des 2026 • 20:38" — pisahkan jadi
  // tanggal & jam, lalu kelompokkan per tanggal agar mudah dipindai.
  final urutTanggal = <String>[];
  final perTanggal = <String, List<(String, ActivityLog)>>{};
  for (final log in logs) {
    var tanggal = '';
    var jam = '';
    final bagian = log.time.split('•');
    if (bagian.length > 1) {
      tanggal = bagian.first.trim();
      jam = bagian.last.trim();
    } else {
      final dt = DateTime.tryParse(log.time)?.toLocal();
      if (dt != null) {
        tanggal = '${dt.day} ${bulan[dt.month - 1]} ${dt.year}';
        jam = '${dua(dt.hour)}:${dua(dt.minute)}';
      }
    }
    if (tanggal.isEmpty) tanggal = 'Waktu lainnya';
    if (!perTanggal.containsKey(tanggal)) {
      perTanggal[tanggal] = [];
      urutTanggal.add(tanggal);
    }
    perTanggal[tanggal]!.add((jam, log));
  }

  int hitung(ActivityCategory k) =>
      logs.where((l) => l.category == k).length;
  final total = logs.length;
  final jmlScan = hitung(ActivityCategory.scan);
  final jmlSiram = hitung(ActivityCategory.irrigation);
  final jmlPupuk = hitung(ActivityCategory.fertilizer);
  final jmlLain = total - jmlScan - jmlSiram - jmlPupuk;

  pw.Widget kotakRingkasan(int angka, String label, PdfColor warna) =>
      pw.Expanded(
        child: pw.Container(
          margin: const pw.EdgeInsets.symmetric(horizontal: 3),
          padding: const pw.EdgeInsets.symmetric(vertical: 8, horizontal: 4),
          decoration: pw.BoxDecoration(
            color: latarKartu,
            borderRadius: pw.BorderRadius.circular(6),
            border: pw.Border.all(color: garis),
          ),
          child: pw.Column(
            children: [
              pw.Text(
                '$angka',
                style: pw.TextStyle(
                  fontSize: 16,
                  fontWeight: pw.FontWeight.bold,
                  color: warna,
                ),
              ),
              pw.SizedBox(height: 2),
              pw.Text(
                label,
                textAlign: pw.TextAlign.center,
                style: const pw.TextStyle(fontSize: 8, color: teksAbu),
              ),
            ],
          ),
        ),
      );

  pw.Widget kartuLog(String jam, ActivityLog log) {
    final warna = pdfWarnaKategori(log.category);
    final isi = log.description.replaceAll('_', ' ').trim();
    return pw.Container(
      margin: const pw.EdgeInsets.only(bottom: 8),
      padding: const pw.EdgeInsets.fromLTRB(12, 8, 12, 10),
      decoration: pw.BoxDecoration(
        color: latarKartu,
        borderRadius: pw.BorderRadius.circular(6),
        // Border seragam per kategori — package pdf tidak mengizinkan
        // border per sisi digabung dengan sudut membulat.
        border: pw.Border.all(color: warna, width: 1.2),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Row(
            children: [
              pw.Expanded(
                child: pw.Text(
                  log.badge,
                  style: pw.TextStyle(
                    fontSize: 10,
                    fontWeight: pw.FontWeight.bold,
                    color: warna,
                  ),
                ),
              ),
              if (jam.isNotEmpty)
                pw.Text(
                  jam,
                  style: const pw.TextStyle(fontSize: 9, color: teksAbu),
                ),
            ],
          ),
          pw.SizedBox(height: 3),
          pw.Text(
            isi.isEmpty ? 'Tidak ada keterangan aktivitas.' : isi,
            style: const pw.TextStyle(fontSize: 10.5, color: teksGelap),
          ),
        ],
      ),
    );
  }

  pw.Widget pillTanggal(String tanggal, int jumlah) => pw.Container(
    margin: const pw.EdgeInsets.only(top: 4, bottom: 8),
    padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: pw.BoxDecoration(
      color: hijau,
      borderRadius: pw.BorderRadius.circular(4),
    ),
    child: pw.Row(
      children: [
        pw.Expanded(
          child: pw.Text(
            tanggal,
            style: pw.TextStyle(
              fontSize: 10,
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.white,
            ),
          ),
        ),
        pw.Text(
          '$jumlah aktivitas',
          style: const pw.TextStyle(fontSize: 9, color: PdfColors.white),
        ),
      ],
    ),
  );

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(32, 26, 32, 22),
      build: (context) => [
        // ── Kepala halaman ──
        pw.Container(height: 6, color: hijau),
        pw.SizedBox(height: 14),
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Expanded(
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    'CAPSEE',
                    style: pw.TextStyle(
                      fontSize: 10,
                      fontWeight: pw.FontWeight.bold,
                      color: hijau,
                    ),
                  ),
                  pw.SizedBox(height: 4),
                  pw.Text(
                    'Riwayat Aktivitas Lahan',
                    style: pw.TextStyle(
                      fontSize: 22,
                      fontWeight: pw.FontWeight.bold,
                      color: hijauTua,
                    ),
                  ),
                  pw.SizedBox(height: 4),
                  pw.Text(
                    namaLahan,
                    style: pw.TextStyle(
                      fontSize: 13,
                      fontWeight: pw.FontWeight.bold,
                      color: teksGelap,
                    ),
                  ),
                  if (lokasiLahan.isNotEmpty)
                    pw.Text(
                      lokasiLahan,
                      style: const pw.TextStyle(fontSize: 10, color: teksAbu),
                    ),
                ],
              ),
            ),
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                pw.Text(
                  'Diekspor',
                  style: const pw.TextStyle(fontSize: 8, color: teksAbu),
                ),
                pw.Text(
                  '$tanggalEkspor $jamEkspor',
                  style: pw.TextStyle(
                    fontSize: 10,
                    fontWeight: pw.FontWeight.bold,
                    color: teksGelap,
                  ),
                ),
              ],
            ),
          ],
        ),
        pw.SizedBox(height: 12),
        pw.Divider(color: hijauMuda, thickness: 1),

        // ── Ringkasan ──
        pw.SizedBox(height: 12),
        pw.Text(
          'Ringkasan',
          style: pw.TextStyle(
            fontSize: 12,
            fontWeight: pw.FontWeight.bold,
            color: hijauTua,
          ),
        ),
        pw.SizedBox(height: 6),
        pw.Row(
          children: [
            kotakRingkasan(total, 'Total', hijauTua),
            kotakRingkasan(jmlScan, 'Hasil Scan', hijau),
            kotakRingkasan(jmlSiram, 'Penyiraman', biru),
            kotakRingkasan(jmlPupuk, 'Pemupukan', hijauPupuk),
            kotakRingkasan(jmlLain, 'Kegiatan Lain', abu),
          ],
        ),
        pw.SizedBox(height: 14),

        // ── Daftar aktivitas per tanggal ──
        pw.Text(
          'Daftar Aktivitas',
          style: pw.TextStyle(
            fontSize: 12,
            fontWeight: pw.FontWeight.bold,
            color: hijauTua,
          ),
        ),
        pw.SizedBox(height: 8),
        for (final tanggal in urutTanggal) ...[
          // Pill tanggal + kartu pertama digabung dalam satu blok yang
          // tidak boleh terpotong (Inseparable), supaya tanggal tidak
          // pernah terpisah dari isinya di batas halaman.
          pw.Inseparable(
            child: pw.Column(
              children: [
                pillTanggal(tanggal, perTanggal[tanggal]!.length),
                if (perTanggal[tanggal]!.isNotEmpty)
                  kartuLog(
                    perTanggal[tanggal]!.first.$1,
                    perTanggal[tanggal]!.first.$2,
                  ),
              ],
            ),
          ),
          for (final entri in perTanggal[tanggal]!.skip(1))
            pw.Inseparable(child: kartuLog(entri.$1, entri.$2)),
        ],
        pw.SizedBox(height: 8),
        pw.Text(
          'Dibuat otomatis oleh aplikasi Capsee.',
          style: const pw.TextStyle(fontSize: 8, color: teksAbu),
        ),
      ],
      footer: (context) => pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            'Riwayat Aktivitas Lahan - $namaLahan',
            style: const pw.TextStyle(fontSize: 8, color: teksAbu),
          ),
          pw.Text(
            'Halaman ${context.pageNumber} dari ${context.pagesCount}',
            style: const pw.TextStyle(fontSize: 8, color: teksAbu),
          ),
        ],
      ),
    ),
  );

  return doc;
}
