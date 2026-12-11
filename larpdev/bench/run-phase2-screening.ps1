param(
    [string]$Session = ('phase2-screen-' + (Get-Date -Format 'yyyyMMdd-HHmmss')),
    [string[]]$Patches = @(),
    [int]$Runs = 3,
    [int]$Cooldown = 30,
    [int]$Seconds = 0
)
$ErrorActionPreference = 'Stop'
$root = 'D:\download\GTA 6\LarpDev'
$bench = Join-Path $root 'bench'
$manifest = Get-Content (Join-Path $bench 'bin\patches\manifest.json') -Raw | ConvertFrom-Json

if (-not $Patches -or $Patches.Count -eq 0) { $Patches = @($manifest | ForEach-Object { $_.name }) }
foreach ($patch in $Patches) {
    $known = $manifest | Where-Object { $_.name -eq $patch }
    if (-not $known) { throw "patch not in manifest: $patch" }
    if (-not (Test-Path (Join-Path $bench "bin\patches\$patch.exe"))) { throw "missing patch exe: $patch" }
}

Write-Host "Phase 2 screening (raw/title FPS, $Runs runs each)"
Write-Host "session: $Session"
Write-Host "patches: $($Patches -join ', ')"
$minutes = [math]::Round(($Patches.Count * $Runs * 202 + ($Patches.Count * $Runs - 1) * $Cooldown) / 60, 0)
Write-Host "about $minutes minutes"
Write-Host ''

& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $bench 'check-prereqs.ps1')
if ($LASTEXITCODE -ne 0) { throw 'prerequisite check failed; nothing was started' }

& (Join-Path $bench 'run-suite.ps1') -Session $Session -SkipBaseline -PatchExes $Patches `
    -PatchModes raw -PatchRuns $Runs -Cooldown $Cooldown -Seconds $Seconds

& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $bench 'check-session.ps1') -Session $Session
if ($LASTEXITCODE -ne 0) { throw 'session check failed; inspect the runs before trusting the numbers' }

Write-Host ''
Write-Host 'Screening done. Compare against the Phase 1 dev baseline:'
Write-Host "  python bench\compare.py --baseline bench\runs\<phase1> --candidate bench\runs\$Session --mode raw"
Write-Host 'Only patches with at least a 3% median gain and no p95 regression above 0.5 ms go to validation.'
