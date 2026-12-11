param(
    [Parameter(Mandatory = $true)][string]$Tag,
    [ValidateSet('rc4', 'dev')][string]$Build = 'dev',
    [string]$ExePath = '',
    [string]$Label = '',
    [ValidateSet('raw', 'raw-fg', 'cap60', 'cap60-fg')][string]$Mode = 'raw',
    [int]$StartOffset = 100,
    [int]$MeasureSeconds = 90,
    [int]$Seconds = 0,
    [string]$Resolution = '1920x1080',
    [string]$InputScript = '',
    [string]$OutDir = '',
    [switch]$NoStage
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'bench-lib.ps1')

$root = 'D:\download\GTA 6\LarpDev'
$rt = Join-Path $root 'runtime'
$bench = Join-Path $root 'bench'
$game = (Get-Content (Join-Path $rt 'game-dir.txt') -TotalCount 1).Trim()
$title = Join-Path $game 'game_scarlett_master.exe'
if (-not $InputScript) { $InputScript = Join-Path $bench 'scripts\city-route.txt' }
if (-not $OutDir) { $OutDir = Join-Path $bench "runs\$Tag" }
if ($Seconds -le 0) { $Seconds = $StartOffset + $MeasureSeconds + 12 }

if ($ExePath -and -not [IO.Path]::IsPathRooted($ExePath)) { $ExePath = Join-Path $root $ExePath }
if ($OutDir -and -not [IO.Path]::IsPathRooted($OutDir)) { $OutDir = Join-Path $root $OutDir }
if (-not $NoStage) { Initialize-DevBackup }
$sourceExe = if ($ExePath) {
    $ExePath
} elseif ($Build -eq 'rc4') {
    Join-Path $rt 'bin\larp-rc4.exe'
} elseif (-not $NoStage) {
    # Always measure the verified dev build, even if a crashed run left a
    # patch staged as larp.exe.
    $script:BenchBackup
} else {
    Join-Path $rt 'bin\larp.exe'
}
$label = if ($Label) { $Label } elseif ($ExePath) { [IO.Path]::GetFileNameWithoutExtension($ExePath) } else { $Build }
foreach ($need in @($sourceExe, $title, $InputScript)) {
    if (-not (Test-Path $need)) { throw "missing: $need" }
}
$sourceHash = Get-BenchHash $sourceExe

$running = Get-Process -Name 'larp', 'larp-rc4', 'game_scarlett_master' -ErrorAction SilentlyContinue
if ($running) {
    $ids = ($running | ForEach-Object { "$($_.ProcessName)#$($_.Id)" }) -join ', '
    throw "a game process is already running ($ids); close it first"
}

switch ($Mode) {
    'raw' { $cap = '1000'; $fg = 'off' }
    'raw-fg' { $cap = '1000'; $fg = '2x' }
    'cap60' { $cap = '60'; $fg = 'off' }
    'cap60-fg' { $cap = '60'; $fg = '2x' }
}

New-Item -ItemType Directory -Force $OutDir | Out-Null
$log = Join-Path $OutDir 'run.log'
$err = Join-Path $OutDir 'run.err'
Remove-Item $log, $err -ErrorAction SilentlyContinue

Get-ChildItem env:LARP_* -ErrorAction SilentlyContinue | Remove-Item
$env:LARP_CACHE_DIR = Join-Path $rt 'cache'
$env:LARP_DATA_DIR = Join-Path $rt 'data'
$env:LARP_DLSS_PATH = Join-Path $rt 'bin\dlss'
$env:LARP_FSR_PATH = Join-Path $rt 'bin\fsr'
$env:LARP_SHADER_REPLACE = Join-Path $rt 'bin\shader-replace'
$env:LARP_DISPLAY_MODE = 'borderless'
$env:LARP_RESOLUTION = $Resolution
$env:LARP_UPSCALER = 'dlss'
$env:LARP_UPSCALER_SCALE = 'balanced'
$env:LARP_REFLEX = 'on'
$env:LARP_FRAME_RATE = $cap
$env:LARP_FRAME_GENERATION = $fg
$env:LARP_INPUT_SCRIPT = $InputScript
$env:LARP_TRAINER = '1'

$runExe = $sourceExe
if (-not $NoStage) { $runExe = Set-ActiveBinary $sourceExe }
$runHash = Get-BenchHash $runExe
if ($runHash -ne $sourceHash) {
    if (-not $NoStage) { Restore-DevBinary }
    throw "staged binary hash mismatch: $sourceExe -> $runExe"
}

$launchArgs = @('run', "`"$title`"", '--execute', '--console', 'series-s', '--', '-skipToIIS')
Write-Host "run:      $Tag"
Write-Host "build:    $label ($sourceExe)"
if ($runExe -ne $sourceExe) { Write-Host "staged:   $runExe" }
Write-Host "mode:     $Mode (cap $cap, frame generation $fg)"
Write-Host "window:   +$StartOffset s, $MeasureSeconds s"
Write-Host "output:   $OutDir"

$started = (Get-Date).ToUniversalTime()
try {
    $p = Start-Process -FilePath $runExe -ArgumentList $launchArgs -WorkingDirectory $rt -NoNewWindow -PassThru -RedirectStandardOutput $log -RedirectStandardError $err
    $null = $p.Handle
    $deadline = (Get-Date).AddSeconds($Seconds)
    while (-not $p.HasExited -and (Get-Date) -lt $deadline) { Start-Sleep -Seconds 1 }
    if (-not $p.HasExited) {
        Write-Host 'closing window...'
        $null = $p.CloseMainWindow()
        if (-not $p.WaitForExit(15000)) {
            Write-Host 'force stop'
            Stop-Process -Id $p.Id -Force
            $p.WaitForExit(10000) | Out-Null
        }
    }
} finally {
    if (-not $NoStage) {
        try { Restore-DevBinary } catch { Write-Warning "could not restore the dev binary: $($_.Exception.Message)" }
    }
}
if (Test-Path $err) {
    Get-Content $err -ErrorAction SilentlyContinue | Add-Content $log
    Remove-Item $err -ErrorAction SilentlyContinue
}

# The input script's seconds count from process creation. The first log line is
# within a fraction of a second of it and gives us the clock the log uses.
$firstMatch = $null
if (Test-Path $log) {
    $firstMatch = Select-String -Path $log -Pattern '(\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d\.\d+Z)' | Select-Object -First 1
}
if (-not $firstMatch) { throw "no timestamped log line in $log" }
$logStart = [DateTimeOffset]::Parse($firstMatch.Matches[0].Groups[1].Value)
$winStart = $logStart.AddSeconds($StartOffset)
$winEnd = $winStart.AddSeconds($MeasureSeconds)

$fr = Join-Path $root 'src\tools\frame-report\frame_report.py'
$stem = Join-Path $OutDir 'report'
$report = & python $fr $log $winStart.ToString('o') $winEnd.ToString('o') $stem
$utf8 = New-Object Text.UTF8Encoding($false)
[IO.File]::WriteAllText((Join-Path $OutDir 'report.stdout.json'), ($report -join "`n"), $utf8)
$parsed = $report | ConvertFrom-Json
if (-not $parsed -or $null -eq $parsed.fps) {
    throw "frame report gave no fps for the window; see $OutDir"
}

$meta = [ordered]@{
    tag = $Tag
    build = $label
    mode = $Mode
    cap = [int]$cap
    frame_generation = $fg
    resolution = $Resolution
    exe = if ($Build -eq 'dev' -and -not $ExePath) { Join-Path $rt 'bin\larp.exe' } else { $sourceExe }
    exe_sha256 = $sourceHash
    staged_as = if ($runExe -ne $sourceExe) { $runExe } else { $null }
    started_utc = $started.ToString('o')
    log_start_utc = $logStart.ToString('o')
    window_start_utc = $winStart.ToString('o')
    window_end_utc = $winEnd.ToString('o')
    seconds = $Seconds
    input_script = $InputScript
    input_sha256 = (Get-FileHash $InputScript -Algorithm SHA256).Hash
    data_dir = $env:LARP_DATA_DIR
    cache_dir = $env:LARP_CACHE_DIR
    settings_sha256 = (Get-FileHash (Join-Path $rt 'data\7952987A\settings.ini') -Algorithm SHA256).Hash
    menyoo_config_sha256 = (Get-FileHash (Join-Path $rt 'bin\menyooStuff\menyooConfig.ini') -Algorithm SHA256).Hash
    startup_preset_sha256 = (Get-FileHash (Join-Path $rt 'bin\menyooStuff\startup_preset.ini') -Algorithm SHA256).Hash
    fps_kind = 'title presents (base FPS); generated frames are not counted'
    report_windows = $parsed.windows
    report_frames = $parsed.frames
    fps = $parsed.fps
    median_window_p95 = $parsed.median_window_p95
    worst_ms = $parsed.worst
    ms = $parsed.ms
    prep_ms = $parsed.prep
    draws = $parsed.draws
    peak_vram_mb = $parsed.peak_vram_used_mb
}
[IO.File]::WriteAllText((Join-Path $OutDir 'meta.json'), ($meta | ConvertTo-Json -Depth 4), $utf8)

[pscustomobject]@{
    tag = $Tag
    build = $label
    mode = $Mode
    windows = $parsed.windows
    frames = $parsed.frames
    fps = $parsed.fps
    p95 = $parsed.median_window_p95
    worst = $parsed.worst
    prep = $parsed.prep
    draws = $parsed.draws
    vram = $parsed.peak_vram_used_mb
} | Format-List
