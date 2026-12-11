# Shared staging helpers for the benchmark harness.
#
# The NVIDIA driver profile and Menyoo's DXGI proxy are keyed to `larp.exe`.
# Every measured binary is therefore copied to `runtime\bin\larp.exe` for its
# run and the dev baseline is restored afterwards. Without this, rc.4 and the
# renamed patch binaries would run with a different shader heap, and the A/B
# would compare driver state instead of code.

$script:BenchRoot = 'D:\download\GTA 6\LarpDev'
$script:BenchRuntime = Join-Path $script:BenchRoot 'runtime'
$script:BenchBin = Join-Path $script:BenchRuntime 'bin'
$script:BenchActive = Join-Path $script:BenchBin 'larp.exe'
$script:BenchBackup = Join-Path $script:BenchBin 'larp-dev-original.exe'
$script:ExpectedDev = '341BF0261C40C780D80D879E089E33C82775A83B53118D78E50EEE92B17C27D8'
$script:ExpectedRc4 = 'A8ADBCE46244E714F715E2BED0D6B56A47F12AB8DC01AC31A0AB1E869EA79782'

function Get-BenchHash([string]$Path) {
    (Get-FileHash $Path -Algorithm SHA256).Hash
}

function Copy-BenchFile([string]$Source, [string]$Destination) {
    for ($attempt = 0; $attempt -lt 5; $attempt++) {
        try {
            Copy-Item $Source $Destination -Force
            return
        } catch {
            if ($attempt -eq 4) { throw }
            Start-Sleep -Milliseconds 500
        }
    }
}

function Get-KnownStagedHashes {
    $hashes = @($script:ExpectedRc4)
    $manifestPath = Join-Path $script:BenchRoot 'bench\bin\patches\manifest.json'
    if (Test-Path $manifestPath) {
        $manifest = Get-Content $manifestPath -Raw | ConvertFrom-Json
        $hashes += @($manifest | ForEach-Object { $_.sha256 })
    }
    return $hashes
}

function Initialize-DevBackup {
    if (Test-Path $script:BenchBackup) {
        $backupHash = Get-BenchHash $script:BenchBackup
        if ($backupHash -ne $script:ExpectedDev) {
            throw "dev backup hash mismatch: $($script:BenchBackup) is $backupHash"
        }
        return
    }
    if (-not (Test-Path $script:BenchActive)) { throw "missing active binary: $($script:BenchActive)" }
    $activeHash = Get-BenchHash $script:BenchActive
    if ($activeHash -ne $script:ExpectedDev) {
        throw "no dev backup and runtime\bin\larp.exe is not the dev build ($activeHash); restore the dev exe first"
    }
    Copy-BenchFile $script:BenchActive $script:BenchBackup
    Write-Host "created dev backup: $($script:BenchBackup)"
}

function Restore-DevBinary {
    Initialize-DevBackup
    $activeHash = Get-BenchHash $script:BenchActive
    if ($activeHash -eq $script:ExpectedDev) { return }
    $known = Get-KnownStagedHashes
    if ($known -notcontains $activeHash) {
        throw "runtime\bin\larp.exe is neither the dev build nor a known benchmark binary ($activeHash); not overwriting it"
    }
    Copy-BenchFile $script:BenchBackup $script:BenchActive
    Write-Host 'restored runtime\bin\larp.exe to the dev build'
}

function Set-ActiveBinary([string]$Source) {
    Initialize-DevBackup
    $resolved = (Resolve-Path $Source).Path
    if ($resolved -eq $script:BenchActive) { return $script:BenchActive }
    Copy-BenchFile $resolved $script:BenchActive
    return $script:BenchActive
}
