import uuid
from datetime import date, timedelta

from fastapi import APIRouter, Depends, File, HTTPException, UploadFile
from pydantic import BaseModel, Field

from app.access import pastikan_lahan_milik_pengguna
from app.cloudinary_utils import CloudinaryUploadError, upload_ke_cloudinary
from app.database import get_db_connection, row_to_dict, rows_to_dicts
from app.image_utils import kompres_gambar
from app.security import verifikasi_token

router = APIRouter(prefix="/api/lahan", tags=["Lahan"])

# Aplikasi menampilkan 14 kartu jadwal berikutnya (hari yang punya agenda).
# Generator menambah tanggal sesuai interval lahan sampai jumlah hari unik
# mencapai angka ini, jadi daftar tidak pernah habis walau intervalnya panjang.
JUMLAH_JADWAL_TAMPIL = 14

# Batas aman agar interval 12 minggu tidak membuat jadwal bertahun-tahun ke
# depan. Dalam setahun biasanya sudah cukup untuk 14 kartu pada interval
# mingguan; interval sangat panjang akan menampilkan kartu seadanya.
MAKS_HORIZON_HARI = 365
BATAS_FOTO_LAHAN_BYTES = 10 * 1024 * 1024


class TambahLahanRequest(BaseModel):
    nama: str = Field(min_length=1)
    provinsi: str = Field(min_length=1)
    kota: str = Field(min_length=1)
    kecamatan: str = Field(min_length=1)
    # Samakan dengan CHECK di DB: umur 1-5 bulan, pupuk & siram 1-12 minggu.
    umur_tanaman_bulan: int = Field(ge=1, le=5)
    tanggal_terakhir_siram: date | None = None
    tanggal_terakhir_pupuk: date | None = None
    interval_pupuk_minggu: int = Field(ge=1, le=12)
    interval_siram_minggu: int = Field(default=1, ge=1, le=12)


class EditLahanRequest(BaseModel):
    nama: str | None = Field(default=None, min_length=1)
    provinsi: str | None = Field(default=None, min_length=1)
    kota: str | None = Field(default=None, min_length=1)
    kecamatan: str | None = Field(default=None, min_length=1)
    umur_tanaman_bulan: int | None = Field(default=None, ge=1, le=5)
    tanggal_terakhir_siram: date | None = None
    tanggal_terakhir_pupuk: date | None = None
    interval_pupuk_minggu: int | None = Field(default=None, ge=1, le=12)
    interval_siram_minggu: int | None = Field(default=None, ge=1, le=12)


# ─────────────────────────────────────────────────
# Pembuat jadwal otomatis (siram & pupuk)
# ─────────────────────────────────────────────────

def _tanggal_berikut(anchor: date, langkah_hari: int, mulai: date) -> date:
    """Tanggal jadwal pertama >= `mulai` setelah `anchor` dengan langkah tetap."""
    if anchor >= mulai:
        return anchor + timedelta(days=langkah_hari)
    selisih = (mulai - anchor).days
    kelipatan = (selisih + langkah_hari - 1) // langkah_hari
    tanggal = anchor + timedelta(days=kelipatan * langkah_hari)
    if tanggal < mulai:
        tanggal += timedelta(days=langkah_hari)
    return tanggal


def _batas_jadwal(jadwal: list[tuple[date, int]], mulai: date) -> date:
    """Tanggal terakhir yang perlu diisi agar ada `JUMLAH_JADWAL_TAMPIL` hari.

    `jadwal` berisi pasangan (anchor, langkah_hari) untuk siram & pupuk.
    Tanggal siram dan pupuk digabung; hari yang sama dihitung sekali karena
    aplikasi menampilkannya dalam satu kartu.
    """
    berikutnya = [
        _tanggal_berikut(anchor, langkah, mulai) for anchor, langkah in jadwal
    ]
    batas_aman = mulai + timedelta(days=MAKS_HORIZON_HARI)
    unik: set[date] = set()
    while len(unik) < JUMLAH_JADWAL_TAMPIL:
        tanggal = min(berikutnya)
        if tanggal > batas_aman:
            break
        unik.add(tanggal)
        for i, t in enumerate(berikutnya):
            if t == tanggal:
                berikutnya[i] = t + timedelta(days=jadwal[i][1])
    return max(unik) if unik else mulai


def _isi_tanggal(
    cur,
    tabel: str,
    id_lahan: str,
    *,
    anchor: date,
    langkah_hari: int,
    mulai: date,
    batas: date,
) -> None:
    """Isi tanggal jadwal pada [tabel] sampai `batas`, tanpa duplikat.

    `tabel` hanya boleh berasal dari pemanggil internal (bukan input pengguna).
    """
    cur.execute(
        f"SELECT tanggal_jadwal FROM {tabel} "
        "WHERE id_lahan = %s AND tanggal_jadwal >= %s",
        (id_lahan, mulai),
    )
    sudah_ada = {baris[0] for baris in cur.fetchall()}

    tanggal = _tanggal_berikut(anchor, langkah_hari, mulai)
    baru: list[date] = []
    while tanggal <= batas:
        if tanggal not in sudah_ada:
            baru.append(tanggal)
        tanggal += timedelta(days=langkah_hari)

    if baru:
        cur.executemany(
            f"INSERT INTO {tabel} (id, id_lahan, tanggal_jadwal) "
            "VALUES (%s, %s, %s)",
            [(str(uuid.uuid4()), id_lahan, t) for t in baru],
        )


def _isi_jadwal_otomatis(cur, id_lahan: str) -> None:
    """Pastikan 14 kartu jadwal berikutnya (siram & pupuk) tersedia.

    Mengikuti interval mingguan lahan dan tanggal terakhir dikerjakan.
    Aman dipanggil berkali-kali: tanggal yang sudah ada tidak diduplikasi.
    """
    cur.execute(
        """
        SELECT tanggal_terakhir_siram, tanggal_terakhir_pupuk,
               interval_siram_minggu, interval_pupuk_minggu
        FROM lahan WHERE id = %s
        """,
        (id_lahan,),
    )
    baris = cur.fetchone()
    if not baris:
        return

    # Kunci per lahan: permintaan siram & pupuk bisa datang bersamaan
    # (Future.wait di Flutter), jadi pembuatan jadwal diserialkan agar
    # tidak ada tanggal ganda.
    cur.execute("SELECT pg_advisory_xact_lock(hashtext(%s))", (id_lahan,))

    akhir_siram, akhir_pupuk, interval_siram, interval_pupuk = baris
    cur.execute("SELECT CURRENT_DATE")
    hari_ini = cur.fetchone()[0]
    langkah_siram = max(1, int(interval_siram or 1)) * 7
    langkah_pupuk = max(1, int(interval_pupuk or 1)) * 7
    batas = _batas_jadwal(
        [
            (akhir_siram or hari_ini, langkah_siram),
            (akhir_pupuk or hari_ini, langkah_pupuk),
        ],
        hari_ini,
    )

    _isi_tanggal(
        cur,
        "jadwal_penyiraman",
        id_lahan,
        anchor=akhir_siram or hari_ini,
        langkah_hari=langkah_siram,
        mulai=hari_ini,
        batas=batas,
    )
    _isi_tanggal(
        cur,
        "jadwal_pemupukan",
        id_lahan,
        anchor=akhir_pupuk or hari_ini,
        langkah_hari=langkah_pupuk,
        mulai=hari_ini,
        batas=batas,
    )


# ─────────────────────────────────────────────────
# CRUD LAHAN
# ─────────────────────────────────────────────────

@router.post("", status_code=201)
def tambah_lahan(data: TambahLahanRequest, id_pengguna: str = Depends(verifikasi_token)):
    with get_db_connection() as conn:
        cur = conn.cursor()
        id_lahan = str(uuid.uuid4())

        cur.execute(
            """
            INSERT INTO lahan
                (id, id_pengguna, nama, provinsi, kota, kecamatan, umur_tanaman_bulan,
                 tanggal_terakhir_siram, tanggal_terakhir_pupuk, interval_pupuk_minggu,
                 interval_siram_minggu)
            VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s)
            RETURNING *
            """,
            (id_lahan, id_pengguna, data.nama, data.provinsi, data.kota, data.kecamatan,
             data.umur_tanaman_bulan, data.tanggal_terakhir_siram,
             data.tanggal_terakhir_pupuk, data.interval_pupuk_minggu,
             data.interval_siram_minggu),
        )
        lahan = row_to_dict(cur, cur.fetchone())

        # Isi jadwal siram & pupuk sampai 14 hari ke depan sesuai interval
        # yang dipilih petani saat menambah lahan.
        _isi_jadwal_otomatis(cur, id_lahan)

        return {"lahan": lahan}


@router.get("")
def daftar_lahan(id_pengguna: str = Depends(verifikasi_token)):
    with get_db_connection() as conn:
        cur = conn.cursor()
        cur.execute(
            "SELECT * FROM lahan WHERE id_pengguna = %s ORDER BY dibuat_pada DESC",
            (id_pengguna,),
        )
        return {"lahan": rows_to_dicts(cur)}


@router.get("/{id_lahan}")
def detail_lahan(id_lahan: str, id_pengguna: str = Depends(verifikasi_token)):
    with get_db_connection() as conn:
        cur = conn.cursor()
        pastikan_lahan_milik_pengguna(cur, id_lahan, id_pengguna)
        cur.execute("SELECT * FROM lahan WHERE id = %s", (id_lahan,))
        row = cur.fetchone()
        if not row:
            raise HTTPException(status_code=404, detail="Lahan tidak ditemukan")
        return {"lahan": row_to_dict(cur, row)}


@router.put("/{id_lahan}")
def edit_lahan(
    id_lahan: str,
    data: EditLahanRequest,
    id_pengguna: str = Depends(verifikasi_token),
):
    """Edit sebagian atau seluruh field lahan. Field yang tidak dikirim tidak berubah."""
    fields = {
        "nama": data.nama,
        "provinsi": data.provinsi,
        "kota": data.kota,
        "kecamatan": data.kecamatan,
        "umur_tanaman_bulan": data.umur_tanaman_bulan,
        "tanggal_terakhir_siram": data.tanggal_terakhir_siram,
        "tanggal_terakhir_pupuk": data.tanggal_terakhir_pupuk,
        "interval_pupuk_minggu": data.interval_pupuk_minggu,
        "interval_siram_minggu": data.interval_siram_minggu,
    }
    # Hanya kolom yang dikirim (bukan None)
    to_update = {k: v for k, v in fields.items() if v is not None}

    if not to_update:
        raise HTTPException(status_code=400, detail="Tidak ada field yang diubah")

    with get_db_connection() as conn:
        cur = conn.cursor()
        pastikan_lahan_milik_pengguna(cur, id_lahan, id_pengguna)

        set_clause = ", ".join(f"{col} = %s" for col in to_update)
        values = list(to_update.values()) + [id_lahan]

        cur.execute(
            f"""
            UPDATE lahan
            SET {set_clause}, diperbarui_pada = now()
            WHERE id = %s
            RETURNING *
            """,
            values,
        )
        row = cur.fetchone()
        if not row:
            raise HTTPException(status_code=404, detail="Lahan tidak ditemukan")
        return {"lahan": row_to_dict(cur, row)}


@router.put("/{id_lahan}/foto")
async def upload_foto_lahan(
    id_lahan: str,
    foto: UploadFile = File(...),
    id_pengguna: str = Depends(verifikasi_token),
):
    """Unggah atau ganti foto utama satu lahan."""
    with get_db_connection() as conn:
        cur = conn.cursor()
        pastikan_lahan_milik_pengguna(cur, id_lahan, id_pengguna)

        try:
            foto_bytes = await foto.read()
            if not foto_bytes:
                raise HTTPException(status_code=400, detail="File foto kosong")
            foto_terkompres = kompres_gambar(foto_bytes, kualitas=70, lebar_maksimal=1280)
        except HTTPException:
            raise
        except Exception:
            raise HTTPException(status_code=400, detail="File bukan gambar yang valid")

        try:
            url_foto = upload_ke_cloudinary(
                foto_terkompres,
                nama_file=f"lahan_{id_lahan}_{uuid.uuid4().hex[:8]}.jpg",
            )
        except CloudinaryUploadError as exc:
            raise HTTPException(status_code=502, detail=str(exc))

        cur.execute(
            "UPDATE lahan SET foto_url = %s, diperbarui_pada = now() WHERE id = %s RETURNING *",
            (url_foto, id_lahan),
        )
        row = cur.fetchone()
        if not row:
            raise HTTPException(status_code=404, detail="Lahan tidak ditemukan")
        return {"lahan": row_to_dict(cur, row)}


@router.delete("/{id_lahan}/foto")
def hapus_foto_lahan(id_lahan: str, id_pengguna: str = Depends(verifikasi_token)):
    """Hapus foto utama lahan dan tampilkan placeholder."""
    with get_db_connection() as conn:
        cur = conn.cursor()
        pastikan_lahan_milik_pengguna(cur, id_lahan, id_pengguna)
        cur.execute(
            "UPDATE lahan SET foto_url = NULL, diperbarui_pada = now() WHERE id = %s RETURNING *",
            (id_lahan,),
        )
        row = cur.fetchone()
        if not row:
            raise HTTPException(status_code=404, detail="Lahan tidak ditemukan")
        return {"lahan": row_to_dict(cur, row)}


@router.delete("/{id_lahan}", status_code=200)
def hapus_lahan(id_lahan: str, id_pengguna: str = Depends(verifikasi_token)):
    """Hapus lahan beserta semua data turunannya (CASCADE dari DB)."""
    with get_db_connection() as conn:
        cur = conn.cursor()
        pastikan_lahan_milik_pengguna(cur, id_lahan, id_pengguna)
        cur.execute("DELETE FROM lahan WHERE id = %s", (id_lahan,))
        return {"pesan": "Lahan berhasil dihapus"}


@router.post("/{id_lahan}/foto")
async def simpan_foto_lahan(
    id_lahan: str,
    gambar: UploadFile = File(...),
    id_pengguna: str = Depends(verifikasi_token),
):
    with get_db_connection() as conn:
        pastikan_lahan_milik_pengguna(conn.cursor(), id_lahan, id_pengguna)

    if gambar.content_type not in {"image/jpeg", "image/png", "image/webp"}:
        raise HTTPException(
            status_code=415,
            detail="Format foto harus JPEG, PNG, atau WebP",
        )

    try:
        gambar_bytes = await gambar.read(BATAS_FOTO_LAHAN_BYTES + 1)
        if not gambar_bytes:
            raise HTTPException(status_code=400, detail="File foto kosong")
        if len(gambar_bytes) > BATAS_FOTO_LAHAN_BYTES:
            raise HTTPException(status_code=413, detail="Ukuran foto maksimal 10 MB")
        gambar_terkompres = kompres_gambar(
            gambar_bytes,
            kualitas=82,
            lebar_maksimal=1600,
        )
    except HTTPException:
        raise
    except Exception as exc:
        raise HTTPException(
            status_code=400,
            detail="File foto bukan gambar yang valid",
        ) from exc

    try:
        foto_url = upload_ke_cloudinary(
            gambar_terkompres,
            nama_file=f"lahan_{id_lahan}.jpg",
        )
    except CloudinaryUploadError as exc:
        raise HTTPException(status_code=502, detail=str(exc)) from exc
    except Exception as exc:
        raise HTTPException(
            status_code=502,
            detail=f"Upload foto lahan gagal: {exc}",
        ) from exc

    with get_db_connection() as conn:
        cur = conn.cursor()
        pastikan_lahan_milik_pengguna(cur, id_lahan, id_pengguna)
        cur.execute(
            """
            UPDATE lahan
            SET foto_url = %s, diperbarui_pada = now()
            WHERE id = %s
            RETURNING *
            """,
            (foto_url, id_lahan),
        )
        return {"lahan": row_to_dict(cur, cur.fetchone())}


@router.delete("/{id_lahan}/foto")
def hapus_foto_lahan(
    id_lahan: str,
    id_pengguna: str = Depends(verifikasi_token),
):
    with get_db_connection() as conn:
        cur = conn.cursor()
        pastikan_lahan_milik_pengguna(cur, id_lahan, id_pengguna)
        cur.execute(
            """
            UPDATE lahan
            SET foto_url = NULL, diperbarui_pada = now()
            WHERE id = %s
            RETURNING *
            """,
            (id_lahan,),
        )
        return {"lahan": row_to_dict(cur, cur.fetchone())}


# ─────────────────────────────────────────────────
# JADWAL PENYIRAMAN
# ─────────────────────────────────────────────────

@router.get("/{id_lahan}/jadwal-penyiraman")
def jadwal_penyiraman(id_lahan: str, id_pengguna: str = Depends(verifikasi_token)):
    with get_db_connection() as conn:
        cur = conn.cursor()
        pastikan_lahan_milik_pengguna(cur, id_lahan, id_pengguna)
        _isi_jadwal_otomatis(cur, id_lahan)
        cur.execute(
            "SELECT * FROM jadwal_penyiraman WHERE id_lahan = %s ORDER BY tanggal_jadwal ASC",
            (id_lahan,),
        )
        return {"jadwal_penyiraman": rows_to_dicts(cur)}


@router.patch("/{id_lahan}/jadwal-penyiraman/{id_jadwal}/selesai")
def selesai_penyiraman(
    id_lahan: str,
    id_jadwal: str,
    id_pengguna: str = Depends(verifikasi_token),
):
    """Tandai jadwal penyiraman sebagai selesai, update tanggal_terakhir_siram di lahan,
    dan catat ke log_aktivitas."""
    with get_db_connection() as conn:
        cur = conn.cursor()
        pastikan_lahan_milik_pengguna(cur, id_lahan, id_pengguna)

        cur.execute(
            "SELECT * FROM jadwal_penyiraman WHERE id = %s AND id_lahan = %s",
            (id_jadwal, id_lahan),
        )
        jadwal = cur.fetchone()
        if not jadwal:
            raise HTTPException(status_code=404, detail="Jadwal penyiraman tidak ditemukan")

        jadwal_dict = row_to_dict(cur, jadwal)
        if jadwal_dict["status"] == "selesai":
            raise HTTPException(status_code=409, detail="Jadwal sudah ditandai selesai")

        # Tandai selesai
        cur.execute(
            """
            UPDATE jadwal_penyiraman
            SET status = 'selesai', selesai_pada = now()
            WHERE id = %s
            RETURNING *
            """,
            (id_jadwal,),
        )
        jadwal_updated = row_to_dict(cur, cur.fetchone())

        # Update tanggal_terakhir_siram di lahan
        cur.execute(
            "UPDATE lahan SET tanggal_terakhir_siram = CURRENT_DATE, diperbarui_pada = now() WHERE id = %s",
            (id_lahan,),
        )

        # Ambil interval siram terbaru, rapikan jadwal pending ke depan,
        # lalu isi ulang sesuai interval supaya selalu bergulir.
        cur.execute(
            "DELETE FROM jadwal_penyiraman WHERE id_lahan = %s "
            "AND status = 'pending' AND tanggal_jadwal >= CURRENT_DATE",
            (id_lahan,),
        )
        _isi_jadwal_otomatis(cur, id_lahan)

        # Catat ke log_aktivitas
        cur.execute(
            """
            INSERT INTO log_aktivitas (id, id_lahan, jenis_aktivitas, id_referensi, deskripsi)
            VALUES (%s, %s, 'siram', %s, %s)
            """,
            (str(uuid.uuid4()), id_lahan, id_jadwal,
             f"Penyiraman selesai untuk jadwal {jadwal_dict['tanggal_jadwal']}"),
        )

        return {"jadwal_penyiraman": jadwal_updated}


# ─────────────────────────────────────────────────
# JADWAL PEMUPUKAN
# ─────────────────────────────────────────────────

@router.get("/{id_lahan}/jadwal-pemupukan")
def jadwal_pemupukan(id_lahan: str, id_pengguna: str = Depends(verifikasi_token)):
    with get_db_connection() as conn:
        cur = conn.cursor()
        pastikan_lahan_milik_pengguna(cur, id_lahan, id_pengguna)
        _isi_jadwal_otomatis(cur, id_lahan)
        cur.execute(
            "SELECT * FROM jadwal_pemupukan WHERE id_lahan = %s ORDER BY tanggal_jadwal ASC",
            (id_lahan,),
        )
        return {"jadwal_pemupukan": rows_to_dicts(cur)}


@router.patch("/{id_lahan}/jadwal-pemupukan/{id_jadwal}/selesai")
def selesai_pemupukan(
    id_lahan: str,
    id_jadwal: str,
    id_pengguna: str = Depends(verifikasi_token),
):
    """Tandai jadwal pemupukan sebagai selesai, update tanggal_terakhir_pupuk di lahan,
    dan generate jadwal pemupukan berikutnya secara otomatis."""
    with get_db_connection() as conn:
        cur = conn.cursor()
        pastikan_lahan_milik_pengguna(cur, id_lahan, id_pengguna)

        cur.execute(
            "SELECT * FROM jadwal_pemupukan WHERE id = %s AND id_lahan = %s",
            (id_jadwal, id_lahan),
        )
        jadwal = cur.fetchone()
        if not jadwal:
            raise HTTPException(status_code=404, detail="Jadwal pemupukan tidak ditemukan")

        jadwal_dict = row_to_dict(cur, jadwal)
        if jadwal_dict["status"] == "selesai":
            raise HTTPException(status_code=409, detail="Jadwal sudah ditandai selesai")

        # Tandai selesai
        cur.execute(
            """
            UPDATE jadwal_pemupukan
            SET status = 'selesai', selesai_pada = now()
            WHERE id = %s
            RETURNING *
            """,
            (id_jadwal,),
        )
        jadwal_updated = row_to_dict(cur, cur.fetchone())

        # Update tanggal_terakhir_pupuk di lahan
        cur.execute(
            "UPDATE lahan SET tanggal_terakhir_pupuk = CURRENT_DATE, diperbarui_pada = now() WHERE id = %s",
            (id_lahan,),
        )

        # Rapikan jadwal pending ke depan lalu isi ulang sesuai interval.
        cur.execute(
            "DELETE FROM jadwal_pemupukan WHERE id_lahan = %s "
            "AND status = 'pending' AND tanggal_jadwal >= CURRENT_DATE",
            (id_lahan,),
        )
        _isi_jadwal_otomatis(cur, id_lahan)

        # Catat ke log_aktivitas
        cur.execute(
            """
            INSERT INTO log_aktivitas (id, id_lahan, jenis_aktivitas, id_referensi, deskripsi)
            VALUES (%s, %s, 'pupuk', %s, %s)
            """,
            (str(uuid.uuid4()), id_lahan, id_jadwal,
             f"Pemupukan selesai untuk jadwal {jadwal_dict['tanggal_jadwal']}"),
        )

        return {"jadwal_pemupukan": jadwal_updated}


# ─────────────────────────────────────────────────
# RIWAYAT AKTIVITAS
# ─────────────────────────────────────────────────

@router.get("/{id_lahan}/riwayat")
def riwayat_lahan(id_lahan: str, id_pengguna: str = Depends(verifikasi_token)):
    with get_db_connection() as conn:
        cur = conn.cursor()
        pastikan_lahan_milik_pengguna(cur, id_lahan, id_pengguna)
        cur.execute(
            "SELECT * FROM log_aktivitas WHERE id_lahan = %s ORDER BY terjadi_pada DESC",
            (id_lahan,),
        )
        return {"riwayat": rows_to_dicts(cur)}
