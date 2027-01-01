# Razer Blade 15 RZ09-0369 Linux ACPI Resume Fix

A small Linux kernel module for the **Razer Blade 15 Base Model (Early 2021), RZ09-0369** that removes the ACPI error flash seen while resuming from S3 suspend.

## Tested configuration

- Model: `Blade 15 Base Model (Early 2021) - RZ09-0369`
- DMI version: `6.04`
- BIOS: `1.00` dated `2021-01-04`
- Distribution: Pop!_OS 26.04
- Kernels: suspend and resume tested on 7.2.15 and 7.3.9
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

The laptop may also suspend again about 30 seconds after the lid is opened, because the aborted wake method never refreshes the lid state.

The laptop usually resumes successfully, but the firmware's `_WAK` path aborts and the error text flashes before the desktop returns.

## Root cause

The firmware's wake method, `_WAK`, calls `RWAK`, which calls:

```asl
\_SB.PCI0.LPCB.EC0.RTEC ()
```

`RTEC` reads the date and time through a `SystemCMOS` region declared under the embedded controller. Linux only provides a `SystemCMOS` handler for the RTC device, so the read fails with `AE_NOT_EXIST` and the rest of the wake method is skipped.

## The fix

A small kernel module supplies the missing handler for that one device. `RTEC` then runs as the firmware intended, and so does the rest of `_WAK`.

- It loads only on the exact supported model.
- It is read-only and limited to the clock registers.
- It replaces no ACPI table and does not touch the BIOS or the boot images.
- DKMS rebuilds it when the kernel is updated.

## Upgrade from version 1

**If you installed version 1, replace it.** Version 1 loaded a patched copy of the whole DSDT. That table contains memory addresses the firmware picks at boot, and they can change. When they do, the saved copy points at the wrong memory. On the tested laptop that happened nine days after installing it, and caused:

- no touchpad (`cannonlake-pinctrl INT34BB:00: ... failed with error -16`)
- missing USB ports and no PCIe hotplug for Thunderbolt

Version 2 does not have this problem. Its installer removes the version 1 files and rebuilds the boot images. Reboot afterwards.

If the laptop is unusable until then, run `./scripts/uninstall.sh` and reboot.

## Requirements

```bash
sudo apt install dkms
```

Kernel headers for the running kernel must be installed. With Secure Boot on, the DKMS signing key must be enrolled before the module can load.

## Install

```bash
git clone https://github.com/Modsplay/razer-blade-rz09-0369-acpi-fix.git
cd razer-blade-rz09-0369-acpi-fix
./scripts/install.sh
```

The installer prompts before changing anything.

## Verify

Suspend the laptop, wake it, then run:

```bash
./scripts/verify.sh
```

One `RTEC` error during boot is expected, because the firmware first calls it before any module can load.

## Uninstall

```bash
./scripts/uninstall.sh
```

This also removes the version 1 files, if present.

## Files

- `module/` - the kernel module and its DKMS configuration.
- `scripts/install.sh` - checks the model, removes version 1, then builds, installs and loads the module.
- `scripts/uninstall.sh` - removes the module and any version 1 files.
- `scripts/verify.sh` - reports whether the fix is active and the last wake was clean.
- `scripts/common.sh` - names and paths shared by the scripts.
- `tests/run.sh` - tests that need neither root nor the laptop.
- `docs/technical-analysis.md` - failure chain and design decisions.

## Reporting results

When opening an issue, include:

```bash
cat /sys/class/dmi/id/product_name
cat /sys/class/dmi/id/product_version
sudo dmidecode -s bios-version
uname -a
./scripts/verify.sh
```

Do not upload ACPI tables unless you understand that they may contain machine-specific OEM data.

## License

The repository's original scripts and documentation are MIT licensed. ACPI tables extracted from a computer remain subject to their respective firmware vendor's terms and are not included here.
