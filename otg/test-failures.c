// SPDX-License-Identifier: GPL-2.0-only
/* Fault injection for the VBUS source; built by test-failures.sh. */
#include <errno.h>
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef uint8_t u8;
#define BIT(n) (1u << (n))
#define GENMASK(h, l) ((~0u >> (31 - (h))) & (~0u << (l)))
#define container_of(p, t, m) ((t *)((char *)(p) - offsetof(t, m)))
#include "driver.h"

struct device { int unused; };
struct mutex { int unused; };
struct regmap { u8 *r; };
struct i2c_client { struct device dev; u8 *r; };
struct work_struct { int unused; };
struct delayed_work { struct work_struct work; };
struct usb_role_switch { int role; };
enum { USB_ROLE_NONE, USB_ROLE_HOST, USB_ROLE_DEVICE };
struct gta4xl_power {
	struct regmap *regmap;
	struct i2c_client *muic, *fg;
	struct mutex lock;
	struct delayed_work work;
	bool thermal_stop, sourcing;
	u8 saved_sw, saved_cfg1, saved_bst;
};

#define to_delayed_work(w) container_of(w, struct delayed_work, work)
#define mutex_lock(l) ((void)0)
#define mutex_unlock(l) ((void)0)
#define mod_delayed_work(...) ((void)0)
#define queue_delayed_work(...) ((void)0)
#define dev_err(...) ((void)0)
#define dev_warn(...) ((void)0)
#define dev_info(...) ((void)0)
#define dev_warn_ratelimited(...) ((void)0)

static u8 chg[256], muic[256], pd[256], fg[256];
static int fail_percent;
static struct gta4xl_power power;

static bool boost(void) { return (chg[SM_CNTL2] & SM_MODE_MASK) == SM_MODE_OTG; }
static bool bad(void) { return rand() % 100 < fail_percent; }

static int regmap_read(struct regmap *m, unsigned int reg, unsigned int *v)
{
	if (bad())
		return -EIO;
	*v = m->r[reg];
	if (reg == SM_STATUS1)
		*v |= boost();		/* our own 5 V shows up as VBUS */
	if (reg == SM_INT3 || reg == SM_INT6)
		m->r[reg] = 0;		/* read to clear */
	return 0;
}

/* A failed write may or may not have reached the chip. */
static int put(u8 *r, u8 v)
{
	bool fail = bad();

	if (!fail || rand() % 2)
		*r = v;
	return fail ? -EIO : 0;
}

static int regmap_update_bits(struct regmap *m, unsigned int reg,
			      unsigned int mask, unsigned int v)
{
	if (bad())
		return -EIO;
	return put(&m->r[reg], (m->r[reg] & ~mask) | (v & mask));
}

static int i2c_smbus_read_byte_data(struct i2c_client *c, u8 reg)
{
	return bad() ? -EIO : c->r[reg];
}

static int i2c_smbus_write_byte_data(struct i2c_client *c, u8 reg, u8 v)
{
	return put(&c->r[reg], v);
}

static int i2c_smbus_read_word_data(struct i2c_client *c, u8 reg)
{
	return bad() ? -EIO : 4000 * 2048 / 1000;
}

static int usb_role_switch_set_role(struct usb_role_switch *s, int role)
{
	s->role = role;
	return 0;
}

static void *dev_get_drvdata(struct device *dev) { return &power; }
static int gta4xl_charge_off(struct gta4xl_power *p) { return bad() ? -EIO : 0; }

#include "driver.c"

static void plug(bool on)
{
	pd[PD_CC_STATUS] = on ? PD_CC_SINK : 0;
	pd[PD_STATUS1] = on ? PD_ATTACH : PD_DETACH;
}

#define CHECK(cond) do { if (!(cond)) { \
	printf("run %d: failed: %s\n", run, #cond); return 1; } } while (0)

int main(void)
{
	static struct regmap map = { chg };
	static struct i2c_client cm = { .r = muic }, cp = { .r = pd }, cf = { .r = fg };
	static struct usb_role_switch sw;
	int stuck = 0;

	for (int run = 0; run < 200000; run++) {
		struct gta4xl_otg otg = { .client = &cp, .power = &cp.dev, .role = &sw };

#define POLL() gta4xl_otg_work(&otg.work.work)
		srand(run);
		memset(chg, 0, sizeof(chg));
		memset(muic, 0, sizeof(muic));
		chg[SM_CNTL2] = SM_MODE_CHG;
		chg[SM_BSTCNTL1] = 0x31;
		power = (struct gta4xl_power){ .regmap = &map, .muic = &cm, .fg = &cf };

		/* A healthy start uses Samsung's values. */
		fail_percent = 0;
		plug(1);
		POLL();
		CHECK(boost() && otg.host && sw.role == USB_ROLE_HOST);
		CHECK(chg[SM_BSTCNTL1] == 0x76);

		/* Chaos. 5 V is never on without the port code knowing. */
		fail_percent = 10 + rand() % 60;
		for (int i = 0; i < 30; i++) {
			if (rand() % 6 == 0)
				plug(rand() % 2);
			if (rand() % 6 == 0)
				chg[SM_INT3] |= SM_OTGFAIL;
			POLL();
			CHECK(!boost() || otg.host);
			if (otg.failed && boost()) {
				stuck++;	/* the case to recover from */
				break;
			}
		}

		/* A reported fault with the cable still in: off, and stays off. */
		fail_percent = 0;
		if (otg.failed && pd[PD_CC_STATUS] == PD_CC_SINK) {
			for (int i = 0; i < 5; i++) {
				POLL();
				CHECK(!boost() && otg.failed);
			}
		}

		/* Unplugged: off, everything restored, and usable again. */
		plug(0);
		POLL();
		POLL();
		CHECK(!boost() && !otg.host && sw.role == USB_ROLE_DEVICE);
		CHECK(!power.sourcing && !otg.failed);
		chg[SM_INT3] = 0;
		plug(1);
		POLL();
		CHECK(boost() && otg.host);
	}
	printf("200000 runs passed; %d of them had a fault whose switch-off failed first\n", stuck);
	return stuck < 1000;	/* otherwise the interesting case was not tested */
}
