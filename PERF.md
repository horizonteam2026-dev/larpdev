# LARPDEV performance log

Fork of [LarpCity](https://github.com/larpcity/larp) focused on city frame rate
at 1080p. Goal: **60 base FPS at 1920x1080 with DLSS Balanced, while keeping
DLSS Frame Generation 2x working**. A change is kept only if repeated runs show
a real gain with no pacing or visual regression.

- Discord: <https://discord.gg/jgTGWB9DBU>
- Source: <https://github.com/horizonteam2026-dev/larpdev>

## Hardware

| Item | Value |
|---|---|
| CPU | AMD Ryzen 7 7800X3D |
| GPU | NVIDIA GeForce RTX 4060 Ti 16 GB |
| RAM | 32 GB DDR5-6000 |
| Display | 1920x1080, 240 Hz |
| Driver | NVIDIA 610.88 (32.0.16.1088) |
| OS | Windows 11 |

## Scene and route

- A dense city scene in a supported Xbox Series title, on foot, noon, clear
  weather locked, from a fixed save.
- Menyoo DX12 is loaded with the same configuration for every build; its
  configuration hashes are recorded per run.
- Camera route: an eight-leg right-stick pan over 90 s. No movement input, so
  the route cannot enter a vehicle or change the save.
- Measurement window: `t+100 s` to `t+190 s` after process start. The world is
  entered around `t+70 s` on a warm cache; the first 30 s are discarded for
  streaming and menu noise.
- Each run closes at `t+202 s`; the frame report is parsed from the title's log.

## Modes

All mode switches are environment variables; the title's settings file is not
edited between runs.

| Mode | Frame-rate cap | Frame generation | What it measures |
|---|---:|---|---|
| `raw` | 1000 (uncapped) | off | Base/title FPS. Primary optimization metric. |
| `raw-fg` | 1000 | 2x | Base/title FPS with 2x FG active; presented is about 2x. |
| `cap60` | 60 | off | Locked 60 base; detects pacing overhead. |
| `cap60-fg` | 60 | 2x | Final user mode: 60 base/title, up to 120 presented. |

Fixed for every run: 1920x1080, DLSS Balanced, Reflex on, borderless. The
host's meter counts the title's own presents, not generated frames, so the log
FPS is always base/title FPS.

## Protocol

1. Preflight: no game, browser, or capture tool running; every binary checked
   by SHA-256 and embedded commit.
2. Three measured runs per build and mode, 30 s cooldown, same save, warm
   cache. Report the median; keep min/max.
3. A patch is kept only if all of these hold:
   - median `raw` FPS improves by at least 3% versus the dev baseline, or
     versus the previous kept patch when testing a stack;
   - the median per-window p95 frame time does not regress by more than 0.5 ms;
   - `cap60-fg` holds about 60 base/title FPS (about 120 presented) with no new
     dropped frames or hitching;
   - Menyoo, the Vietnamese localization, and DLSS FG 2x still work visually.
4. Each kept patch is exactly one commit with its measured numbers in the
   message. Dropped patches are reverted, not stacked.
5. Every measured binary runs under the same executable name, so the NVIDIA
   driver profile and the overlay attach identically for every build.

## Baseline

| Build | Mode | Runs | Median title FPS | p95 ms | Worst ms | Draws | VRAM MB |
|---|---|---:|---:|---:|---:|---:|---:|
| upstream rc.4 | raw | 3 | pending | | | | |
| dev | raw | 3 | pending | | | | |
| upstream rc.4 | cap60-fg | 3 | pending | | | | |
| dev | cap60-fg | 3 | pending | | | | |

## Patch candidates

| Change | Risk | Status |
|---|---|---|
| Commit streamed geometry buffers whole in VRAM on >=14 GiB cards | low/medium | pending |
| Deduplicate and subsume redundant global barriers per Barrier call | medium | pending |
| Keep reset command allocators affine to their thread | medium | pending |
| Scoped finals eviction, SmallFinals, batched marks | medium | pending |
| Coalesce small fed-heap writes before upload staging | high | pending |
| Mark read-only layer root SRVs static for the driver's descriptor cache | low | pending |
| Batch small packed linear texture rows on upload | low | pending |
| MMCSS "Games" boost for relay + lander threads (ported from [Vodka](https://github.com/skuza-oss/vodka) v0.5.5, GPL-3.0) | low | pending |

## Caveats

- Borderless created a 1920x1061 window while the output is 1920x1080. Both
  builds see the same window, so the A/B is still valid; the warning is noted,
  not hidden.
- The test configuration uses an overlay's reduced LOD scale and normal ped
  density. It is kept constant; absolute FPS is not comparable with other
  people's runs.
- The title's settings, the overlay configuration, and the shader cache are
  hashed into every run's metadata. If a hash changes, the run is not
  comparable.
- The first run after a driver update or shader change is a warm-up and is
  discarded.
