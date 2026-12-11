param(
    [Parameter(Mandatory = $true)][string[]]$Patches,
    [string]$Session = ('phase2-validate-' + (Get-Date -Format 'yyyyMMdd-HHmmss')),
    [int]$Runs = 1,
    [int]$Cooldown = 30,
    [int]$Seconds = 260
)
$ErrorActionPreference = 'Stop'
$root = 'D:\download\GTA 6\LarpDev'
$bench = Join-Path $root 'bench'
$manifest = Get-Content (Join-Path $bench 'bin\patches\manifest.json') -Raw | ConvertFrom-Json

foreach ($patch in $Patches) {
    if (-not ($manifest | Where-Object { $_.name -eq $patch })) { throw "patch not in manifest: $patch" }
    if (-not (Test-Path (Join-Path $bench "bin\patches\$patch.exe"))) { throw "missing patch exe: $patch" }
}

Write-Host "Phase 2 validation: cap60-fg (60 base/title, up to 120 presented)"
Write-Host "session: $Session"
Write-Host "patches: $($Patches -join ', ')"
Write-Host "Each run measures t+100..t+190, then stays open until t+$Seconds."
Write-Host 'Use that last window to open Menyoo (F7 / RB + D-Pad Down), confirm Vietnamese text, and confirm FG 2x.'
Write-Host ''

& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $bench 'check-prereqs.ps1')
if ($LASTEXITCODE -ne 0) { throw 'prerequisite check failed; nothing was started' }

& (Join-Path $bench 'run-suite.ps1') -Session $Session -SkipBaseline -PatchExes $Patches `
    -PatchModes cap60-fg -PatchRuns $Runs -Cooldown $Cooldown -Seconds $Seconds

& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $bench 'check-session.ps1') -Session $Session
if ($LASTEXITCODE -ne 0) { throw 'session check failed; inspect the runs before trusting the numbers' }

Write-Host ''
Write-Host 'Validation done. Compare against the Phase 1 dev cap60-fg baseline:'
Write-Host "  python bench\compare.py --baseline bench\runs\<phase1> --candidate bench\runs\$Session --mode cap60-fg"
Write-Host 'Also confirm by eye: Menyoo F7, Vietnamese text, DLSS FG 2x, no new hitching.'
