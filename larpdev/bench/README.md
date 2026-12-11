# LARPDEV benchmark harness

Everything here runs against the dev runtime copy, never the official `Larp`
folder. A game process is never started automatically by the suite if another
one is already running.

## One-time city save

The benchmark route assumes the save loads in the city. If it still loads in
the bathroom safehouse, do this once:

1. `powershell -NoProfile -ExecutionPolicy Bypass -File bench\launch-city-setup.ps1`
2. In the world, press **F7** (or **RB + D-Pad Down**) and run
   **Main Menu -> Scripts & Macros -> city-setup**.
3. Confirm you are at Ocean Beach (noon, clear).
4. Save the game to a slot named `BENCH-CITY` (pause menu or the game's save
   option). If the build has no manual save, note that and use the fallback.
5. Exit normally.

Fallback if the game cannot save in the city: run `city-setup.ms` manually
after loading, then start the benchmark immediately. This adds menu time and
is less repeatable; record it in the session notes.

## Prerequisites

```
powershell -NoProfile -ExecutionPolicy Bypass -File bench\check-prereqs.ps1
```

It checks the dev/rc.4 hashes, runtime, data, shader replacement, Menyoo,
Python, disk space, the stream budget, every staged patch binary's SHA-256 and
embedded commit, and that no game is running. It exits non-zero if anything
fails, so a suite cannot start on a bad setup.

## One run

```
powershell -NoProfile -ExecutionPolicy Bypass -File bench\run-one.ps1 `
  -Tag pilot-dev-raw -Build dev -Mode raw
```

Output: `bench\runs\<tag>\run.log`, `meta.json`, `report.json`, `report.csv`.

Modes:

| Mode | Meaning |
|---|---|
| `raw` | FG off, uncapped. Primary base/title-FPS metric. |
| `raw-fg` | FG 2x, uncapped. Title FPS with FG active; presented is about 2x. |
| `cap60` | FG off, 60 cap. Locked 60 base check. |
| `cap60-fg` | FG 2x, 60 cap. Final user mode: 60 base, up to 120 presented. |

The run takes 202 s by default: the measurement window is `t+100..t+190`.
`-Seconds` keeps the process open longer after the window, which is useful for
manual Menyoo / Vietnamese / FG checks. The script refuses to start if `larp`,
`larp-rc4`, or the game is already running.

Before launch, the selected binary is copied to `runtime\bin\larp.exe`; after
the process exits, the dev binary is restored from
`runtime\bin\larp-dev-original.exe`. The NVIDIA driver shader-heap profile and
Menyoo's DXGI proxy are keyed to the name `larp.exe`, so every build must run
under that name or the A/B compares driver state instead of code. `-NoStage`
is for debugging only. If preflight finds a known patch or rc.4 left active
after a crash, it restores dev automatically; an unknown binary is never
overwritten.

The log's `fps` is always **title/base FPS**: the host meter counts the title's
own presents, not the frames DLSS/FSR generate between them. In `cap60-fg`, 60
title FPS means up to about 120 presented frames.

## Patch candidates

The Phase 2 binaries are built and listed in `bench\bin\patches\manifest.json`.
Run one against the same route:

```
powershell -NoProfile -ExecutionPolicy Bypass -File bench\run-one.ps1 `
  -Tag geo-r1 -ExePath bench\bin\patches\geometry-whole-14g.exe `
  -Label geometry-whole-14g -Mode raw
```

Every patch is measured against the `dev` baseline built at `68ab8ca4`, not
against another patch, unless it is being tested as a stack.

## Phase 1: parity (official rc.4 vs dev)

```
powershell -NoProfile -ExecutionPolicy Bypass -File bench\run-phase1.ps1
```

This runs two discarded warm-up runs, then three measured runs per build and
mode (`rc4`/`dev` x `raw`/`cap60-fg`), checks the session, and prints the
summary. It takes about 55 minutes including cool-downs. Use
`-SkipWarmup` only when the cache and driver state are already known warm.

The measured sequence is: rc4 raw, rc4 cap60-fg, dev raw, dev cap60-fg.
The report gives medians in `bench\runs\<session>\summary.md`.

## Phase 2: screening

Run every candidate once for raw FPS, three runs each:

```
powershell -NoProfile -ExecutionPolicy Bypass -File bench\run-phase2-screening.ps1
```

This is 21 runs, about 85 minutes. To screen a subset or a stack order:

```
powershell -NoProfile -ExecutionPolicy Bypass -File bench\run-phase2-screening.ps1 `
  -Patches geometry-whole-14g,barrier-coalesce,allocator-affinity
```

Only a patch with at least a 3% median raw gain and no p95 regression above
0.5 ms goes to validation. Compare automatically:

```
python bench\compare.py `
  --baseline bench\runs\phase1-YYYYMMDD-HHMMSS `
  --candidate bench\runs\phase2-screen-YYYYMMDD-HHMMSS --mode raw
```

## Phase 2: validation

Final-mode validation for the patches that passed screening:

```
powershell -NoProfile -ExecutionPolicy Bypass -File bench\run-phase2-validate.ps1 `
  -Patches geometry-whole-14g,barrier-coalesce
```

Default: one `cap60-fg` run per patch, 260 s each. The measurement window is
still `t+100..t+190`; the last ~70 s are there so you can press **F7**, open
Menyoo, check the Vietnamese text, and confirm DLSS FG 2x by eye before the
window closes. Compare against the Phase 1 `dev` `cap60-fg` baseline:

```
python bench\compare.py `
  --baseline bench\runs\phase1-YYYYMMDD-HHMMSS `
  --candidate bench\runs\phase2-validate-YYYYMMDD-HHMMSS --mode cap60-fg
```

`PASS` means title FPS held within 1%, p95 regressed no more than 0.5 ms, and
draws stayed at or above 2000. The visual Menyoo / Vietnamese / FG check is
still manual.

## Session check

Every phase runner calls this at the end; it can also be run by hand:

```
powershell -NoProfile -ExecutionPolicy Bypass -File bench\check-session.ps1 `
  -Session phase1-YYYYMMDD-HHMMSS
```

It fails a session when a run has no usable window, draws look like a loading
screen, or the settings / Menyoo / preset / input hashes changed mid-session.
Warm-up runs live under `_warmup\`, so they are excluded from the summary.

## Interpreting a run

- Discard the run if `draws` is in the hundreds or the log shows loading
  screens inside the window. A valid Ocean Beach window has roughly 2000+
  draws/frame. The checker fails below 1200 and warns below 2000.
- Compare `report.json` fields: `fps`, `median_window_p95`, `worst`, `prep`,
  `draws`, `peak_vram_used_mb`.
- `report.json` comes from `src\tools\frame-report\frame_report.py`; do not
  compute FPS by averaging log lines by hand.
- `meta.json` records the exe, settings, Menyoo, preset, and input hashes for
  every run. The checker enforces that they stayed constant.

## Rules

- Do not edit `settings.ini` while the game is running. All benchmark modes are
  environment variables.
- Do not change Menyoo configs between A/B runs; their hashes are recorded.
- Keep the cache warm; do not delete `runtime\cache`.
- Close browsers, launchers, and capture tools before a suite.
- The official `D:\download\GTA 6\Larp` folder is read-only for this work.
- A patch is one commit, three runs, and only kept above 3% raw gain with no
  pacing regression. Dropped patches are reverted, not stacked.

## Release

The public package is assembled only after the final in-title check:

```
powershell -NoProfile -ExecutionPolicy Bypass -File release\package-release.ps1 `
  -Exe src\target\release\larp.exe -Version v1.0.0 -Commit (git -C src rev-parse HEAD)
```

It verifies the PE header, the embedded commit, and that the zip contains only
`larp.exe`, `README.md`, `NOTICE.md`, `LICENSE.txt`, and `SHA256SUMS.txt`.
See `release\RELEASE-CHECKLIST.md`.
