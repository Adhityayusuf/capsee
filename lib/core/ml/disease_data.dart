import 'package:flutter/foundation.dart';
import '../../models/treatment_recommendation.dart';
import '../../services/pemindaian_service.dart';

/// Model representasi data penyakit cabai
/// yang diambil langsung dari database PostgreSQL (tabel `penyakit`
/// beserta turunannya: `penanganan`, `deskripsi`, `langkah_tindakan`).
class DiseaseInfo {
  final String id;
  final String key;
  final String name;
  final String? latinName;
  final String description;

  /// Ringkasan teks penanganan (fallback untuk klien lama).
  final String treatment;

  /// Poin penanganan per langkah dari tabel `penanganan`.
  final List<TreatmentPoint> treatments;

  /// Poin deskripsi/gejala dari tabel `deskripsi`.
  final List<DescriptionPoint> descriptionPoints;

  /// Langkah tindakan dari tabel `langkah_tindakan`.
  final List<ActionStep> actionSteps;

  const DiseaseInfo({
    this.id = '',
    required this.key,
    required this.name,
    this.latinName,
    required this.description,
    this.treatment = '',
    this.treatments = const [],
    this.descriptionPoints = const [],
    this.actionSteps = const [],
  });

  factory DiseaseInfo.fromJson(Map<String, dynamic> json) {
    String str(Object? v) => v?.toString().trim() ?? '';

    // Poin penanganan dari tabel `penanganan` (kolom baru judul/isi/urutan,
    // dengan fallback ke kolom lama nama_produk/cara_pakai).
    final treatments = <TreatmentPoint>[];
    if (json['daftar_penanganan'] is List) {
      for (final item in json['daftar_penanganan'] as List) {
        if (item is Map) {
          treatments.add(TreatmentPoint.fromJson(Map<String, dynamic>.from(item)));
        }
      }
    }
    treatments.sort((a, b) => a.urutan.compareTo(b.urutan));

    // Poin deskripsi/gejala dari tabel `deskripsi`.
    final descriptionPoints = <DescriptionPoint>[];
    final rawDeskripsi = json['daftar_deskripsi'] ?? json['pencegahan'];
    if (rawDeskripsi is List) {
      for (final item in rawDeskripsi) {
        if (item is Map) {
          descriptionPoints.add(
            DescriptionPoint.fromJson(Map<String, dynamic>.from(item)),
          );
        }
      }
    }
    descriptionPoints.sort((a, b) => a.urutan.compareTo(b.urutan));

    // Langkah tindakan.
    final actionSteps = <ActionStep>[];
    if (json['langkah_tindakan'] is List) {
      for (final item in json['langkah_tindakan'] as List) {
        if (item is Map) {
          actionSteps.add(ActionStep.fromJson(Map<String, dynamic>.from(item)));
        }
      }
    }
    actionSteps.sort((a, b) => a.urutan.compareTo(b.urutan));

    // Teks ringkasan: kolom lama `penanganan` (jika masih ada) atau
    // dirangkai dari poin penanganan.
    var penangananText = str(json['penanganan']);
    if (penangananText.isEmpty && treatments.isNotEmpty) {
      penangananText = treatments.map((t) {
        final judul = t.judul.isNotEmpty ? t.judul : t.namaProduk;
        final line = StringBuffer('- $judul');
        if (t.dosis.isNotEmpty) line.write(' (${t.dosis})');
        if (t.isi.isNotEmpty) line.write(': ${t.isi}');
        return line.toString();
      }).join('\n');
    }

    return DiseaseInfo(
      id: str(json['id']),
      key: str(json['kelas']).isNotEmpty ? str(json['kelas']) : str(json['nama']),
      name: str(json['nama']),
      latinName: json['nama_latin']?.toString(),
      description: str(json['deskripsi']),
      treatment: penangananText,
      treatments: treatments,
      descriptionPoints: descriptionPoints,
      actionSteps: actionSteps,
    );
  }
}

/// In-memory cache agar data penyakit dari database yang telah di-fetch
/// tidak perlu dipanggil berulang kali melalui jaringan.
final Map<String, DiseaseInfo> _diseaseCache = {};

String _normalizeKey(String label) {
  return label.trim().toLowerCase().replaceAll(' ', '_').replaceAll('-', '_');
}

/// Mengambil data penyakit langsung dari database PostgreSQL backend via API.
///
/// Hasilnya disimpan di memory cache agar pemanggilan selanjutnya instan.
Future<DiseaseInfo?> fetchDiseaseInfo(String? label) async {
  if (label == null || label.trim().isEmpty) return null;
  final raw = label.trim();
  final normKey = _normalizeKey(raw);

  if (_diseaseCache.containsKey(normKey)) {
    return _diseaseCache[normKey];
  }
  if (_diseaseCache.containsKey(raw.toLowerCase())) {
    return _diseaseCache[raw.toLowerCase()];
  }

  try {
    final data = await getPenyakitInfo(raw);
    if (data != null) {
      final info = DiseaseInfo.fromJson(data);
      _diseaseCache[normKey] = info;
      _diseaseCache[raw.toLowerCase()] = info;
      if (info.name.isNotEmpty) {
        _diseaseCache[info.name.toLowerCase()] = info;
        _diseaseCache[_normalizeKey(info.name)] = info;
      }
      return info;
    }
  } catch (e) {
    debugPrint('Gagal mengambil data penyakit dari server: $e');
  }

  return null;
}

/// Mengambil data penyakit dari cache memori jika sudah di-cache sebelumnya.
DiseaseInfo? getChiliDiseaseInfo(String? label) {
  if (label == null || label.trim().isEmpty) return null;
  final normKey = _normalizeKey(label);
  return _diseaseCache[normKey] ?? _diseaseCache[label.trim().toLowerCase()];
}

/// Membersihkan cache data penyakit jika ingin reload data terbaru dari server.
void clearDiseaseCache() {
  _diseaseCache.clear();
}
