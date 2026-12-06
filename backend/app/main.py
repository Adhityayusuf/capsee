import os
from pathlib import Path

from dotenv import load_dotenv
from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from app.routers import auth, cuaca, jadwal_kegiatan, lahan, notifikasi, pemindaian, pengguna

load_dotenv(Path(__file__).resolve().parents[1] / ".env")

app = FastAPI(title="Capsee Backend", version="1.0.0")

# Di production, isi CORS_ORIGINS dengan domain spesifik (dipisah koma).
_origins = os.getenv("CORS_ORIGINS", "*").strip()
allow_origins = (
    ["*"] if _origins == "*" else [origin.strip() for origin in _origins.split(",")]
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=allow_origins,
    allow_methods=["*"],
    allow_headers=["*"],
)

app.include_router(auth.router)
app.include_router(pengguna.router)
app.include_router(lahan.router)
app.include_router(jadwal_kegiatan.router)
app.include_router(pemindaian.router)
app.include_router(notifikasi.router)
app.include_router(cuaca.router)


@app.on_event("startup")
def _log_db_target() -> None:
    """Tulis database tujuan ke console (tanpa password) agar ketahuan
    kalau backend nyambung ke project Neon yang salah."""
    from urllib.parse import urlparse

    try:
        parts = urlparse(os.getenv("DATABASE_URL", ""))
        print(f"[capsee] DB target: {parts.hostname}{parts.path}")
    except Exception:
        print("[capsee] DB target: tidak terbaca (cek DATABASE_URL)")

    # Migrasi ringan agar DB lama langsung memiliki kolom foto lahan & foto profil.
    try:
        from app.database import get_db_connection
        with get_db_connection() as conn:
            with conn.cursor() as cur:
                cur.execute("ALTER TABLE lahan ADD COLUMN IF NOT EXISTS foto_url TEXT")
                cur.execute("ALTER TABLE pengguna ADD COLUMN IF NOT EXISTS foto_url TEXT")
    except Exception as exc:
        print(f"[capsee] Migrasi foto_url dilewati: {exc}")

    # Dukung notifikasi dari jadwal kegiatan manual.
    try:
        from app.database import get_db_connection
        with get_db_connection() as conn:
            with conn.cursor() as cur:
                cur.execute(
                    "ALTER TABLE notifikasi DROP CONSTRAINT IF EXISTS notifikasi_jenis_check"
                )
                cur.execute(
                    "ALTER TABLE notifikasi ADD CONSTRAINT notifikasi_jenis_check "
                    "CHECK (jenis IN ('siram', 'pupuk', 'scan_ulang', 'cuaca', 'kegiatan'))"
                )
    except Exception as exc:
        print(f"[capsee] Migrasi jenis notifikasi dilewati: {exc}")


@app.get("/")
def root():
    return {"status": "Capsee backend (Python) berjalan dengan baik"}


@app.get("/health")
def health_check():
    return {"status": "ok", "message": "Server is healthy"}
