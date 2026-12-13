# Installs the QcProbe driver package from this folder after checking it.
# Run from an admin PowerShell, in the unpacked release folder:
#   powershell -ExecutionPolicy Bypass -File .\Install.ps1

#Requires -RunAsAdministrator
$ErrorActionPreference = 'Stop'
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location $here

# 1. The files must match SHA256SUMS (made by the release build).
if (Test-Path .\SHA256SUMS) {
    $bad = 0
    foreach ($line in Get-Content .\SHA256SUMS) {
        if ($line -notmatch '^([0-9a-f]{64})\s+(.+)$') { continue }
        $f = Join-Path $here ($Matches[2] -replace '/', '\')
        if (-not (Test-Path $f) -or (Get-FileHash -Algorithm SHA256 $f).Hash.ToLower() -ne $Matches[1]) {
            Write-Warning "Hash mismatch or missing: $($Matches[2])"; $bad++
        }
    }
    if ($bad) { throw "$bad file(s) do not match SHA256SUMS - not installing." }
    Write-Host "All files match SHA256SUMS."
} else {
    Write-Warning "SHA256SUMS not found: cannot check the package (fine for your own local build)."
}

# 2. Test signing must be on, otherwise Windows refuses the driver (Code 52).
$bcd = (bcdedit /enum '{current}') -join "`n"
if ($bcd -notmatch 'testsigning\s+Yes') {
    throw "Test signing is off. Run 'bcdedit /set testsigning on' (Secure Boot must be off), reboot, then run this again."
}
try { if (Confirm-SecureBootUEFI) { throw "Secure Boot is on: test-signed drivers cannot load. Turn it off in the BIOS first." } } catch [System.PlatformNotSupportedException] { }

# 3. Firmware must be in place.
$fw = Join-Path $env:SystemRoot 'System32\drivers\QcProbe\fw'
foreach ($n in 'amss.bin', 'm3.bin', 'board-2.bin') {
    if (-not (Test-Path (Join-Path $fw $n))) { throw "Missing $fw\$n - run .\Get-Firmware.ps1 first." }
}

# 4. Install.
pnputil /add-driver .\QcProbe\QcProbe.inf /install
if ($LASTEXITCODE -ne 0 -and $LASTEXITCODE -ne 3010) { throw "pnputil failed ($LASTEXITCODE)" }
Write-Host "Installed. Log: $env:SystemRoot\System32\drivers\QcProbe\log\probe.log"
