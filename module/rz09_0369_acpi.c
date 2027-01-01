// SPDX-License-Identifier: GPL-2.0
/*
 * Razer Blade 15 Base Model (Early 2021), RZ09-0369: ACPI resume fix.
 *
 * The firmware's _WAK path calls \_SB.PCI0.LPCB.EC0.RTEC, which reads the date
 * and time through a SystemCMOS region declared under the embedded controller.
 * Linux only handles SystemCMOS below the RTC device, so the read fails with
 * AE_NOT_EXIST and the rest of _WAK, including the lid refresh, is skipped.
 *
 * Supply the missing handler for that one device. The firmware's own tables
 * stay in use, so nothing here depends on where the firmware places its data.
 */
#define pr_fmt(fmt) KBUILD_MODNAME ": " fmt

#include <linux/acpi.h>
#include <linux/dmi.h>
#include <linux/mc146818rtc.h>
#include <linux/module.h>
#include <linux/spinlock.h>

#define EC_PATH "\\_SB.PCI0.LPCB.EC0"

static acpi_handle ec_handle;

/*
 * Read-only, and only the clock registers (seconds to year). RTEC needs no
 * more, and reading register C would acknowledge pending RTC interrupts.
 */
static acpi_status cmos_read_handler(u32 function,
				     acpi_physical_address address,
				     u32 bits, u64 *value,
				     void *handler_context,
				     void *region_context)
{
	unsigned long flags;

	if (!value || bits != 8 || address > RTC_YEAR)
		return AE_BAD_PARAMETER;
	if ((function & ACPI_IO_MASK) != ACPI_READ)
		return AE_SUPPORT;

	spin_lock_irqsave(&rtc_lock, flags);
	*value = CMOS_READ(address);
	spin_unlock_irqrestore(&rtc_lock, flags);

	return AE_OK;
}

static const struct dmi_system_id rz09_0369_ids[] = {
	{
		.matches = {
			DMI_EXACT_MATCH(DMI_SYS_VENDOR, "Razer"),
			DMI_EXACT_MATCH(DMI_PRODUCT_NAME,
					"Blade 15 Base Model (Early 2021) - RZ09-0369"),
		},
	},
	{ }
};
MODULE_DEVICE_TABLE(dmi, rz09_0369_ids);

static int __init rz09_0369_acpi_init(void)
{
	acpi_status status;

	if (!dmi_check_system(rz09_0369_ids))
		return -ENODEV;

	status = acpi_get_handle(NULL, EC_PATH, &ec_handle);
	if (ACPI_FAILURE(status)) {
		pr_err("%s not found: %s\n", EC_PATH,
		       acpi_format_exception(status));
		return -ENODEV;
	}

	status = acpi_install_address_space_handler(ec_handle,
						    ACPI_ADR_SPACE_CMOS,
						    cmos_read_handler,
						    NULL, NULL);
	if (ACPI_FAILURE(status)) {
		pr_err("cannot install SystemCMOS handler: %s\n",
		       acpi_format_exception(status));
		return status == AE_ALREADY_EXISTS ? -EBUSY : -EIO;
	}

	pr_info("SystemCMOS handler installed for %s\n", EC_PATH);
	return 0;
}
module_init(rz09_0369_acpi_init);

static void __exit rz09_0369_acpi_exit(void)
{
	acpi_remove_address_space_handler(ec_handle, ACPI_ADR_SPACE_CMOS,
					  cmos_read_handler);
}
module_exit(rz09_0369_acpi_exit);

MODULE_DESCRIPTION("Razer Blade 15 RZ09-0369 ACPI resume fix");
MODULE_LICENSE("GPL");
