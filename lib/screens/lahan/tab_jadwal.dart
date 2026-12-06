import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:showcaseview/showcaseview.dart';

import '../../core/app_text.dart';
import '../../core/app_theme.dart';
import '../../services/services.dart';
import '../../widgets/feature_tour.dart';
import '../../widgets/popup_notifikasi.dart';
import '../../widgets/ui_kit.dart';

const _namaBulan = [
  'Januari',
  'Februari',
  'Maret',
  'April',
  'Mei',
  'Juni',
  'Juli',
  'Agustus',
  'September',
  'Oktober',
  'November',
  'Desember',
];

const _namaHari = ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'];

String _formatTanggalPanjang(DateTime date) =>
    '${date.day} ${_namaBulan[date.month - 1]} ${date.year}';

DateTime _tanggalSaja(DateTime date) =>
    DateTime(date.year, date.month, date.day);

String _dua(int nilai) => nilai.toString().padLeft(2, '0');

String _formatJam(DateTime? waktu) =>
    waktu == null ? '-' : '${_dua(waktu.hour)}:${_dua(waktu.minute)}';

class _AdditionalSchedule {
  const _AdditionalSchedule({
    this.id,
    required this.name,
    required this.date,
    required this.description,
    this.status = 'pending',
  });

  final String? id;
  final String name;
  final DateTime date;
  final String description;
  final String status;
}

/// Jenis agenda yang tampil di dalam satu kartu hari.
enum _AgendaJenis { siram, pupuk, kegiatan }

class _AgendaItem {
  const _AgendaItem({
    required this.jenis,
    required this.judul,
    this.id,
    this.catatan = '',
    this.status = 'pending',
  });

  final _AgendaJenis jenis;
  final String judul;
  final String? id;
  final String catatan;
  final String status;

  bool get selesai => status == 'selesai';
}

class TabJadwal extends StatefulWidget {
  final String idLahan;

  /// Dipanggil setelah jadwal ditandai selesai/dihapus agar halaman induk
  /// dapat memuat ulang riwayat aktivitas asli.
  final VoidCallback? onDataChanged;

  const TabJadwal({super.key, required this.idLahan, this.onDataChanged});

  @override
  State<TabJadwal> createState() => _TabJadwalState();
}

class _TabJadwalState extends State<TabJadwal> with WidgetsBindingObserver {
  bool activitySaved = false;
  bool syncing = false;
  final List<_AdditionalSchedule> _additionalSchedules = [];
  DateTime? _expandedScheduleDate;
  bool _tampilkanTerlewat = false;
  Timer? _midnightTimer;

  // ── State jadwal dari backend ──
  bool _backendLoading = true;
  String? _backendError;
  String? _backendPesanOffline;
  bool _backendDariCache = false;
  DateTime? _backendCacheAt;
  List<Map<String, dynamic>> _siramList = [];
  List<Map<String, dynamic>> _pupukList = [];

  // ── State prakiraan cuaca 14 hari ──
  Map<String, dynamic>? _cuacaData;
  Map<DateTime, Map<String, dynamic>> _prakiraanPerHari = {};
  bool _cuacaLoading = true;
  String? _cuacaError;
  String? _cuacaPesanOffline;
  bool _cuacaDariCache = false;
  DateTime? _cuacaCacheAt;

  final GlobalKey _scheduleTourKey = GlobalKey();
  final GlobalKey _weatherScheduleTourKey = GlobalKey();
  bool _scheduleTourScheduled = false;

  String get _cacheCuacaKey => 'cuaca_cache_${widget.idLahan}';
  String get _cacheJadwalKey => 'jadwal_cache_${widget.idLahan}';

  bool get _sedangMemuat => _cuacaLoading || _backendLoading;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    FeatureTour.register();
    _scheduleMidnightRefresh();
    _loadBackend();
    _loadCuaca();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _midnightTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Saat aplikasi dibuka lagi (mis. besok pagi), prakiraan 14 hari bergeser
    // sehingga tanggal yang tadinya "di luar prakiraan" ikut terisi cuaca.
    if (state == AppLifecycleState.resumed && !_sedangMemuat) {
      _muatUlangSemua();
    }
  }

  // ─────────────────────────────────────────────────────────────
  // Muat data
  // ─────────────────────────────────────────────────────────────

  Future<void> _muatUlangSemua({bool beriUmpanBalik = false}) async {
    if (syncing) return;
    setState(() => syncing = true);
    await Future.wait([_loadBackend(), _loadCuaca()]);
    if (!mounted) return;
    setState(() => syncing = false);
    if (!beriUmpanBalik) return;
    if (_backendError != null) {
      showErrorPopup(context, 'Gagal memperbarui jadwal: $_backendError');
    } else if (_cuacaError != null) {
      showSuccessPopup(
        context,
        'Jadwal sudah diperbarui, tetapi cuaca gagal dimuat.',
      );
    } else {
      final jumlah = _tanggalBerkegiatan().length;
      showSuccessPopup(
        context,
        'Jadwal diperbarui • $jumlah kartu jadwal berikutnya.',
      );
    }
  }

  Future<void> _loadBackend() async {
    if (widget.idLahan.isEmpty) {
      if (mounted) {
        setState(() {
          _backendLoading = false;
          _backendError = 'ID lahan tidak tersedia.';
        });
      }
      return;
    }
    if (mounted) {
      setState(() {
        _backendLoading = true;
        _backendError = null;
      });
    }
    try {
      final results = await Future.wait([
        getJadwalPenyiraman(widget.idLahan),
        getJadwalPemupukan(widget.idLahan),
        getJadwalKegiatan(widget.idLahan),
      ]);
      if (!mounted) return;
      final kegiatan = _petakanKegiatan(results[2]);
      setState(() {
        _siramList = results[0];
        _pupukList = results[1];
        _additionalSchedules
          ..clear()
          ..addAll(kegiatan);
        _backendLoading = false;
        _backendError = null;
        _backendPesanOffline = null;
        _backendDariCache = false;
        _backendCacheAt = DateTime.now();
      });
      await _simpanCache(_cacheJadwalKey, {
        'at': DateTime.now().toIso8601String(),
        'siram': results[0],
        'pupuk': results[1],
        'kegiatan': results[2],
      });
    } catch (e) {
      final cache = await _bacaCache(_cacheJadwalKey);
      if (!mounted) return;
      if (cache != null) {
        setState(() {
          _siramList = _daftarPeta(cache['siram']);
          _pupukList = _daftarPeta(cache['pupuk']);
          _additionalSchedules
            ..clear()
            ..addAll(_petakanKegiatan(cache['kegiatan']));
          _backendLoading = false;
          _backendError = null;
          _backendPesanOffline = pesanError(e);
          _backendDariCache = true;
          _backendCacheAt = DateTime.tryParse(
            (cache['at'] ?? '').toString(),
          );
        });
      } else {
        setState(() {
          _backendLoading = false;
          _backendError = pesanError(e);
        });
      }
    }
    _scheduleTour();
  }

  Future<void> _loadCuaca() async {
    if (widget.idLahan.isEmpty) {
      if (mounted) {
        setState(() {
          _cuacaLoading = false;
          _cuacaError = 'ID lahan tidak tersedia.';
        });
      }
      return;
    }
    if (mounted) {
      setState(() {
        _cuacaLoading = true;
        _cuacaError = null;
      });
    }
    try {
      final data = await getCuacaLahan(widget.idLahan);
      if (!mounted) return;
      setState(() {
        _cuacaData = data;
        _prakiraanPerHari = _susunPrakiraan(data);
        _cuacaLoading = false;
        _cuacaError = null;
        _cuacaPesanOffline = null;
        _cuacaDariCache = false;
        _cuacaCacheAt = DateTime.now();
      });
      await _simpanCache(_cacheCuacaKey, {
        'at': DateTime.now().toIso8601String(),
        'data': data,
      });
    } catch (e) {
      final cache = await _bacaCache(_cacheCuacaKey);
      if (!mounted) return;
      final data = cache?['data'];
      if (data is Map) {
        final salinan = Map<String, dynamic>.from(data);
        setState(() {
          _cuacaData = salinan;
          _prakiraanPerHari = _susunPrakiraan(salinan);
          _cuacaLoading = false;
          _cuacaError = null;
          _cuacaPesanOffline = pesanError(e);
          _cuacaDariCache = true;
          _cuacaCacheAt = DateTime.tryParse((cache?['at'] ?? '').toString());
        });
      } else {
        setState(() {
          _cuacaLoading = false;
          _cuacaError = pesanError(e);
        });
      }
    }
    _scheduleTour();
  }

  List<_AdditionalSchedule> _petakanKegiatan(dynamic data) {
    return ((data as List?) ?? const [])
        .whereType<Map>()
        .map(
          (e) => _AdditionalSchedule(
            id: e['id'] as String?,
            name: (e['nama_kegiatan'] ?? 'Kegiatan').toString(),
            date:
                DateTime.tryParse((e['tanggal_jadwal'] ?? '').toString()) ??
                DateTime.now(),
            description: (e['deskripsi'] ?? '').toString(),
            status: (e['status'] ?? 'pending').toString(),
          ),
        )
        .toList();
  }

  List<Map<String, dynamic>> _daftarPeta(dynamic data) {
    return ((data as List?) ?? const [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Map<DateTime, Map<String, dynamic>> _susunPrakiraan(
    Map<String, dynamic>? data,
  ) {
    final hasil = <DateTime, Map<String, dynamic>>{};
    final daftar = (data?['prakiraan'] as List?) ?? const [];
    for (final item in daftar.whereType<Map>()) {
      final peta = Map<String, dynamic>.from(item);
      final tanggal = _tanggalDari(peta['waktu_lokal']);
      if (tanggal != null) hasil[tanggal] = peta;
    }
    return hasil;
  }

  DateTime? _tanggalDari(dynamic nilai) {
    final teks = nilai?.toString() ?? '';
    if (teks.isEmpty) return null;
    final parsed = DateTime.tryParse(teks);
    return parsed == null ? null : _tanggalSaja(parsed);
  }

  Future<Map<String, dynamic>?> _bacaCache(String key) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(key);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      return decoded is Map ? Map<String, dynamic>.from(decoded) : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> _simpanCache(String key, Map<String, dynamic> isi) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, jsonEncode(isi));
    } catch (e) {
      debugPrint('Gagal menyimpan cache $key: $e');
    }
  }

  void _scheduleTour() {
    if (_scheduleTourScheduled) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _scheduleTourScheduled) return;
      // Tunggu cuaca & jadwal selesai dimuat. Kalau tour dimulai saat masih
      // ada setState dari pemuatan data, overlay bisa dibangun ulang di tengah
      // animasi sehingga tombol "Next" berhenti merespons.
      if (_cuacaLoading || _backendLoading) return;
      _scheduleTourScheduled = true;
      Future<void>.delayed(const Duration(milliseconds: 300), () async {
        if (!mounted) return;
        await FeatureTour.start(
          pageKey: 'jadwal',
          keys: [_weatherScheduleTourKey, _scheduleTourKey],
        );
      });
    });
  }

  DateTime _dateOnly(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  void _scheduleMidnightRefresh() {
    final now = DateTime.now();
    final nextMidnight = DateTime(now.year, now.month, now.day + 1);
    _midnightTimer = Timer(nextMidnight.difference(now), () {
      if (!mounted) return;
      // Lewat tengah malam: muat ulang supaya jendela prakiraan 14 hari
      // bergeser dan jadwal yang habis langsung diisi lagi.
      _muatUlangSemua();
      _scheduleMidnightRefresh();
    });
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _plotInfo(),
          const SizedBox(height: 12),
          _jadwalCuacaSection(),
          const SizedBox(height: 16),
          Showcase(
            key: _scheduleTourKey,
            title: 'Catat realisasi',
            description:
                'Catat kegiatan yang sudah dikerjakan dan perbarui cuaca '
                'serta jadwal kapan saja.',
            child: _actions(),
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────
  // Kartu utama: cuaca + seluruh agenda per hari (satu kartu)
  // ─────────────────────────────────────────────────────────────

  Widget _jadwalCuacaSection() {
    final p = context.palette;
    final hariIni = _dateOnly(DateTime.now());
    final cuacaHariIni = _prakiraanPerHari[hariIni];
    final adaCache = _cuacaDariCache || _backendDariCache;
    // Hanya tampilkan hari yang punya agenda. Backend menjaga minimal 14 hari
    // berkegiatan sesuai interval lahan, jadi tanggalnya bisa melewati 14
    // hari (prakiraan cuaca hanya tersedia untuk 14 hari pertama).
    final hariBerkegiatan = _tanggalBerkegiatan();

    return CapseeCard(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Showcase(
            key: _weatherScheduleTourKey,
            title: 'Jadwal & cuaca berikutnya',
            description:
                'Setiap hari menampilkan prakiraan cuaca dan seluruh agenda '
                'siram, pupuk, serta kegiatan lahan. Ketuk hari untuk detail.',
            child: SectionHeader(
              icon: Icons.event_available_rounded,
              title: 'Jadwal & Cuaca',
              subtitle: '14 jadwal berikutnya • hanya hari berkegiatan',
              trailing: IconButton(
                tooltip: 'Perbarui cuaca & jadwal',
                visualDensity: VisualDensity.compact,
                onPressed: _sedangMemuat ? null : () => _muatUlangSemua(),
                icon: _sedangMemuat
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(Icons.refresh_rounded, color: p.primary),
              ),
            ),
          ),
          const SizedBox(height: 10),
          _ringkasanHariIni(cuacaHariIni),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Prakiraan & agenda harian',
                  style: AppText.micro(
                    context,
                    color: p.subtitle,
                  ).copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              FilledButton.icon(
                onPressed: _showAddScheduleDialog,
                style: FilledButton.styleFrom(
                  backgroundColor: p.primary,
                  foregroundColor: p.onPrimary,
                  minimumSize: const Size(0, 36),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  textStyle: AppText.micro(
                    context,
                    color: p.onPrimary,
                  ).copyWith(fontWeight: FontWeight.w700),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppSpace.radiusTile),
                  ),
                ),
                icon: const Icon(Icons.add_rounded, size: 17),
                label: const Text('Tambah'),
              ),
            ],
          ),
          if (adaCache) _offlineNotice(),
          _terlewatSection(_agendaTerlewat()),
          if (_cuacaLoading && _cuacaData == null && _backendLoading)
            _skeletonHari()
          else ...[
            if (_cuacaError != null && _cuacaData == null)
              _errorBox('Cuaca tidak tersedia', _cuacaError!, _loadCuaca),
            if (_backendError != null)
              _errorBox(
                'Jadwal lahan tidak tersedia',
                _backendError!,
                _loadBackend,
              ),
            for (final tanggal in hariBerkegiatan) _hariTile(tanggal),
            if (hariBerkegiatan.isEmpty) _kosongHari(),
            const SizedBox(height: 6),
            Row(
              children: [
                Icon(
                  Icons.cloud_outlined,
                  size: 13,
                  color: p.hint,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    'Sumber cuaca: ${_cuacaData?['sumber'] ?? 'Open-Meteo'}'
                    '${_cuacaCacheAt != null && !_cuacaDariCache ? ' • diperbarui ${_formatJam(_cuacaCacheAt)}' : ''}',
                    style: AppText.micro(context, color: p.hint),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _ringkasanHariIni(Map<String, dynamic>? cuaca) {
    final p = context.palette;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hujan = _peluangHujan(cuaca);
    final suhu = cuaca?['suhu'];
    final deskripsi = (cuaca?['cuaca'] ?? 'Memuat cuaca…').toString();
    final max = cuaca?['suhu_max'];
    final min = cuaca?['suhu_min'];

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDark
              ? const [Color(0xFF15352A), Color(0xFF10261E)]
              : const [Color(0xFFE9FFF4), Color(0xFFDCFCE7)],
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: p.accent.withValues(alpha: .22)),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: p.surface.withValues(alpha: .85),
              shape: BoxShape.circle,
            ),
            child: Icon(_ikonCuaca(cuaca), color: p.accent, size: 23),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  suhu == null ? deskripsi : '$suhu°C • $deskripsi',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.bodySm(
                    context,
                    color: p.title,
                  ).copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 2),
                Text(
                  cuaca == null
                      ? 'Menunggu data Open-Meteo…'
                      : 'Hari ini • ${max ?? '-'}° / ${min ?? '-'}°'
                            ' • ${hujan ?? '-'}% hujan',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.micro(context, color: p.subtitle),
                ),
              ],
            ),
          ),
          if (hujan != null && hujan >= 60)
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: Tooltip(
                message: 'Risiko hujan tinggi',
                child: Icon(
                  Icons.warning_amber_rounded,
                  size: 18,
                  color: p.error,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _hariTile(DateTime tanggal) {
    final p = context.palette;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cuaca = _prakiraanPerHari[tanggal];
    final agenda = _agendaPada(tanggal);
    final isToday = tanggal == _dateOnly(DateTime.now());
    final isExpanded = _expandedScheduleDate == tanggal;
    final belum = agenda.where((e) => !e.selesai).length;
    final peluang = _peluangHujan(cuaca);
    final risiko =
        (peluang ?? 0) >= 60 || (_curahHujan(cuaca) ?? 0) >= 10;

    return Container(
      margin: const EdgeInsets.only(top: 8),
      decoration: BoxDecoration(
        color: isExpanded
            ? p.surfaceAlt
            : isToday
            ? p.accentSoft.withValues(alpha: isDark ? .55 : .6)
            : p.surfaceAlt.withValues(alpha: isDark ? .45 : .55),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isExpanded || isToday
              ? p.accent.withValues(alpha: .35)
              : p.border.withValues(alpha: .6),
        ),
      ),
      child: Column(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () {
              setState(() {
                _expandedScheduleDate = isExpanded ? null : tanggal;
              });
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
              child: Row(
                children: [
                  _tanggalChip(tanggal, isToday),
                  const SizedBox(width: 9),
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: p.surface,
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(
                        color: p.border.withValues(alpha: .7),
                      ),
                    ),
                    child: Icon(
                      _ikonCuaca(cuaca),
                      size: 19,
                      color: cuaca == null ? p.hint : p.accent,
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                cuaca == null
                                    ? 'Di luar prakiraan cuaca'
                                    : (cuaca['cuaca'] ?? '-').toString(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppText.bodySm(
                                  context,
                                  color: p.title,
                                ).copyWith(fontWeight: FontWeight.w700),
                              ),
                            ),
                            if (risiko)
                              Padding(
                                padding: const EdgeInsets.only(left: 4),
                                child: Tooltip(
                                  message: 'Risiko hujan',
                                  child: Icon(
                                    Icons.warning_amber_rounded,
                                    size: 14,
                                    color: p.error,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _subjudulHari(cuaca, agenda, belum),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.micro(
                            context,
                            color: risiko ? p.error : p.subtitle,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    isExpanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    color: p.subtitle,
                    size: 20,
                  ),
                ],
              ),
            ),
          ),
          if (isExpanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _cuacaDetail(cuaca),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Agenda ${_namaHari[tanggal.weekday - 1]}, '
                          '${_dua(tanggal.day)} '
                          '${_namaBulan[tanggal.month - 1]}',
                          style: AppText.micro(
                            context,
                            color: p.subtitle,
                          ).copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () => _showAddScheduleDialog(tanggal),
                        style: TextButton.styleFrom(
                          minimumSize: const Size(0, 32),
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                        icon: const Icon(Icons.add_rounded, size: 15),
                        label: const Text('Tambah'),
                      ),
                    ],
                  ),
                  if (agenda.isEmpty)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: p.surface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: p.border.withValues(alpha: .7),
                        ),
                      ),
                      child: Text(
                        'Belum ada agenda untuk hari ini.',
                        style: AppText.caption(context),
                      ),
                    )
                  else
                    for (final item in agenda) _agendaTile(item),
                ],
              ),
            ),
        ],
      ),
    );
  }

  String _subjudulHari(
    Map<String, dynamic>? cuaca,
    List<_AgendaItem> agenda,
    int belum,
  ) {
    final bagian = <String>[];
    final max = cuaca?['suhu_max'];
    final min = cuaca?['suhu_min'];
    if (max != null && min != null) bagian.add('$max° / $min°');
    final peluang = _peluangHujan(cuaca);
    if (peluang != null) bagian.add('$peluang% hujan');
    if (agenda.isEmpty) {
      bagian.add('tidak ada agenda');
    } else {
      bagian.add('${agenda.length} agenda');
      if (belum > 0) bagian.add('$belum belum');
    }
    return bagian.join(' • ');
  }

  Widget _tanggalChip(DateTime tanggal, bool isToday) {
    final p = context.palette;
    return Container(
      width: 40,
      padding: const EdgeInsets.symmetric(vertical: 5),
      decoration: BoxDecoration(
        color: isToday ? p.primary : p.surface,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: isToday ? p.primary : p.border),
      ),
      child: Column(
        children: [
          Text(
            _namaHari[tanggal.weekday - 1],
            style: AppText.micro(
              context,
              color: isToday ? p.onPrimary : p.subtitle,
            ).copyWith(fontWeight: FontWeight.w700),
          ),
          Text(
            _dua(tanggal.day),
            style: AppText.bodySm(
              context,
              color: isToday ? p.onPrimary : p.title,
            ).copyWith(fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );
  }

  Widget _cuacaDetail(Map<String, dynamic>? cuaca) {
    final p = context.palette;
    if (cuaca == null) {
      return Text(
        'Tanggal ini di luar jangkauan prakiraan 14 hari. '
        'Cuaca akan muncul otomatis saat tanggalnya masuk jendela prakiraan.',
        style: AppText.caption(context),
      );
    }
    final peringatan = _peringatanCuaca(cuaca);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            _infoChip(
              Icons.thermostat_rounded,
              '${cuaca['suhu_max'] ?? cuaca['suhu'] ?? '-'}° / '
              '${cuaca['suhu_min'] ?? '-'}°',
            ),
            _infoChip(
              Icons.water_drop_outlined,
              '${_peluangHujan(cuaca) ?? '-'}% hujan',
            ),
            _infoChip(Icons.air_rounded, '${_angin(cuaca)} km/j'),
            _infoChip(
              Icons.opacity_rounded,
              '${_curahHujan(cuaca)?.toStringAsFixed(1) ?? '-'} mm',
            ),
            if (cuaca['kelembapan'] != null)
              _infoChip(
                Icons.thermostat_auto_rounded,
                '${cuaca['kelembapan']}% RH',
              ),
          ],
        ),
        if (peringatan != null) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
            decoration: BoxDecoration(
              color: p.error.withValues(alpha: .08),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: p.error.withValues(alpha: .25)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.warning_amber_rounded,
                  size: 16,
                  color: p.error,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    peringatan,
                    style: AppText.caption(
                      context,
                      color: p.error,
                    ).copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _infoChip(IconData icon, String label) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: p.border.withValues(alpha: .7)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: p.subtitle),
          const SizedBox(width: 4),
          Text(label, style: AppText.micro(context, color: p.title)),
        ],
      ),
    );
  }

  String? _peringatanCuaca(Map<String, dynamic> cuaca) {
    final curah = _curahHujan(cuaca) ?? 0;
    final peluang = _peluangHujan(cuaca) ?? 0;
    if (curah >= 20) {
      return 'Curah hujan tinggi (${curah.toStringAsFixed(1)} mm). '
          'Tunda pemupukan dan kurangi penyiraman.';
    }
    if (peluang >= 70) {
      return 'Peluang hujan $peluang%. Pertimbangkan menunda penyiraman.';
    }
    if (curah >= 10) {
      return 'Hujan ${curah.toStringAsFixed(1)} mm diprakirakan turun. '
          'Siapkan drainase bedengan.';
    }
    if (peluang >= 40) {
      return 'Ada peluang hujan $peluang%. Pantau kondisi tanah sebelum menyiram.';
    }
    return null;
  }

  int? _peluangHujan(Map<String, dynamic>? cuaca) {
    final nilai = cuaca?['kemungkinan_hujan_persen'];
    if (nilai is num) return nilai.toInt();
    if (cuaca?['kemungkinan_hujan'] == true) return 100;
    return null;
  }

  double? _curahHujan(Map<String, dynamic>? cuaca) {
    final nilai = cuaca?['curah_hujan_mm'];
    return nilai is num ? nilai.toDouble() : null;
  }

  String _angin(Map<String, dynamic>? cuaca) {
    final nilai = cuaca?['kecepatan_angin'];
    if (nilai is! num) return '-';
    return nilai % 1 == 0
        ? nilai.toStringAsFixed(0)
        : nilai.toStringAsFixed(1);
  }

  IconData _ikonCuaca(Map<String, dynamic>? cuaca) {
    final nama = (cuaca?['ikon'] ?? '').toString();
    switch (nama) {
      case 'wb_sunny_rounded':
        return Icons.wb_sunny_rounded;
      case 'cloud_rounded':
        return Icons.cloud_rounded;
      case 'fog_rounded':
        return Icons.foggy;
      case 'rainy_rounded':
        return Icons.water_drop_rounded;
      case 'ac_unit_rounded':
        return Icons.ac_unit_rounded;
      case 'shower_rounded':
        return Icons.grain_rounded;
      case 'thunderstorm_rounded':
        return Icons.thunderstorm_rounded;
    }
    final teks = (cuaca?['cuaca'] ?? '').toString().toLowerCase();
    if (teks.contains('petir') || teks.contains('badai')) {
      return Icons.thunderstorm_rounded;
    }
    if (teks.contains('hujan')) return Icons.water_drop_rounded;
    if (teks.contains('awan') ||
        teks.contains('mendung') ||
        teks.contains('kabut')) {
      return Icons.cloud_rounded;
    }
    return Icons.wb_sunny_rounded;
  }

  /// Tanggal (>= hari ini) yang punya agenda, urut dari yang terdekat.
  /// Backend menjaga minimal 14 hari berkegiatan sesuai interval lahan.
  List<DateTime> _tanggalBerkegiatan() {
    final hariIni = _dateOnly(DateTime.now());
    final tanggal = <DateTime>{};

    void tambah(dynamic nilai) {
      final hasil = _tanggalDari(nilai);
      if (hasil != null && !hasil.isBefore(hariIni)) tanggal.add(hasil);
    }

    for (final jadwal in _siramList) {
      tambah(jadwal['tanggal_jadwal']);
    }
    for (final jadwal in _pupukList) {
      tambah(jadwal['tanggal_jadwal']);
    }
    for (final kegiatan in _additionalSchedules) {
      final hasil = _dateOnly(kegiatan.date);
      if (!hasil.isBefore(hariIni)) tanggal.add(hasil);
    }
    return tanggal.toList()..sort();
  }

  List<_AgendaItem> _agendaPada(DateTime tanggal) {
    final hasil = <_AgendaItem>[];
    for (final jadwal in _siramList) {
      if (_tanggalDari(jadwal['tanggal_jadwal']) != tanggal) continue;
      hasil.add(
        _AgendaItem(
          jenis: _AgendaJenis.siram,
          id: (jadwal['id'] ?? '').toString(),
          judul: 'Penyiraman',
          catatan: 'Jadwal siram lahan',
          status: (jadwal['status'] ?? 'pending').toString(),
        ),
      );
    }
    for (final jadwal in _pupukList) {
      if (_tanggalDari(jadwal['tanggal_jadwal']) != tanggal) continue;
      final jenis = (jadwal['jenis_pupuk'] ?? '').toString().trim();
      hasil.add(
        _AgendaItem(
          jenis: _AgendaJenis.pupuk,
          id: (jadwal['id'] ?? '').toString(),
          judul: jenis.isEmpty ? 'Pemupukan' : 'Pemupukan • $jenis',
          catatan: 'Jadwal pupuk & nutrisi',
          status: (jadwal['status'] ?? 'pending').toString(),
        ),
      );
    }
    for (final kegiatan in _additionalSchedules) {
      if (_dateOnly(kegiatan.date) != tanggal) continue;
      hasil.add(
        _AgendaItem(
          jenis: _AgendaJenis.kegiatan,
          id: kegiatan.id,
          judul: kegiatan.name,
          catatan: kegiatan.description,
          status: kegiatan.status,
        ),
      );
    }
    return hasil;
  }

  /// Jadwal pending yang tanggalnya sudah lewat, supaya tidak hilang dari
  /// tampilan 14 hari ke depan.
  List<_AgendaItem> _agendaTerlewat() {
    final hariIni = _dateOnly(DateTime.now());
    final hasil = <_AgendaItem>[];
    void tambah(_AgendaJenis jenis, dynamic jadwal, String judul) {
      final tanggal = _tanggalDari(jadwal['tanggal_jadwal']);
      if (tanggal == null || !tanggal.isBefore(hariIni)) return;
      if ((jadwal['status'] ?? '').toString() == 'selesai') return;
      hasil.add(
        _AgendaItem(
          jenis: jenis,
          id: (jadwal['id'] ?? '').toString(),
          judul: judul,
          catatan: 'Terlewat • ${_labelTanggal(tanggal)}',
          status: (jadwal['status'] ?? 'pending').toString(),
        ),
      );
    }

    for (final jadwal in _siramList) {
      tambah(_AgendaJenis.siram, jadwal, 'Penyiraman');
    }
    for (final jadwal in _pupukList) {
      final jenis = (jadwal['jenis_pupuk'] ?? '').toString().trim();
      tambah(
        _AgendaJenis.pupuk,
        jadwal,
        jenis.isEmpty ? 'Pemupukan' : 'Pemupukan • $jenis',
      );
    }
    for (final kegiatan in _additionalSchedules) {
      final tanggal = _dateOnly(kegiatan.date);
      if (!tanggal.isBefore(hariIni) || kegiatan.status == 'selesai') {
        continue;
      }
      hasil.add(
        _AgendaItem(
          jenis: _AgendaJenis.kegiatan,
          id: kegiatan.id,
          judul: kegiatan.name,
          catatan: 'Terlewat • ${_labelTanggal(tanggal)}',
          status: kegiatan.status,
        ),
      );
    }
    return hasil;
  }

  String _labelTanggal(DateTime tanggal) =>
      '${_dua(tanggal.day)} ${_namaBulan[tanggal.month - 1]}';

  Widget _terlewatSection(List<_AgendaItem> terlewat) {
    if (terlewat.isEmpty) return const SizedBox.shrink();
    final p = context.palette;
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.fromLTRB(10, 4, 6, 4),
      decoration: BoxDecoration(
        color: p.error.withValues(alpha: .06),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: p.error.withValues(alpha: .22)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Icon(Icons.history_rounded, size: 16, color: p.error),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '${terlewat.length} jadwal terlewat',
                  style: AppText.bodySm(
                    context,
                    color: p.error,
                  ).copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              TextButton(
                onPressed: () => setState(
                  () => _tampilkanTerlewat = !_tampilkanTerlewat,
                ),
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 32),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                child: Text(_tampilkanTerlewat ? 'Tutup' : 'Lihat'),
              ),
            ],
          ),
          if (_tampilkanTerlewat) ...[
            for (final item in terlewat) _agendaTile(item),
            const SizedBox(height: 4),
          ],
        ],
      ),
    );
  }

  Widget _agendaTile(_AgendaItem item) {
    final p = context.palette;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final (ikon, warna) = switch (item.jenis) {
      _AgendaJenis.siram => (
        Icons.water_drop_rounded,
        const Color(0xFF0284C7),
      ),
      _AgendaJenis.pupuk => (Icons.science_rounded, const Color(0xFFB45309)),
      _AgendaJenis.kegiatan => (
        Icons.event_note_rounded,
        const Color(0xFF7C3AED),
      ),
    };
    final latar = warna.withValues(alpha: isDark ? .22 : .12);
    final catatan = item.catatan.isNotEmpty
        ? item.catatan
        : item.selesai
        ? 'Sudah dikerjakan'
        : 'Belum dikerjakan';
    final id = item.id;
    final bisaAksi = id != null && id.isNotEmpty;

    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: p.border.withValues(alpha: .7)),
      ),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: latar,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(ikon, size: 17, color: warna),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.judul,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.bodySm(
                    context,
                    color: p.title,
                  ).copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 1),
                Text(
                  catatan,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.micro(context, color: p.subtitle),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          if (item.selesai)
            const StatusBadge(label: 'Selesai', kind: BadgeKind.success)
          else if (item.jenis == _AgendaJenis.kegiatan)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: 'Tandai selesai',
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  padding: EdgeInsets.zero,
                  icon: Icon(
                    Icons.check_circle_outline_rounded,
                    size: 20,
                    color: p.accent,
                  ),
                  onPressed: bisaAksi
                      ? () => _selesaikanKegiatan(id)
                      : null,
                ),
                IconButton(
                  tooltip: 'Hapus',
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  padding: EdgeInsets.zero,
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    size: 20,
                    color: p.error,
                  ),
                  onPressed: bisaAksi ? () => _hapusKegiatan(id) : null,
                ),
              ],
            )
          else
            FilledButton.tonalIcon(
              onPressed: bisaAksi
                  ? item.jenis == _AgendaJenis.siram
                        ? () => _selesaikanSiram(id)
                        : () => _selesaikanPupuk(id)
                  : null,
              style: FilledButton.styleFrom(
                backgroundColor: p.accentSoft,
                foregroundColor: p.onAccentSoft,
                minimumSize: const Size(0, 34),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                textStyle: AppText.micro(
                  context,
                  color: p.onAccentSoft,
                ).copyWith(fontWeight: FontWeight.w700),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              icon: const Icon(Icons.check_rounded, size: 15),
              label: const Text('Selesai'),
            ),
        ],
      ),
    );
  }

  Widget _offlineNotice() {
    final p = context.palette;
    final waktu = _cuacaDariCache ? _cuacaCacheAt : _backendCacheAt;
    final pesan = _cuacaDariCache
        ? _cuacaPesanOffline
        : _backendPesanOffline;
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: p.surfaceAlt,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: p.border),
      ),
      child: Row(
        children: [
          Icon(Icons.cloud_off_rounded, size: 15, color: p.subtitle),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              'Menampilkan data tersimpan'
              '${waktu != null ? ' (${_formatJam(waktu)})' : ''}. '
              '${pesan ?? 'Periksa koneksi untuk memperbarui.'}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppText.micro(context, color: p.subtitle),
            ),
          ),
          TextButton(
            onPressed: () => _muatUlangSemua(),
            style: TextButton.styleFrom(
              minimumSize: const Size(0, 30),
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            child: const Text('Coba lagi'),
          ),
        ],
      ),
    );
  }

  Widget _errorBox(
    String judul,
    String pesan,
    Future<void> Function() muatUlang,
  ) {
    final p = context.palette;
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: p.error.withValues(alpha: .06),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: p.error.withValues(alpha: .25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.error_outline_rounded, size: 17, color: p.error),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  judul,
                  style: AppText.bodySm(
                    context,
                    color: p.error,
                  ).copyWith(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            pesan,
            style: AppText.micro(context, color: p.subtitle),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 6),
          OutlinedButton.icon(
            onPressed: muatUlang,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 34),
              padding: const EdgeInsets.symmetric(horizontal: 10),
            ),
            icon: const Icon(Icons.refresh_rounded, size: 15),
            label: const Text('Coba lagi'),
          ),
        ],
      ),
    );
  }

  Widget _kosongHari() {
    final p = context.palette;
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: p.surfaceAlt,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: p.border.withValues(alpha: .7)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.event_busy_rounded, size: 20, color: p.subtitle),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  'Jadwal tidak tersedia. Silakan perbarui jadwal untuk '
                  'menambahkan siram & pupuk berikutnya sesuai interval lahan.',
                  style: AppText.caption(context),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: syncing
                  ? null
                  : () => _muatUlangSemua(beriUmpanBalik: true),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(38),
                padding: const EdgeInsets.symmetric(horizontal: 10),
              ),
              icon: syncing
                  ? const SizedBox(
                      width: 15,
                      height: 15,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh_rounded, size: 17),
              label: const Text('Perbarui Jadwal'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _skeletonHari() {
    final p = context.palette;
    return Column(
      children: [
        for (var i = 0; i < 4; i++)
          Container(
            margin: const EdgeInsets.only(top: 8),
            height: 54,
            decoration: BoxDecoration(
              color: p.surfaceAlt,
              borderRadius: BorderRadius.circular(14),
            ),
          ),
      ],
    );
  }

  // ─────────────────────────────────────────────────────────────
  // Aksi simpan & hapus jadwal
  // ─────────────────────────────────────────────────────────────

  Future<void> _selesaikanSiram(String idJadwal) async {
    try {
      await selesaiPenyiraman(widget.idLahan, idJadwal);
      if (!mounted) return;
      showSuccessPopup(context, 'Jadwal siram ditandai selesai.');
      widget.onDataChanged?.call();
      await _loadBackend();
    } catch (e) {
      if (!mounted) return;
      showErrorPopup(context, 'Gagal menyelesaikan siram: ${pesanError(e)}');
    }
  }

  Future<void> _selesaikanPupuk(String idJadwal) async {
    try {
      await selesaiPemupukan(widget.idLahan, idJadwal);
      if (!mounted) return;
      showSuccessPopup(context, 'Jadwal pupuk ditandai selesai.');
      widget.onDataChanged?.call();
      await _loadBackend();
    } catch (e) {
      if (!mounted) return;
      showErrorPopup(context, 'Gagal menyelesaikan pupuk: ${pesanError(e)}');
    }
  }

  Future<void> _selesaikanKegiatan(String idJadwal) async {
    try {
      await selesaiJadwalKegiatan(widget.idLahan, idJadwal);
      if (!mounted) return;
      showSuccessPopup(context, 'Kegiatan ditandai selesai.');
      widget.onDataChanged?.call();
      await _loadBackend();
    } catch (e) {
      if (!mounted) return;
      showErrorPopup(context, 'Gagal menyelesaikan kegiatan: ${pesanError(e)}');
    }
  }

  Future<void> _hapusKegiatan(String idJadwal) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus jadwal?'),
        content: const Text('Jadwal kegiatan ini akan dihapus permanen.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: context.palette.error,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    try {
      await hapusJadwalKegiatan(widget.idLahan, idJadwal);
      if (!mounted) return;
      showSuccessPopup(context, 'Jadwal dihapus.');
      await _loadBackend();
    } catch (e) {
      if (!mounted) return;
      showErrorPopup(context, 'Gagal menghapus: ${pesanError(e)}');
    }
  }

  Future<void> _showAddScheduleDialog([DateTime? tanggal]) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) =>
          _AddScheduleDialog(idLahan: widget.idLahan, initialDate: tanggal),
    );
    if (confirmed != true || !mounted) return;
    showSuccessPopup(context, 'Jadwal kegiatan tersimpan.');
    await _loadBackend();
  }

  // ─────────────────────────────────────────────────────────────
  // Bagian atas & bawah halaman
  // ─────────────────────────────────────────────────────────────

  Widget _plotInfo() {
    return CapseeCard(
      padding: const EdgeInsets.all(AppSpace.tile),
      child: Row(
        children: [
          _iconBox(Icons.local_florist, context.palette.accentSoft),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Petak Rawit Blok A • Umur 3 Bln',
                  style: AppText.bodySm(
                    context,
                    color: context.palette.title,
                  ).copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(
                  'Fase Berbuah Aktif (Generatif II)',
                  style: AppText.bodySm(context),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _actions() {
    final p = context.palette;
    final memuat = _sedangMemuat || syncing;
    return Column(
      children: [
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: () {
              setState(() => activitySaved = true);
              showSuccessPopup(context, 'Tersimpan di Jurnal Petani!');
            },
            icon: Icon(
              activitySaved ? Icons.done_all : Icons.assignment_turned_in,
            ),
            label: Text(
              activitySaved
                  ? 'Tersimpan di Jurnal Petani!'
                  : 'Catat Realisasi Pupuk / Siram',
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: p.primary,
              foregroundColor: p.onPrimary,
              minimumSize: const Size.fromHeight(48),
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
            ),
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: memuat
                ? null
                : () => _muatUlangSemua(beriUmpanBalik: true),
            style: OutlinedButton.styleFrom(
              foregroundColor: p.title,
              side: BorderSide(color: p.border),
              minimumSize: const Size.fromHeight(48),
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
            ),
            icon: memuat
                ? const SizedBox(
                    width: 17,
                    height: 17,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.cloud_sync_rounded),
            label: const Text('Perbarui Cuaca & Jadwal'),
          ),
        ),
      ],
    );
  }

  Widget _iconBox(IconData icon, Color background, {Color? iconColor}) {
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AppSpace.radiusTile),
      ),
      child: Icon(icon, color: iconColor ?? context.palette.primary, size: 21),
    );
  }
}

/// Dialog tambah jadwal kegiatan. Controller dimiliki widget ini supaya
/// tidak di-dispose saat animasi tutup dialog masih berjalan.
class _AddScheduleDialog extends StatefulWidget {
  final String idLahan;
  final DateTime? initialDate;

  const _AddScheduleDialog({required this.idLahan, this.initialDate});

  @override
  State<_AddScheduleDialog> createState() => _AddScheduleDialogState();
}

class _AddScheduleDialogState extends State<_AddScheduleDialog> {
  final TextEditingController _nama = TextEditingController();
  final TextEditingController _deskripsi = TextEditingController();
  late DateTime _tanggal;
  bool _menyimpan = false;

  @override
  void initState() {
    super.initState();
    final awal = widget.initialDate ?? DateTime.now();
    _tanggal = _tanggalSaja(awal);
  }

  @override
  void dispose() {
    _nama.dispose();
    _deskripsi.dispose();
    super.dispose();
  }

  String get _tanggalIso =>
      '${_tanggal.year.toString().padLeft(4, '0')}-'
      '${_tanggal.month.toString().padLeft(2, '0')}-'
      '${_tanggal.day.toString().padLeft(2, '0')}';

  Future<void> _pilihTanggal() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _tanggal,
      firstDate: _tanggalSaja(DateTime.now()),
      lastDate: DateTime(2100),
    );
    if (picked == null || !mounted) return;
    setState(() => _tanggal = _tanggalSaja(picked));
  }

  Future<void> _simpan() async {
    setState(() => _menyimpan = true);
    try {
      await tambahJadwalKegiatan(
        idLahan: widget.idLahan,
        namaKegiatan: _nama.text.trim(),
        tanggalJadwal: _tanggalIso,
        deskripsi: _deskripsi.text.trim(),
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _menyimpan = false);
      showErrorPopup(context, 'Gagal menambah jadwal: ${pesanError(e)}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final bisaSimpan = _nama.text.trim().isNotEmpty && !_menyimpan;

    return AlertDialog(
      title: const Text('Jadwal Tambahan'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _nama,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Nama kegiatan',
                border: OutlineInputBorder(),
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _menyimpan ? null : _pilihTanggal,
                icon: const Icon(Icons.calendar_month),
                label: Text(_formatTanggalPanjang(_tanggal)),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _deskripsi,
              textCapitalization: TextCapitalization.sentences,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(
                labelText: 'Deskripsi',
                alignLabelWithHint: true,
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _menyimpan ? null : () => Navigator.of(context).pop(false),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: bisaSimpan ? _simpan : null,
          child: Text(_menyimpan ? 'Menyimpan…' : 'Tambah'),
        ),
      ],
    );
  }
}
