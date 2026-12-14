import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:printing/printing.dart';
import 'package:showcaseview/showcaseview.dart';

import '../../core/app_text.dart';
import '../../core/app_theme.dart';
import '../../core/ml/chili_object_validator.dart';
import '../../core/ml/fruit_detector.dart';
import '../../core/ml/image_quality_validator.dart';
import '../../core/ml/leaf_detector.dart';
import '../../core/ml/model_config.dart';
import '../../core/ml/model_loader.dart';
import '../../core/pdf_riwayat.dart';
import '../../models/activity_log.dart';
import '../../models/land_data.dart';
import '../../widgets/land_card.dart';
import '../scan/scan_buah_result_screen.dart';
import '../scan/scan_daun_result_screen.dart';
import '../scan/scan_validasi_gagal_screen.dart';
import '../scan/treatment_recommendation_screen.dart';
import 'tab_jadwal.dart';
import 'tambah_lahan_page.dart';
import '../../services/services.dart';
import '../../widgets/popup_notifikasi.dart';
import '../../widgets/ui_kit.dart';
import '../../widgets/in_app_scan_camera.dart';
import '../../widgets/scan_crop_screen.dart';
import '../../widgets/feature_tour.dart';

class LandDetailScreen extends StatefulWidget {
  final LandData land;
  final int initialTab;
  final VoidCallback? onBack;
  final Future<void> Function()? onScanSaved;

  /// Dipanggil saat ikon profil di AppBar ditekan — berpindah ke
  /// halaman Akun pada dashboard.
  final VoidCallback? onBukaAkun;

  const LandDetailScreen({
    super.key,
    required this.land,
    this.initialTab = 2,
    this.onBack,
    this.onScanSaved,
    this.onBukaAkun,
  });

  @override
  State<LandDetailScreen> createState() => _LandDetailScreenState();
}

class _LandDetailScreenState extends State<LandDetailScreen> {
  late int _tabIndex;
  String _filter = 'Semua Aktivitas';

  // Data lahan yang bisa berubah setelah diedit.
  late LandData _land = widget.land;
  List<ActivityLog> _activityLogs = [];
  bool _riwayatLoading = true;
  String? _riwayatError;

  // State alur scan.
  bool _isAnalyzing = false;
  bool _hasilScanTersimpan = false;
  bool _cameraOpen = false;
  XFile? _selectedImage;
  Uint8List? _selectedImageBytes;
  String _bagianTanaman = 'otomatis';
  String? _hasilStatusModel;
  String? _hasilLabelModel;
  double? _hasilSkorModel;
  String _selectedPetak = 'A';
  final TextEditingController _catatanController = TextEditingController();
  final PageController _bagianController = PageController(
    initialPage: 0,
    viewportFraction: 0.88,
  );
  Map<String, dynamic>? _scanResult;
  Map<String, String>? _scanKeterangan;

  // Penanda sinkronisasi posisi carousel bagian tanaman.
  bool _sinkronBagianTerjadwal = false;

  // Foto profil pengguna untuk ikon di AppBar (kosong = pakai ikon dummy).
  String _fotoProfilUrl = '';

  // ── State cuaca ──
  Map<String, dynamic>? _cuaca; // prakiraan[0]
  bool _cuacaLoading = true;
  bool _cuacaError = false;
  String _cuacaErrorMsg = '';
  final GlobalKey _editLandTourKey = GlobalKey();
  final GlobalKey _detailTabsTourKey = GlobalKey();
  bool _detailTourScheduled = false;

  @override
  void initState() {
    super.initState();
    FeatureTour.register();
    _tabIndex = widget.initialTab.clamp(0, 2).toInt();
    _cameraOpen = _tabIndex == 0;
    _loadCuaca();
    _muatFotoProfil();
    if (_tabIndex == 2) _loadRiwayat(showLoading: true);
    _scheduleDetailTour();
  }

  /// Muat foto profil pengguna untuk ikon di pojok kanan atas. Gagal muat
  /// tidak masalah — ikon dummy tetap dipakai.
  Future<void> _muatFotoProfil() async {
    try {
      final profil = await getProfil();
      if (!mounted) return;
      setState(() {
        _fotoProfilUrl = (profil['foto_url'] ?? '').toString().trim();
      });
    } catch (_) {
      // Biarkan ikon dummy jika profil tidak bisa dimuat.
    }
  }

  void _scheduleDetailTour() {
    if (_detailTourScheduled) return;
    // Saat masuk langsung ke tab Jadwal, biarkan panduan Jadwal yang tampil.
    // Dua tour yang saling menutup bisa membuat tombol Next terasa macet.
    if (_tabIndex == 1) return;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      _detailTourScheduled = true;
      await FeatureTour.start(
        pageKey: 'detail_lahan',
        keys: [_editLandTourKey, _detailTabsTourKey],
      );
    });
  }

  @override
  void dispose() {
    _catatanController.dispose();
    _bagianController.dispose();
    // Lepaskan interpreter TFLite saat layar scan ditutup.
    ModelLoader.disposeAll();
    super.dispose();
  }

  Future<void> _loadCuaca() async {
    final idLahan = _land.id;
    if (idLahan == null || idLahan.isEmpty) {
      setState(() {
        _cuacaLoading = false;
        _cuacaError = true;
        _cuacaErrorMsg = 'Lahan belum tersinkron.';
      });
      return;
    }
    if (mounted) {
      setState(() {
        _cuacaLoading = true;
        _cuacaError = false;
        _cuacaErrorMsg = '';
      });
    }
    try {
      final data = await getCuacaLahan(idLahan);
      final prakiraan = data['prakiraan'] as List?;
      if (mounted) {
        setState(() {
          _cuaca = (prakiraan != null && prakiraan.isNotEmpty)
              ? prakiraan[0] as Map<String, dynamic>
              : null;
          _cuacaLoading = false;
          _cuacaError = _cuaca == null;
          if (_cuacaError) _cuacaErrorMsg = 'Data cuaca kosong.';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _cuacaLoading = false;
          _cuacaError = true;
          _cuacaErrorMsg = pesanError(e);
        });
      }
    }
  }

  Future<void> _openEditLahan() async {
    final id = _land.id;
    if (id == null || id.isEmpty) {
      _showError('Data lahan belum tersinkron, tidak bisa diedit.');
      return;
    }

    final result = await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => TambahLahanPage(initial: _land, idLahan: id),
      ),
    );

    // TambahLahanPage mengembalikan true jika simpan sukses → muat ulang dari server.
    if (result == true && mounted) {
      try {
        final fresh = await getDetailLahan(id);
        if (!mounted) return;
        setState(() {
          _land = landDataFromMap(fresh);
        });
      } catch (_) {
        // Biarkan data lama tampil; user bisa refresh manual.
      }
      _loadCuaca();
    }
  }

  Future<void> _openHapusLahan() async {
    final id = _land.id;
    if (id == null || id.isEmpty) {
      _showError('Data lahan belum tersinkron, tidak bisa dihapus.');
      return;
    }

    final konfirmasi = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Hapus Lahan?', style: AppText.title(dialogContext)),
        content: Text(
          'Lahan "${_land.name}" beserta seluruh jadwal dan riwayatnya akan '
          'dihapus permanen. Tindakan ini tidak bisa dibatalkan.',
          style: AppText.body(dialogContext),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: context.palette.error,
            ),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );

    if (konfirmasi != true || !mounted) return;

    try {
      await hapusLahan(id);
      if (!mounted) return;
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      _showError('Gagal menghapus lahan: ${pesanError(e)}');
    }
  }

  static const _filters = [
    'Semua Aktivitas',
    'Diagnosa Scan',
    'Penyiraman',
    'Pemupukan',
    'Kegiatan Lain',
  ];

  List<ActivityLog> get _visibleLogs {
    if (_filter == 'Semua Aktivitas') return _activityLogs;
    switch (_filter) {
      case 'Diagnosa Scan':
        return _activityLogs
            .where((l) => l.category == ActivityCategory.scan)
            .toList();
      case 'Penyiraman':
        return _activityLogs
            .where((l) => l.category == ActivityCategory.irrigation)
            .toList();
      case 'Pemupukan':
        return _activityLogs
            .where((l) => l.category == ActivityCategory.fertilizer)
            .toList();
      case 'Kegiatan Lain':
        return _activityLogs
            .where(
              (l) =>
                  l.category == ActivityCategory.other ||
                  l.category == ActivityCategory.alert,
            )
            .toList();
      default:
        return _activityLogs;
    }
  }

  Future<void> _loadRiwayat({bool showLoading = false}) async {
    final idLahan = (_land.id ?? '').trim();
    if (idLahan.isEmpty) {
      _riwayatLoading = false;
      _riwayatError = 'Data lahan belum tersinkron.';
      return;
    }

    if (showLoading && mounted) {
      setState(() {
        _riwayatLoading = true;
        _riwayatError = null;
      });
    }

    try {
      final rows = await getRiwayat(idLahan);
      final logs = rows.map(ActivityLog.fromMap).toList();
      if (!mounted) return;
      setState(() {
        _activityLogs = logs;
        _riwayatLoading = false;
        _riwayatError = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _riwayatLoading = false;
        _riwayatError = pesanError(e);
      });
    }
  }

  void _showTodo(String message) {
    if (!mounted) return;
    showInfoPopup(context, message);
  }

  void _showError(String message) {
    if (!mounted) return;
    showErrorPopup(context, message);
  }

  void _openScanCamera() {
    final idLahan = (_land.id ?? '').trim();
    if (idLahan.isEmpty) {
      _showError(
        'Pilih/buka lahan dulu sebelum scan agar foto tidak terbuang.',
      );
      return;
    }
    if (_isAnalyzing) return;
    setState(() {
      _clearSelectedScan();
      _cameraOpen = true;
    });
  }

  void _clearSelectedScan() {
    _selectedImage = null;
    _selectedImageBytes = null;
    _hasilScanTersimpan = false;
    _hasilStatusModel = null;
    _hasilLabelModel = null;
    _hasilSkorModel = null;
    _scanResult = null;
    _scanKeterangan = null;
  }

  void _handleCapture(ScanCapture capture) {
    setState(() {
      _selectedImage = capture.file;
      _selectedImageBytes = capture.bytes;
      _bagianTanaman = capture.bagianTanaman;
      _cameraOpen = false;
      _scanResult = null;
      _scanKeterangan = null;
      _hasilStatusModel = null;
      _hasilLabelModel = null;
      _hasilSkorModel = null;
    });
    // Selaraskan posisi carousel dengan pilihan dari kamera (dengan retry
    // sampai PageView terpasang — form bisa masih di luar viewport).
    _scheduleSinkronBagian();
  }

  void _closeScanCamera() {
    if (mounted) setState(() => _cameraOpen = false);
  }

  int _bagianPageIndex(String bagian) => switch (bagian) {
    'daun' => 1,
    'buah' => 2,
    _ => 0,
  };

  String _bagianFromPage(int index) => switch (index) {
    1 => 'daun',
    2 => 'buah',
    _ => 'otomatis',
  };

  /// Perbarui pilihan bagian tanaman (dipakai oleh kartu maupun geseran).
  /// Hasil pemeriksaan lalu dianggap basi dan direset.
  void _setBagian(String bagian) {
    setState(() {
      _bagianTanaman = bagian;
      _scanResult = null;
      _scanKeterangan = null;
    });
  }

  /// Ketuk kartu bagian tanaman: pilih bagian itu lalu geser carousel-nya
  /// ke posisinya. Pilihan manual selalu diperbolehkan — model yang dipakai
  /// "Periksa" selalu mengikuti pilihan terakhir di sini.
  void _pilihBagianDariKartu(String bagian) {
    if (_isAnalyzing) return;
    _setBagian(bagian);
    _scheduleSinkronBagian();
  }

  /// Jadwalkan penyesuaian posisi carousel ke pilihan [_bagianTanaman]
  /// setelah frame berikutnya. Posisi bisa saja belum terpasang (form baru
  /// muncul / masih di luar viewport) atau ter-reset saat form tampil ulang.
  void _scheduleSinkronBagian() {
    if (_sinkronBagianTerjadwal || !mounted || _selectedImage == null) return;
    _sinkronBagianTerjadwal = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _sinkronBagianTerjadwal = false;
      _sinkronHalamanBagian(percobaan: 0);
    });
  }

  /// Posisi carousel harus selalu mengikuti pilihan bagian — pilihan di
  /// state adalah sumber kebenaran, bukan sebaliknya. Tanpa ini, pilihan
  /// dari kamera bisa "hilang" ketika carousel belum terpasang saat
  /// `jumpToPage` dipanggil, sehingga Periksa jadi jalan seperti Otomatis.
  void _sinkronHalamanBagian({required int percobaan}) {
    if (!mounted || _selectedImage == null) return;
    final target = _bagianPageIndex(_bagianTanaman);
    if (_bagianController.hasClients) {
      final halaman = _bagianController.page;
      if (halaman == null) {
        // Position belum siap (dimensi belum dihitung) — coba lagi nanti.
        if (percobaan >= 10) return;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _sinkronHalamanBagian(percobaan: percobaan + 1);
        });
        return;
      }
      if (halaman.round() != target) {
        _bagianController.jumpToPage(target);
      }
      return;
    }
    // PageView belum terpasang — coba lagi pada frame berikutnya.
    if (percobaan >= 10) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _sinkronHalamanBagian(percobaan: percobaan + 1);
    });
  }

  /// Jalankan kedua model lalu pilih yang paling yakin.
  ///
  /// Ini mencegah daun diproses oleh model buah (atau sebaliknya) ketika
  /// pengguna tidak sempat mengubah pilihan bagian tanaman.
  Future<_AutoDetectResult?> _deteksiOtomatis(Uint8List bytes) async {
    final hasilDaun = await LeafDetector().detect(bytes);
    final hasilBuah = await FruitDetector().detect(bytes);

    final skorDaun = hasilDaun.topDetection?.confidence ?? 0.0;
    final skorBuah = hasilBuah.topDetection?.confidence ?? 0.0;

    if (skorDaun < ModelConfig.autoDetectMinConfidence &&
        skorBuah < ModelConfig.autoDetectMinConfidence) {
      return null;
    }

    return skorDaun >= skorBuah
        ? _AutoDetectResult('daun')
        : _AutoDetectResult('buah');
  }

  Future<bool> _simpanHasilScan() async {
    if (_hasilScanTersimpan) return true;

    final idLahan = (_land.id ?? '').trim();
    final image = _selectedImage;
    if (idLahan.isEmpty || image == null) {
      if (mounted) {
        await showErrorPopup(
          context,
          'Lahan dan gambar scan harus tersedia sebelum disimpan.',
        );
      }
      return false;
    }

    try {
      await uploadScan(
        file: image,
        idLahan: idLahan,
        bagianTanaman: _bagianTanaman,
        statusHasil: _hasilStatusModel,
        labelHasil: _hasilLabelModel,
        skorKeyakinan: _hasilSkorModel,
      );
    } catch (e) {
      if (mounted) {
        await showErrorPopup(
          context,
          'Hasil scan gagal disimpan.\n${pesanError(e)}',
        );
      }
      return false;
    }

    _hasilScanTersimpan = true;
    await widget.onScanSaved?.call();
    await _loadRiwayat(showLoading: true);
    return true;
  }

  Future<void> _handleAnalyze() async {
    final idLahan = (_land.id ?? '').trim();
    if (idLahan.isEmpty) {
      _showError(
        'Pilih/buka lahan dulu sebelum scan agar foto tidak terbuang.',
      );
      return;
    }
    final image = _selectedImage;
    if (image == null) {
      _showError('Ambil atau pilih gambar terlebih dahulu.');
      return;
    }

    final pilihanBagian = _bagianTanaman;
    final bytes = _selectedImageBytes;
    if (bytes == null) {
      _showError('Gagal membaca file gambar.');
      return;
    }

    setState(() {
      _isAnalyzing = true;
      _hasilScanTersimpan = false;
    });

    try {
      // ── 1. Validasi kualitas gambar ──────────────────────────────────────
      final qualityValidator = const ImageQualityValidator();
      final qualityResult = await qualityValidator.validate(bytes);
      if (!qualityResult.isValid) {
        if (!mounted) return;
        setState(() => _isAnalyzing = false);
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => ScanValidasiGagalScreen(
              kind: ScanProblemKind.imageTechnical,
              customMessage: qualityResult.reason,
              onAmbilUlang: _openScanCamera,
              onPilihLain: () => _pickFromGallery(),
            ),
          ),
        );
        return;
      }

      // ── 2. Validasi objek cabai (stub – siap diintegrasikan) ─────────────
      final chiValidator = const ChiliObjectValidator();
      final bagianValidasi = pilihanBagian == 'buah' ? 'buah' : 'daun';
      final chiResult = await chiValidator.validate(bytes, bagianValidasi);
      if (!chiResult.isValid) {
        if (!mounted) return;
        setState(() => _isAnalyzing = false);
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => ScanValidasiGagalScreen(
              kind: bagianValidasi == 'daun'
                  ? ScanProblemKind.invalidLeaf
                  : ScanProblemKind.invalidFruit,
              customMessage: chiResult.reason,
              onAmbilUlang: _openScanCamera,
              onPilihLain: () => _pickFromGallery(),
            ),
          ),
        );
        return;
      }

      // ── 3a. Deteksi otomatis & inferensi model daun ──────────────────────
      String bagian = pilihanBagian;

      if (pilihanBagian == 'otomatis') {
        final otomatis = await _deteksiOtomatis(bytes);
        if (otomatis == null) {
          if (!mounted) return;
          setState(() => _isAnalyzing = false);
          await Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => ScanValidasiGagalScreen(
                kind: ScanProblemKind.invalidLeaf,
                customMessage:
                    'Belum ditemukan objek daun atau buah cabai yang dapat '
                    'dikenali. Pilih bagian tanaman secara manual atau ambil '
                    'gambar ulang dengan objek yang lebih jelas.',
                onAmbilUlang: _openScanCamera,
                onPilihLain: () => _pickFromGallery(),
              ),
            ),
          );
          return;
        }
        bagian = otomatis.bagian;
        if (mounted) {
          setState(() {
            _bagianTanaman = bagian;
          });
          _scheduleSinkronBagian();
        }
      }

      // ── 3. Inferensi model daun (YOLOv5n) ──────────────────────────────
      if (bagian == 'daun') {
        final detector = LeafDetector();
        final leafResult = await detector.detect(bytes);
        if (!mounted) return;
        setState(() => _isAnalyzing = false);

        // Jika tidak ada deteksi sama sekali, hindari reduce pada list kosong
        // dan tampilkan alur validasi gagal seperti pada inferensi buah.
        if (leafResult.isEmpty) {
          await Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => ScanValidasiGagalScreen(
                kind: ScanProblemKind.invalidLeaf,
                customMessage:
                    'Belum ditemukan objek daun cabai yang dapat dikenali. '
                    'Silakan ambil gambar ulang.',
                onAmbilUlang: _openScanCamera,
                onPilihLain: () => _pickFromGallery(),
              ),
            ),
          );
          return;
        }

        setState(() {
          _isAnalyzing = false;
          _hasilStatusModel = leafResult.isHealthy ? 'sehat' : 'tidak_sehat';
          _hasilLabelModel = leafResult.detections
              .map((d) => d.className)
              .toSet()
              .join(', ');
          _hasilSkorModel = leafResult.detections
              .map((detection) => detection.confidencePercent)
              .reduce((a, b) => a > b ? a : b);
        });

        await Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => ScanDaunResultScreen(
              imageBytes: bytes,
              result: leafResult,
              imageWidth: leafResult.imageWidth,
              imageHeight: leafResult.imageHeight,
              onScanUlang: _openScanCamera,
              onSimpan: _simpanHasilScan,
            ),
          ),
        );
        if (mounted) setState(_clearSelectedScan);
        return;
      }

      // ── 3b. Inferensi model buah (YOLOv5n) ──────────────────────────────
      if (bagian == 'buah') {
        final detector = FruitDetector();
        final fruitResult = await detector.detect(bytes);
        if (!mounted) return;
        setState(() => _isAnalyzing = false);

        final problemKind = ScanProblemKind.invalidFruit;
        final objectLabel = 'buah cabai';

        // Jika tidak ada deteksi sama sekali, navigasi ke screen gagal
        if (fruitResult.isEmpty) {
          await Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => ScanValidasiGagalScreen(
                kind: problemKind,
                customMessage:
                    'Belum ditemukan objek $objectLabel yang dapat dikenali. '
                    'Silakan ambil gambar ulang.',
                onAmbilUlang: _openScanCamera,
                onPilihLain: () => _pickFromGallery(),
              ),
            ),
          );
          return;
        }

        // Gerbang plausibilitas opsional (nonaktif secara default).
        final topConfidence = fruitResult.detections
            .map((d) => d.confidence)
            .reduce(math.max);
        final plausibility = chiValidator.evaluateConfidence(
          scanType: bagian,
          topConfidence: topConfidence,
        );
        if (!plausibility.isValid) {
          await Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => ScanValidasiGagalScreen(
                kind: problemKind,
                customMessage: plausibility.reason,
                onAmbilUlang: _openScanCamera,
                onPilihLain: _pickFromGallery,
              ),
            ),
          );
          return;
        }

        setState(() {
          _isAnalyzing = false;
          _hasilStatusModel = fruitResult.isHealthy ? 'sehat' : 'tidak_sehat';
          _hasilLabelModel = fruitResult.detections
              .map((detection) => detection.className)
              .toSet()
              .join(', ');
          _hasilSkorModel = fruitResult.detections
              .map((detection) => detection.confidencePercent)
              .reduce((a, b) => a > b ? a : b);
        });

        await Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => ScanBuahResultScreen(
              imageBytes: bytes,
              result: fruitResult,
              imageWidth: fruitResult.imageWidth,
              imageHeight: fruitResult.imageHeight,
              onScanUlang: _openScanCamera,
              onSimpan: _simpanHasilScan,
            ),
          ),
        );
        if (mounted) setState(_clearSelectedScan);
        return;
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isAnalyzing = false);

      // Penolakan dari backend (bila jalur API dipakai kembali) untuk gambar
      // yang bukan tanaman cabai.
      if (e is ApiException && e.code == apiCodeNotChiliPlant) {
        setState(() {
          _scanResult = null;
          _scanKeterangan = null;
        });
        if (!mounted) return;
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => ScanValidasiGagalScreen(
              kind: _bagianTanaman == 'daun'
                  ? ScanProblemKind.invalidLeaf
                  : ScanProblemKind.invalidFruit,
              customMessage:
                  'Capsee hanya dapat memeriksa daun atau buah cabai. '
                  'Ambil gambar tanaman cabai dan pastikan bagian tersebut '
                  'terlihat jelas di dalam bingkai.',
              onAmbilUlang: _openScanCamera,
              onPilihLain: _pickFromGallery,
            ),
          ),
        );
        return;
      }

      // Bedakan gagal memuat model dengan kegagalan inference lainnya.
      final errorMsg = e.toString();
      final isModelLoadFailure =
          errorMsg.contains('assets/models') ||
          errorMsg.contains('Gagal memuat model TFLite');
      if (isModelLoadFailure) {
        _showError(
          'Model TFLite belum tersedia atau gagal dimuat.\n'
          'Pastikan file yolov5n-daun.tflite (daun) dan yolov5n.tflite (buah) '
          'sudah diletakkan di folder assets/models/ dan flutter pub get sudah dijalankan.\n\n'
          'Detail: $errorMsg',
        );
      } else {
        if (!mounted) return;
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => ScanValidasiGagalScreen(
              kind: ScanProblemKind.inferenceError,
              customMessage:
                  'Terjadi kesalahan saat memproses gambar: ${pesanError(e)}',
              onAmbilUlang: _openScanCamera,
              onPilihLain: _pickFromGallery,
            ),
          ),
        );
      }
    } finally {
      if (mounted && _isAnalyzing) {
        setState(() => _isAnalyzing = false);
      }
    }
  }

  /// Ambil gambar dari galeri (diperlukan oleh ScanValidasiGagalScreen).
  Future<void> _pickFromGallery() async {
    final picker = ImagePicker();
    try {
      final file = await picker.pickImage(source: ImageSource.gallery);
      if (file == null || !mounted) return;
      final originalBytes = await file.readAsBytes();
      if (!mounted) return;
      // Biarkan pengguna memilih area yang dipindai sebelum dianalisis.
      final bytes = await ScanCropScreen.open(context, originalBytes);
      if (bytes == null || !mounted) return;
      setState(() {
        _selectedImage = XFile.fromData(
          bytes,
          name: 'capsee-scan.png',
          mimeType: 'image/png',
        );
        _selectedImageBytes = bytes;
        _cameraOpen = false;
        _scanResult = null;
        _scanKeterangan = null;
      });
    } catch (e) {
      if (mounted) _showError('Gagal membuka galeri: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.palette.background,
      appBar: _buildAppBar(),
      body: Column(
        children: [
          Showcase(
            key: _detailTabsTourKey,
            title: 'Fitur detail lahan',
            description:
                'Gunakan tab Scan, Jadwal, dan Riwayat untuk memantau lahan secara lengkap.',
            child: _buildTabSelector(),
          ),
          Expanded(
            child: switch (_tabIndex) {
              0 => _buildScanTab(),
              1 => TabJadwal(
                idLahan: _land.id ?? '',
                onDataChanged: () => _loadRiwayat(showLoading: true),
              ),
              _ => _buildRiwayatTab(),
            },
          ),
        ],
      ),
    );
  }

  Widget _buildScanTab() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        _buildScanPlotCard(),
        const SizedBox(height: 14),
        _buildScanSectionLabel(
          'Gambar Scan',
          _cameraOpen
              ? 'Pilih bagian tanaman lalu ambil foto dari kamera internal.'
              : 'Foto sudah siap untuk diperiksa.',
        ),
        const SizedBox(height: 10),
        if (_cameraOpen)
          InAppScanCamera(
            initialBagianTanaman: _bagianTanaman,
            onConfirmed: _handleCapture,
            onClose: _closeScanCamera,
          )
        else ...[
          _buildViewfinder(),
          const SizedBox(height: 12),
          _buildPickImageButton(),
        ],
        if (_selectedImage != null) ...[
          const SizedBox(height: 18),
          _buildScanDetailsForm(),
          const SizedBox(height: 14),
          _buildAnalyzeButton(),
        ],
        if (_scanResult != null) ...[
          const SizedBox(height: 16),
          _buildScanResultCard(),
        ],
        const SizedBox(height: 20),
        _buildScanTelemetryCard(),
      ],
    );
  }

  Widget _buildScanSectionLabel(String title, String? subtitle) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: AppText.title(context)),
        if (subtitle != null) ...[
          const SizedBox(height: 2),
          Text(subtitle, style: AppText.bodySm(context)),
        ],
      ],
    );
  }

  Widget _buildViewfinder() {
    final p = context.palette;
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppSpace.radiusCard),
      child: AspectRatio(
        aspectRatio: 4 / 3,
        child: _selectedImageBytes == null
            ? Container(
                color: p.surfaceAlt,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.add_a_photo_outlined, size: 52, color: p.icon),
                    const SizedBox(height: 10),
                    Text(
                      'Gambar scan akan tampil di sini',
                      style: AppText.bodySm(context),
                    ),
                  ],
                ),
              )
            : Image.memory(
                _selectedImageBytes!,
                width: double.infinity,
                fit: BoxFit.cover,
              ),
      ),
    );
  }

  Widget _buildPickImageButton() {
    final p = context.palette;
    return SizedBox(
      width: double.infinity,
      height: 48,
      child: OutlinedButton.icon(
        onPressed: _isAnalyzing ? null : _openScanCamera,
        style: OutlinedButton.styleFrom(
          foregroundColor: p.title,
          side: BorderSide(color: p.primary),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppSpace.radiusTile),
          ),
        ),
        icon: const Icon(Icons.photo_camera_rounded, size: 19),
        label: Text(
          _selectedImage == null ? 'Buka Kamera / Galeri' : 'Ganti Foto',
        ),
      ),
    );
  }

  Widget _buildScanDetailsForm() {
    final p = context.palette;
    // Saat form tampil (termasuk tampil ulang setelah pindah tab),
    // pastikan posisi carousel sejajar dengan pilihan bagian tanaman.
    _scheduleSinkronBagian();
    return CapseeCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Keterangan Pemeriksaan', style: AppText.subtitle(context)),
          const SizedBox(height: 4),
          Text(
            'Pilih Otomatis agar Capsee menentukan daun/buah sendiri, '
            'atau geser untuk memilih manual.',
            style: AppText.bodySm(context),
          ),
          const SizedBox(height: 14),
          Text('Bagian tanaman', style: AppText.body(context)),
          const SizedBox(height: 8),
          SizedBox(
            height: 104,
            child: IgnorePointer(
              // Kunci hanya saat model sedang berjalan — di luar itu
              // pilihan bagian bebas diubah agar model bisa diganti.
              ignoring: _isAnalyzing,
              child: PageView(
                controller: _bagianController,
                onPageChanged: (index) {
                  if (_isAnalyzing) return;
                  final bagian = _bagianFromPage(index);
                  // Abaikan jika tidak berubah (mis. notifikasi dari
                  // penyesuaian posisi hasil sinkronisasi).
                  if (bagian != _bagianTanaman) _setBagian(bagian);
                },
                children: [
                  _plantPartSlide(
                    bagian: 'otomatis',
                    icon: Icons.auto_awesome_outlined,
                    title: 'Otomatis',
                    description:
                        'Capsee memilih model daun atau buah yang paling yakin.',
                    selected: _bagianTanaman == 'otomatis',
                  ),
                  _plantPartSlide(
                    bagian: 'daun',
                    icon: Icons.eco_outlined,
                    title: 'Daun',
                    description: 'Periksa bercak, perubahan warna, atau hama.',
                    selected: _bagianTanaman == 'daun',
                  ),
                  _plantPartSlide(
                    bagian: 'buah',
                    icon: Icons.local_florist_outlined,
                    title: 'Buah',
                    description: 'Periksa kondisi dan gejala pada buah cabai.',
                    selected: _bagianTanaman == 'buah',
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          Center(
            child: Text(switch (_bagianTanaman) {
              'daun' => '2 / 3  •  Geser untuk memilih buah',
              'buah' => '3 / 3  •  Geser untuk memilih otomatis',
              _ => '1 / 3  •  Bagian tanaman dideteksi otomatis',
            }, style: AppText.caption(context, color: p.hint)),
          ),
          const SizedBox(height: 16),
          Text('Petak yang bermasalah', style: AppText.body(context)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final petak in ['A', 'B', 'C'])
                ChoiceChip(
                  label: Text('Petak $petak'),
                  selected: _selectedPetak == petak,
                  onSelected: _isAnalyzing
                      ? null
                      : (_) => setState(() {
                          _selectedPetak = petak;
                          _scanResult = null;
                          _scanKeterangan = null;
                        }),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Text('Keterangan tambahan', style: AppText.body(context)),
          const SizedBox(height: 8),
          TextField(
            controller: _catatanController,
            enabled: !_isAnalyzing,
            minLines: 2,
            maxLines: 4,
            onChanged: (_) => setState(() {
              _scanResult = null;
              _scanKeterangan = null;
            }),
            decoration: InputDecoration(
              hintText: 'Contoh: bercak mulai terlihat sejak kemarin...',
              filled: true,
              fillColor: p.surfaceAlt,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppSpace.radiusTile),
                borderSide: BorderSide(color: p.border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppSpace.radiusTile),
                borderSide: BorderSide(color: p.border),
              ),
              contentPadding: const EdgeInsets.all(12),
            ),
          ),
        ],
      ),
    );
  }

  Widget _plantPartSlide({
    required String bagian,
    required IconData icon,
    required String title,
    required String description,
    required bool selected,
  }) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(right: 10),
      child: GestureDetector(
        // Selain digeser, kartu juga bisa diketuk untuk memilih bagian.
        onTap: () => _pilihBagianDariKartu(bagian),
        child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: selected ? p.accentSoft : p.surfaceAlt,
          borderRadius: BorderRadius.circular(AppSpace.radiusTile),
          border: Border.all(color: selected ? p.primary : p.border),
        ),
        child: Row(
          children: [
            Icon(icon, size: 30, color: selected ? p.primary : p.icon),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AppText.subtitle(context)),
                  const SizedBox(height: 3),
                  Text(description, style: AppText.caption(context)),
                ],
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }

  Widget _buildAnalyzeButton() {
    final p = context.palette;
    return SizedBox(
      width: double.infinity,
      height: 50,
      child: ElevatedButton(
        onPressed: _isAnalyzing || _selectedImage == null
            ? null
            : _handleAnalyze,
        style: ElevatedButton.styleFrom(
          backgroundColor: p.primary,
          foregroundColor: p.onPrimary,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppSpace.radiusTile),
          ),
        ),
        child: _isAnalyzing
            ? Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: p.onPrimary,
                    ),
                  ),
                  SizedBox(width: 8),
                  Text('Memproses Citra...'),
                ],
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const SizedBox(width: 8),
                  Text(_scanResult == null ? 'Periksa' : 'Periksa ulang'),
                ],
              ),
      ),
    );
  }

  Widget _buildScanPlotCard() {
    final p = context.palette;
    return CapseeCard(
      border: Border.all(color: p.accent.withValues(alpha: .35), width: 1.5),
      boxShadow: [
        BoxShadow(color: p.shadow, blurRadius: 14, offset: const Offset(0, 4)),
        BoxShadow(
          color: p.accent.withValues(alpha: .06),
          blurRadius: 8,
          offset: const Offset(0, 2),
        ),
      ],
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          LandPhotoThumbnail(
            photoUrl: _land.photoUrl,
            size: 56,
            backgroundColor: p.accentSoft,
            borderColor: p.accent.withValues(alpha: .3),
            iconColor: p.primary,
            placeholderIcon: Icons.local_florist_rounded,
            iconSize: 28,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _land.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.headline(context, color: p.title).copyWith(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.2,
                    height: 1.25,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'Umur ${_land.plantAgeMonths} Bulan • '
                  '${plantPhaseLabels[_land.plantAgeMonths] ?? '-'}',
                  style: AppText.bodySm(context),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildScanResultCard() {
    final p = context.palette;
    final scan = Map<String, dynamic>.from(
      (_scanResult?['pemindaian'] as Map?) ?? const {},
    );
    final penyakitData = _scanResult?['penyakit'];
    final penyakit = penyakitData is Map
        ? Map<String, dynamic>.from(penyakitData)
        : null;
    final penanganan = (_scanResult?['penanganan'] as List? ?? const [])
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
    final sehat = scan['status_hasil'] == 'sehat';
    final badgeKind = sehat ? BadgeKind.success : BadgeKind.error;
    final bagian = _scanKeterangan?['bagian'] ?? _bagianTanaman;
    final petak = _scanKeterangan?['petak'] ?? _selectedPetak;
    final catatan = _scanKeterangan?['catatan'] ?? '';
    final skor = scan['skor_keyakinan']?.toString();

    return CapseeCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                sehat ? Icons.verified_rounded : Icons.warning_amber_rounded,
                color: sehat ? p.primary : p.error,
                size: 22,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Diagnosis Pemeriksaan',
                  style: AppText.subtitle(context),
                ),
              ),
              StatusBadge(
                label: sehat ? 'Sehat' : 'Perlu perhatian',
                kind: badgeKind,
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text('Keterangan Scan', style: AppText.body(context)),
          const SizedBox(height: 8),
          _scanInfoRow('Bagian tanaman', switch (bagian) {
            'daun' => 'Daun',
            'buah' => 'Buah',
            _ => 'Otomatis',
          }),
          _scanInfoRow('Petak', 'Petak $petak'),
          _scanInfoRow(
            'Catatan',
            catatan.isEmpty ? 'Tidak ada catatan tambahan' : catatan,
          ),
          const Divider(height: 24),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: sehat ? p.accentSoft : p.error.withValues(alpha: .08),
              borderRadius: BorderRadius.circular(AppSpace.radiusTile),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  sehat
                      ? 'Tanaman terdeteksi sehat'
                      : (penyakit?['nama']?.toString() ??
                            'Gejala penyakit terdeteksi'),
                  style: AppText.subtitle(
                    context,
                    color: sehat ? p.onAccentSoft : p.error,
                  ).copyWith(fontWeight: FontWeight.w800),
                ),
                if (penyakit?['nama_latin'] != null) ...[
                  const SizedBox(height: 3),
                  Text(
                    penyakit!['nama_latin'].toString(),
                    style: AppText.bodySm(
                      context,
                    ).copyWith(fontStyle: FontStyle.italic),
                  ),
                ],
                if ((penyakit?['deskripsi'] ?? '').toString().isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    penyakit!['deskripsi'].toString(),
                    style: AppText.bodySm(context),
                  ),
                ],
                if (skor != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Tingkat keyakinan: $skor%',
                    style: AppText.caption(context),
                  ),
                ],
              ],
            ),
          ),
          if (penanganan.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text('Saran penanganan', style: AppText.body(context)),
            const SizedBox(height: 6),
            for (final item in penanganan.take(3))
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  '• ${(item['judul'] ?? item['nama_produk'] ?? 'Penanganan').toString()}',
                  style: AppText.bodySm(context),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _scanInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(top: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 112,
            child: Text(label, style: AppText.caption(context)),
          ),
          Expanded(child: Text(value, style: AppText.bodySm(context))),
        ],
      ),
    );
  }

  Widget _buildScanTelemetryCard() {
    final p = context.palette;
    return CapseeCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('Cuaca Lapangan', style: AppText.subtitle(context)),
              const Spacer(),
              // Atribusi sumber data cuaca (Open-Meteo)
              Text(
                'Sumber: ${_cuaca?['sumber'] ?? 'Open-Meteo'}',
                style: AppText.micro(context, color: p.subtitle),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (_cuacaLoading)
            const Center(
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            )
          else if (_cuacaError || _cuaca == null)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _cuacaErrorMsg.isEmpty
                      ? 'Data cuaca tidak tersedia'
                      : _cuacaErrorMsg,
                  style: AppText.bodySm(context),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _loadCuaca,
                  icon: const Icon(Icons.refresh, size: 16),
                  label: const Text('Coba lagi'),
                ),
              ],
            )
          else
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _ScanMetric(
                  icon: Icons.thermostat,
                  label: 'Suhu',
                  value: '${_cuaca!['suhu'] ?? '--'}°C',
                ),
                _ScanMetric(
                  icon: Icons.water_drop,
                  label: 'Kelembapan',
                  value: '${_cuaca!['kelembapan'] ?? '--'}% RH',
                ),
                _ScanMetric(
                  icon: Icons.air,
                  label: 'Angin',
                  value:
                      '${_cuaca!['kecepatan_angin']?.toStringAsFixed(0) ?? '--'} km/j',
                ),
              ],
            ),
          if (!_cuacaLoading && !_cuacaError && _cuaca != null) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(Icons.wb_cloudy_outlined, size: 14, color: p.subtitle),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    '${_cuaca!['cuaca'] ?? ''}'
                    '${(_cuaca!['kemungkinan_hujan'] == true) ? " • ⚠ Kemungkinan Hujan" : ""}',
                    style: AppText.caption(context),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  // ---------------------------------------------------------------
  // App bar
  // ---------------------------------------------------------------
  PreferredSizeWidget _buildAppBar() {
    final p = context.palette;
    return AppBar(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      shape: Border(bottom: BorderSide(color: p.border)),
      titleSpacing: 0,
      leading: IconButton(
        icon: Icon(Icons.arrow_back_rounded, color: p.title),
        onPressed: widget.onBack ?? () => Navigator.of(context).pop(),
      ),
      title: Text(
        'Detail Lahan ${_land.name}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppText.subtitle(context),
      ),
      actions: [
        Showcase(
          key: _editLandTourKey,
          title: 'Edit lahan',
          description:
              'Gunakan tombol ini untuk mengubah informasi lahan yang sedang dibuka.',
          child: IconButton(
            tooltip: 'Edit informasi lahan',
            onPressed: _openEditLahan,
            icon: Icon(Icons.edit_outlined, color: p.title),
          ),
        ),
        IconButton(
          tooltip: 'Hapus lahan',
          onPressed: _openHapusLahan,
          icon: Icon(Icons.delete_outline, color: p.error),
        ),
        Padding(
          padding: const EdgeInsets.only(right: 16, left: 4),
          child: GestureDetector(
            onTap: widget.onBukaAkun,
            child: Tooltip(
              message: 'Buka halaman akun',
              child: Container(
                width: 34,
                height: 34,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: p.primary,
                  shape: BoxShape.circle,
                ),
                child: _fotoProfilUrl.isNotEmpty
                    ? Image.network(
                        _fotoProfilUrl,
                        fit: BoxFit.cover,
                        // Kalau URL foto gagal dimuat, kembali ke ikon dummy.
                        errorBuilder: (_, _, _) => Icon(
                          Icons.person_rounded,
                          size: 18,
                          color: p.onPrimary,
                        ),
                      )
                    : Icon(Icons.person_rounded, size: 18, color: p.onPrimary),
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------
  // Segmented tab: Scan | Jadwal | Riwayat
  // ---------------------------------------------------------------
  Widget _buildTabSelector() {
    final p = context.palette;
    const tabs = [
      (Icons.center_focus_strong_outlined, 'Scan'),
      (Icons.event_note_outlined, 'Jadwal'),
      (Icons.history_rounded, 'Riwayat'),
    ];

    return Container(
      color: p.surface,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: p.surfaceAlt,
          borderRadius: BorderRadius.circular(AppSpace.radiusTile),
        ),
        child: Row(
          children: [
            for (var i = 0; i < tabs.length; i++)
              Expanded(
                child: GestureDetector(
                  onTap: () {
                    setState(() {
                      _tabIndex = i;
                      _cameraOpen = i == 0;
                      if (i == 0) _clearSelectedScan();
                    });
                    if (i == 2) _loadRiwayat(showLoading: true);
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(
                      color: _tabIndex == i ? p.primary : Colors.transparent,
                      borderRadius: BorderRadius.circular(AppSpace.radiusTile),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            tabs[i].$1,
                            size: 17,
                            color: _tabIndex == i ? p.onPrimary : p.icon,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            tabs[i].$2,
                            style: AppText.body(
                              context,
                              color: _tabIndex == i ? p.onPrimary : p.subtitle,
                            ).copyWith(fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------
  // Tab "Riwayat"
  // ---------------------------------------------------------------
  Widget _buildRiwayatTab() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(
              children: [
                _buildLandHeaderCard(),
                const SizedBox(height: 12),
                _buildQuickLandActions(),
                const SizedBox(height: 14),
                _buildFilterChips(),
                const SizedBox(height: 14),
                if (_riwayatLoading)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 36),
                    child: Column(
                      children: [
                        CircularProgressIndicator(),
                        SizedBox(height: 12),
                        Text('Memuat riwayat lahan...'),
                      ],
                    ),
                  )
                else if (_riwayatError != null)
                  EmptyState(
                    icon: Icons.cloud_off_outlined,
                    title: 'Riwayat belum dapat dimuat',
                    message: _riwayatError!,
                    actionLabel: (_land.id ?? '').trim().isNotEmpty
                        ? 'Coba Lagi'
                        : null,
                    onAction: (_land.id ?? '').trim().isNotEmpty
                        ? () => _loadRiwayat(showLoading: true)
                        : null,
                  )
                else ...[
                  _buildStatsCard(),
                  const SizedBox(height: 20),
                  _buildSectionTitle(),
                  const SizedBox(height: 12),
                  if (_visibleLogs.isEmpty)
                    EmptyState(
                      icon: Icons.history_rounded,
                      title: _activityLogs.isEmpty
                          ? 'Belum ada riwayat'
                          : 'Tidak ada aktivitas',
                      message: _activityLogs.isEmpty
                          ? 'Aktivitas untuk lahan ini akan tampil setelah tercatat di server.'
                          : 'Tidak ada aktivitas yang cocok dengan filter ini.',
                    )
                  else
                    for (final log in _visibleLogs) ...[
                      _ActivityCard(log: log),
                      const SizedBox(height: 12),
                    ],
                  if (_activityLogs.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    _buildBottomActions(),
                    const SizedBox(height: 14),
                    _buildFooterNote(),
                  ],
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  // Kartu identitas lahan: ikon, nama, status, umur/fase
  Widget _buildLandHeaderCard() {
    final land = _land;
    final p = context.palette;
    return CapseeCard(
      border: Border.all(color: p.accent.withValues(alpha: .35), width: 1.5),
      boxShadow: [
        BoxShadow(color: p.shadow, blurRadius: 14, offset: const Offset(0, 4)),
        BoxShadow(
          color: p.accent.withValues(alpha: .06),
          blurRadius: 8,
          offset: const Offset(0, 2),
        ),
      ],
      child: Row(
        children: [
          LandPhotoThumbnail(
            photoUrl: land.photoUrl,
            size: 52,
            backgroundColor: p.accentSoft,
            borderColor: p.accent.withValues(alpha: .3),
            iconColor: p.primary,
            iconSize: 28,
            isCircle: true,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        land.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.headline(context, color: p.title)
                            .copyWith(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.2,
                              height: 1.25,
                            ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    const StatusBadge(
                      label: 'Optimal',
                      kind: BadgeKind.success,
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'Umur ${land.plantAgeMonths} Bln • '
                  '${plantPhaseLabels[land.plantAgeMonths] ?? '-'}',
                  style: AppText.bodySm(context),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // Kartu aksi cepat: Scan Tanaman, Buka Jadwal, Edit Lahan
  Widget _buildQuickLandActions() {
    final p = context.palette;
    return CapseeCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Aksi Cepat Lahan',
            style: AppText.subtitle(
              context,
              color: p.title,
            ).copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: () {
                setState(() {
                  _tabIndex = 0;
                  _cameraOpen = true;
                });
              },
              style: FilledButton.styleFrom(
                backgroundColor: p.primary,
                foregroundColor: p.onPrimary,
                minimumSize: const Size.fromHeight(46),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppSpace.radiusTile),
                ),
              ),
              icon: const Icon(Icons.document_scanner_rounded, size: 18),
              label: const Text('Scan Tanaman'),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () {
                    setState(() {
                      _tabIndex = 1;
                      _cameraOpen = false;
                    });
                  },
                  style: OutlinedButton.styleFrom(
                    foregroundColor: p.title,
                    side: BorderSide(color: p.border),
                    minimumSize: const Size.fromHeight(44),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppSpace.radiusTile),
                    ),
                  ),
                  icon: const Icon(Icons.event_note_rounded, size: 17),
                  label: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('Buka Jadwal'),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _openEditLahan,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: p.title,
                    side: BorderSide(color: p.border),
                    minimumSize: const Size.fromHeight(44),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppSpace.radiusTile),
                    ),
                  ),
                  icon: const Icon(Icons.edit_outlined, size: 17),
                  label: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('Edit Lahan'),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // Chip filter horizontal
  Widget _buildFilterChips() {
    final p = context.palette;
    return SizedBox(
      height: 38,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: _filters.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final label = _filters[i];
          final selected = _filter == label;
          return GestureDetector(
            onTap: () => setState(() => _filter = label),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              padding: const EdgeInsets.symmetric(horizontal: 16),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected ? p.primary : p.surface,
                borderRadius: BorderRadius.circular(AppSpace.radiusPill),
                border: Border.all(color: selected ? p.primary : p.border),
              ),
              child: Text(
                label,
                style: AppText.body(
                  context,
                  color: selected ? p.onPrimary : p.subtitle,
                ).copyWith(fontWeight: FontWeight.w700),
              ),
            ),
          );
        },
      ),
    );
  }

  // Kartu ringkasan statistik
  Widget _buildStatsCard() {
    final p = context.palette;
    final counts = {
      for (final cat in ActivityCategory.values)
        cat: _activityLogs.where((log) => log.category == cat).length,
    };
    final otherCount =
        (counts[ActivityCategory.alert] ?? 0) +
        (counts[ActivityCategory.other] ?? 0);

    return CapseeCard(
      child: Column(
        children: [
          Row(
            children: [
              Icon(Icons.verified_rounded, size: 18, color: p.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${_activityLogs.length} Catatan Aktivitas',
                  style: AppText.subtitle(
                    context,
                  ).copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: p.surfaceAlt,
                  borderRadius: BorderRadius.circular(AppSpace.radiusPill),
                ),
                child: Text(
                  'Dari Server',
                  style: AppText.micro(
                    context,
                    color: p.subtitle,
                  ).copyWith(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Divider(height: 1, color: p.border),
          const SizedBox(height: 14),
          Row(
            children: [
              _buildStatColumn('${counts[ActivityCategory.scan]}', 'Scan AI'),
              _buildStatDivider(),
              _buildStatColumn(
                '${counts[ActivityCategory.irrigation]}',
                'Siram',
              ),
              _buildStatDivider(),
              _buildStatColumn(
                '${counts[ActivityCategory.fertilizer]}',
                'Pupuk',
              ),
              _buildStatDivider(),
              _buildStatColumn('$otherCount', 'Lainnya'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStatColumn(String value, String label) {
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            style: AppText.headline(
              context,
            ).copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 2),
          Text(label, style: AppText.caption(context)),
        ],
      ),
    );
  }

  Widget _buildStatDivider() {
    return Container(width: 1, height: 32, color: context.palette.border);
  }

  Widget _buildSectionTitle() {
    final p = context.palette;
    return Row(
      children: [
        Expanded(
          child: Text(
            'Kronologi Aktivitas',
            style: AppText.title(context).copyWith(fontWeight: FontWeight.w800),
          ),
        ),
        IconButton(
          tooltip: 'Muat ulang riwayat',
          onPressed: _riwayatLoading
              ? null
              : () => _loadRiwayat(showLoading: true),
          icon: Icon(Icons.refresh_rounded, color: p.accent),
          visualDensity: VisualDensity.compact,
        ),
      ],
    );
  }

  Widget _buildBottomActions() {
    final p = context.palette;
    return SizedBox(
      height: AppText.scaledSize(context, 50),
      width: double.infinity,
      child: OutlinedButton.icon(
        onPressed: _eksporLogPdf,
        icon: const Icon(Icons.ios_share_rounded, size: 18),
        label: Text('Ekspor Log (PDF)', style: AppText.subtitle(context)),
        style: OutlinedButton.styleFrom(
          foregroundColor: p.title,
          side: BorderSide(color: p.border),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppSpace.radiusTile),
          ),
        ),
      ),
    );
  }

  /// Ekspor kronologi aktivitas lahan menjadi PDF yang rapi dan mudah
  /// dibaca petani. Tata letak lengkapnya ada di [buildRiwayatAktivitasPdf].
  Future<void> _eksporLogPdf() async {
    if (_activityLogs.isEmpty) {
      _showTodo('Belum ada log aktivitas untuk diekspor.');
      return;
    }
    try {
      final sekarang = DateTime.now();
      final lokasi = [
        _land.district,
        _land.city,
        _land.province,
      ].where((e) => e.toString().trim().isNotEmpty).join(', ');
      final doc = buildRiwayatAktivitasPdf(
        logs: _activityLogs,
        namaLahan: _land.name,
        lokasiLahan: lokasi,
        waktuEkspor: sekarang,
      );

      final bytes = await doc.save();
      await Printing.sharePdf(
        bytes: bytes,
        filename:
            'riwayat_${_land.name.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_')}_'
            '${sekarang.millisecondsSinceEpoch}.pdf',
      );
    } catch (e) {
      if (!mounted) return;
      _showError('Gagal membuat PDF: ${pesanError(e)}');
    }
  }

  Widget _buildFooterNote() {
    final p = context.palette;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(Icons.shield_outlined, size: 14, color: p.icon),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            'Riwayat ini menampilkan aktivitas yang tersimpan untuk lahan ini.',
            style: AppText.caption(context).copyWith(height: 1.4),
          ),
        ),
      ],
    );
  }
}

/// ---------------------------------------------------------------
/// Satu kartu pada Kronologi Aktivitas
/// ---------------------------------------------------------------
class _ActivityCard extends StatelessWidget {
  final ActivityLog log;
  const _ActivityCard({required this.log});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final color = log.category.color;
    final softColor = log.category.softColor;

    return CapseeCard(
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(color: softColor, shape: BoxShape.circle),
            child: Icon(log.icon, size: 19, color: color),
          ),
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
                        log.badge,
                        style: AppText.caption(
                          context,
                          color: color,
                        ).copyWith(fontWeight: FontWeight.w800),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      log.time,
                      style: AppText.micro(context, color: p.subtitle),
                    ),
                  ],
                ),
                if (log.title.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Text(
                    log.title,
                    style: AppText.subtitle(
                      context,
                    ).copyWith(fontWeight: FontWeight.w800),
                  ),
                ],
                if (log.description.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Text(log.description, style: AppText.body(context)),
                ],
                if (log.stats != null) ...[
                  const SizedBox(height: 10),
                  _StatsRow(items: log.stats!),
                ],
                if (log.photo != null) ...[
                  const SizedBox(height: 10),
                  _PhotoRow(photo: log.photo!),
                ],
                if (log.action != null) ...[
                  const SizedBox(height: 10),
                  _ActionRow(
                    action: log.action!,
                    onTap: log.category == ActivityCategory.alert
                        ? () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) =>
                                  const TreatmentRecommendationScreen(),
                            ),
                          )
                        : null,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Baris chip statistik kecil, mis: "23°C  Lengas 74%  Otomatis"
class _StatsRow extends StatelessWidget {
  final List<StatItem> items;
  const _StatsRow({required this.items});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: items
          .map(
            (item) => Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: p.surfaceAlt,
                borderRadius: BorderRadius.circular(AppSpace.radiusTile),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(item.icon, size: 13, color: p.icon),
                  const SizedBox(width: 5),
                  Text(
                    item.label,
                    style: AppText.caption(
                      context,
                      color: p.title,
                    ).copyWith(fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          )
          .toList(),
    );
  }
}

class _ScanMetric extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _ScanMetric({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      children: [
        Icon(icon, color: p.primary, size: 20),
        const SizedBox(height: 4),
        Text(label, style: AppText.micro(context, color: p.subtitle)),
        const SizedBox(height: 2),
        Text(
          value,
          style: AppText.caption(
            context,
            color: p.title,
          ).copyWith(fontWeight: FontWeight.w700),
        ),
      ],
    );
  }
}

/// Footer berupa foto sampel + keterangan + tautan.
class _PhotoRow extends StatelessWidget {
  final PhotoResult photo;
  const _PhotoRow({required this.photo});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: p.surfaceAlt,
        borderRadius: BorderRadius.circular(AppSpace.radiusTile),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: BorderRadius.circular(AppSpace.radiusTile),
            ),
            child: Icon(Icons.image_outlined, size: 20, color: p.icon),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  photo.caption,
                  style: AppText.bodySm(
                    context,
                    color: p.title,
                  ).copyWith(fontWeight: FontWeight.w700),
                ),
                Text(photo.subtitle, style: AppText.caption(context)),
              ],
            ),
          ),
          Text(
            '${photo.linkLabel} →',
            style: AppText.bodySm(
              context,
              color: p.primary,
            ).copyWith(fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

/// Footer berupa kartu hijau "tindakan selesai" + tautan.
class _ActionRow extends StatelessWidget {
  final ActionResult action;
  final VoidCallback? onTap;
  const _ActionRow({required this.action, this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return InkWell(
      borderRadius: BorderRadius.circular(AppSpace.radiusTile),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: p.accentSoft,
          borderRadius: BorderRadius.circular(AppSpace.radiusTile),
        ),
        child: Row(
          children: [
            Icon(Icons.check_circle_rounded, size: 20, color: p.primary),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    action.title,
                    style: AppText.bodySm(
                      context,
                      color: p.title,
                    ).copyWith(fontWeight: FontWeight.w700),
                  ),
                  Text(action.subtitle, style: AppText.caption(context)),
                ],
              ),
            ),
            Text(
              '${action.linkLabel} →',
              style: AppText.bodySm(
                context,
                color: p.primary,
              ).copyWith(fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    );
  }
}

/// Hasil pemilihan model otomatis: bagian tanaman.
class _AutoDetectResult {
  final String bagian;

  const _AutoDetectResult(this.bagian);
}
