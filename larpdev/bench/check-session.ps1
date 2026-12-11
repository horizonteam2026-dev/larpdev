param(
    [Parameter(Mandatory = $true)][string]$Session,
    [switch]$AllowLowDraws
)
$ErrorActionPreference = 'Stop'
$root = 'D:\download\GTA 6\LarpDev'
$bench = Join-Path $root 'bench'
if (-not [IO.Path]::IsPathRooted($Session)) { $Session = Join-Path $bench "runs\$Session" }
if (-not (Test-Path $Session)) { throw "no session directory: $Session" }

$metas = @(Get-ChildItem $Session -Directory | ForEach-Object {
    $m = Join-Path $_.FullName 'meta.json'
    if (Test-Path $m) { $m }
})
if ($metas.Count -eq 0) { throw "no meta.json directly under $Session" }

Write-Host "session: $Session"
Write-Host "runs:    $($metas.Count)"
Write-Host ''

$rows = foreach ($path in $metas) {
    $m = Get-Content $path -Raw | ConvertFrom-Json
    [pscustomobject]@{
        tag = $m.tag
        build = $m.build
        mode = $m.mode
        fps = $m.fps
        p95 = $m.median_window_p95
        draws = $m.draws
        windows = $m.report_windows
        frames = $m.report_frames
        exe = $m.exe_sha256
        settings = $m.settings_sha256
        menyoo = $m.menyoo_config_sha256
        preset = $m.startup_preset_sha256
        input = $m.input_sha256
        meta = $path
    }
}

$failed = 0
function Fail($text) {
    $script:failed++
    Write-Host "FAIL $text"
}
function Warn($text) { Write-Host "WARN $text" }

# Every run must have produced a usable measurement window.
foreach ($r in $rows) {
    if ($null -eq $r.fps) { Fail "$($r.tag): no fps" }
    if (-not $r.windows -or $r.windows -lt 8) { Fail "$($r.tag): only $($r.windows) report windows" }
    if (-not $r.frames -or $r.frames -lt 100) { Fail "$($r.tag): only $($r.frames) frames" }
    if (-not $AllowLowDraws) {
        if ($r.draws -lt 1200) { Fail "$($r.tag): draws $($r.draws) looks like a loading screen" }
        elseif ($r.draws -lt 2000) { Warn "$($r.tag): draws $($r.draws) below the 2000 city target" }
    }
}

# The A/B is only valid if the inputs stayed byte-identical for the session.
foreach ($key in @('settings', 'menyoo', 'preset', 'input')) {
    $values = @($rows | ForEach-Object { $_.$key } | Where-Object { $_ } | Sort-Object -Unique)
    if ($values.Count -gt 1) {
        Fail "$key hash changed inside the session: $($values -join ', ')"
    } elseif ($values.Count -eq 0) {
        Fail "$key hash missing"
    } else {
        Write-Host ("OK   {0,-8} {1}" -f $key, $values[0])
    }
}

# One build label must mean one executable.
foreach ($group in ($rows | Group-Object build)) {
    $exes = @($group.Group | ForEach-Object { $_.exe } | Sort-Object -Unique)
    if ($exes.Count -gt 1) { Fail "$($group.Name): more than one exe hash in the session" }
}

Write-Host ''
& python (Join-Path $bench 'summarize.py') --dir $Session
if ($LASTEXITCODE -ne 0) { Fail 'summarizer failed; no summary.csv/markdown was written' }

Write-Host ''
if ($failed -gt 0) {
    Write-Host "FAILED: $failed problem(s). Do not use these numbers."
    exit 1
}
Write-Host 'Session is comparable: hashes stable, windows usable.'
