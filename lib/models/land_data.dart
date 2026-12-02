/// Label fase pertumbuhan berdasarkan umur tanaman (bulan).
/// Dipakai oleh form Tambah Data Lahan dan halaman Detail Lahan.
const Map<int, String> plantPhaseLabels = {
  1: 'Fase Vegetatif Awal',
  2: 'Fase Vegetatif Lanjut',
  3: 'Fase Berbunga & Berbuah',
  4: 'Fase Berbuah',
  5: 'Fase Panen',
};

/// Data lahan / petak kebun cabai yang diinput user.
class LandData {
  final String? id;
  final String? photoUrl;
  final String name;
  final String province;
  final String city;
  final String district;
  final int plantAgeMonths;
  final DateTime lastWatered;
  final DateTime lastFertilized;
  final int fertilizeIntervalWeeks;
  final int wateringIntervalWeeks;
  final String? photoUrl;

  const LandData({
    this.id,
    this.photoUrl,
    required this.name,
    required this.province,
    required this.city,
    required this.district,
    required this.plantAgeMonths,
    required this.lastWatered,
    required this.lastFertilized,
    required this.fertilizeIntervalWeeks,
    this.wateringIntervalWeeks = 1,
    this.photoUrl,
  });

  /// Dipakai nanti saat mengirim data ke API.
  Map<String, dynamic> toJson() => {
        'name': name,
        'province': province,
        'city': city,
        'district': district,
        'plant_age_months': plantAgeMonths,
        'last_watered': lastWatered.toIso8601String(),
        'last_fertilized': lastFertilized.toIso8601String(),
        'fertilize_interval_weeks': fertilizeIntervalWeeks,
        'watering_interval_weeks': wateringIntervalWeeks,
        if (photoUrl != null) 'photo_url': photoUrl,
      };
}