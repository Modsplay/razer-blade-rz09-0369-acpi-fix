/* Runs the module's handler in user space against a fake clock chip. */
#include <assert.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stddef.h>

typedef uint32_t u32;
typedef uint64_t u64;
typedef u32 acpi_status;
typedef u64 acpi_physical_address;
typedef void *acpi_handle;
typedef acpi_status (*handler_t)(u32, acpi_physical_address, u32, u64 *, void *, void *);

enum { AE_OK, AE_BAD_PARAMETER, AE_SUPPORT, AE_ALREADY_EXISTS };
#define ACPI_FAILURE(s) ((s) != AE_OK)
#define ACPI_READ 0
#define ACPI_WRITE 1
#define ACPI_IO_MASK 1
#define ACPI_ADR_SPACE_CMOS 5
#define RTC_YEAR 9
#define KBUILD_MODNAME "test"
#define ENODEV 19
#define EBUSY 16
#define EIO 5
#define __init
#define __exit
#define module_init(f) int (*test_init)(void) = f;
#define module_exit(f) void (*test_exit)(void) = f;
#define MODULE_DEVICE_TABLE(t, n)
#define MODULE_DESCRIPTION(s)
#define MODULE_LICENSE(s)
#define pr_err(...) ((void)0)
#define pr_info(...) ((void)0)
#define acpi_format_exception(s) ""
struct dmi_system_id { struct { int field; const char *s; } matches[4]; };
#define DMI_SYS_VENDOR 1
#define DMI_PRODUCT_NAME 2
#define DMI_EXACT_MATCH(f, v) { f, v }

static int rtc_lock, reads;
static bool model_ok = true;
static handler_t installed;
#define spin_lock_irqsave(l, f) do { assert(!*(l)); *(l) = 1; (f) = 1; } while (0)
#define spin_unlock_irqrestore(l, f) do { assert(*(l) && (f)); *(l) = 0; } while (0)
static unsigned char CMOS_READ(u64 a) { assert(rtc_lock); reads++; return 0x20 + a; }
static int dmi_check_system(const struct dmi_system_id *i) { (void)i; return model_ok; }
static acpi_status acpi_get_handle(void *p, const char *n, acpi_handle *h)
{ (void)p; (void)n; *h = &installed; return AE_OK; }
static acpi_status acpi_install_address_space_handler(acpi_handle h, int s, handler_t f, void *a, void *b)
{ (void)a; (void)b; assert(h == &installed && s == ACPI_ADR_SPACE_CMOS); installed = f; return AE_OK; }
static acpi_status acpi_remove_address_space_handler(acpi_handle h, int s, handler_t f)
{ (void)h; (void)s; assert(installed == f); installed = NULL; return AE_OK; }

#include "module_under_test.h"

int main(void)
{
	u64 v;

	model_ok = false;
	assert(test_init() == -ENODEV && !installed);
	model_ok = true;
	assert(test_init() == 0 && installed);

	for (u64 a = 0; a <= 9; a++) {
		v = ~0ULL;
		assert(installed(ACPI_READ, a, 8, &v, NULL, NULL) == AE_OK);
		assert(v == 0x20 + a && !rtc_lock);
	}
	reads = 0;
	assert(installed(ACPI_WRITE, 9, 8, &v, NULL, NULL) != AE_OK);
	assert(installed(ACPI_READ, 0x0c, 8, &v, NULL, NULL) != AE_OK);
	assert(installed(ACPI_READ, ~0ULL, 8, &v, NULL, NULL) != AE_OK);
	assert(installed(ACPI_READ, 9, 16, &v, NULL, NULL) != AE_OK);
	assert(installed(ACPI_READ, 9, 8, NULL, NULL, NULL) != AE_OK);
	assert(reads == 0 && !rtc_lock);

	test_exit();
	assert(!installed);
	puts("handler tests passed");
	return 0;
}
