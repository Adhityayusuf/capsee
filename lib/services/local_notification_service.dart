import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Layanan notifikasi lokal (popup di HP) untuk pengingat jadwal hari ini.
///
/// Dipakai oleh dashboard: setiap notifikasi jadwal yang belum dibaca dan
/// dibuat hari ini akan ditampilkan sekali sebagai notifikasi sistem.
class LocalNotificationService {
  LocalNotificationService._();

  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  static const String _channelId = 'jadwal_harian';
  static const String _channelName = 'Jadwal Harian';
  static const String _channelDescription =
      'Pengingat jadwal penyiraman, pemupukan, dan kegiatan lahan hari ini.';

  static bool _siap = false;

  /// Siapkan plugin dan channel notifikasi Android.
  ///
  /// Aman dipanggil berulang kali dan tidak pernah melempar exception agar
  /// kegagalan notifikasi tidak menghalangi aplikasi berjalan.
  static Future<void> init() async {
    if (_siap) return;
    try {
      const android = AndroidInitializationSettings('@mipmap/ic_launcher');
      const darwin = DarwinInitializationSettings(
        requestAlertPermission: true,
        requestBadgePermission: true,
        requestSoundPermission: true,
      );
      const settings = InitializationSettings(
        android: android,
        iOS: darwin,
        macOS: darwin,
      );
      await _plugin.initialize(settings);

      final androidPlugin = _plugin
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      await androidPlugin?.createNotificationChannel(
        const AndroidNotificationChannel(
          _channelId,
          _channelName,
          description: _channelDescription,
          importance: Importance.high,
        ),
      );
      // Android 13+ membutuhkan izin runtime untuk menampilkan notifikasi.
      // Izin diminta terpisah setelah UI siap (lihat [mintaIzin]).
      _siap = true;
    } catch (_) {
      // Notifikasi bersifat pelengkap; abaikan bila platform tidak mendukung.
    }
  }

  /// Minta izin notifikasi Android 13+. Aman dipanggil setelah aplikasi tampil.
  static Future<void> mintaIzin() async {
    try {
      await _plugin
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
    } catch (_) {}
  }

  /// Tampilkan satu notifikasi jadwal.
  ///
  /// [id] dipakai sebagai penanda unik (biasanya id notifikasi backend) agar
  /// notifikasi yang sama tidak menumpuk.
  static Future<void> tampilkan({
    required String id,
    required String judul,
    required String pesan,
  }) async {
    if (!_siap) await init();
    if (!_siap) return;
    try {
      final notifId = id.hashCode & 0x7fffffff;
      const details = NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          channelDescription: _channelDescription,
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: DarwinNotificationDetails(),
        macOS: DarwinNotificationDetails(),
      );
      await _plugin.show(
        notifId,
        judul,
        pesan,
        details,
        payload: id,
      );
    } catch (_) {
      // Abaikan kegagalan satu notifikasi.
    }
  }
}
