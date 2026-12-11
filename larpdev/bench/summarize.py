"""Summarize LarpDev benchmark run directories into CSV and Markdown."""
import argparse
import csv
import json
import statistics
from pathlib import Path

FIELDS = [
    ("fps", "fps"),
    ("median_window_p95", "p95_ms"),
    ("worst_ms", "worst_ms"),
    ("ms", "ms"),
    ("prep_ms", "prep_ms"),
    ("draws", "draws"),
    ("peak_vram_mb", "vram_mb"),
]


def median(values):
    values = [v for v in values if v is not None]
    return statistics.median(values) if values else None


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--dir", required=True, help="session directory with run subdirectories")
    ap.add_argument("--out", default=None, help="output stem (default: <dir>/summary)")
    args = ap.parse_args()
    session = Path(args.dir)
    out = Path(args.out) if args.out else session / "summary"

    rows = []
    for meta_path in sorted(session.glob("*/meta.json")):
        # Windows PowerShell's `Set-Content -Encoding UTF8` writes a BOM;
        # utf-8-sig accepts both that and plain UTF-8.
        meta = json.loads(meta_path.read_text(encoding="utf-8-sig"))
        report_path = meta_path.with_name("report.json")
        report = json.loads(report_path.read_text(encoding="utf-8-sig")) if report_path.exists() else {}
        row = {
            "tag": meta.get("tag", meta_path.parent.name),
            "build": meta.get("build"),
            "mode": meta.get("mode"),
            "cap": meta.get("cap"),
            "frame_generation": meta.get("frame_generation"),
            "fps": meta.get("fps", report.get("fps")),
            "median_window_p95": meta.get("median_window_p95", report.get("median_window_p95")),
            "worst_ms": meta.get("worst_ms", report.get("worst")),
            "ms": meta.get("ms", report.get("ms")),
            "prep_ms": meta.get("prep_ms", report.get("prep")),
            "draws": meta.get("draws", report.get("draws")),
            "peak_vram_mb": meta.get("peak_vram_mb", report.get("peak_vram_used_mb")),
            "exe_sha256": meta.get("exe_sha256"),
            "window_start_utc": meta.get("window_start_utc"),
            "window_end_utc": meta.get("window_end_utc"),
        }
        # The host meter counts the title's own presents, not the frames DLSS/FSR
        # generate between them: `fps` is base/title FPS in every mode. The
        # presented estimate applies the frame-generation multiplier on top.
        row["title_fps_est"] = row["fps"]
        fg = str(row.get("frame_generation") or "off").lower()
        try:
            multiplier = int(fg.rstrip("x")) if fg.endswith("x") else 1
        except ValueError:
            multiplier = 1
        row["presented_fps_est"] = row["fps"] * multiplier if row["fps"] is not None else None
        rows.append(row)

    if not rows:
        raise SystemExit(f"no meta.json under {session}")

    keys = ["tag", "build", "mode", "cap", "frame_generation", "fps", "title_fps_est",
            "presented_fps_est", "median_window_p95", "worst_ms", "ms", "prep_ms", "draws",
            "peak_vram_mb", "exe_sha256", "window_start_utc", "window_end_utc"]
    with out.with_suffix(".csv").open("w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=keys, extrasaction="ignore")
        w.writeheader()
        w.writerows(rows)

    groups = {}
    for row in rows:
        groups.setdefault((row["build"], row["mode"]), []).append(row)

    lines = []
    lines.append("| build | mode | runs | title fps median (min-max) | presented est | p95 ms median | worst ms | prep ms | draws | VRAM MB |")
    lines.append("|---|---|---:|---:|---:|---:|---:|---:|---:|---:|")
    for (build, mode), items in sorted(groups.items()):
        fps = [r["fps"] for r in items if r["fps"] is not None]
        fps_text = "-"
        if fps:
            fps_text = f"{median(fps):.2f} ({min(fps):.2f}-{max(fps):.2f})"
        presented = [r["presented_fps_est"] for r in items if r.get("presented_fps_est") is not None]
        presented_text = f"{median(presented):.1f}" if presented else "-"
        lines.append(
            "| {} | {} | {} | {} | {} | {} | {} | {} | {} | {} |".format(
                build, mode, len(items), fps_text, presented_text,
                "-" if median([r["median_window_p95"] for r in items]) is None else f"{median([r['median_window_p95'] for r in items]):.2f}",
                "-" if median([r["worst_ms"] for r in items]) is None else f"{median([r['worst_ms'] for r in items]):.2f}",
                "-" if median([r["prep_ms"] for r in items]) is None else f"{median([r['prep_ms'] for r in items]):.2f}",
                "-" if median([r["draws"] for r in items]) is None else f"{median([r['draws'] for r in items]):.0f}",
                "-" if median([r["peak_vram_mb"] for r in items]) is None else f"{median([r['peak_vram_mb'] for r in items]):.0f}",
            )
        )

    text = "\n".join(lines) + "\n"
    out.with_suffix(".md").write_text(text, encoding="utf-8")
    print(text)


if __name__ == "__main__":
    main()
