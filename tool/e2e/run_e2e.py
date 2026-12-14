"""Runner E2E Capsee: build sekali, jalankan berkali-kali, hasil ke Excel.

Alur:
  1. (Hanya bila perlu) `patrol build android` lalu install APK app + APK test.
  2. Reset data aplikasi sekali (`pm clear`), kirim config + gambar uji ke HP.
  3. Jalankan test di patrol_test/ satu per satu, berurutan, lewat
     `adb shell am instrument` (tanpa Gradle, tanpa build ulang). Data
     aplikasi dibawa dari satu test ke test berikutnya.
  4. Ukur cold start (`am start -W`) dan memori (`dumpsys meminfo`).
  5. Simpan hasil ke reports/e2e/<waktu>/ dan buat laporan Excel.

Contoh:
  python tool/e2e/run_e2e.py --build                 # pertama kali / setelah ubah kode
  python tool/e2e/run_e2e.py                         # run berikutnya, tanpa build
  python tool/e2e/run_e2e.py --base-url http://192.168.1.10:8000
  python tool/e2e/run_e2e.py --from E2E-04           # lanjut dari test tertentu
  python tool/e2e/run_e2e.py --only E2E-06           # ulang satu test saja
  python tool/e2e/run_e2e.py --report-only reports/e2e/20261214-093000/hasil.json
"""

from __future__ import annotations

import argparse
import json
import os
import re
import shutil
import subprocess
import sys
import threading
import time
import urllib.request
from datetime import datetime
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]  # folder capsee/
APP_ID = "id.capsee.app"
ACTIVITY = "com.example.capsee.MainActivity"
# Output Gradle. File ini bisa tertimpa oleh `flutter run` / tombol Run di IDE
# (APK biasa dengan main.dart, bukan entrypoint test Patrol), jadi hasil
# `patrol build` langsung disalin ke E2E_APK_DIR dan hanya salinan itu yang
# di-install.
GRADLE_APK_APP = ROOT / "build/app/outputs/apk/debug/app-debug.apk"
GRADLE_APK_TEST = ROOT / "build/app/outputs/apk/androidTest/debug/app-debug-androidTest.apk"
E2E_APK_DIR = ROOT / "build/e2e"
APK_APP = E2E_APK_DIR / "app-e2e.apk"
APK_TEST = E2E_APK_DIR / "app-e2e-androidTest.apk"
LIST_TIMEOUT_S = 150
FIXTURE = ROOT / "patrol_test/fixtures/scan_buah_antraknosa.jpg"
REPORT_DIR = ROOT / "reports/e2e"
STATE_FILE = REPORT_DIR / "state.json"
HISTORY_FILE = REPORT_DIR / "riwayat.json"
DEVICE_TMP = "/data/local/tmp/capsee_e2e"
DEVICE_EXT = f"/sdcard/Android/data/{APP_ID}/files/e2e"
MARKER = "CAPSEE_E2E "
TEST_TIMEOUT_S = 8 * 60

STATUS_CODES = {0: "Lulus", -1: "Error", -2: "Gagal", -3: "Dilewati", -4: "Dilewati"}


# ───────────────────────────── utilitas proses ─────────────────────────────


def log(msg: str) -> None:
    print(f"[e2e] {msg}", flush=True)


def find_tool(name: str, extra: list[Path]) -> str:
    found = shutil.which(name)
    if found:
        return found
    for p in extra:
        if p.exists():
            return str(p)
    sys.exit(f"Tidak menemukan '{name}'. Pastikan sudah terpasang dan ada di PATH.")


def run(cmd: list[str], timeout: float | None = 120, check: bool = False,
        cwd: Path | None = None) -> subprocess.CompletedProcess:
    proc = subprocess.run(
        cmd, capture_output=True, text=True, encoding="utf-8", errors="replace",
        timeout=timeout, cwd=cwd,
    )
    if check and proc.returncode != 0:
        sys.exit(f"Perintah gagal ({proc.returncode}): {' '.join(cmd)}\n{proc.stdout}\n{proc.stderr}")
    return proc


class Adb:
    def __init__(self, exe: str, serial: str):
        self.exe = exe
        self.serial = serial

    def __call__(self, *args: str, timeout: float | None = 120, check: bool = False):
        return run([self.exe, "-s", self.serial, *args], timeout=timeout, check=check)

    def shell(self, *args: str, timeout: float | None = 120, check: bool = False) -> str:
        return self("shell", *args, timeout=timeout, check=check).stdout


def pick_device(adb_exe: str, serial: str | None) -> str:
    out = run([adb_exe, "devices"]).stdout
    devices = [l.split("\t")[0] for l in out.splitlines()[1:] if l.strip().endswith("\tdevice")]
    if serial:
        if serial not in devices:
            sys.exit(f"Perangkat {serial} tidak terhubung. Terhubung: {devices}")
        return serial
    if not devices:
        sys.exit("Tidak ada HP/emulator terhubung. Cek dengan: adb devices")
    if len(devices) > 1:
        sys.exit(f"Lebih dari satu perangkat {devices}. Pilih dengan --serial")
    return devices[0]


# ───────────────────────────── state & build ─────────────────────────────


def load_json(path: Path, default):
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return default


def save_json(path: Path, data) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data, indent=2, ensure_ascii=False), encoding="utf-8")


def build_apks(patrol_exe: str) -> None:
    log("Build APK aplikasi + APK test (patrol build android). Ini yang lama, hanya perlu sekali.")
    env = {**os.environ, "PATROL_ANALYTICS_ENABLED": "false"}
    proc = subprocess.run([patrol_exe, "build", "android"], cwd=ROOT, env=env)
    # Jangan cek waktu file: Gradle tidak menulis ulang APK yang tidak berubah
    # (APK test biasanya tetap). Yang penting build sukses dan langsung disalin.
    if proc.returncode != 0 or not (GRADLE_APK_APP.exists() and GRADLE_APK_TEST.exists()):
        sys.exit("Build gagal. Lihat output di atas.")
    E2E_APK_DIR.mkdir(parents=True, exist_ok=True)
    shutil.copy2(GRADLE_APK_APP, APK_APP)
    shutil.copy2(GRADLE_APK_TEST, APK_TEST)
    log(f"APK test disimpan di {E2E_APK_DIR.relative_to(ROOT)} (aman dari flutter run).")


def ensure_installed(adb: Adb, state: dict, force: bool) -> None:
    packages = {l.strip() for l in adb.shell("pm", "list", "packages", APP_ID).splitlines()}
    installed = {f"package:{APP_ID}", f"package:{APP_ID}.test"} <= packages
    # Waktu update di HP ikut dicatat: `flutter run` mengganti aplikasi di HP
    # dengan build biasa, dan itu harus memicu install ulang.
    stamp = f"{APK_APP.stat().st_mtime:.0f}-{APK_TEST.stat().st_mtime:.0f}-{_device_update_time(adb)}"
    key = f"installed:{adb.serial}"
    if installed and not force and state.get(key) == stamp:
        log("APK test sudah terpasang dan belum berubah, install dilewati.")
        return
    for apk in (APK_APP, APK_TEST):
        log(f"Install {apk.name} ...")
        out = adb("install", "-r", "-t", str(apk), timeout=600)
        if "Success" not in out.stdout:
            msg = out.stdout + out.stderr
            if "INSTALL_FAILED_UPDATE_INCOMPATIBLE" in msg:
                sys.exit(
                    "Install gagal: Capsee di HP ditandatangani dengan key lain.\n"
                    f"Uninstall dulu: adb uninstall {APP_ID}   lalu ulangi."
                )
            sys.exit(f"Install {apk.name} gagal:\n{msg}")
    state[key] = f"{APK_APP.stat().st_mtime:.0f}-{APK_TEST.stat().st_mtime:.0f}-{_device_update_time(adb)}"


def _device_update_time(adb: Adb) -> str:
    m = re.search(r"lastUpdateTime=(.+)", adb.shell("dumpsys", "package", APP_ID))
    return m.group(1).strip() if m else ""


def instrumentation_component(adb: Adb) -> str:
    out = adb.shell("pm", "list", "instrumentation")
    for line in out.splitlines():
        m = re.match(r"instrumentation:(\S+)\s+\(target=(\S+)\)", line.strip())
        if m and m.group(2) == APP_ID:
            return m.group(1)
    sys.exit("Instrumentation Capsee tidak ditemukan. Jalankan dengan --build.")


# ───────────────────────────── data uji di HP ─────────────────────────────


def new_config(base_url: str | None) -> dict:
    run_id = datetime.now().strftime("%m%d%H%M%S")
    return {
        "runId": run_id,
        "email": f"e2e.{run_id}@capsee.test",
        "password": "CapseeE2E#2026",
        "nama": "Petani E2E",
        "namaLahan": f"Lahan E2E {run_id}",
        "noHp": "081234567890",
        "provinsi": "JAWA TIMUR",
        "kota": "KOTA MALANG",
        "kecamatan": "LOWOKWARU",
        "baseUrl": base_url or "",
    }


def push_test_data(adb: Adb, config: dict, out_dir: Path) -> None:
    cfg_file = out_dir / "config.json"
    save_json(cfg_file, config)
    adb.shell("mkdir", "-p", DEVICE_TMP)
    adb("push", str(cfg_file), f"{DEVICE_TMP}/config.json", check=True)
    adb("push", str(FIXTURE), f"{DEVICE_TMP}/{FIXTURE.name}", check=True)
    adb.shell("chmod", "644", f"{DEVICE_TMP}/config.json", f"{DEVICE_TMP}/{FIXTURE.name}")

    # Cara 1: salin ke folder internal aplikasi lewat run-as (APK debug).
    script = (
        f"'mkdir -p files/e2e && cp {DEVICE_TMP}/config.json files/e2e/ && "
        f"cp {DEVICE_TMP}/{FIXTURE.name} files/e2e/'"
    )
    adb.shell("run-as", APP_ID, "sh", "-c", script)
    ok_internal = "config.json" in adb.shell("run-as", APP_ID, "ls", "files/e2e")

    # Cara 2 (cadangan): folder eksternal milik aplikasi.
    adb.shell("mkdir", "-p", DEVICE_EXT)
    adb("push", str(cfg_file), f"{DEVICE_EXT}/config.json")
    adb("push", str(FIXTURE), f"{DEVICE_EXT}/{FIXTURE.name}")
    log(f"Data uji dikirim ke HP ({'internal' if ok_internal else 'eksternal'}).")


# ───────────────────────────── instrumentasi ─────────────────────────────


def parse_instrument(text: str) -> dict:
    """Mengurai output `am instrument -r` menjadi daftar hasil test."""
    tests, cur, key = [], {}, None
    result = {"crash": False, "pesan": ""}
    for line in text.splitlines():
        if line.startswith("INSTRUMENTATION_STATUS: "):
            k, _, v = line[len("INSTRUMENTATION_STATUS: "):].partition("=")
            cur[k], key = v, k
        elif line.startswith("INSTRUMENTATION_STATUS_CODE: "):
            code = int(line.split(":", 1)[1].strip())
            if code != 1:  # 1 = test mulai
                m = re.match(r"runDartTest\[(.*)\]$", cur.get("test", ""), re.S)
                tests.append({
                    "nama": m.group(1) if m else cur.get("test", ""),
                    "kode": code,
                    "stack": cur.get("stack", ""),
                })
            cur, key = {}, None
        elif line.startswith("INSTRUMENTATION_RESULT: "):
            k, _, v = line[len("INSTRUMENTATION_RESULT: "):].partition("=")
            if k in ("shortMsg", "longMsg"):
                result["crash"] = True
                result["pesan"] += v + " "
            key = None
        elif line.startswith("INSTRUMENTATION_FAILED") or "Process crashed" in line:
            result["crash"] = True
            result["pesan"] += line + " "
            key = None
        elif line.startswith("INSTRUMENTATION_"):
            key = None
        elif key:
            cur[key] += "\n" + line
    result["tests"] = tests
    return result


def list_tests(adb: Adb, comp: str) -> list[str]:
    log("Mengambil daftar test dari APK ...")
    try:
        out = adb.shell("am", "instrument", "-w", "-r", "-e", "capseeList", "true", comp,
                        timeout=LIST_TIMEOUT_S)
    except subprocess.TimeoutExpired:
        adb.shell("am", "force-stop", APP_ID)
        sys.exit(
            f"Daftar test tidak didapat dalam {LIST_TIMEOUT_S} detik.\n"
            "Penyebab paling umum: APK di HP bukan build Patrol (tertimpa flutter run).\n"
            "Jalankan ulang dengan: python tool/e2e/run_e2e.py --build"
        )
    parsed = parse_instrument(out)
    names = [t["nama"] for t in parsed["tests"]]
    if not names:
        sys.exit(f"Daftar test kosong. Output instrumentasi:\n{out[-3000:]}")
    return names


def case_id(name: str) -> str:
    m = re.search(r"E2E-\d+", name)
    return m.group(0) if m else name


class LogcatCapture:
    """Membaca baris CAPSEE_E2E dari logcat selama satu test berjalan."""

    def __init__(self, adb: Adb):
        epoch = adb.shell("date", "+%s").strip() or str(int(time.time()))
        self.lines: list[str] = []
        self.proc = subprocess.Popen(
            [adb.exe, "-s", adb.serial, "logcat", "-v", "raw", "-T", f"{epoch}.000",
             "-s", "flutter:I"],
            stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
            text=True, encoding="utf-8", errors="replace",
        )
        self.thread = threading.Thread(target=self._read, daemon=True)
        self.thread.start()

    def _read(self) -> None:
        assert self.proc.stdout
        for line in self.proc.stdout:
            self.lines.append(line.rstrip("\n"))

    def stop(self) -> list[dict]:
        time.sleep(1.5)
        self.proc.terminate()
        self.thread.join(timeout=3)
        events = []
        for line in self.lines:
            i = line.find(MARKER)
            if i < 0:
                continue
            try:
                events.append(json.loads(line[i + len(MARKER):]))
            except ValueError:
                pass
        return events


def run_one(adb: Adb, comp: str, index: int, name: str, log_dir: Path) -> dict:
    cid = case_id(name)
    log(f"▶ {name}")
    cap = LogcatCapture(adb)
    started = datetime.now()
    t0 = time.monotonic()
    try:
        out = adb.shell("am", "instrument", "-w", "-r", "-e", "capseeIndex", str(index), comp,
                        timeout=TEST_TIMEOUT_S)
        timed_out = False
    except subprocess.TimeoutExpired as e:
        out = (e.stdout or b"").decode("utf-8", "replace") if isinstance(e.stdout, bytes) else (e.stdout or "")
        timed_out = True
        adb.shell("am", "force-stop", APP_ID)
    durasi = time.monotonic() - t0
    events = cap.stop()

    parsed = parse_instrument(out)
    t = parsed["tests"][0] if parsed["tests"] else None
    if timed_out:
        status, pesan = "Error", f"Melebihi batas waktu {TEST_TIMEOUT_S // 60} menit"
    elif t is None:
        status, pesan = "Error", parsed["pesan"].strip() or "Tidak ada hasil dari instrumentasi"
    else:
        status = STATUS_CODES.get(t["kode"], "Error")
        pesan = t["stack"].strip()
        if parsed["crash"] and status == "Lulus":
            status, pesan = "Error", parsed["pesan"].strip()

    (log_dir / f"{cid}.txt").write_text(
        out + "\n\n=== CAPSEE_E2E ===\n" + "\n".join(json.dumps(e, ensure_ascii=False) for e in events),
        encoding="utf-8",
    )
    meta = next((e for e in events if e.get("type") == "case"), {})
    icon = {"Lulus": "✔", "Gagal": "✘", "Error": "✘"}.get(status, "•")
    log(f"  {icon} {status} ({durasi:.1f} s)")
    return {
        "index": index,
        "nama_test": name,
        "id": meta.get("id", cid),
        "fitur": meta.get("fitur", ""),
        "skenario": meta.get("skenario", name),
        "langkah": meta.get("langkah", []),
        "harapan": meta.get("harapan", ""),
        "status": status,
        "pesan": _ringkas_pesan(pesan),
        "pesan_lengkap": pesan,
        "mulai": started.isoformat(timespec="seconds"),
        "durasi_s": round(durasi, 2),
        "steps": [e for e in events if e.get("type") == "step"],
        "metrics": [e for e in events if e.get("type") == "metric"],
        "frames": next((e for e in events if e.get("type") == "frames"), None),
    }


def _ringkas_pesan(stack: str) -> str:
    if not stack:
        return ""
    # Detail kegagalan Dart ada setelah baris "Dart test failed: <nama>".
    m = re.search(r"Dart test failed:[^\n]*\n(.*)", stack, re.S)
    body = m.group(1) if m else stack
    lines = [l.strip() for l in body.splitlines() if l.strip() and not l.strip().startswith("at ")]
    return " ".join(lines)[:600]


# ───────────────────────────── performa perangkat ─────────────────────────────


def measure_startup(adb: Adb, runs: int) -> list[dict]:
    hasil = []
    for i in range(runs):
        out = adb.shell("am", "start", "-W", "-S", "-n", f"{APP_ID}/{ACTIVITY}", timeout=60)
        def num(key):
            m = re.search(rf"{key}:\s*(\d+)", out)
            return int(m.group(1)) if m else None
        state = re.search(r"LaunchState:\s*(\w+)", out)
        hasil.append({
            "ke": i + 1,
            "total_ms": num("TotalTime"),
            "wait_ms": num("WaitTime"),
            "launch_state": state.group(1) if state else "",
        })
        log(f"  Cold start #{i + 1}: {hasil[-1]['total_ms']} ms")
        time.sleep(5)
    return hasil


def measure_memory(adb: Adb) -> dict:
    out = adb.shell("dumpsys", "meminfo", APP_ID)
    def kb(pattern):
        m = re.search(pattern, out, re.M)
        return int(m.group(1).replace(",", "")) if m else None
    mem = {"total_pss_kb": kb(r"TOTAL PSS:\s+([\d,]+)") or kb(r"^\s*TOTAL\s+([\d,]+)")}
    for label in ("Java Heap", "Native Heap", "Code", "Stack", "Graphics", "Private Other", "System"):
        mem[label] = kb(rf"^\s*{label}:\s+([\d,]+)")
    return mem


def device_info(adb: Adb) -> dict:
    def prop(k):
        return adb.shell("getprop", k).strip()
    size = re.search(r"(\d+x\d+)", adb.shell("wm", "size"))
    return {
        "serial": adb.serial,
        "merek": prop("ro.product.manufacturer"),
        "model": prop("ro.product.model"),
        "android": prop("ro.build.version.release"),
        "sdk": prop("ro.build.version.sdk"),
        "layar": size.group(1) if size else "",
    }


def check_backend(base_url: str | None) -> str:
    if not base_url:
        return "default aplikasi"
    for path in ("/health", "/docs"):
        try:
            with urllib.request.urlopen(base_url.rstrip("/") + path, timeout=5) as r:
                if r.status < 500:
                    return "terjangkau dari laptop"
        except Exception:  # noqa: BLE001
            continue
    log(f"PERINGATAN: backend {base_url} tidak terjangkau dari laptop. Test yang butuh server bisa gagal.")
    return "tidak terjangkau dari laptop"


# ───────────────────────────── Google Drive ─────────────────────────────


def resolve_gdrive_dir(arg: str | None, state: dict) -> Path | None:
    """Folder tujuan: --gdrive-dir > env CAPSEE_E2E_GDRIVE_DIR > nilai tersimpan.

    `--gdrive-dir ""` mematikan salinan dan menghapus nilai tersimpan.
    """
    if arg is not None:
        state["gdrive_dir"] = arg.strip()
    value = os.environ.get("CAPSEE_E2E_GDRIVE_DIR") or state.get("gdrive_dir") or ""
    return Path(value).expanduser() if value.strip() else None


def copy_to_gdrive(xlsx: Path, folder: Path | None) -> None:
    """Menyalin laporan ke folder Google Drive for Desktop.

    Drive for Desktop menyinkronkan folder itu ke Google Drive secara otomatis,
    jadi tidak perlu login atau API key di script ini. Kegagalan hanya
    diberi peringatan karena laporan tetap tersimpan di reports/e2e/.
    """
    if folder is None:
        return
    # Akar folder (mis. G:\ atau "G:\My Drive") harus ada; kalau tidak,
    # biasanya Drive for Desktop belum jalan / belum login.
    anchor = Path(folder.anchor) if folder.anchor else None
    if anchor is not None and not anchor.exists():
        log(f"PERINGATAN: {anchor} tidak ditemukan. Pastikan Google Drive for Desktop berjalan. "
            "Laporan tidak disalin ke Drive.")
        return
    try:
        folder.mkdir(parents=True, exist_ok=True)
        tujuan = folder / xlsx.name
        shutil.copy2(xlsx, tujuan)
        log(f"Laporan disalin ke Google Drive: {tujuan}")
    except OSError as e:
        log(f"PERINGATAN: gagal menyalin ke {folder}: {e}")


# ───────────────────────────── main ─────────────────────────────


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--build", action="store_true", help="build ulang APK dan install (setelah kode berubah)")
    ap.add_argument("--serial", help="serial perangkat bila lebih dari satu (lihat adb devices)")
    ap.add_argument("--base-url", help="alamat backend, mis. http://192.168.1.10:8000")
    ap.add_argument("--from", dest="dari", help="lanjutkan dari ID test ini, tanpa reset data")
    ap.add_argument("--only", help="jalankan ID tertentu saja (pisahkan koma), tanpa reset data")
    ap.add_argument("--no-reset", action="store_true", help="jangan hapus data aplikasi di awal")
    ap.add_argument("--startup-runs", type=int, default=5, help="jumlah pengukuran cold start (0 = lewati)")
    ap.add_argument("--stop-on-fail", action="store_true", help="berhenti di test pertama yang gagal")
    ap.add_argument("--report-only", help="buat ulang Excel dari hasil.json yang sudah ada")
    ap.add_argument("--gdrive-dir",
                    help="folder Google Drive (sinkron Drive for Desktop) tujuan salinan Excel; "
                         "diingat untuk run berikutnya, isi \"\" untuk mematikan")
    args = ap.parse_args()

    sys.path.insert(0, str(Path(__file__).parent))
    import e2e_report  # noqa: E402  (butuh openpyxl, dicek lebih awal)

    if args.report_only:
        hasil_path = Path(args.report_only)
        data = load_json(hasil_path, None) or sys.exit(f"Tidak bisa membaca {hasil_path}")
        xlsx = e2e_report.build_excel(data, load_json(HISTORY_FILE, []), hasil_path.parent)
        log(f"Laporan: {xlsx}")
        state = load_json(STATE_FILE, {})
        copy_to_gdrive(xlsx, resolve_gdrive_dir(args.gdrive_dir, state))
        save_json(STATE_FILE, state)
        return

    android_home = Path(os.environ.get("ANDROID_HOME") or os.environ.get("ANDROID_SDK_ROOT") or
                        Path(os.environ.get("LOCALAPPDATA", "")) / "Android/Sdk")
    adb_exe = find_tool("adb", [android_home / "platform-tools/adb.exe", android_home / "platform-tools/adb"])
    patrol_exe = find_tool("patrol", [Path(os.environ.get("LOCALAPPDATA", "")) / "Pub/Cache/bin/patrol.bat"])
    adb = Adb(adb_exe, pick_device(adb_exe, args.serial))
    state = load_json(STATE_FILE, {})

    if args.build or not (APK_APP.exists() and APK_TEST.exists()):
        build_apks(patrol_exe)
    ensure_installed(adb, state, force=args.build)
    comp = instrumentation_component(adb)

    stamp = datetime.now().strftime("%Y%m%d-%H%M%S")
    out_dir = REPORT_DIR / stamp
    log_dir = out_dir / "log"
    log_dir.mkdir(parents=True, exist_ok=True)

    partial = bool(args.dari or args.only)
    base_url = args.base_url if args.base_url is not None else (state.get("config", {}).get("baseUrl") or None)
    if partial and state.get("config"):
        config = {**state["config"], "baseUrl": base_url or ""}
        log(f"Melanjutkan data run {config['runId']} ({config['email']}).")
    else:
        config = new_config(base_url)

    reset = not (partial or args.no_reset)
    if reset:
        log("Reset data aplikasi (pm clear) sekali di awal ...")
        adb.shell("pm", "clear", APP_ID)
    adb.shell("am", "force-stop", APP_ID)
    push_test_data(adb, config, out_dir)
    state["config"] = config
    save_json(STATE_FILE, state)
    backend_status = check_backend(base_url)

    names = list_tests(adb, comp)
    ids = [case_id(n) for n in names]
    selected = list(range(len(names)))
    if args.only:
        wanted = {s.strip() for s in args.only.split(",")}
        selected = [i for i in selected if ids[i] in wanted]
    elif args.dari:
        if args.dari not in ids:
            sys.exit(f"{args.dari} tidak ada. Test tersedia: {ids}")
        selected = selected[ids.index(args.dari):]
    log(f"{len(selected)} test akan dijalankan berurutan: {', '.join(ids[i] for i in selected)}")

    t0 = time.monotonic()
    results = []
    for i in selected:
        res = run_one(adb, comp, i, names[i], log_dir)
        results.append(res)
        if args.stop_on_fail and res["status"] != "Lulus":
            log("Berhenti karena --stop-on-fail.")
            break
    durasi_test = time.monotonic() - t0

    startup, memory = [], {}
    if args.startup_runs > 0:
        log(f"Mengukur cold start {args.startup_runs}x dan memori ...")
        startup = measure_startup(adb, args.startup_runs)
        memory = measure_memory(adb)
        adb.shell("am", "force-stop", APP_ID)

    data = {
        "run_id": config["runId"],
        "waktu": datetime.now().isoformat(timespec="seconds"),
        "perangkat": device_info(adb),
        "build": "debug (patrol build android)",
        "backend": base_url or "default aplikasi",
        "backend_status": backend_status,
        "akun_uji": config["email"],
        "mode": "lanjutan" if partial else ("tanpa reset" if args.no_reset else "penuh"),
        "durasi_test_s": round(durasi_test, 1),
        "tests": results,
        "startup": startup,
        "memori": memory,
    }
    save_json(out_dir / "hasil.json", data)

    history = load_json(HISTORY_FILE, [])
    history.append(e2e_report.history_entry(data))
    save_json(HISTORY_FILE, history)

    xlsx = e2e_report.build_excel(data, history, out_dir)
    lulus = sum(r["status"] == "Lulus" for r in results)
    log(f"Selesai: {lulus}/{len(results)} lulus dalam {durasi_test / 60:.1f} menit.")
    log(f"Laporan Excel: {xlsx}")
    copy_to_gdrive(xlsx, resolve_gdrive_dir(args.gdrive_dir, state))
    save_json(STATE_FILE, state)
    sys.exit(0 if lulus == len(results) else 1)


if __name__ == "__main__":
    main()
