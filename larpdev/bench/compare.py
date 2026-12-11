"""Compare a candidate benchmark session against a baseline session.

Groups runs by build label and mode, takes medians, and applies the PERF.md
keep rule: at least 3% raw FPS gain with p95 regression no worse than 0.5 ms.
Capped modes use the final-mode rule instead: title FPS must hold, pacing must
not regress, and the scene must still draw the city.
"""
import argparse
import json
import statistics
from pathlib import Path


def load_session(path: Path):
    rows = []
    for meta_path in sorted(path.glob("*/meta.json")):
        meta = json.loads(meta_path.read_text(encoding="utf-8-sig"))
        rows.append(meta)
    if not rows:
        raise SystemExit(f"no meta.json directly under {path}")
    return rows


def median(rows, field):
    values = [r.get(field) for r in rows if isinstance(r.get(field), (int, float))]
    return statistics.median(values) if values else None


def group_runs(rows):
    groups = {}
    for row in rows:
        key = (row.get("build") or "?", row.get("mode") or "?")
        groups.setdefault(key, []).append(row)
    return groups


def fmt(value, digits=2, suffix=""):
    if value is None:
        return "-"
    return f"{value:.{digits}f}{suffix}"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--baseline", required=True, help="baseline session directory")
    ap.add_argument("--candidate", required=True, help="candidate session directory")
    ap.add_argument("--mode", default="raw", help="baseline mode (default: raw)")
    ap.add_argument("--candidate-mode", default=None, help="candidate mode (default: same as --mode)")
    ap.add_argument("--baseline-build", default="dev", help="baseline build label (default: dev)")
    ap.add_argument("--min-gain", type=float, default=3.0, help="minimum FPS gain in percent (default: 3)")
    ap.add_argument("--max-p95-regression", type=float, default=0.5,
                    help="maximum p95 regression in ms (default: 0.5)")
    ap.add_argument("--min-draws", type=float, default=2000.0, help="minimum median draws (default: 2000)")
    ap.add_argument("--out", default=None, help="optional Markdown output path")
    args = ap.parse_args()

    baseline_rows = load_session(Path(args.baseline))
    candidate_rows = load_session(Path(args.candidate))
    candidate_mode = args.candidate_mode or args.mode

    baseline_groups = group_runs(baseline_rows)
    base_key = (args.baseline_build, args.mode)
    if base_key not in baseline_groups:
        available = ", ".join(f"{b}/{m}" for b, m in sorted(baseline_groups))
        raise SystemExit(f"no {args.baseline_build}/{args.mode} in baseline; have: {available}")
    base = baseline_groups[base_key]
    base_fps = median(base, "fps")
    base_p95 = median(base, "median_window_p95")
    base_draws = median(base, "draws")
    if base_fps is None:
        raise SystemExit("baseline has no fps")

    capped = candidate_mode.startswith("cap")
    print(f"baseline: {args.baseline_build}/{args.mode}, {len(base)} runs, "
          f"{fmt(base_fps)} fps, p95 {fmt(base_p95)} ms, draws {fmt(base_draws, 0)}")
    print(f"candidate mode: {candidate_mode} ({'final-mode rule' if capped else 'raw keep rule'})")
    print()

    cand_groups = group_runs(candidate_rows)
    lines = []
    header = ("| build | runs | title fps | gain % | p95 ms | delta p95 | draws | verdict |")
    sep = "|---|---:|---:|---:|---:|---:|---:|---|"
    lines.extend([header, sep])
    print(header)
    print(sep)

    any_keep = False
    for (build, mode), rows in sorted(cand_groups.items()):
        if mode != candidate_mode:
            continue
        if build == args.baseline_build and len(cand_groups) > 1:
            continue
        fps = median(rows, "fps")
        p95 = median(rows, "median_window_p95")
        draws = median(rows, "draws")
        if fps is None:
            verdict = "NO DATA"
            gain = delta = None
        else:
            gain = (fps / base_fps - 1.0) * 100.0
            delta = None if p95 is None or base_p95 is None else p95 - base_p95
            enough_draws = draws is not None and draws >= args.min_draws
            if capped:
                holds = fps >= base_fps * 0.99
                paced = delta is None or delta <= args.max_p95_regression
                verdict = "PASS" if holds and paced and enough_draws else "CHECK"
            else:
                gained = gain >= args.min_gain
                paced = delta is None or delta <= args.max_p95_regression
                verdict = "KEEP" if gained and paced and enough_draws else "DROP"
        any_keep = any_keep or verdict in ("KEEP", "PASS")
        row = (f"| {build} | {len(rows)} | {fmt(fps)} | {fmt(gain, 1)} | {fmt(p95)} | "
               f"{fmt(delta, 2)} | {fmt(draws, 0)} | {verdict} |")
        lines.append(row)
        print(row)

    print()
    if capped:
        print("PASS = title FPS holds within 1%, p95 regresses no more than "
              f"{args.max_p95_regression} ms, and draws stay at or above {args.min_draws:.0f}.")
        print("A PASS still needs the manual Menyoo F7 / Vietnamese / DLSS FG 2x check.")
    else:
        print(f"KEEP = at least {args.min_gain}% median gain, p95 regression no worse than "
              f"{args.max_p95_regression} ms, draws at or above {args.min_draws:.0f}.")
        print("DROP patches should be reverted, not stacked.")

    if not any_keep:
        print("No candidate passed; do not merge a patch from this session.")

    if args.out:
        out = Path(args.out)
        out.parent.mkdir(parents=True, exist_ok=True)
        out.write_text("\n".join(lines) + "\n", encoding="utf-8")
        print(f"wrote {out}")


if __name__ == "__main__":
    main()
