-- Migrasi 3 Desember 2026
-- 1) Kolom foto profil pengguna.
-- 2) Notifikasi dari jadwal kegiatan manual (jenis 'kegiatan').
--
-- Jalankan sekali di Neon SQL Editor / psql:
--   psql "$DATABASE_URL" -f backend/migrations/20261203_pengguna_foto_dan_notifikasi_kegiatan.sql
--
-- Backend juga menjalankan migrasi ini otomatis saat startup. File ini
-- disediakan untuk migrasi manual bila backend tidak sempat start.

BEGIN;

-- ── Foto profil pengguna ─────────────────────────────────
ALTER TABLE pengguna ADD COLUMN IF NOT EXISTS foto_url TEXT;

-- Pastikan kolom foto lahan juga ada (biasanya sudah ada).
ALTER TABLE lahan ADD COLUMN IF NOT EXISTS foto_url TEXT;

-- ── Jenis notifikasi: tambah 'kegiatan' ──────────────────
-- Hapus semua CHECK constraint pada kolom jenis (nama constraint bisa
-- berbeda antar database), lalu pasang aturan baru.
DO $$
DECLARE
  c record;
BEGIN
  FOR c IN
    SELECT conname
    FROM pg_constraint
    WHERE conrelid = 'notifikasi'::regclass
      AND contype = 'c'
      AND pg_get_constraintdef(oid) ILIKE '%jenis%'
  LOOP
    EXECUTE format('ALTER TABLE notifikasi DROP CONSTRAINT %I', c.conname);
  END LOOP;
END $$;

ALTER TABLE notifikasi
  ADD CONSTRAINT notifikasi_jenis_check
  CHECK (jenis IN ('siram', 'pupuk', 'scan_ulang', 'cuaca', 'kegiatan'));

COMMIT;
