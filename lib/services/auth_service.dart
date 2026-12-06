import 'dart:convert';
import 'api_client.dart';

// ─────────────────────────────────────────────────────────
// MODEL RESPONSE
// ─────────────────────────────────────────────────────────

class HasilLogin {
  final String token;
  final Map<String, dynamic> pengguna;
  final bool sudahPunyaLahan;
  final bool profilLengkap;

  HasilLogin({
    required this.token,
    required this.pengguna,
    required this.sudahPunyaLahan,
    required this.profilLengkap,
  });

  factory HasilLogin.fromJson(Map<String, dynamic> json) {
    final pengguna = Map<String, dynamic>.from(
      (json['pengguna'] as Map?) ?? {},
    );
    final flag = json['profil_lengkap'] as bool?;
    // Fallback untuk backend lama: hitung dari field profil.
    bool lengkap = flag ?? true;
    if (flag == null) {
      lengkap = true;
      for (final key in ['nama', 'nomor_hp', 'provinsi', 'kota', 'kecamatan']) {
        if ((pengguna[key] ?? '').toString().trim().isEmpty) {
          lengkap = false;
          break;
        }
      }
    }
    return HasilLogin(
      token: json['token'] as String,
      pengguna: pengguna,
      sudahPunyaLahan: json['sudah_punya_lahan'] as bool? ?? false,
      profilLengkap: lengkap,
    );
  }
}

// ─────────────────────────────────────────────────────────
// AUTH SERVICE
// ─────────────────────────────────────────────────────────

/// Kirim permintaan registrasi akun baru.
/// Backend langsung mengembalikan token, jadi pendaftar otomatis masuk
/// tanpa perlu login ulang. Token JWT otomatis disimpan.
Future<HasilLogin> register({
  required String nama,
  required String email,
  required String password,
  String? nomorHp,
}) async {
  final res = await apiPost(
    '/api/auth/register',
    headers: headerJson(),
    body: jsonEncode({
      'nama': nama,
      'email': email,
      'password': password,
      'nomor_hp': ?nomorHp,
    }),
  );
  final body = parseResponse(res);
  final hasil = HasilLogin.fromJson(body);
  await simpanToken(hasil.token);
  return hasil;
}

/// Login dengan email + password.
/// Token JWT otomatis disimpan ke SharedPreferences.
Future<HasilLogin> login({
  required String email,
  required String password,
}) async {
  final res = await apiPost(
    '/api/auth/login',
    headers: headerJson(),
    body: jsonEncode({'email': email, 'password': password}),
  );
  final body = parseResponse(res);
  final hasil = HasilLogin.fromJson(body);
  await simpanToken(hasil.token);
  return hasil;
}

/// Logout — hapus token dari penyimpanan lokal.
Future<void> logout() => hapusToken();

/// Minta token reset kata sandi untuk [email].
/// Backend mengembalikan token langsung karena layanan email belum aktif.
Future<String> mintaResetSandi(String email) async {
  final res = await apiPost(
    '/api/auth/lupa-sandi',
    headers: headerJson(),
    body: jsonEncode({'email': email.trim().toLowerCase()}),
  );
  final body = parseResponse(res);
  final token = (body['reset_token'] ?? '').toString();
  if (token.isEmpty) {
    throw Exception('Token reset tidak diterima dari server');
  }
  return token;
}

/// Simpan kata sandi baru memakai token dari [mintaResetSandi].
Future<void> resetSandi({
  required String token,
  required String sandiBaru,
}) async {
  final res = await apiPost(
    '/api/auth/reset-sandi',
    headers: headerJson(),
    body: jsonEncode({'token': token, 'sandi_baru': sandiBaru}),
  );
  parseResponse(res);
}
