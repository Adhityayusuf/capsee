import os
from pathlib import Path
import bcrypt
import jwt
from datetime import datetime, timedelta, timezone
from fastapi import Header, HTTPException
from dotenv import load_dotenv

load_dotenv(Path(__file__).resolve().parents[1] / ".env")

JWT_SECRET = os.getenv("JWT_SECRET")

if not JWT_SECRET:
    raise RuntimeError(
        "JWT_SECRET belum diset. Salin backend/.env.example menjadi "
        "backend/.env lalu isi JWT_SECRET."
    )

JWT_ALGORITHM = "HS256"
JWT_EXPIRE_DAYS = 7
JWT_RESET_MINUTES = 15


def hash_password(password: str) -> str:
    return bcrypt.hashpw(password.encode(), bcrypt.gensalt()).decode()


def verify_password(password: str, password_hash: str | None) -> bool:
    try:
        if not password or not password_hash:
            return False
        return bcrypt.checkpw(password.encode(), password_hash.encode())
    except (ValueError, TypeError, AttributeError):
        # Hash korup / NULL (akun Google) / format tidak dikenal
        # → anggap tidak cocok (401 di caller), jangan biarkan jadi 500.
        return False


def buat_token(id_pengguna: str) -> str:
    payload = {
        "id": id_pengguna,
        "scope": "akses",
        "exp": datetime.now(timezone.utc) + timedelta(days=JWT_EXPIRE_DAYS),
    }
    return jwt.encode(payload, JWT_SECRET, algorithm=JWT_ALGORITHM)


def buat_token_reset(id_pengguna: str) -> str:
    """Token sekali pakai untuk reset kata sandi (berlaku 15 menit)."""
    payload = {
        "id": id_pengguna,
        "scope": "reset_sandi",
        "exp": datetime.now(timezone.utc) + timedelta(minutes=JWT_RESET_MINUTES),
    }
    return jwt.encode(payload, JWT_SECRET, algorithm=JWT_ALGORITHM)


def verifikasi_token_reset(token: str) -> str:
    """Validasi token reset dan kembalikan id_pengguna."""
    try:
        payload = jwt.decode(token, JWT_SECRET, algorithms=[JWT_ALGORITHM])
    except jwt.ExpiredSignatureError:
        raise HTTPException(
            status_code=403,
            detail="Tautan reset kata sandi sudah kedaluwarsa, silakan minta ulang",
        )
    except jwt.InvalidTokenError:
        raise HTTPException(status_code=403, detail="Tautan reset kata sandi tidak valid")

    if payload.get("scope") != "reset_sandi" or not payload.get("id"):
        raise HTTPException(status_code=403, detail="Tautan reset kata sandi tidak valid")
    return payload["id"]


def verifikasi_token(authorization: str | None = Header(default=None)) -> str:
    """
    Dipakai sebagai dependency FastAPI untuk melindungi endpoint.
    Flutter wajib kirim header: Authorization: Bearer <token>
    Mengembalikan id_pengguna yang sudah login.
    """
    if not authorization or not authorization.startswith("Bearer "):
        raise HTTPException(status_code=401, detail="Token tidak ditemukan, silakan login ulang")

    token = authorization.split(" ")[1]
    try:
        payload = jwt.decode(token, JWT_SECRET, algorithms=[JWT_ALGORITHM])
        # Token reset tidak boleh dipakai sebagai token akses biasa.
        if payload.get("scope") not in (None, "akses"):
            raise HTTPException(status_code=403, detail="Token tidak valid")
        id_pengguna = payload.get("id")
        if not id_pengguna:
            raise HTTPException(status_code=403, detail="Token tidak valid")
        return id_pengguna
    except HTTPException:
        raise
    except jwt.ExpiredSignatureError:
        raise HTTPException(status_code=403, detail="Token sudah kedaluwarsa, silakan login ulang")
    except jwt.InvalidTokenError:
        raise HTTPException(status_code=403, detail="Token tidak valid")
