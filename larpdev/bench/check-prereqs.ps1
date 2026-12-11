$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'bench-lib.ps1')
$root = 'D:\download\GTA 6\LarpDev'
$rt = Join-Path $root 'runtime'
$bench = Join-Path $root 'bench'
$dev = Join-Path $rt 'bin\larp.exe'
$rc4 = Join-Path $rt 'bin\larp-rc4.exe'
$officialRc4 = Join-Path $bench 'bin\rc4\larp.exe'
$expectedDev = $script:ExpectedDev
$expectedRc4 = $script:ExpectedRc4

$script:failed = 0
function Check($name, $ok, $detail) {
    if ($ok) { Write-Host ("OK   {0,-24} {1}" -f $name, $detail) }
    else { $script:failed++; Write-Host ("FAIL {0,-24} {1}" -f $name, $detail) }
}

Check 'dev exe' (Test-Path $dev) $dev
$restoreError = $null
try { Restore-DevBinary } catch { $restoreError = $_.Exception.Message }
$restoreDetail = if ($restoreError) { $restoreError } else { 'active larp.exe is the dev build' }
Check 'dev restore' (-not $restoreError) $restoreDetail
Check 'rc4 exe (bin)' (Test-Path $rc4) $rc4
Check 'rc4 exe (source)' (Test-Path $officialRc4) $officialRc4
Check 'runtime' (Test-Path (Join-Path $rt 'cache')) (Join-Path $rt 'cache')
Check 'data' (Test-Path (Join-Path $rt 'data\7952987A\settings.ini')) (Join-Path $rt 'data\7952987A')
Check 'shader replace' (Test-Path (Join-Path $rt 'bin\shader-replace')) (Join-Path $rt 'bin\shader-replace')
Check 'menyoo' (Test-Path (Join-Path $rt 'bin\menyooStuff\menyooConfig.ini')) (Join-Path $rt 'bin\menyooStuff')
Check 'menyoo city-setup' (Test-Path (Join-Path $rt 'bin\menyooStuff\scripts\city-setup.ms')) 'scripts\city-setup.ms'
Check 'menyoo city-downtown' (Test-Path (Join-Path $rt 'bin\menyooStuff\scripts\city-downtown.ms')) 'scripts\city-downtown.ms'
Check 'game dir' (Test-Path (Join-Path $rt 'game-dir.txt')) (Get-Content (Join-Path $rt 'game-dir.txt') -TotalCount 1)
Check 'input script' (Test-Path (Join-Path $bench 'scripts\city-route.txt')) 'city-route.txt'
Check 'frame report' (Test-Path (Join-Path $root 'src\tools\frame-report\frame_report.py')) 'frame_report.py'

$opts = Get-Content (Join-Path $rt 'options.ini') -ErrorAction SilentlyContinue
$stream = ($opts | Select-String -Pattern '^\s*stream_budget\s*=' | Select-Object -First 1).Line
$streamText = if ($stream) { $stream.Trim() } else { '(not found)' }
Check 'stream budget default' ($stream -match '=\s*default\s*$') $streamText

$patches = Get-ChildItem (Join-Path $bench 'bin\patches') -Filter '*.exe' -ErrorAction SilentlyContinue
$manifestItems = Get-Content (Join-Path $bench 'bin\patches\manifest.json') -Raw -ErrorAction SilentlyContinue | ConvertFrom-Json
$expectedPatches = if ($manifestItems) { $manifestItems.Count } else { 0 }
Check 'patch binaries' ($expectedPatches -gt 0 -and $patches.Count -eq $expectedPatches) "$($patches.Count) exe, manifest $expectedPatches"

# A staged patch is only usable if it matches its published hash and really
# embeds the branch commit: a mistyped copy would make Phase 2 measure the
# wrong code without failing anywhere else.
$manifestPath = Join-Path $bench 'bin\patches\manifest.json'
if (Test-Path $manifestPath) {
    $manifest = Get-Content $manifestPath -Raw | ConvertFrom-Json
    $bad = @()
    foreach ($m in $manifest) {
        $patchExe = Join-Path $bench "bin\patches\$($m.name).exe"
        if (-not (Test-Path $patchExe)) { $bad += "$($m.name): missing"; continue }
        $h = (Get-FileHash $patchExe -Algorithm SHA256).Hash
        if ($h -ne $m.sha256) { $bad += "$($m.name): hash mismatch"; continue }
        $text = [Text.Encoding]::ASCII.GetString([IO.File]::ReadAllBytes($patchExe))
        if (-not $text.Contains($m.commit)) { $bad += "$($m.name): commit $($m.commit) not embedded" }
    }
    $detail = if ($bad.Count -eq 0) { "$($manifest.Count) hash + commit verified" } else { $bad -join '; ' }
    Check 'patch manifest' ($bad.Count -eq 0) $detail
} else {
    Check 'patch manifest' $false $manifestPath
}

if (Test-Path $dev) {
    $text = [Text.Encoding]::ASCII.GetString([IO.File]::ReadAllBytes($dev))
    Check 'dev commit embedded' ($text.Contains('68ab8ca4')) '68ab8ca4'
}

$settingsHash = (Get-FileHash (Join-Path $rt 'data\7952987A\settings.ini') -Algorithm SHA256).Hash
$menyooHash = (Get-FileHash (Join-Path $rt 'bin\menyooStuff\menyooConfig.ini') -Algorithm SHA256).Hash
$presetHash = (Get-FileHash (Join-Path $rt 'bin\menyooStuff\startup_preset.ini') -Algorithm SHA256).Hash
Write-Host "settings sha256:  $settingsHash"
Write-Host "menyoo sha256:    $menyooHash"
Write-Host "preset sha256:    $presetHash"

if (Test-Path $dev) {
    $h = (Get-FileHash $dev -Algorithm SHA256).Hash
    Check 'dev hash' ($h -eq $expectedDev) $h
}
if (Test-Path $rc4) {
    $h = (Get-FileHash $rc4 -Algorithm SHA256).Hash
    Check 'rc4 hash' ($h -eq $expectedRc4) $h
}

$running = Get-Process -Name 'larp', 'larp-rc4', 'game_scarlett_master' -ErrorAction SilentlyContinue
Check 'no game running' (-not $running) (($running | ForEach-Object { "$($_.ProcessName)#$($_.Id)" }) -join ', ')

$py = & python --version 2>&1
Check 'python' ($LASTEXITCODE -eq 0) $py

$free = [math]::Round((Get-PSDrive D).Free / 1GB, 1)
Check 'disk D free GB' ($free -gt 20) $free

Write-Host ''
if ($script:failed -gt 0) {
    Write-Host "FAILED: $($script:failed) check(s). Do not start a benchmark."
    exit 1
}
Write-Host 'All checks passed.'
