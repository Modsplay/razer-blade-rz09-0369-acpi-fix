# Technical analysis

## Failure chain

The tested firmware's wake path is:

```text
_WAK(Arg0)
  -> RWAK(Arg0)
       -> \\_SB.PCI0.LPCB.EC0.RTEC()
            -> reads YEAR/MON/DAY/HOR/MIN fields in VRTC SystemCMOS region
```

Linux reports that no handler exists for `VRTC`/`SystemCMOS`. The failed field access returns `AE_NOT_EXIST`, causing ACPICA to abort `RTEC`, then `RWAK`, then `_WAK`.

## Why a handler instead of a patched table

Version 1 replaced the DSDT with a copy that omitted the `RTEC` call. The DSDT also holds addresses that the firmware fills in at boot:

```text
OperationRegion (GNVS, SystemMemory, 0x83FD3000, 0x07FA)
Name (PNVB, 0x8400BB18)
```

Those were correct when the copy was made. The firmware later placed its ACPI data `0x212000` bytes lower, and the copy kept the old values. Linux then read unrelated memory for settings such as the chipset register base, which came back as zero. The GPIO controller was looked up at `0x006e0000` instead of `0xfd6e0000`, so its driver failed and the touchpad disappeared.

The symptom can appear late. On the tested laptop, the first boot after the move still worked, possibly because the old values were still in memory after a warm restart.

Any saved DSDT has this weakness. Supplying the handler leaves the firmware's own table, with its current addresses, in use.

## What the handler allows

`RTEC` reads five values (year, month, day, hour, minute) and copies them to the embedded controller. The handler permits single-byte reads of registers 0 to 9 and refuses everything else. In particular, reading register C would acknowledge pending RTC interrupts.

It takes the kernel's `rtc_lock`. It does not wait for an update in progress, so a copied value could rarely be wrong.

## Effect on the lid

Later in `RWAK`, the firmware re-reads the lid state from the embedded controller into `LIDS` and notifies `LID0`. The `RTEC` abort skips that code. If no separate lid event arrives, `LIDS` still says "closed" after the lid is opened, and systemd-logind suspends the laptop again when its hold-off period (30 seconds by default) ends. Letting `RWAK` continue past `RTEC` should allow that refresh to run.

## Remaining boot-time error

The firmware also calls `RTEC` from the EC `_REG` method during early ACPI setup, before modules can load. One `RTEC`/`SystemCMOS` error during boot therefore remains.
