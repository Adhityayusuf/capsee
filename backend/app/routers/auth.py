import re
import uuid

from fastapi import APIRouter, HTTPException
from pydantic import BaseModel, Field, field_validator

from app.database import get_db_connection, row_to_dict
from app.security import (
    buat_token,
    buat_token_reset,
    hash_password,
    verifikasi_token_reset,
    verify_password,
)

router = APIRouter(prefix="/api/auth", tags=["Auth"])

_EMAIL_REGEX = re.compile(r"^[^@\s]+@[^@\s]+\.[^@\s]+$")

_PROFIL_COLUMNS = "id, nama, email, nomor_hp, provinsi, kota, kecamatan, foto_url"


def _profil_lengkap(pengguna: dict) -> bool:
    for key in ("nama", "nomor_hp", "provinsi", "kota", "kecamatan"):
        value = pengguna.get(key)
        if not value or not str(value).strip():
            return False
    return True


class RegisterRequest(BaseModel):
    nama: str
    email: str
    nomor_hp: str | None = None
    password: str

    @field_validator("nama")
    @classmethod
    def _nama_valid(cls, value: str) -> str:
        value = value.strip()
        if len(value) < 3:
            raise ValueError("Nama minimal 3 karakter")
        return value

    @field_validator("email")
    @classmethod
    def _email_valid(cls, value: str) -> str:
        value = value.strip().lower()
        if not _EMAIL_REGEX.match(value):
            raise ValueError("Format email tidak valid")
        return value

    @field_validator("password")
    @classmethod
    def _password_valid(cls, value: str) -> str:
        if len(value) < 8:
            raise ValueError("Kata sandi minimal 8 karakter")
        return value


class LoginRequest(BaseModel):
    email: str
    password: str

    @field_validator("email")
    @classmethod
    def _email_normalized(cls, value: str) -> str:
        return value.strip().lower()


class LupaSandiRequest(BaseModel):
    email: str

    @field_validator("email")
    @classmethod
    def _email_valid(cls, value: str) -> str:
        value = value.strip().lower()
        if not _EMAIL_REGEX.match(value):
            raise ValueError("Format email tidak valid")
        return value


class ResetSandiRequest(BaseModel):
    token: str
    sandi_baru: str = Field(min_length=8)

    @field_validator("token")
    @classmethod
    def _token_valid(cls, value: str) -> str:
        value = value.strip()
        if not value:
            raise ValueError("Token reset wajib diisi")
        return value


@router.post("/register", status_code=201)
def register(data: RegisterRequest):
    with get_db_connection() as conn:
        cur = conn.cursor()

        cur.execute("SELECT id FROM pengguna WHERE email = %s", (data.email,))
        if cur.fetchone():
            raise HTTPException(status_code=409, detail="Email sudah terdaftar")

        cur.execute(
            f"""
            INSERT INTO pengguna (id, nama, email, nomor_hp, kata_sandi_hash)
            VALUES (%s, %s, %s, %s, %s)
            RETURNING {_PROFIL_COLUMNS}
            """,
            (str(uuid.uuid4()), data.nama, data.email, data.nomor_hp,
             hash_password(data.password)),
        )
        pengguna = row_to_dict(cur, cur.fetchone())
        # Pendaftar baru pasti belum punya lokasi → wajib isi identitas dulu.
        return {
            "token": buat_token(pengguna["id"]),
            "pengguna": pengguna,
            "sudah_punya_lahan": False,
            "profil_lengkap": False,
        }


@router.post("/login")
def login(data: LoginRequest):
    with get_db_connection() as conn:
        cur = conn.cursor()

        cur.execute(
            f"SELECT {_PROFIL_COLUMNS}, kata_sandi_hash, google_id FROM pengguna WHERE email = %s",
            (data.email,),
        )
        row = cur.fetchone()

        if not row:
            raise HTTPException(status_code=401, detail="Email atau password salah")

        # Petakan berdasarkan nama kolom, jangan indeks, supaya urutan
        # _PROFIL_COLUMNS bisa berubah tanpa merusak login.
        data_pengguna = row_to_dict(cur, row)
        kata_sandi_hash = data_pengguna.pop("kata_sandi_hash", None)
        data_pengguna.pop("google_id", None)

        # Akun Google (kata_sandi_hash NULL) tidak bisa login pakai password.
        if not kata_sandi_hash:
            raise HTTPException(
                status_code=401,
                detail="Akun ini terdaftar via Google. Silakan masuk dengan Google.",
            )

        if not verify_password(data.password, kata_sandi_hash):
            raise HTTPException(status_code=401, detail="Email atau password salah")

        id_pengguna = data_pengguna["id"]
        pengguna = data_pengguna
        cur.execute("SELECT id FROM lahan WHERE id_pengguna = %s LIMIT 1", (id_pengguna,))
        sudah_punya_lahan = cur.fetchone() is not None

        return {
            "token": buat_token(id_pengguna),
            "pengguna": pengguna,
            "sudah_punya_lahan": sudah_punya_lahan,
            "profil_lengkap": _profil_lengkap(pengguna),
        }


@router.post("/lupa-sandi")
def lupa_sandi(data: LupaSandiRequest):
    """Minta tautan reset kata sandi.

    Karena aplikasi belum terhubung layanan email, backend mengembalikan
    `reset_token` langsung agar pengguna bisa melanjutkan ke formulir sandi
    baru di aplikasi. Token berlaku 15 menit dan hanya bisa dipakai untuk
    reset kata sandi.
    """
    with get_db_connection() as conn:
        cur = conn.cursor()
        cur.execute(
            "SELECT id, kata_sandi_hash FROM pengguna WHERE email = %s",
            (data.email,),
        )
        row = cur.fetchone()

        if not row:
            raise HTTPException(status_code=404, detail="Email belum terdaftar")

        if not row[1]:
            raise HTTPException(
                status_code=400,
                detail="Akun ini terdaftar via Google. Silakan masuk dengan Google.",
            )

        return {
            "pesan": "Email terdaftar. Silakan buat kata sandi baru.",
            "reset_token": buat_token_reset(str(row[0])),
        }


@router.post("/reset-sandi")
def reset_sandi(data: ResetSandiRequest):
    """Simpan kata sandi baru memakai token dari /lupa-sandi."""
    id_pengguna = verifikasi_token_reset(data.token)

    with get_db_connection() as conn:
        cur = conn.cursor()
        cur.execute(
            "UPDATE pengguna SET kata_sandi_hash = %s, diperbarui_pada = now() "
            "WHERE id = %s RETURNING id",
            (hash_password(data.sandi_baru), id_pengguna),
        )
        if not cur.fetchone():
            raise HTTPException(status_code=404, detail="Pengguna tidak ditemukan")

    return {"pesan": "Kata sandi berhasil diperbarui. Silakan masuk kembali."}
