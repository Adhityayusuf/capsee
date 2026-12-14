import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../core/app_text.dart';

/// Layar untuk memilih area gambar (dari galeri) yang akan dipindai.
///
/// Pengguna dapat menggeser kotak area scan dan menarik sudut/sisinya untuk
/// mengubah ukuran. Hasilnya berupa PNG berisi area terpilih, atau `null`
/// bila pengguna membatalkan.
class ScanCropScreen extends StatefulWidget {
  final Uint8List imageBytes;

  /// Sisi terpanjang maksimum gambar hasil crop (piksel).
  ///
  /// Model YOLO hanya memakai input 320 px dan backend menyimpan gambar
  /// maksimal 1280 px, jadi resolusi di atas ini hanya memperlambat proses.
  /// Pengecilan dilakukan dengan [FilterQuality.high] agar tekstur bercak
  /// tidak pecah (aliasing).
  static const int maxOutputDimension = 1280;

  /// Menghitung area awal kotak scan dari ukuran gambar (piksel), dalam
  /// koordinat ternormalisasi 0–1. `null` berarti seluruh gambar.
  final Rect Function(Size imageSize)? initialCrop;

  const ScanCropScreen({super.key, required this.imageBytes, this.initialCrop});

  /// Buka layar crop dan kembalikan bytes PNG area terpilih.
  static Future<Uint8List?> open(
    BuildContext context,
    Uint8List imageBytes, {
    Rect Function(Size imageSize)? initialCrop,
  }) {
    return Navigator.of(context).push<Uint8List>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) =>
            ScanCropScreen(imageBytes: imageBytes, initialCrop: initialCrop),
      ),
    );
  }

  @override
  State<ScanCropScreen> createState() => _ScanCropScreenState();
}

enum _DragHandle {
  none,
  move,
  left,
  top,
  right,
  bottom,
  topLeft,
  topRight,
  bottomLeft,
  bottomRight,
}

class _ScanCropScreenState extends State<ScanCropScreen> {
  static const double _framePadding = 24;
  static const double _cornerHitRadius = 30;
  static const double _edgeHitWidth = 22;
  static const double _minCropDisplaySize = 48;

  /// Sama dengan ModelConfig.minImageDimension agar hasil crop tidak
  /// ditolak oleh validasi kualitas gambar.
  static const double _minCropImagePixels = 100;

  static const Rect _fullCrop = Rect.fromLTRB(0, 0, 1, 1);

  ui.Image? _image;
  String? _error;
  bool _processing = false;

  /// Area crop dalam koordinat ternormalisasi (0–1) terhadap gambar.
  Rect _crop = _fullCrop;

  /// Posisi gambar di layar, diperbarui setiap layout.
  Rect _imageRect = Rect.zero;

  _DragHandle _activeHandle = _DragHandle.none;
  Rect _dragStartCrop = _fullCrop;
  Offset _dragStartPosition = Offset.zero;

  @override
  void initState() {
    super.initState();
    _decodeImage();
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  Future<void> _decodeImage() async {
    try {
      // Dekoder Flutter menerapkan orientasi EXIF, sama seperti Image.memory.
      final codec = await ui.instantiateImageCodec(widget.imageBytes);
      try {
        final frame = await codec.getNextFrame();
        if (!mounted) {
          frame.image.dispose();
          return;
        }
        final image = frame.image;
        setState(() {
          _image = image;
          _crop = _resolveInitialCrop(image);
        });
      } finally {
        codec.dispose();
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Gambar tidak dapat dibuka. Silakan pilih gambar lain.';
      });
    }
  }

  // ── Geometri ─────────────────────────────────────────────────────────────

  Rect _resolveInitialCrop(ui.Image image) {
    final builder = widget.initialCrop;
    if (builder == null) return _fullCrop;
    final requested = builder(
      Size(image.width.toDouble(), image.height.toDouble()),
    ).intersect(_fullCrop);
    // Pastikan area awal valid dan tidak lebih kecil dari batas minimum.
    final minW = math.min(1.0, _minCropImagePixels / image.width);
    final minH = math.min(1.0, _minCropImagePixels / image.height);
    if (requested.width < minW || requested.height < minH) return _fullCrop;
    return requested;
  }

  Rect _fitImage(Size area, ui.Image image) {
    final available = Rect.fromLTWH(
      _framePadding,
      _framePadding,
      math.max(0, area.width - _framePadding * 2),
      math.max(0, area.height - _framePadding * 2),
    );
    final scale = math.min(
      available.width / image.width,
      available.height / image.height,
    );
    final width = image.width * scale;
    final height = image.height * scale;
    return Rect.fromLTWH(
      available.left + (available.width - width) / 2,
      available.top + (available.height - height) / 2,
      width,
      height,
    );
  }

  Rect get _displayCropRect => Rect.fromLTRB(
    _imageRect.left + _crop.left * _imageRect.width,
    _imageRect.top + _crop.top * _imageRect.height,
    _imageRect.left + _crop.right * _imageRect.width,
    _imageRect.top + _crop.bottom * _imageRect.height,
  );

  double get _minCropWidth {
    final image = _image;
    if (image == null || _imageRect.width <= 0) return 1;
    return math.min(
      1.0,
      math.max(
        _minCropDisplaySize / _imageRect.width,
        _minCropImagePixels / image.width,
      ),
    );
  }

  double get _minCropHeight {
    final image = _image;
    if (image == null || _imageRect.height <= 0) return 1;
    return math.min(
      1.0,
      math.max(
        _minCropDisplaySize / _imageRect.height,
        _minCropImagePixels / image.height,
      ),
    );
  }

  Rect _cropInImagePixels(ui.Image image) {
    final left = (_crop.left * image.width).floorToDouble();
    final top = (_crop.top * image.height).floorToDouble();
    final right = (_crop.right * image.width).ceilToDouble().clamp(
      left + 1,
      image.width.toDouble(),
    );
    final bottom = (_crop.bottom * image.height).ceilToDouble().clamp(
      top + 1,
      image.height.toDouble(),
    );
    return Rect.fromLTRB(left, top, right, bottom);
  }

  // ── Gestur ───────────────────────────────────────────────────────────────

  _DragHandle _hitTest(Offset point) {
    final rect = _displayCropRect;
    bool nearCorner(Offset corner) =>
        (point - corner).distance <= _cornerHitRadius;

    if (nearCorner(rect.topLeft)) return _DragHandle.topLeft;
    if (nearCorner(rect.topRight)) return _DragHandle.topRight;
    if (nearCorner(rect.bottomLeft)) return _DragHandle.bottomLeft;
    if (nearCorner(rect.bottomRight)) return _DragHandle.bottomRight;

    final withinVertical =
        point.dy >= rect.top - _edgeHitWidth &&
        point.dy <= rect.bottom + _edgeHitWidth;
    final withinHorizontal =
        point.dx >= rect.left - _edgeHitWidth &&
        point.dx <= rect.right + _edgeHitWidth;

    if (withinVertical && (point.dx - rect.left).abs() <= _edgeHitWidth) {
      return _DragHandle.left;
    }
    if (withinVertical && (point.dx - rect.right).abs() <= _edgeHitWidth) {
      return _DragHandle.right;
    }
    if (withinHorizontal && (point.dy - rect.top).abs() <= _edgeHitWidth) {
      return _DragHandle.top;
    }
    if (withinHorizontal && (point.dy - rect.bottom).abs() <= _edgeHitWidth) {
      return _DragHandle.bottom;
    }
    if (rect.contains(point)) return _DragHandle.move;
    return _DragHandle.none;
  }

  void _onPanStart(DragStartDetails details) {
    if (_image == null || _processing) return;
    final handle = _hitTest(details.localPosition);
    setState(() {
      _activeHandle = handle;
      _dragStartCrop = _crop;
      _dragStartPosition = details.localPosition;
    });
  }

  void _onPanUpdate(DragUpdateDetails details) {
    if (_activeHandle == _DragHandle.none || _imageRect.isEmpty) return;

    final total = details.localPosition - _dragStartPosition;
    final dx = total.dx / _imageRect.width;
    final dy = total.dy / _imageRect.height;
    final start = _dragStartCrop;
    final minW = _minCropWidth;
    final minH = _minCropHeight;

    var left = start.left;
    var top = start.top;
    var right = start.right;
    var bottom = start.bottom;

    if (_activeHandle == _DragHandle.move) {
      final shiftX = dx.clamp(-start.left, 1 - start.right);
      final shiftY = dy.clamp(-start.top, 1 - start.bottom);
      left += shiftX;
      right += shiftX;
      top += shiftY;
      bottom += shiftY;
    } else {
      final h = _activeHandle;
      if (h == _DragHandle.left ||
          h == _DragHandle.topLeft ||
          h == _DragHandle.bottomLeft) {
        left = math.max(0.0, math.min(start.left + dx, start.right - minW));
      }
      if (h == _DragHandle.right ||
          h == _DragHandle.topRight ||
          h == _DragHandle.bottomRight) {
        right = math.min(1.0, math.max(start.right + dx, start.left + minW));
      }
      if (h == _DragHandle.top ||
          h == _DragHandle.topLeft ||
          h == _DragHandle.topRight) {
        top = math.max(0.0, math.min(start.top + dy, start.bottom - minH));
      }
      if (h == _DragHandle.bottom ||
          h == _DragHandle.bottomLeft ||
          h == _DragHandle.bottomRight) {
        bottom = math.min(1.0, math.max(start.bottom + dy, start.top + minH));
      }
    }

    setState(() => _crop = Rect.fromLTRB(left, top, right, bottom));
  }

  void _onPanEnd([DragEndDetails? _]) {
    if (_activeHandle == _DragHandle.none) return;
    setState(() => _activeHandle = _DragHandle.none);
  }

  // ── Aksi ─────────────────────────────────────────────────────────────────

  void _resetCrop() {
    setState(() => _crop = _fullCrop);
  }

  Future<void> _confirmCrop() async {
    final image = _image;
    if (image == null || _processing) return;
    setState(() => _processing = true);
    try {
      final bytes = await _cropImage(image);
      if (!mounted) return;
      Navigator.of(context).pop(bytes);
    } catch (error) {
      if (!mounted) return;
      setState(() => _processing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal memotong gambar: $error')),
      );
    }
  }

  Future<Uint8List> _cropImage(ui.Image image) async {
    final source = _cropInImagePixels(image);
    final longest = math.max(source.width, source.height);
    final scale = longest > ScanCropScreen.maxOutputDimension
        ? ScanCropScreen.maxOutputDimension / longest
        : 1.0;
    final outWidth = math.max(1, (source.width * scale).round());
    final outHeight = math.max(1, (source.height * scale).round());

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawImageRect(
      image,
      source,
      Rect.fromLTWH(0, 0, outWidth.toDouble(), outHeight.toDouble()),
      Paint()..filterQuality = FilterQuality.high,
    );
    final picture = recorder.endRecording();
    final ui.Image cropped;
    try {
      cropped = await picture.toImage(outWidth, outHeight);
    } finally {
      picture.dispose();
    }
    try {
      final data = await cropped.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) {
        throw StateError('Gambar hasil potong tidak dapat disiapkan.');
      }
      return data.buffer.asUint8List();
    } finally {
      cropped.dispose();
    }
  }

  // ── UI ───────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(
          'Atur Area Scan',
          style: AppText.headline(context, color: Colors.white),
        ),
        leading: IconButton(
          tooltip: 'Batal',
          icon: const Icon(Icons.close_rounded),
          onPressed: _processing ? null : () => Navigator.of(context).pop(),
        ),
        actions: [
          IconButton(
            tooltip: 'Reset area',
            icon: const Icon(Icons.crop_free_rounded),
            onPressed: _image == null || _processing ? null : _resetCrop,
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
              child: Text(
                'Geser kotak atau tarik sudut dan sisinya agar daun atau buah '
                'cabai memenuhi area scan.',
                textAlign: TextAlign.center,
                style: AppText.bodySm(context, color: Colors.white70),
              ),
            ),
            Expanded(child: _buildCropArea()),
            _buildBottomBar(context),
          ],
        ),
      ),
    );
  }

  Widget _buildCropArea() {
    final image = _image;
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            _error!,
            textAlign: TextAlign.center,
            style: AppText.body(context, color: Colors.white),
          ),
        ),
      );
    }
    if (image == null) {
      return const Center(child: CircularProgressIndicator());
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        _imageRect = _fitImage(constraints.biggest, image);
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanStart: _onPanStart,
          onPanUpdate: _onPanUpdate,
          onPanEnd: _onPanEnd,
          onPanCancel: _onPanEnd,
          child: Stack(
            children: [
              Positioned.fromRect(
                rect: _imageRect,
                child: RawImage(
                  image: image,
                  fit: BoxFit.fill,
                  filterQuality: FilterQuality.medium,
                ),
              ),
              Positioned.fill(
                child: CustomPaint(
                  painter: _CropOverlayPainter(
                    imageRect: _imageRect,
                    cropRect: _displayCropRect,
                    showGrid: _activeHandle != _DragHandle.none,
                  ),
                ),
              ),
              if (_processing)
                const Positioned.fill(
                  child: ColoredBox(
                    color: Colors.black45,
                    child: Center(child: CircularProgressIndicator()),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildBottomBar(BuildContext context) {
    final image = _image;
    final sizeLabel = image == null
        ? ''
        : () {
            final px = _cropInImagePixels(image);
            return 'Area: ${px.width.round()} × ${px.height.round()} px';
          }();

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (sizeLabel.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                sizeLabel,
                style: AppText.caption(context, color: Colors.white60),
              ),
            ),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _processing
                      ? null
                      : () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                  label: const Text('Batal'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppSpace.radiusTile),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  onPressed: image == null || _processing
                      ? null
                      : _confirmCrop,
                  icon: const Icon(Icons.check_rounded),
                  label: const Text('Gunakan Area'),
                  style: FilledButton.styleFrom(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppSpace.radiusTile),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CropOverlayPainter extends CustomPainter {
  final Rect imageRect;
  final Rect cropRect;
  final bool showGrid;

  const _CropOverlayPainter({
    required this.imageRect,
    required this.cropRect,
    required this.showGrid,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // Gelapkan bagian gambar di luar area scan.
    final mask = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(imageRect)
      ..addRect(cropRect);
    canvas.drawPath(mask, Paint()..color = const Color.fromARGB(150, 0, 0, 0));

    canvas.drawRect(
      cropRect,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );

    if (showGrid) {
      final gridPaint = Paint()
        ..color = const Color.fromARGB(110, 255, 255, 255)
        ..strokeWidth = 1;
      for (var i = 1; i < 3; i++) {
        final x = cropRect.left + cropRect.width * i / 3;
        final y = cropRect.top + cropRect.height * i / 3;
        canvas.drawLine(
          Offset(x, cropRect.top),
          Offset(x, cropRect.bottom),
          gridPaint,
        );
        canvas.drawLine(
          Offset(cropRect.left, y),
          Offset(cropRect.right, y),
          gridPaint,
        );
      }
    }

    // Pegangan sudut berbentuk L dan pegangan tengah sisi.
    final handlePaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    final length = math.min(
      22.0,
      math.min(cropRect.width, cropRect.height) / 3,
    );
    final r = cropRect;
    final corners = Path()
      ..moveTo(r.left, r.top + length)
      ..lineTo(r.left, r.top)
      ..lineTo(r.left + length, r.top)
      ..moveTo(r.right - length, r.top)
      ..lineTo(r.right, r.top)
      ..lineTo(r.right, r.top + length)
      ..moveTo(r.right, r.bottom - length)
      ..lineTo(r.right, r.bottom)
      ..lineTo(r.right - length, r.bottom)
      ..moveTo(r.left + length, r.bottom)
      ..lineTo(r.left, r.bottom)
      ..lineTo(r.left, r.bottom - length);
    canvas.drawPath(corners, handlePaint);

    final half = length / 2;
    canvas.drawLine(
      Offset(r.center.dx - half, r.top),
      Offset(r.center.dx + half, r.top),
      handlePaint,
    );
    canvas.drawLine(
      Offset(r.center.dx - half, r.bottom),
      Offset(r.center.dx + half, r.bottom),
      handlePaint,
    );
    canvas.drawLine(
      Offset(r.left, r.center.dy - half),
      Offset(r.left, r.center.dy + half),
      handlePaint,
    );
    canvas.drawLine(
      Offset(r.right, r.center.dy - half),
      Offset(r.right, r.center.dy + half),
      handlePaint,
    );
  }

  @override
  bool shouldRepaint(covariant _CropOverlayPainter oldDelegate) =>
      oldDelegate.imageRect != imageRect ||
      oldDelegate.cropRect != cropRect ||
      oldDelegate.showGrid != showGrid;
}
