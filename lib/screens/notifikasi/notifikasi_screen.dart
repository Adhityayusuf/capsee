// notifikasi_screen.dart
//
// Layar daftar notifikasi Capsee.
// Dependensi: google_fonts.

import 'package:flutter/material.dart';
import 'package:showcaseview/showcaseview.dart';

import '../../core/app_text.dart';
import '../../core/app_theme.dart';
import '../../services/services.dart';
import '../../widgets/dashboard_header.dart';
import '../../widgets/feature_tour.dart';
import '../../widgets/popup_notifikasi.dart';
import '../../widgets/ui_kit.dart';

// â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€ Model â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
enum NotifType { reminder, weather, disease }

enum NotifGroup { today, earlier }

class NotifItem {
  final NotifType type;
  final NotifGroup group;
  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final String badge;
  final Color badgeBg;
  final Color badgeFg;
  final String time;
  final Color dotColor;
  final String title;
  final String body;
  final String actionLabel;
  final IconData? actionIcon;
  final Color actionColor;
  final bool actionFilled;
  bool unread;
  bool confirmed;

  final String id;
  NotifItem({
    required this.id,
    required this.type,
    required this.group,
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.badge,
    required this.badgeBg,
    required this.badgeFg,
    required this.time,
    required this.dotColor,
    required this.title,
    required this.body,
    required this.actionLabel,
    this.actionIcon,
    required this.actionColor,
    this.actionFilled = false,
    required this.unread,
    this.confirmed = false,
  });
}

// â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€ Layar â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
class NotifikasiScreen extends StatefulWidget {
  final bool isActive;
  final String? tutorialPageRequest;
  final int tutorialRequest;

  const NotifikasiScreen({
    super.key,
    this.isActive = true,
    this.tutorialPageRequest,
    this.tutorialRequest = 0,
  });

  @override
  State<NotifikasiScreen> createState() => _NotifikasiScreenState();
}

class _NotifikasiScreenState extends State<NotifikasiScreen> {
  final GlobalKey _filterTourKey = GlobalKey();
  final GlobalKey _markReadTourKey = GlobalKey();
  final GlobalKey _listTourKey = GlobalKey();
  bool _tourScheduled = false;

  NotifType? _selected; // null = Semua

  bool _isLoading = true;
  List<NotifItem> _items = [];

  @override
  void initState() {
    super.initState();
    FeatureTour.register();
    _loadNotif();
  }

  @override
  void didUpdateWidget(covariant NotifikasiScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActive && !oldWidget.isActive) {
      _tourScheduled = false;
      _loadNotif();
      _scheduleTour();
    }
    if (widget.tutorialRequest != oldWidget.tutorialRequest &&
        widget.tutorialPageRequest == 'notifikasi' &&
        widget.isActive) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _replayTutorial();
      });
    }
  }

  Future<void> _replayTutorial() async {
    await FeatureTour.replay(
      pageKey: 'notifikasi',
      keys: [
        _filterTourKey,
        _markReadTourKey,
        if (_items.isNotEmpty) _listTourKey,
      ],
    );
  }

  void _scheduleTour() {
    if (!widget.isActive || _tourScheduled) return;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || !widget.isActive || _isLoading) return;
      _tourScheduled = true;
      final started = await FeatureTour.start(
        pageKey: 'notifikasi',
        keys: [
          _filterTourKey,
          _markReadTourKey,
          if (_items.isNotEmpty) _listTourKey,
        ],
      );
      if (!started && mounted) _tourScheduled = false;
    });
  }

  Future<void> _loadNotif() async {
    try {
      final data = await getDaftarNotifikasi();
      if (!mounted) return;
      // context.palette baru boleh diakses setelah initState selesai.
      final p = context.palette;
      final List<NotifItem> mapped = data.map((n) {
        final jenis = (n['jenis'] ?? '').toString().toLowerCase();
        final dibuat = DateTime.tryParse(
          (n['dibuat_pada'] ?? '').toString(),
        )?.toLocal();
        final sekarang = DateTime.now();
        final hariIni = dibuat != null &&
            dibuat.year == sekarang.year &&
            dibuat.month == sekarang.month &&
            dibuat.day == sekarang.day;

        late final NotifType type;
        late final IconData icon;
        late final String badge;
        late final Color iconColor;
        switch (jenis) {
          case 'cuaca':
            type = NotifType.weather;
            icon = Icons.wb_sunny_outlined;
            badge = 'Cuaca';
            iconColor = p.accent;
            break;
          case 'scan_ulang':
            type = NotifType.disease;
            icon = Icons.eco_outlined;
            badge = 'Kesehatan Tanaman';
            iconColor = p.error;
            break;
          case 'pupuk':
            type = NotifType.reminder;
            icon = Icons.grass_outlined;
            badge = 'Pemupukan';
            iconColor = p.accent;
            break;
          case 'siram':
            type = NotifType.reminder;
            icon = Icons.water_drop_outlined;
            badge = 'Penyiraman';
            iconColor = p.accent;
            break;
          case 'kegiatan':
            type = NotifType.reminder;
            icon = Icons.event_note_outlined;
            badge = 'Kegiatan Lahan';
            iconColor = p.accent;
            break;
          default:
            type = NotifType.reminder;
            icon = Icons.notifications_outlined;
            badge = 'Pengingat';
            iconColor = p.accent;
        }

        return NotifItem(
          id: (n['id'] ?? '').toString(),
          type: type,
          group: hariIni ? NotifGroup.today : NotifGroup.earlier,
          icon: icon,
          iconBg: p.accentSoft,
          iconColor: iconColor,
          badge: badge,
          badgeBg: p.accentSoft.withValues(alpha: 0.3),
          badgeFg: p.onAccentSoft,
          time: _formatWaktu(dibuat),
          dotColor: p.primary,
          title: (n['judul'] ?? '').toString(),
          body: (n['pesan'] ?? '').toString(),
          actionLabel: (n['sudah_dibaca'] ?? false)
              ? 'Sudah dibaca'
              : 'Tandai dibaca',
          actionColor: p.primary,
          unread: !(n['sudah_dibaca'] ?? false),
        );
      }).toList();

      if (mounted) {
        setState(() {
          _items = mapped;
          _isLoading = false;
        });
        _scheduleTour();
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  String _formatWaktu(DateTime? waktu) {
    if (waktu == null) return '';
    final sekarang = DateTime.now();
    final selisih = sekarang.difference(waktu);
    if (selisih.inMinutes < 1) return 'Baru saja';
    if (selisih.inMinutes < 60) return '${selisih.inMinutes} menit lalu';
    if (selisih.inHours < 24 &&
        waktu.day == sekarang.day &&
        waktu.month == sekarang.month &&
        waktu.year == sekarang.year) {
      return '${selisih.inHours} jam lalu';
    }
    String dua(int n) => n.toString().padLeft(2, '0');
    return '${dua(waktu.day)}/${dua(waktu.month)}/${waktu.year}';
  }

  String get _tanggalHariIni {
    const bulan = [
      'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun',
      'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des',
    ];
    final now = DateTime.now();
    return '${now.day} ${bulan[now.month - 1]} ${now.year}';
  }

  int get _unreadCount => _items.where((e) => e.unread).length;

  Future<void> _markAllRead() async {
    var gagal = false;
    for (final e in _items) {
      if (!e.unread) continue;
      try {
        await tandaiDibaca(e.id);
      } catch (_) {
        gagal = true;
      }
    }
    if (!mounted) return;
    if (gagal) {
      showErrorPopup(
        context,
        'Sebagian notifikasi gagal ditandai. Periksa koneksi lalu coba lagi.',
      );
    }
    _loadNotif();
  }

  List<NotifItem> _visible(NotifGroup g) => _items
      .where((e) => e.group == g && (_selected == null || e.type == _selected))
      .toList();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    if (_isLoading) {
      return Scaffold(
        backgroundColor: p.background,
        appBar: _buildAppBar(),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    final today = _visible(NotifGroup.today);
    final earlier = _visible(NotifGroup.earlier);

    return Scaffold(
      backgroundColor: p.background,
      appBar: _buildAppBar(),
      body: ListView(
        padding: const EdgeInsets.only(bottom: AppSpace.gapXl),
        children: [
          _buildStatusBar(),
          _buildChips(),
          const SizedBox(height: 16),
          if (_items.isEmpty)
            const Padding(
              padding: EdgeInsets.all(AppSpace.page),
              child: EmptyState(
                icon: Icons.notifications_outlined,
                title: 'Belum Ada Notifikasi',
                message:
                    'Sensor lapangan dan pengingat tani akan muncul di sini.',
              ),
            )
          else
            Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: AppSpace.page),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (today.isNotEmpty)
                    _buildSection(
                      'Hari Ini',
                      _tanggalHariIni,
                      today,
                      withTour: true,
                    )
                  else if (earlier.isNotEmpty)
                    _buildSection(
                      'Kemarin & Sebelumnya',
                      'Riwayat Log',
                      earlier,
                      withTour: true,
                    ),
                  if (today.isNotEmpty && earlier.isNotEmpty)
                    const SizedBox(height: 24),
                  if (today.isNotEmpty && earlier.isNotEmpty)
                    _buildSection('Kemarin & Sebelumnya', 'Riwayat Log', earlier),
                  const SizedBox(height: 8),
                  _buildFooter(),
                ],
              ),
            ),
        ],
      ),
    );
  }

  // â”€â”€â”€â”€â”€â”€â”€â”€â”€ Header â”€â”€â”€â”€â”€â”€â”€â”€â”€
  PreferredSizeWidget _buildAppBar() {
    final p = context.palette;
    return PreferredSize(
      preferredSize: Size.fromHeight(capseeHeaderHeight(context, base: 64)),
      child: Container(
        decoration: BoxDecoration(
          color: p.surface.withValues(alpha: 0.95),
          boxShadow: [
            BoxShadow(
                color: p.shadow, blurRadius: 8, offset: const Offset(0, 1)),
          ],
        ),
        child: SafeArea(
          bottom: false,
          child: SizedBox(
            height: capseeHeaderHeight(context, base: 64),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  if (Navigator.of(context).canPop()) ...[
                    IconButton(
                      tooltip: 'Kembali',
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: Icon(Icons.arrow_back_rounded,
                          size: 22, color: p.title),
                      style: IconButton.styleFrom(
                        minimumSize: const Size(40, 40),
                        shape: const CircleBorder(),
                      ),
                    ),
                    const SizedBox(width: 4),
                  ],
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: p.accentSoft,
                      borderRadius:
                          BorderRadius.circular(AppSpace.radiusTile),
                    ),
                    child: Icon(Icons.notifications_outlined,
                        size: 22, color: p.accent),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('CAPSEE',
                            style:
                                AppText.overline(context, color: p.accent)),
                        Text('Notifikasi',
                            style: AppText.headline(context)),
                      ],
                    ),
                  ),
                  Showcase(
                    key: _filterTourKey,
                    title: 'Filter notifikasi',
                    description:
                        'Gunakan tombol ini untuk memfilter notifikasi berdasarkan kategorinya.',
                    child: _roundIconButton(Icons.tune, 'Filter notifikasi', () {}),
                  ),
                  const SizedBox(width: 6),
                  Showcase(
                    key: _markReadTourKey,
                    title: 'Tandai sudah dibaca',
                    description:
                        'Tandai seluruh notifikasi sebagai sudah dibaca dengan tombol ini.',
                    child: _roundIconButton(
                      Icons.done_all,
                      'Tandai semua dibaca',
                      _markAllRead,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _roundIconButton(IconData icon, String tooltip, VoidCallback onTap) {
    final p = context.palette;
    return IconButton(
      tooltip: tooltip,
      onPressed: onTap,
      icon: Icon(icon, size: 20, color: p.icon),
      style: IconButton.styleFrom(
        minimumSize: const Size(40, 40),
        shape: const CircleBorder(),
      ),
    );
  }

  // â”€â”€â”€â”€â”€â”€â”€â”€â”€ Bar status atas â”€â”€â”€â”€â”€â”€â”€â”€â”€
  Widget _buildStatusBar() {
    final p = context.palette;
    final allRead = _unreadCount == 0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
          AppSpace.page, 8, AppSpace.page, 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Row(
              children: [
                StatusBadge(
                  label: allRead
                      ? 'Semua Sudah Dibaca'
                      : '$_unreadCount Belum Dibaca',
                  kind: allRead ? BadgeKind.info : BadgeKind.success,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text('Pembaruan Lapangan',
                      overflow: TextOverflow.ellipsis,
                      style: AppText.bodySm(context, color: p.icon)),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: allRead ? null : _markAllRead,
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Text(
              allRead ? 'Selesai' : 'Tandai Selesai',
              style: AppText.bodySm(
                      context, color: allRead ? p.icon : p.primary)
                  .copyWith(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  // â”€â”€â”€â”€â”€â”€â”€â”€â”€ Filter kategori â”€â”€â”€â”€â”€â”€â”€â”€â”€
  Widget _buildChips() {
    final p = context.palette;
    final chips = <(String, NotifType?)>[
      ('Semua', null),
      ('Pengingat Rutin', NotifType.reminder),
      ('Peringatan Cuaca', NotifType.weather),
      ('Kesehatan Tanaman', NotifType.disease),
    ];
    return SizedBox(
      height: 40,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.page),
        itemCount: chips.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final (label, type) = chips[i];
          final active = _selected == type;
          return GestureDetector(
            onTap: () => setState(() => _selected = type),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: active ? p.primary : p.surfaceAlt,
                borderRadius: BorderRadius.circular(AppSpace.radiusPill),
                boxShadow: active
                    ? [
                        BoxShadow(
                            color: p.shadow,
                            blurRadius: 2,
                            offset: const Offset(0, 1))
                      ]
                    : null,
              ),
              child: Text(
                label,
                style: AppText.bodySm(
                        context, color: active ? p.onPrimary : p.subtitle)
                    .copyWith(fontWeight: FontWeight.w600),
              ),
            ),
          );
        },
      ),
    );
  }

  // â”€â”€â”€â”€â”€â”€â”€â”€â”€ Section â”€â”€â”€â”€â”€â”€â”€â”€â”€
  Widget _buildSection(
    String title,
    String trailing,
    List<NotifItem> items, {
    bool withTour = false,
  }) {
    final isToday = title.toLowerCase().contains('hari');
    final header = SectionHeader(
      icon: isToday ? Icons.today_outlined : Icons.history_outlined,
      title: title,
      subtitle: trailing,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Sorotan hanya pada judul seksi, bukan seluruh daftar kartu, supaya
        // posisi tooltip/Next tetap di dalam layar meski notifikasi banyak.
        if (withTour)
          Showcase(
            key: _listTourKey,
            title: 'Daftar notifikasi',
            description:
                'Baca pengingat cuaca, jadwal, dan kondisi tanaman dari daftar ini.',
            child: header,
          )
        else
          header,
        const SizedBox(height: 8),
        for (int i = 0; i < items.length; i++) ...[
          _buildCard(items[i]),
          if (i != items.length - 1) const SizedBox(height: 8),
        ],
      ],
    );
  }

  // â”€â”€â”€â”€â”€â”€â”€â”€â”€ Kartu notifikasi â”€â”€â”€â”€â”€â”€â”€â”€â”€
  Widget _buildCard(NotifItem n) {
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 200),
      opacity: n.unread ? 1.0 : 0.9,
      child: CapseeCard(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: n.iconBg,
                borderRadius: BorderRadius.circular(AppSpace.radiusTile),
              ),
              child: Icon(n.icon, size: 24, color: n.iconColor),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: StatusBadge(
                          label: n.badge,
                          kind: BadgeKind.info,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Row(
                        children: [
                          Text(n.time, style: AppText.bodySm(context)),
                          if (n.unread) ...[
                            const SizedBox(width: 6),
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                  color: n.dotColor, shape: BoxShape.circle),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    n.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: n.unread
                        ? AppText.headline(context)
                        : AppText.headline(context)
                            .copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    n.body,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.bodySm(context),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerRight,
                    child: _buildAction(n),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAction(NotifItem n) {
    final p = context.palette;
    if (n.actionFilled) {
      final done = n.confirmed;
      return Material(
        color: done ? p.icon.withValues(alpha: 0.75) : p.primary,
        borderRadius: BorderRadius.circular(AppSpace.radiusTile),
        elevation: 1,
        child: InkWell(
          borderRadius: BorderRadius.circular(AppSpace.radiusTile),
          onTap: done ? null : () => setState(() => n.confirmed = true),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Text(
              done ? 'Terselesaikan âœ“' : n.actionLabel,
              style: AppText.bodySm(context, color: p.onPrimary)
                  .copyWith(fontWeight: FontWeight.w700),
            ),
          ),
        ),
      );
    }
    return InkWell(
      borderRadius: BorderRadius.circular(AppSpace.radiusTile),
      onTap: n.unread
          ? () async {
              try {
                await tandaiDibaca(n.id);
                if (!mounted) return;
                setState(() => n.unread = false);
              } catch (_) {
                // Abaikan: daftar tetap tampil meski gagal menandai.
              }
            }
          : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(n.actionLabel,
                style: AppText.bodySm(context, color: n.actionColor)
                    .copyWith(fontWeight: FontWeight.w700)),
            if (n.actionIcon != null) ...[
              const SizedBox(width: 4),
              Icon(n.actionIcon, size: 16, color: n.actionColor),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildFooter() {
    final p = context.palette;
    return Column(
      children: [
        Text('Pengingat dibuat otomatis dari jadwal lahan Anda.',
            textAlign: TextAlign.center,
            style: AppText.micro(context, color: p.icon)),
        const SizedBox(height: 16),
      ],
    );
  }

}
