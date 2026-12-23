# Razer Blade 15 RZ09-0369 Linux ACPI Resume Fix

A reproducible Linux DSDT override for the **Razer Blade 15 Base Model (Early 2021), RZ09-0369** that removes the ACPI error flash seen while resuming from S3 suspend.

## Tested configuration

- Model: `Blade 15 Base Model (Early 2021) - RZ09-0369`
- DMI version: `6.04`
- BIOS: `1.00` dated `2021-01-04`
- Distribution: Pop!_OS 24.04 using `initramfs-tools` and systemd-boot
- Sleep mode: S3/deep

## Symptoms

During resume, the virtual terminal briefly displays errors such as:

```text
ACPI Error: No handler for Region [VRTC] [SystemCMOS]
ACPI Error: Region SystemCMOS (ID=5) has no handler
ACPI Error: Aborting method \\_SB.PCI0.LPCB.EC0.RTEC due to previous error (AE_NOT_EXIST)
ACPI Error: Aborting method \\RWAK due to previous error (AE_NOT_EXIST)
ACPI Error: Aborting method \\_WAK due to previous error (AE_NOT_EXIST)
```

The laptop usually resumes successfully, but the firmware's `_WAK` path aborts and the error text flashes before the desktop returns.

## Root cause

The vendor DSDT calls:

```asl
\\_SB.PCI0.LPCB.EC0.RTEC ()
```

from `RWAK`, which is called by `_WAK`. `RTEC` reads fields backed by a `SystemCMOS` operation region named `VRTC`. On the tested Linux kernel, that region has no handler during resume, producing `AE_NOT_EXIST` and aborting the rest of the wake method.

This project:

1. Dumps the machine's own ACPI tables.
2. Decompiles its DSDT with the machine's SSDTs as externals.
3. Removes only the `RTEC()` call in `RWAK`.
4. Removes duplicate vendor `Case` entries in `ECRD` and `ECWT` solely so modern `iasl` can recompile the table.
5. Increments the DSDT OEM revision so Linux accepts it as an upgrade.
6. Compiles and validates the AML.
7. Adds it to the early, uncompressed initramfs ACPI override archive.

The repository does **not** redistribute Razer's complete DSDT. It patches the table extracted from the user's own firmware.

## Warning

This is an unofficial firmware workaround. It does not flash or permanently modify the BIOS, but a malformed ACPI override can prevent Linux from booting or cause hardware-management problems.

Have another bootable kernel/initramfs entry or live USB available. Review the scripts before running them.

Only use this on the exact supported model. The installer refuses other DMI product names.

## Requirements

Debian/Ubuntu/Pop!_OS-style systems using `initramfs-tools`:

```bash
sudo apt install acpica-tools cpio initramfs-tools
```

The running kernel must contain:

```text
CONFIG_ACPI_TABLE_UPGRADE=y
```

Check with:

```bash
grep CONFIG_ACPI_TABLE_UPGRADE /boot/config-$(uname -r)
```

Secure Boot or kernel lockdown may prevent ACPI table replacement on some systems.

On Arch/CachyOS with mkinitcpio:

```bash
sudo pacman -S --needed acpica cpio
```

There the kernel configuration is in `/proc/config.gz`:

```bash
zgrep CONFIG_ACPI_TABLE_UPGRADE /proc/config.gz
```

## Install

The installer detects `initramfs-tools` or `mkinitcpio`. On mkinitcpio systems,
kernels whose package name ends in `-lts` keep the original firmware table, so
the LTS boot entry can be used for recovery. Limine images are refreshed through
`limine-mkinitcpio` when it is installed.

```bash
git clone https://github.com/Modsplay/razer-blade-rz09-0369-acpi-fix.git
cd razer-blade-rz09-0369-acpi-fix
./scripts/install.sh
sudo reboot
```

The installer prompts before changing anything. Build artifacts and the unmodified DSL are retained in `build/`.

## Verify

After reboot:

```bash
sudo dmesg | grep -iE 'ACPI.*override|Table Upgrade|DSDT'
```

A successful load looks similar to:

```text
ACPI: DSDT ACPI table found in initrd [kernel/firmware/acpi/DSDT.aml]
ACPI: Table Upgrade: override [DSDT-ALASKA-  A M I ]
ACPI: DSDT ... Physical table override, new table: ...
```

Suspend and wake the laptop:

```bash
systemctl suspend
```

Then check the new resume interval. Do not confuse the known boot-time `_REG` invocation with the fixed resume-time `_WAK` invocation:

```bash
sudo journalctl -k -b --since '2 minutes ago' \
  | grep -E 'VRTC|SystemCMOS|RTEC|AE_NOT_EXIST|_WAK|_REG'
```

On the tested machine, the resume flash disappeared and no new `_WAK`/`RWAK` error was logged. A separate `RTEC` error can still occur once during initial boot through the EC `_REG` method; this project intentionally leaves that path untouched.

## Uninstall

```bash
./scripts/uninstall.sh
sudo reboot
```

On Arch/CachyOS, if the patched kernel does not boot, choose the LTS entry and
run the uninstall script from there.

Emergency manual rollback (initramfs-tools):

```bash
sudo rm -f /usr/lib/firmware/acpi/DSDT.aml
sudo rm -f /etc/initramfs-tools/hooks/rz09-0369-acpi-override
sudo update-initramfs -u -k all
sudo reboot
```

## Files

- `scripts/install.sh` — validates the model, dumps, patches, compiles, validates, and installs.
- `scripts/backend-*.sh` — initramfs-tools and mkinitcpio specifics.
- `mkinitcpio/` — mkinitcpio hook and configuration drop-in.
- `scripts/patch_dsdt.py` — narrowly scoped source transformation.
- `scripts/verify.sh` — displays override and matching ACPI log entries.
- `scripts/uninstall.sh` — removes the override and rebuilds initramfs.
- `docs/technical-analysis.md` — detailed call path and design decisions.
- `patches/change-summary.diff` — human-readable representation of the intentional firmware change.

## Reporting results

When opening an issue, include:

```bash
cat /sys/class/dmi/id/product_name
cat /sys/class/dmi/id/product_version
sudo dmidecode -s bios-version
uname -a
sudo dmesg | grep -iE 'ACPI.*override|Table Upgrade|DSDT'
```

Do not upload ACPI tables unless you understand that they may contain machine-specific OEM data.

## License

The repository's original scripts and documentation are MIT licensed. ACPI tables extracted from a computer remain subject to their respective firmware vendor's terms and are not included here.
