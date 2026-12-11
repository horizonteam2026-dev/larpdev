param(
    [string]$Session = (Get-Date -Format 'yyyyMMdd-HHmmss'),
    [string[]]$Builds = @('rc4', 'dev'),
    [string[]]$Modes = @('raw', 'cap60-fg'),
    [string[]]$PatchExes = @(),
    [string[]]$PatchModes = @('raw'),
    [switch]$SkipBaseline,
    [int]$Runs = 3,
    [int]$PatchRuns = 0,
    [int]$Cooldown = 30,
    [int]$StartOffset = 100,
    [int]$MeasureSeconds = 90,
    [int]$Seconds = 0,
    [string]$Resolution = '1920x1080'
)
$ErrorActionPreference = 'Stop'
$root = 'D:\download\GTA 6\LarpDev'
$bench = Join-Path $root 'bench'
$sessionDir = Join-Path $bench "runs\$Session"
New-Item -ItemType Directory -Force $sessionDir | Out-Null

if ($PatchRuns -le 0) { $PatchRuns = $Runs }
$baselineTotal = if ($SkipBaseline) { 0 } else { @($Builds).Count * @($Modes).Count * $Runs }
$total = $baselineTotal + (@($PatchExes).Count * @($PatchModes).Count * $PatchRuns)
$done = 0
function Invoke-BenchRun($tag, $oneArgs) {
    $script:done++
    Write-Host ''
    Write-Host "===== $tag ($script:done/$total) ====="
    & (Join-Path $bench 'run-one.ps1') @oneArgs
    if ($script:done -lt $total) {
        Write-Host "cooling down $Cooldown s..."
        Start-Sleep -Seconds $Cooldown
    }
}

if (-not $SkipBaseline) {
    foreach ($build in $Builds) {
        foreach ($mode in $Modes) {
            for ($i = 1; $i -le $Runs; $i++) {
                $tag = '{0}-{1}-r{2}' -f $build, $mode, $i
                Invoke-BenchRun $tag @{
                    Tag = $tag; Build = $build; Mode = $mode
                    StartOffset = $StartOffset; MeasureSeconds = $MeasureSeconds
                    Seconds = $Seconds; Resolution = $Resolution; OutDir = (Join-Path $sessionDir $tag)
                }
            }
        }
    }
}

foreach ($patch in $PatchExes) {
    foreach ($mode in $PatchModes) {
        for ($i = 1; $i -le $PatchRuns; $i++) {
            $tag = '{0}-{1}-r{2}' -f $patch, $mode, $i
            Invoke-BenchRun $tag @{
                Tag = $tag; ExePath = (Join-Path $bench "bin\patches\$patch.exe"); Label = $patch; Mode = $mode
                StartOffset = $StartOffset; MeasureSeconds = $MeasureSeconds
                Seconds = $Seconds; Resolution = $Resolution; OutDir = (Join-Path $sessionDir $tag)
            }
        }
    }
}

Write-Host ''
Write-Host '===== summary ====='
& python (Join-Path $bench 'summarize.py') --dir $sessionDir
