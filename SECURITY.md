# Security

QcProbe is an unofficial kernel-mode driver. A bug in it can crash Windows or, worse, give an attacker kernel access, so security reports are welcome.

## Reporting

Open a [private security advisory](../../security/advisories/new) on this repository instead of a public issue. Include the QcProbe version, what you did, and the relevant part of `probe.log`.

## Fixed in the security-hardening release (after v0.24.3)

| Issue | Impact | Fix |
|---|---|---|
| Log, log rotation, RDDM dump and firmware lived in `C:\QcProbe`, which inherits *Authenticated Users: Modify* from `C:\`. The kernel opened them with `Zw*` calls (no access check) and followed junctions/symbolic links. | Any local user or unprivileged malware could make the driver create, append to, overwrite or rename arbitrary files as the kernel (local privilege escalation), or replace the firmware and board files the driver parses. | Files moved to `%SystemRoot%\System32\drivers\QcProbe\{fw,log}` (admin-only). The folder is opened without following reparse points and every file is opened relative to it with `OBJ_DONT_REPARSE`. |
| `board-2.bin` parser: `sub + len > size` checks could wrap around for huge 32-bit lengths. | A crafted board file made the kernel read past its buffer and send that memory to the chip, or crash. | Overflow-safe bounds checks. |
| WMI event parsing from firmware read fixed offsets without checking the element length (`MAC_PHY_CAPABILITIES`, management-frame RX header). | Out-of-bounds reads on malformed firmware events. | Length checks before every read. |
| Authentication, association, block-ack and deauthentication frames were accepted from any transmitter addressed to us, not only from the AP. | A nearby attacker could more easily inject fake association results, block-ack sessions or deauthentications. | Frames are ignored unless the transmitter address is the AP we are joining. |
| `Get-Firmware.ps1` downloaded the latest files without checking them. | A tampered or unexpected firmware update would be installed blindly. | Pinned linux-firmware release, SHA-256 checked, two mirrors. |
| A prebuilt `QcProbe.sys` and catalog were committed, signed with a private test certificate, with no way to tie them to the source. | Users had to trust an unverifiable kernel binary. | Binaries removed from the repository; releases are built by GitHub Actions with `SHA256SUMS` and a build-provenance attestation. |

## Known limitations

- The driver must be test-signed, which requires turning off Secure Boot and turning on test signing. That lowers the security of the whole system (see README).
- Received data frames are reported to Windows as protected once keys are installed; the driver does not yet check the hardware's per-frame decryption status. Until it does, plaintext data frames injected by a nearby attacker might be passed up while connected. Tracked as a follow-up.
- No 802.11w (protected management frames) or WPA3-SAE yet, so deauthentication spoofing works as on any WPA2 network without PMF.
