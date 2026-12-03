/// Parse timestamp dari API/database lalu ubah ke zona waktu lokal perangkat.
///
/// Timestamp PostgreSQL `TIMESTAMPTZ` biasanya dikirim dengan offset atau
/// penanda UTC. Semua tampilan waktu aplikasi harus memakai helper ini agar
/// riwayat tidak menampilkan jam UTC sebagai jam WIB.
DateTime? parseServerDateTime(Object? value) {
  if (value == null) return null;
  final raw = value.toString().trim();
  if (raw.isEmpty) return null;

  return DateTime.tryParse(raw)?.toLocal();
}

String formatLocalDateTime(Object? value) {
  final dateTime = parseServerDateTime(value);
  if (dateTime == null) return '-';

  String two(int number) => number.toString().padLeft(2, '0');
  return '${two(dateTime.day)}/${two(dateTime.month)}/${dateTime.year} '
      '• ${two(dateTime.hour)}:${two(dateTime.minute)} WIB';
}
