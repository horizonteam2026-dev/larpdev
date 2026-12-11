param(
    [string]$Session = ('phase1-' + (Get-Date -Format 'yyyyMMdd-HHmmss')),
    [int]$Runs = 3,
    [int]$Cooldown = 30,
    [switch]$SkipWarmup
)
$ErrorActionPreference = 'Stop'
$root = 'D:\download\GTA 6\LarpDev'
$bench = Join-Path $root 'bench'
$sessionDir = Join-Path $bench "runs\$Session"

Write-Host "Phase 1 parity: official rc.4 vs dev baseline"
Write-Host "session: $Session"
$measured = 2 * 2 * $Runs
$warmups = if ($SkipWarmup) { 0 } else { 2 }
$minutes = [math]::Round((($measured + $warmups) * 202 + ($measured + $warmups - 1) * $Cooldown) / 60, 0)
Write-Host "runs: $warmups warm-up + $measured measured, about $minutes minutes"
Write-Host ''

& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $bench 'check-prereqs.ps1')
if ($LASTEXITCODE -ne 0) { throw 'prerequisite check failed; nothing was started' }

if (-not $SkipWarmup) {
    Write-Host ''
    Write-Host '===== warm-up: dev raw (discarded) ====='
    & (Join-Path $bench 'run-one.ps1') -Tag 'warmup-dev-raw' -Build dev -Mode raw `
        -OutDir (Join-Path $sessionDir '_warmup\dev-raw')
    Start-Sleep -Seconds $Cooldown
    Write-Host ''
    Write-Host '===== warm-up: rc4 raw (discarded) ====='
    & (Join-Path $bench 'run-one.ps1') -Tag 'warmup-rc4-raw' -Build rc4 -Mode raw `
        -OutDir (Join-Path $sessionDir '_warmup\rc4-raw')
    Start-Sleep -Seconds $Cooldown
}

& (Join-Path $bench 'run-suite.ps1') -Session $Session -Builds rc4, dev `
    -Modes raw, cap60-fg -Runs $Runs -Cooldown $Cooldown

& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $bench 'check-session.ps1') -Session $Session
if ($LASTEXITCODE -ne 0) { throw 'session check failed; inspect the runs before trusting the numbers' }

Write-Host ''
Write-Host 'Phase 1 done. Copy the summary into PERF.md, then run Phase 2 screening.'
