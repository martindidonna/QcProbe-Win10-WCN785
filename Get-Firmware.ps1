# Downloads the Qualcomm WCN7850 / NCM865 firmware QcProbe needs from linux-firmware into
# %SystemRoot%\System32\drivers\QcProbe\fw, and checks every file against a pinned SHA-256 first.
# Run from an admin PowerShell:
#   powershell -ExecutionPolicy Bypass -File .\Get-Firmware.ps1
# The firmware is Qualcomm's, redistributable under LICENSE.qcom / LICENSE.QualcommAtheros_ath10k in linux-firmware.
#
# Why a fixed release and fixed hashes: the driver parses these files in the kernel and hands them to the chip,
# so the script only installs the exact files that were reviewed and tested. To move to a newer linux-firmware
# release, change $tag and the three hashes together (sha256sum of the new files) and test before publishing.

#Requires -RunAsAdministrator
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$tag = '20261124'
$files = [ordered]@{
    'amss.bin'    = @{ Path = 'ath12k/WCN7850/hw2.0/ncm865/amss.bin'; Sha256 = 'ffbcccbdfb19402b734132544d30c4c6dd940e71fe6c530ac11e9c6f494b3477' }
    'm3.bin'      = @{ Path = 'ath12k/WCN7850/hw2.0/ncm865/m3.bin';   Sha256 = '0e72f44df7defc269fe92dcea25d4d409046c04b77d41c510c52879b3dfc1055' }
    'board-2.bin' = @{ Path = 'ath12k/WCN7850/hw2.0/board-2.bin';     Sha256 = '6a98237c743d864773a547e81e23f0c6dc721dcd7331926bee7381e2152e00fd' }
}
$mirrors = @(
    { param($p) "https://git.kernel.org/pub/scm/linux/kernel/git/firmware/linux-firmware.git/plain/$($p)?h=$tag" },
    { param($p) "https://gitlab.com/kernel-firmware/linux-firmware/-/raw/$tag/$p" }
)

$dir = Join-Path $env:SystemRoot 'System32\drivers\QcProbe\fw'
$tmp = Join-Path ([IO.Path]::GetTempPath()) ("QcProbe-fw-" + [Guid]::NewGuid())
New-Item -ItemType Directory -Force $tmp | Out-Null
try {
    foreach ($name in $files.Keys) {
        $want = $files[$name].Sha256
        $out = Join-Path $tmp $name
        $ok = $false
        foreach ($m in $mirrors) {
            $url = & $m $files[$name].Path
            Write-Host "Downloading $name from $url"
            try { Invoke-WebRequest -UseBasicParsing -Uri $url -OutFile $out } catch { Write-Warning "  failed: $($_.Exception.Message)"; continue }
            $got = (Get-FileHash -Algorithm SHA256 $out).Hash.ToLower()
            if ($got -eq $want) { $ok = $true; break }
            Write-Warning "  SHA-256 mismatch for $name (got $got, expected $want) - trying the next mirror"
        }
        if (-not $ok) { throw "Could not get a verified copy of $name. Nothing was installed." }
    }
    New-Item -ItemType Directory -Force $dir | Out-Null
    foreach ($name in $files.Keys) { Copy-Item -Force (Join-Path $tmp $name) (Join-Path $dir $name) }
} finally {
    Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
}

Get-ChildItem $dir | Format-Table Name, Length
Write-Host "Firmware (linux-firmware $tag, SHA-256 verified) ready in $dir"
if (Test-Path 'C:\QcProbe') {
    Write-Warning "C:\QcProbe is left over from QcProbe v0.24.3 or older. This version no longer uses it: delete the folder (any user on this PC can write to it)."
}
