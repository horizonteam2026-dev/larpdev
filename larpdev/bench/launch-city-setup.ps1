param(
    [string]$Tag = ('city-setup-' + (Get-Date -Format 'yyyyMMdd-HHmmss'))
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'bench-lib.ps1')
$root = 'D:\download\GTA 6\LarpDev'
$rt = Join-Path $root 'runtime'
$bench = Join-Path $root 'bench'
$game = (Get-Content (Join-Path $rt 'game-dir.txt') -TotalCount 1).Trim()
$title = Join-Path $game 'game_scarlett_master.exe'
$exe = Join-Path $rt 'bin\larp.exe'
$log = Join-Path $bench "logs\$Tag.log"
$err = Join-Path $bench "logs\$Tag.err"
$cap = Join-Path $bench "capture\$Tag"
New-Item -ItemType Directory -Force (Join-Path $bench 'logs'), $cap | Out-Null

# Menyoo only lists scripts from menyooStuff\scripts, so install the setup
# macros there before the game starts.
$msDst = Join-Path $rt 'bin\menyooStuff\scripts'
New-Item -ItemType Directory -Force $msDst | Out-Null
foreach ($ms in @('city-setup.ms', 'city-downtown.ms')) {
    Copy-Item (Join-Path $bench "scripts\$ms") (Join-Path $msDst $ms) -Force
}

$running = Get-Process -Name 'larp', 'larp-rc4', 'game_scarlett_master' -ErrorAction SilentlyContinue
if ($running) { throw 'a game process is already running; close it first' }
Restore-DevBinary

Get-ChildItem env:LARP_* -ErrorAction SilentlyContinue | Remove-Item
$env:LARP_CACHE_DIR = Join-Path $rt 'cache'
$env:LARP_DATA_DIR = Join-Path $rt 'data'
$env:LARP_DLSS_PATH = Join-Path $rt 'bin\dlss'
$env:LARP_FSR_PATH = Join-Path $rt 'bin\fsr'
$env:LARP_SHADER_REPLACE = Join-Path $rt 'bin\shader-replace'
$env:LARP_DISPLAY_MODE = 'borderless'
$env:LARP_RESOLUTION = '1920x1080'
$env:LARP_FRAME_RATE = '60'
$env:LARP_FRAME_GENERATION = 'off'
$env:LARP_UPSCALER = 'dlss'
$env:LARP_UPSCALER_SCALE = 'balanced'
$env:LARP_REFLEX = 'on'
$env:LARP_TRAINER = '1'

Write-Host 'Launching LarpDev for city save setup.'
Write-Host 'In the world:'
Write-Host '  1. Press F7 (or RB + D-Pad Down) to open Menyoo.'
Write-Host '  2. Main Menu -> Scripts & Macros -> city-setup.'
Write-Host '  3. Verify you are at Ocean Beach, then save the game'
Write-Host '     (pause menu, or the game''s save option) as BENCH-CITY.'
Write-Host '  4. Exit the game normally when done.'
Write-Host ''
Write-Host "log: $log"
$launchArgs = @('run', "`"$title`"", '--execute', '--console', 'series-s', '--', '-skipToIIS')
$p = Start-Process -FilePath $exe -ArgumentList $launchArgs -WorkingDirectory $rt -NoNewWindow -PassThru -RedirectStandardOutput $log -RedirectStandardError $err
$p.WaitForExit()
if (Test-Path $err) {
    Get-Content $err -ErrorAction SilentlyContinue | Add-Content $log
    Remove-Item $err -ErrorAction SilentlyContinue
}
Write-Host "exit: $($p.ExitCode)"
