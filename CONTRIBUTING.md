# Contributing

Please keep changes model-specific and auditable.

- Do not commit complete vendor ACPI tables.
- Do not install saved copies of firmware tables; they contain addresses that can change between boots.
- Include the exact DMI product name, BIOS revision, distribution, and kernel when reporting results.
- The module must refuse to load when the expected firmware structure is not found.
- Installer changes must preserve an obvious rollback path.
- Do not broaden the supported-model check without test results from that exact hardware.
