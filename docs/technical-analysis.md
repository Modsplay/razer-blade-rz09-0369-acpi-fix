# Technical analysis

## Failure chain

The tested firmware's wake path is:

```text
_WAK(Arg0)
  -> RWAK(Arg0)
       -> \\_SB.PCI0.LPCB.EC0.RTEC()
            -> reads YEAR/MNTH/DAY/HR/MIN fields in VRTC SystemCMOS region
```

Linux reports that no handler exists for `VRTC`/`SystemCMOS`. The failed field access returns `AE_NOT_EXIST`, causing ACPICA to abort `RTEC`, then `RWAK`, then `_WAK`.

## Why patch the call instead of replacing `_WAK`

`_WAK` and `RWAK` perform other platform work involving the embedded controller, graphics, thermal state, and wake notifications. Replacing either method wholesale would be unnecessarily invasive.

The tested change suppresses only the call that fails. The rest of the original wake method remains intact.

## Why duplicate Case entries are removed

The vendor DSDT contains duplicate `Case` values in `ECRD` and `ECWT`. Modern `iasl` reports error 6022 and refuses to generate AML. In these two methods, the later duplicate cases are behaviorally redundant with earlier entries. The patcher removes only subsequent duplicate simple `Case` blocks inside those specifically named methods.

This cleanup is a compiler-compatibility step, not part of the ACPI resume fix.

## Why the OEM revision is incremented

Finding a DSDT in the early initramfs does not guarantee that Linux will load it. The replacement table must match the firmware table identity and have a higher OEM revision. The patcher increments the existing revision by one while preserving the signature, OEM ID, and OEM Table ID.

## Why an early uncompressed CPIO archive is required

The ACPI table must be available before the normal compressed initramfs is unpacked. The installed `initramfs-tools` hook creates a small uncompressed `newc` CPIO archive containing:

```text
/kernel/firmware/acpi/DSDT.aml
```

and passes it to `prepend_earlyinitramfs`.

## Remaining boot-time error

The firmware also invokes `RTEC` from the EC `_REG` method during initial ACPI setup. The tested patch intentionally does not alter `_REG`. Therefore, a boot-time `RTEC`/`SystemCMOS` log entry may remain even though resume-time `_WAK` errors and the visible flash are gone.

Expanding the patch merely to silence a harmless boot-time entry would increase risk without fixing the original user-visible problem.
