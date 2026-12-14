"""Membuat laporan Excel dari hasil run E2E (hasil.json).

Dipanggil otomatis oleh run_e2e.py. Bisa juga manual:
  python tool/e2e/e2e_report.py reports/e2e/<waktu>/hasil.json
"""

from __future__ import annotations

import json
import sys
from datetime import datetime
from pathlib import Path
from statistics import mean

try:
    from openpyxl import Workbook
    from openpyxl.chart import BarChart, LineChart, PieChart, Reference
    from openpyxl.chart.label import DataLabelList
    from openpyxl.styles import Alignment, Border, Font, PatternFill, Side
    from openpyxl.utils import get_column_letter
except ImportError:
    sys.exit(
        "Modul openpyxl belum terpasang. Jalankan:\n"
        "  python -m pip install --user -r tool/e2e/requirements.txt"
    )

# Batas cold start dari Android vitals: 5 detik atau lebih dianggap berlebihan.
COLD_START_LIMIT_MS = 5000

HIJAU_TUA = "1B7A3A"
FILL_HEADER = PatternFill("solid", fgColor=HIJAU_TUA)
FILL_SECTION = PatternFill("solid", fgColor="E2F0E6")
FILL_STATUS = {
    "Lulus": PatternFill("solid", fgColor="C6EFCE"),
    "Gagal": PatternFill("solid", fgColor="FFC7CE"),
    "Error": PatternFill("solid", fgColor="FFC7CE"),
    "Dilewati": PatternFill("solid", fgColor="FFEB9C"),
    "Lambat": PatternFill("solid", fgColor="FFEB9C"),
    "Sesuai target": PatternFill("solid", fgColor="C6EFCE"),
}
FONT_STATUS = {
    "Lulus": Font(bold=True, color="006100"),
    "Gagal": Font(bold=True, color="9C0006"),
    "Error": Font(bold=True, color="9C0006"),
    "Dilewati": Font(bold=True, color="9C5700"),
}
TIPIS = Side(style="thin", color="BFBFBF")
BORDER = Border(left=TIPIS, right=TIPIS, top=TIPIS, bottom=TIPIS)
WRAP = Alignment(wrap_text=True, vertical="top")
TENGAH = Alignment(horizontal="center", vertical="top", wrap_text=True)


# ───────────────────────────── perhitungan ─────────────────────────────


def _avg(xs):
    xs = [x for x in xs if isinstance(x, (int, float))]
    return round(mean(xs), 1) if xs else None


def _metric(tests, kata: str):
    for t in tests:
        for m in t.get("metrics", []):
            if kata.lower() in m.get("nama", "").lower():
                return m.get("nilai")
    return None


def _metric_all(tests, kata: str):
    return [m.get("nilai") for t in tests for m in t.get("metrics", [])
            if kata.lower() in m.get("nama", "").lower()]


def _step(tests, kata: str):
    for t in tests:
        for s in t.get("steps", []):
            if kata.lower() in s.get("nama", "").lower() and s.get("ok"):
                return s.get("ms")
    return None


def _counts(tests):
    c = {"Lulus": 0, "Gagal": 0, "Error": 0, "Dilewati": 0}
    for t in tests:
        c[t["status"] if t["status"] in c else "Error"] += 1
    return c


def summary(data: dict) -> dict:
    tests = data.get("tests", [])
    c = _counts(tests)
    total = len(tests)
    startup = [s.get("total_ms") for s in data.get("startup", [])]
    frames = [t["frames"] for t in tests if t.get("frames") and t["frames"].get("jumlah")]
    pss = (data.get("memori") or {}).get("total_pss_kb")
    return {
        **c,
        "total": total,
        "persen_lulus": round(c["Lulus"] * 100 / total, 1) if total else 0,
        "cold_avg": _avg(startup),
        "cold_min": min([s for s in startup if s], default=None),
        "cold_max": max([s for s in startup if s], default=None),
        "buka_avg": _avg(_metric_all(tests, "sampai layar pertama")),
        "scan_ms": _metric(tests, "analisis scan"),
        "upload_ms": _step(tests, "simpan hasil scan"),
        "pss_mb": round(pss / 1024, 1) if pss else None,
        "jank_avg": _avg([f.get("jank_pct") for f in frames]),
        "p90_avg": _avg([f.get("total_p90_ms") for f in frames]),
    }


def history_entry(data: dict) -> dict:
    s = summary(data)
    return {
        "waktu": data.get("waktu"),
        "run_id": data.get("run_id"),
        "mode": data.get("mode"),
        "total": s["total"],
        "lulus": s["Lulus"],
        "gagal": s["Gagal"] + s["Error"],
        "persen_lulus": s["persen_lulus"],
        "cold_avg": s["cold_avg"],
        "scan_ms": s["scan_ms"],
        "pss_mb": s["pss_mb"],
        "jank_avg": s["jank_avg"],
    }


# ───────────────────────────── gaya sel ─────────────────────────────


def _header(ws, row: int, labels: list[str], col: int = 1) -> None:
    for i, label in enumerate(labels):
        c = ws.cell(row=row, column=col + i, value=label)
        c.fill, c.font, c.border = FILL_HEADER, Font(bold=True, color="FFFFFF"), BORDER
        c.alignment = Alignment(horizontal="center", vertical="center", wrap_text=True)


def _row(ws, row: int, values: list, col: int = 1, align=WRAP) -> None:
    for i, v in enumerate(values):
        c = ws.cell(row=row, column=col + i, value=v)
        c.border, c.alignment = BORDER, align


def _section(ws, row: int, text: str, width: int, col: int = 1) -> None:
    ws.merge_cells(start_row=row, start_column=col, end_row=row, end_column=col + width - 1)
    c = ws.cell(row=row, column=col, value=text)
    c.font, c.fill = Font(bold=True, size=12, color=HIJAU_TUA), FILL_SECTION


def _status(cell, status: str) -> None:
    if status in FILL_STATUS:
        cell.fill = FILL_STATUS[status]
    if status in FONT_STATUS:
        cell.font = FONT_STATUS[status]
    cell.alignment = TENGAH


def _widths(ws, widths: list[int]) -> None:
    for i, w in enumerate(widths, start=1):
        ws.column_dimensions[get_column_letter(i)].width = w


def _fmt(v, suffix=""):
    return "-" if v is None else f"{v}{suffix}"


# ───────────────────────────── sheet ─────────────────────────────


def _sheet_ringkasan(wb, data, s):
    ws = wb.active
    ws.title = "Ringkasan"
    _widths(ws, [34, 30, 3, 22, 12, 3, 14, 14, 14, 14])
    ws.merge_cells("A1:J1")
    ws["A1"] = "Laporan Hasil Pengujian E2E Aplikasi Capsee"
    ws["A1"].font = Font(bold=True, size=16, color=HIJAU_TUA)
    ws.merge_cells("A2:J2")
    ws["A2"] = ("Pengujian otomatis end-to-end dengan Patrol di perangkat Android, "
                "dijalankan sebagai satu alur pengguna berkelanjutan.")
    ws["A2"].font = Font(italic=True, color="595959")

    dev = data.get("perangkat", {})
    info = [
        ("Tanggal pengujian", data.get("waktu", "").replace("T", " ")),
        ("Run ID", data.get("run_id")),
        ("Perangkat", f"{dev.get('merek', '')} {dev.get('model', '')}".strip()),
        ("Versi Android", f"{dev.get('android', '')} (SDK {dev.get('sdk', '')})"),
        ("Resolusi layar", dev.get("layar")),
        ("Jenis build", data.get("build")),
        ("Backend", f"{data.get('backend')} ({data.get('backend_status', '')})"),
        ("Akun uji", data.get("akun_uji")),
        ("Mode run", data.get("mode")),
        ("Durasi seluruh test", f"{round(data.get('durasi_test_s', 0) / 60, 1)} menit"),
    ]
    _header(ws, 4, ["Informasi Pengujian", ""])
    for i, (k, v) in enumerate(info, start=5):
        _row(ws, i, [k, v])
        ws.cell(row=i, column=1).font = Font(bold=True)

    _header(ws, 4, ["Hasil", "Jumlah"], col=4)
    hasil = [("Lulus", s["Lulus"]), ("Gagal", s["Gagal"]), ("Error", s["Error"]),
             ("Dilewati", s["Dilewati"])]
    for i, (k, v) in enumerate(hasil, start=5):
        _row(ws, i, [k, v], col=4)
        _status(ws.cell(row=i, column=4), k)
    _row(ws, 9, ["Total test", s["total"]], col=4)
    _row(ws, 10, ["Persentase lulus", s["persen_lulus"] / 100], col=4)
    ws.cell(row=10, column=5).number_format = "0.0%"
    for r in (9, 10):
        ws.cell(row=r, column=4).font = Font(bold=True)

    pie = PieChart()
    pie.title = "Status Test Case"
    pie.add_data(Reference(ws, min_col=5, min_row=5, max_row=8), titles_from_data=False)
    pie.set_categories(Reference(ws, min_col=4, min_row=5, max_row=8))
    pie.dataLabels = DataLabelList()
    pie.dataLabels.showVal = True
    pie.height, pie.width = 7, 9
    ws.add_chart(pie, "G4")

    row = 17
    _section(ws, row, "Performa Utama", 4)
    _header(ws, row + 1, ["Metrik", "Nilai", "", "Penilaian"])
    cold_nilai = "-"
    if s["cold_avg"] is not None:
        cold_nilai = ("Baik (di bawah 5 detik)" if s["cold_avg"] < COLD_START_LIMIT_MS
                      else "Lambat (5 detik atau lebih)")
    perf = [
        ("Cold start rata-rata (am start -W)", _fmt(s["cold_avg"], " ms"), cold_nilai),
        ("Cold start tercepat / terlama",
         f"{_fmt(s['cold_min'])} / {_fmt(s['cold_max'])} ms", ""),
        ("Buka aplikasi sampai layar pertama (rata-rata di test, termasuk splash 2,2 s)",
         _fmt(s["buka_avg"], " ms"), ""),
        ("Analisis scan on-device (validasi + model)", _fmt(s["scan_ms"], " ms"), ""),
        ("Simpan hasil scan ke server (upload)", _fmt(s["upload_ms"], " ms"), ""),
        ("Memori aplikasi (Total PSS)", _fmt(s["pss_mb"], " MB"), ""),
        ("Rata-rata frame lambat / jank (> 16,7 ms)", _fmt(s["jank_avg"], " %"), ""),
        ("Rata-rata waktu frame persentil 90", _fmt(s["p90_avg"], " ms"), ""),
    ]
    for i, (k, v, n) in enumerate(perf, start=row + 2):
        _row(ws, i, [k, v, None, n])
        ws.merge_cells(start_row=i, start_column=2, end_row=i, end_column=3)
        if n.startswith("Baik"):
            ws.cell(row=i, column=4).fill = FILL_STATUS["Lulus"]
        elif n.startswith("Lambat"):
            ws.cell(row=i, column=4).fill = FILL_STATUS["Lambat"]

    note_row = row + 2 + len(perf) + 1
    ws.merge_cells(start_row=note_row, start_column=1, end_row=note_row + 3, end_column=5)
    c = ws.cell(row=note_row, column=1, value=(
        "Catatan: angka performa diukur pada build debug (dipakai Patrol), yang lebih lambat "
        "daripada build rilis karena mode JIT dan pemeriksaan debug. Gunakan angka ini untuk "
        "membandingkan antar-run (lihat sheet Tren), bukan sebagai performa akhir aplikasi. "
        "Batas cold start 5 detik mengikuti Android vitals."))
    c.alignment = WRAP
    c.font = Font(italic=True, color="595959")
    ws.freeze_panes = "A4"


def _hasil_aktual(t: dict) -> str:
    if t["status"] == "Lulus":
        n = sum(1 for s in t.get("steps", []) if s.get("ok"))
        return f"Sesuai harapan. {n} langkah berhasil dijalankan."
    gagal = next((s for s in t.get("steps", []) if not s.get("ok")), None)
    if gagal:
        return f"Gagal pada langkah \"{gagal['nama']}\": {gagal.get('error', '')}"[:900]
    return (t.get("pesan") or "Test tidak selesai").strip()[:900]


def _sheet_test_case(wb, data):
    ws = wb.create_sheet("Test Case")
    _widths(ws, [5, 9, 16, 32, 46, 36, 44, 10, 11, 18])
    _header(ws, 1, ["No", "ID", "Fitur", "Skenario", "Langkah Pengujian",
                    "Hasil yang Diharapkan", "Hasil Aktual", "Status", "Durasi (detik)",
                    "Waktu Mulai"])
    for i, t in enumerate(data.get("tests", []), start=1):
        langkah = "\n".join(f"{n}. {l}" for n, l in enumerate(t.get("langkah", []), start=1))
        r = i + 1
        _row(ws, r, [i, t["id"], t.get("fitur"), t.get("skenario"), langkah, t.get("harapan"),
                     _hasil_aktual(t), t["status"], t.get("durasi_s"),
                     t.get("mulai", "").replace("T", " ")])
        _status(ws.cell(row=r, column=8), t["status"])
        ws.cell(row=r, column=1).alignment = TENGAH
        ws.cell(row=r, column=9).alignment = TENGAH
    ws.freeze_panes = "C2"
    ws.auto_filter.ref = f"A1:J{len(data.get('tests', [])) + 1}"
    return ws


def _sheet_langkah(wb, data):
    ws = wb.create_sheet("Detail Langkah")
    _widths(ws, [9, 30, 5, 44, 12, 12, 10, 14, 60])
    _header(ws, 1, ["ID", "Skenario", "No", "Langkah", "Durasi (ms)", "Target (ms)",
                    "Hasil", "Performa", "Keterangan"])
    r = 2
    for t in data.get("tests", []):
        for n, s in enumerate(t.get("steps", []), start=1):
            hasil = "Lulus" if s.get("ok") else "Gagal"
            batas = s.get("batas_ms")
            if not s.get("ok") or not batas:
                perf = "-"
            else:
                perf = "Sesuai target" if s["ms"] <= batas else "Lambat"
            _row(ws, r, [t["id"], t.get("skenario"), n, s.get("nama"), s.get("ms"), batas,
                         hasil, perf, s.get("error", "")])
            _status(ws.cell(row=r, column=7), hasil)
            if perf in FILL_STATUS:
                ws.cell(row=r, column=8).fill = FILL_STATUS[perf]
            ws.cell(row=r, column=5).number_format = "#,##0"
            ws.cell(row=r, column=6).number_format = "#,##0"
            r += 1
    ws.freeze_panes = "A2"
    ws.auto_filter.ref = f"A1:I{max(r - 1, 1)}"


def _sheet_performa(wb, data, s):
    ws = wb.create_sheet("Performa")
    _widths(ws, [10, 46, 14, 14, 14, 14, 14, 14, 12, 12])
    tests = data.get("tests", [])

    row = 1
    _section(ws, row, "1. Waktu Proses Penting (diukur di dalam test)", 5)
    _header(ws, row + 1, ["ID", "Metrik", "Nilai", "Satuan", "Catatan"])
    row += 2
    for t in tests:
        for m in t.get("metrics", []):
            _row(ws, row, [t["id"], m.get("nama"), m.get("nilai"), m.get("satuan"),
                           m.get("catatan", "")])
            ws.cell(row=row, column=3).number_format = "#,##0"
            row += 1

    row += 1
    _section(ws, row, "2. Cold Start Aplikasi (am start -W, aplikasi dimatikan dulu)", 5)
    _header(ws, row + 1, ["Percobaan", "Keterangan", "TotalTime (ms)", "WaitTime (ms)",
                          "Launch State"])
    start_first = row + 2
    row += 2
    for st in data.get("startup", []):
        _row(ws, row, [st["ke"], "Buka aplikasi dari kondisi mati", st.get("total_ms"),
                       st.get("wait_ms"), st.get("launch_state")])
        row += 1
    start_last = row - 1
    if data.get("startup"):
        for label, val in (("Rata-rata", s["cold_avg"]), ("Tercepat", s["cold_min"]),
                           ("Terlama", s["cold_max"])):
            _row(ws, row, [label, "", val, "", ""])
            ws.cell(row=row, column=1).font = Font(bold=True)
            row += 1
        chart = BarChart()
        chart.title = "Cold Start per Percobaan (ms)"
        chart.y_axis.title = "ms"
        chart.add_data(Reference(ws, min_col=3, min_row=start_first - 1, max_row=start_last),
                       titles_from_data=True)
        chart.set_categories(Reference(ws, min_col=1, min_row=start_first, max_row=start_last))
        chart.height, chart.width = 7, 13
        chart.legend = None
        ws.add_chart(chart, f"G{start_first - 1}")

    row += 1
    _section(ws, row, "3. Memori Aplikasi (dumpsys meminfo, setelah cold start)", 5)
    _header(ws, row + 1, ["", "Komponen", "KB", "MB", ""])
    row += 2
    mem = data.get("memori") or {}
    labels = [("total_pss_kb", "Total PSS")] + [(k, k) for k in
              ("Java Heap", "Native Heap", "Code", "Stack", "Graphics", "Private Other", "System")]
    for key, label in labels:
        kb = mem.get(key)
        _row(ws, row, ["", label, kb, round(kb / 1024, 1) if kb else None, ""])
        if key == "total_pss_kb":
            ws.cell(row=row, column=2).font = Font(bold=True)
        row += 1

    row += 1
    _section(ws, row, "4. Kelancaran Tampilan per Test (FrameTiming, build + raster)", 10)
    _header(ws, row + 1, ["ID", "Skenario", "Jumlah frame", "Build rata-rata (ms)",
                          "Raster rata-rata (ms)", "Total rata-rata (ms)", "P90 (ms)",
                          "Terlama (ms)", "Frame jank", "Jank (%)"])
    f_first = row + 2
    row += 2
    for t in tests:
        f = t.get("frames") or {}
        _row(ws, row, [t["id"], t.get("skenario"), f.get("jumlah"), f.get("build_avg_ms"),
                       f.get("raster_avg_ms"), f.get("total_avg_ms"), f.get("total_p90_ms"),
                       f.get("total_max_ms"), f.get("jank"), f.get("jank_pct")])
        row += 1
    if tests:
        chart = BarChart()
        chart.title = "Persentase Frame Jank per Test"
        chart.y_axis.title = "%"
        chart.add_data(Reference(ws, min_col=10, min_row=f_first - 1, max_row=row - 1),
                       titles_from_data=True)
        chart.set_categories(Reference(ws, min_col=1, min_row=f_first, max_row=row - 1))
        chart.height, chart.width = 7, 16
        chart.legend = None
        ws.add_chart(chart, f"B{row + 1}")


def _sheet_tren(wb, history):
    ws = wb.create_sheet("Tren")
    _widths(ws, [19, 13, 12, 8, 8, 8, 10, 16, 16, 13, 13])
    _header(ws, 1, ["Waktu", "Run ID", "Mode", "Total", "Lulus", "Gagal", "% Lulus",
                    "Cold start rata-rata (ms)", "Analisis scan (ms)", "Memori (MB)",
                    "Jank rata-rata (%)"])
    for i, h in enumerate(history, start=2):
        _row(ws, i, [(h.get("waktu") or "").replace("T", " "), h.get("run_id"), h.get("mode"),
                     h.get("total"), h.get("lulus"), h.get("gagal"),
                     (h.get("persen_lulus") or 0) / 100, h.get("cold_avg"), h.get("scan_ms"),
                     h.get("pss_mb"), h.get("jank_avg")])
        ws.cell(row=i, column=7).number_format = "0.0%"
    last = len(history) + 1
    if len(history) >= 2:
        c1 = LineChart()
        c1.title = "Persentase Lulus per Run"
        c1.add_data(Reference(ws, min_col=7, min_row=1, max_row=last), titles_from_data=True)
        c1.set_categories(Reference(ws, min_col=2, min_row=2, max_row=last))
        c1.y_axis.number_format = "0%"
        c1.height, c1.width = 7, 15
        ws.add_chart(c1, f"A{last + 3}")
        c2 = LineChart()
        c2.title = "Cold Start & Analisis Scan per Run (ms)"
        c2.add_data(Reference(ws, min_col=8, max_col=9, min_row=1, max_row=last),
                    titles_from_data=True)
        c2.set_categories(Reference(ws, min_col=2, min_row=2, max_row=last))
        c2.height, c2.width = 7, 15
        ws.add_chart(c2, f"G{last + 3}")
    ws.freeze_panes = "A2"


def _sheet_error(wb, data):
    ws = wb.create_sheet("Log Error")
    _widths(ws, [9, 40, 10, 120])
    _header(ws, 1, ["ID", "Test", "Status", "Pesan lengkap"])
    r = 2
    for t in data.get("tests", []):
        if t["status"] == "Lulus":
            continue
        _row(ws, r, [t["id"], t.get("nama_test"), t["status"],
                     (t.get("pesan_lengkap") or t.get("pesan") or "")[:30000]])
        _status(ws.cell(row=r, column=3), t["status"])
        r += 1
    if r == 2:
        ws.cell(row=2, column=1, value="Tidak ada error pada run ini.")


def _chart_durasi(wb, ws_tc, n):
    if not n:
        return
    chart = BarChart()
    chart.type = "bar"
    chart.title = "Durasi per Test Case (detik)"
    chart.add_data(Reference(ws_tc, min_col=9, min_row=1, max_row=n + 1), titles_from_data=True)
    chart.set_categories(Reference(ws_tc, min_col=2, min_row=2, max_row=n + 1))
    chart.legend = None
    chart.height, chart.width = 8, 14
    wb["Ringkasan"].add_chart(chart, "G18")


def build_excel(data: dict, history: list, out_dir: Path) -> Path:
    s = summary(data)
    wb = Workbook()
    _sheet_ringkasan(wb, data, s)
    ws_tc = _sheet_test_case(wb, data)
    _sheet_langkah(wb, data)
    _sheet_performa(wb, data, s)
    _sheet_tren(wb, history)
    _sheet_error(wb, data)
    _chart_durasi(wb, ws_tc, len(data.get("tests", [])))
    stamp = (data.get("waktu") or datetime.now().isoformat()).replace(":", "").replace("-", "")[:13]
    out = Path(out_dir) / f"Laporan_E2E_Capsee_{stamp}.xlsx"
    wb.save(out)
    return out


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit("Pakai: python tool/e2e/e2e_report.py <path ke hasil.json>")
    p = Path(sys.argv[1])
    d = json.loads(p.read_text(encoding="utf-8"))
    hist_file = Path(__file__).resolve().parents[2] / "reports/e2e/riwayat.json"
    hist = json.loads(hist_file.read_text(encoding="utf-8")) if hist_file.exists() else [history_entry(d)]
    print(build_excel(d, hist, p.parent))
