from fastapi import APIRouter, Depends, HTTPException

from app.database import get_db_connection, row_to_dict, rows_to_dicts
from app.security import verifikasi_token

router = APIRouter(prefix="/api/notifikasi", tags=["Notifikasi"])


def _buat_notifikasi_hari_ini(cur, id_pengguna: str) -> int:
    """Buat notifikasi dari jadwal hari ini yang masih pending.

    Dipanggil setiap kali daftar notifikasi diminta, sehingga aplikasi selalu
    menampilkan pengingat yang berasal dari data jadwal asli pengguna.
    Duplikat dicegah dengan mengecek notifikasi sejenis yang sudah dibuat
    pada hari yang sama.
    """
    cur.execute(
        """
        SELECT
            l.id AS id_lahan,
            l.nama AS nama_lahan,
            js.id AS id_siram,
            jp.id AS id_pupuk,
            jk.id AS id_kegiatan,
            jk.nama_kegiatan
        FROM lahan l
        LEFT JOIN jadwal_penyiraman js
            ON js.id_lahan = l.id
           AND js.tanggal_jadwal = CURRENT_DATE
           AND js.status = 'pending'
        LEFT JOIN jadwal_pemupukan jp
            ON jp.id_lahan = l.id
           AND jp.tanggal_jadwal = CURRENT_DATE
           AND jp.status = 'pending'
        LEFT JOIN jadwal_kegiatan jk
            ON jk.id_lahan = l.id
           AND jk.tanggal_jadwal = CURRENT_DATE
           AND jk.status = 'pending'
        WHERE l.id_pengguna = %s
        """,
        (id_pengguna,),
    )

    kandidat: list[tuple[str, str, str, str]] = []
    for row in cur.fetchall():
        id_lahan, nama_lahan, id_siram, id_pupuk, id_kegiatan, nama_kegiatan = row
        if id_siram:
            kandidat.append(
                (
                    id_lahan,
                    "siram",
                    "Jadwal penyiraman hari ini",
                    f"Lahan {nama_lahan} perlu disiram hari ini.",
                )
            )
        if id_pupuk:
            kandidat.append(
                (
                    id_lahan,
                    "pupuk",
                    "Jadwal pemupukan hari ini",
                    f"Lahan {nama_lahan} perlu dipupuk hari ini.",
                )
            )
        if id_kegiatan:
            kandidat.append(
                (
                    id_lahan,
                    "kegiatan",
                    f"Kegiatan hari ini: {nama_kegiatan}",
                    f"Jadwal '{nama_kegiatan}' untuk lahan {nama_lahan} jatuh tempo hari ini.",
                )
            )

    dibuat = 0
    for id_lahan, jenis, judul, pesan in kandidat:
        cur.execute(
            """
            INSERT INTO notifikasi (id_pengguna, id_lahan, jenis, judul, pesan)
            SELECT %s, %s, %s, %s, %s
            WHERE NOT EXISTS (
                SELECT 1 FROM notifikasi
                WHERE id_pengguna = %s
                  AND id_lahan = %s
                  AND jenis = %s
                  AND judul = %s
                  AND dibuat_pada::date = CURRENT_DATE
            )
            """,
            (
                id_pengguna,
                id_lahan,
                jenis,
                judul,
                pesan,
                id_pengguna,
                id_lahan,
                jenis,
                judul,
            ),
        )
        dibuat += cur.rowcount or 0
    return dibuat


@router.get("")
def daftar_notifikasi(id_pengguna: str = Depends(verifikasi_token)):
    with get_db_connection() as conn:
        cur = conn.cursor()
        # Sinkronkan pengingat dari jadwal asli hari ini sebelum membaca.
        try:
            _buat_notifikasi_hari_ini(cur, id_pengguna)
        except Exception:
            # Jangan gagalkan daftar notifikasi hanya karena sinkronisasi gagal.
            conn.rollback()
            cur = conn.cursor()
        cur.execute(
            "SELECT * FROM notifikasi WHERE id_pengguna = %s ORDER BY dibuat_pada DESC",
            (id_pengguna,),
        )
        return {"notifikasi": rows_to_dicts(cur)}


@router.post("/sinkron")
def sinkron_notifikasi(id_pengguna: str = Depends(verifikasi_token)):
    """Paksa sinkronisasi jadwal hari ini menjadi notifikasi."""
    with get_db_connection() as conn:
        cur = conn.cursor()
        dibuat = _buat_notifikasi_hari_ini(cur, id_pengguna)
        return {"dibuat": dibuat}


@router.patch("/{id_notifikasi}/baca")
def tandai_dibaca(id_notifikasi: str, id_pengguna: str = Depends(verifikasi_token)):
    with get_db_connection() as conn:
        cur = conn.cursor()
        cur.execute(
            """
            UPDATE notifikasi SET sudah_dibaca = true
            WHERE id = %s AND id_pengguna = %s
            RETURNING *
            """,
            (id_notifikasi, id_pengguna),
        )
        row = cur.fetchone()
        if not row:
            raise HTTPException(status_code=404, detail="Notifikasi tidak ditemukan")
        return {"notifikasi": row_to_dict(cur, row)}
