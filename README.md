# QcProbe: Windows 10 Wi-Fi driver for the Qualcomm NCM865 / WCN7850

Qualcomm's NCM865 (WCN7850, Wi-Fi 7) card ships on many current motherboards, such as the MSI PRO X870E-P WIFI. Its official Windows driver supports Windows 11 only, so on Windows 10 the Wi-Fi side shows up as an unknown device. QcProbe is an unofficial, community-written Windows 10 driver for it. It plugs into Windows' own Wi-Fi framework (WDI), so the normal Wi-Fi menu, saved networks and passwords all work as usual.

**Unofficial and unsupported.** Not affiliated with Qualcomm, Microsoft or any board maker. It is test-signed, so Windows has to run in test-signing mode (see Install). Use at your own risk.

## Hardware

- PCI ID `PCI\VEN_17CB&DEV_1107`: Qualcomm WCN785x / NCM865, the Wi-Fi function.
- Bluetooth on the same card is a separate USB device. Windows 10's own Bluetooth driver handles it; QcProbe doesn't touch it.
- Tested on: MSI PRO X870E-P WIFI (subsystem `E0F7105B`), Windows 10 Pro 22H2 x64.

## What works

- Scanning and connecting through the normal Windows Wi-Fi UI. Windows keeps the network list and passwords, so changing your router's name or password works as with any adapter.
- WPA2-Personal, and WPA2/WPA3 mixed ("transition") networks, which connect using WPA2.
- 5 GHz: Wi-Fi 6 (802.11ax) at 80 MHz with 2 streams, 1201 Mbps link rate. Falls back to Wi-Fi 5 (802.11ac) when the router doesn't support Wi-Fi 6.
- Speed measured on a 1 Gbps line: about 650-680 Mbps down and 530-540 Mbps up (speedtest.net / fast.com).
- Sleep and resume: the adapter is rebuilt on wake and reconnects about 13 s later.
- Disconnect/reconnect, and Windows' connection statistics.

## Not supported (yet)

- WPA3-only networks (SAE authentication), 6 GHz, 160 MHz channels, Wi-Fi 7 features.
- Mobile hotspot / Wi-Fi Direct, wake-on-wireless.
- Windows labels the connection "802.11ac" even when it runs as Wi-Fi 6. This is cosmetic; the link-speed figure is correct.

## Install

Download the latest release zip from this repository's **Releases** page and unpack it. Each release is built by GitHub Actions from the tagged source; you can check that with `gh attestation verify QcProbe-<version>-x64.zip --repo martindidonna/QcProbe-Win10-WCN785`, and `Install.ps1` checks every file against `SHA256SUMS`. Do not install a `QcProbe.sys` you cannot trace back to a build like this.

1. **Turn off Secure Boot** in your BIOS/UEFI. Test-signed drivers can't load while it's on.
2. **Turn on test signing.** In an admin Command Prompt, run `bcdedit /set testsigning on`, then reboot. Windows shows a "Test Mode" watermark in the corner. Read *Security trade-offs* below first.
3. **Get the firmware.** In an admin PowerShell, in the unpacked folder, run
   `powershell -ExecutionPolicy Bypass -File .\Get-Firmware.ps1`.
   It downloads three files of a fixed linux-firmware release, checks each against a pinned SHA-256, and only then copies them into `%SystemRoot%\System32\drivers\QcProbe\fw\`:
   - `ath12k/WCN7850/hw2.0/ncm865/amss.bin`
   - `ath12k/WCN7850/hw2.0/ncm865/m3.bin`
   - `ath12k/WCN7850/hw2.0/board-2.bin`
4. **Install the driver.** In the same admin PowerShell run
   `powershell -ExecutionPolicy Bypass -File .\Install.ps1`.
   It checks the package hashes, test signing and the firmware, then runs `pnputil /add-driver .\QcProbe\QcProbe.inf /install`. Windows asks whether to install software from an unverified publisher; choose Install. The adapter then appears under Network adapters as "QcProbe Wi-Fi - Qualcomm WCN785x (WDI)".

**Upgrading from v0.24.3 or older:** those versions used `C:\QcProbe`, which every user on the PC can write to (see `SECURITY.md`). Run `Get-Firmware.ps1` again (it installs into the new folder), install the new driver, then delete `C:\QcProbe`.

## Security trade-offs

- Test signing plus Secure Boot off lets Windows load *any* test-signed kernel driver, not only this one, and removes the boot-chain protection. Some anti-cheat software and BitLocker setups react to it. If you can, the safer options are Windows 11 with Qualcomm's signed driver, or a Wi-Fi card with a signed Windows 10 driver in the board's M.2 Wi-Fi slot.
- The firmware runs on the Wi-Fi chip with DMA access to memory. QcProbe only loads it from a folder that administrators alone can write, and `Get-Firmware.ps1` only installs files matching the pinned hashes.
- Report security problems as described in `SECURITY.md`.

## Uninstall

Device Manager → Network adapters → QcProbe Wi-Fi → Uninstall device → tick "Delete the driver software for this device". Then delete `%SystemRoot%\System32\drivers\QcProbe` and, if you want, turn test signing off again with `bcdedit /set testsigning off`.

## Troubleshooting

- **Log:** the driver writes `%SystemRoot%\System32\drivers\QcProbe\log\probe.log` (open it from an admin prompt). Past 8 MB it moves to `probe.old.log`. A firmware crash dump, if one is taken, goes to `rddm.bin` in the same folder.
- **Adapter missing, or Code 45 after a crash or forced power-off.** The card's Wi-Fi part can stay stuck while the PSU keeps supplying standby power. Shut down, switch the PSU off (or unplug it) for 30-60 s, then boot. Enabling "ErP Ready" in the BIOS makes a normal shutdown cut that power.
- **"No exact board-data match" in the log.** board-2.bin has no calibration entry for your board's PCI subsystem ID, so the driver falls back to Qualcomm's reference entry. It usually works, with possibly lower range. Please open an issue with the "Board name" line from the log.

## Building from source

- Requirements: Visual Studio 2022 or newer with the "Desktop development with C++" workload, and `nuget.exe`. The Windows SDK and WDK come from NuGet at the versions pinned in `packages.config`; an installed WDK also works.
- Restore and build:
  ```
  nuget restore packages.config -PackagesDirectory packages
  msbuild QcProbe.vcxproj /p:Configuration=Release /p:Platform=x64 /p:EnableInfVerif=false /p:ApiValidator_Enable=false
  ```
- CI (`.github/workflows/build.yml`) does the same on every push and pull request. Pushing a tag `vX.Y.Z` also test-signs the package, writes `SHA256SUMS`, attests build provenance and publishes a release. Set the repository secrets `QCPROBE_TESTSIGN_PFX` (base64 of a code-signing .pfx) and `QCPROBE_TESTSIGN_PASSWORD` so every release carries the same test certificate; without them each build signs with a one-off certificate.

## How it was made

The hardware programming follows the Linux ath12k driver (`drivers/net/wireless/ath/ath12k`). This covers MHI/QMI firmware boot, WMI commands, and the HAL/data-path rings for TX/RX, block-ack reorder and HE peer setup.

The Windows side follows Microsoft's WDI (Wi-Fi Driver Interface) documentation and the WDK's WDI TLV generator/parser. WDI framework behaviour that the documentation leaves out (TX frame completion, firmware-stall recovery) was confirmed against Microsoft's public symbols for `wdiwifi.sys`.

## License

BSD-3-Clause-Clear (see `LICENSE`), the same license as the Linux ath12k driver it's based on. The firmware isn't included; it belongs to Qualcomm and is distributed under its own license in linux-firmware.
