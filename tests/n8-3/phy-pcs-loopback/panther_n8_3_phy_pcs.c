// SPDX-License-Identifier: GPL-2.0
/*
 * Panther X2 N8-3: controlled RTL8211F PHY PCS loopback helper.
 *
 * This module is inert when loaded. The only activation path is the
 * writable "enable" module parameter. It uses phylib's phy_loopback()
 * API; it never writes MDIO registers directly.
 */

#include <linux/errno.h>
#include <linux/init.h>
#include <linux/kernel.h>
#include <linux/mii.h>
#include <linux/module.h>
#include <linux/moduleparam.h>
#include <linux/mutex.h>
#include <linux/netdevice.h>
#include <linux/net_namespace.h>
#include <linux/phy.h>
#include <linux/rtnetlink.h>
#include <linux/string.h>

#define N8_3_IFNAME          "eth0"
#define N8_3_PHY_ID          0x001cc916
#define N8_3_PHY_DRIVER      "RTL8211F Gigabit Ethernet"

static DEFINE_MUTEX(n8_3_lock);
static bool enabled;
static bool ready;
static bool module_pinned;
static u16 saved_bmcr;
static int saved_autoneg;
static int saved_speed;
static int saved_duplex;

static int n8_3_disable_phy(struct phy_device *phydev)
{
	int ret = 0;
	int retry;
	int bmcr;

	/*
	 * Normally phy_loopback() owns phylib's loopback_enabled state.
	 * If enable failed before that state was committed but BMCR readback
	 * still shows loopback, use the same generic phylib implementation
	 * under phydev->lock as a cleanup-only fallback.
	 */
	if (phydev->loopback_enabled) {
		ret = phy_loopback(phydev, false, 0);
		if (ret && phydev->loopback_enabled) {
			retry = phy_loopback(phydev, false, 0);
			if (!retry)
				ret = 0;
		}
	} else {
		mutex_lock(&phydev->lock);
		ret = genphy_loopback(phydev, false, 0);
		mutex_unlock(&phydev->lock);
	}

	bmcr = phy_read(phydev, MII_BMCR);
	if (bmcr < 0)
		return bmcr;

	/* Do not release the helper's module pin until both states agree. */
	if (bmcr & BMCR_LOOPBACK)
		return -EIO;
	if (phydev->loopback_enabled)
		return -EBUSY;
	if (!!(bmcr & BMCR_ANENABLE) != !!(saved_bmcr & BMCR_ANENABLE))
		return -EIO;
	if (phydev->autoneg != saved_autoneg ||
	    phydev->speed != saved_speed ||
	    phydev->duplex != saved_duplex)
		return -EIO;

	if (ret)
		pr_warn("phylib disable returned %d, but BMCR/phylib state readback is restored\n",
			ret);

	return 0;
}

static int n8_3_change_loopback(bool request_enable)
{
	struct net_device *ndev = NULL;
	struct phy_device *phydev;
	int bmcr;
	int bmsr;
	int ret = 0;

	mutex_lock(&n8_3_lock);

	if (request_enable == enabled)
		goto out_mutex;

	if (request_enable && !ready) {
		ret = -EPERM;
		goto out_mutex;
	}

	rtnl_lock();
	ndev = dev_get_by_name(&init_net, N8_3_IFNAME);
	if (!ndev) {
		ret = -ENODEV;
		goto out_rtnl;
	}

	phydev = ndev->phydev;
	if (!phydev || !phydev->drv) {
		ret = -ENODEV;
		goto out_dev;
	}

	if (phydev->phy_id != N8_3_PHY_ID ||
	    strcmp(phydev->drv->name, N8_3_PHY_DRIVER)) {
		pr_err("refusing unexpected PHY: id=0x%08x driver=%s\n",
		       phydev->phy_id, phydev->drv->name);
		ret = -ENODEV;
		goto out_dev;
	}

	if (request_enable) {
		if (!netif_running(ndev) || !netif_carrier_ok(ndev)) {
			ret = -ENOLINK;
			goto out_dev;
		}

		if (phydev->autoneg != AUTONEG_ENABLE ||
		    phydev->speed != SPEED_1000 ||
		    phydev->duplex != DUPLEX_FULL) {
			pr_err("precondition mismatch: autoneg=%d speed=%d duplex=%d\n",
			       phydev->autoneg, phydev->speed, phydev->duplex);
			ret = -EINVAL;
			goto out_dev;
		}

		bmcr = phy_read(phydev, MII_BMCR);
		if (bmcr < 0) {
			ret = bmcr;
			goto out_dev;
		}
		if (bmcr & BMCR_LOOPBACK) {
			ret = -EBUSY;
			goto out_dev;
		}
		if (!(bmcr & BMCR_ANENABLE)) {
			ret = -EINVAL;
			goto out_dev;
		}

		saved_bmcr = bmcr;
		saved_autoneg = phydev->autoneg;
		saved_speed = phydev->speed;
		saved_duplex = phydev->duplex;

		if (!try_module_get(THIS_MODULE)) {
			ret = -EBUSY;
			goto out_dev;
		}
		module_pinned = true;

		pr_info("enabling phylib PHY loopback: phy_id=0x%08x BMCR_before=0x%04x speed=%d duplex=%d autoneg=%d\n",
			phydev->phy_id, saved_bmcr, saved_speed,
			saved_duplex, saved_autoneg);

		ret = phy_loopback(phydev, true, SPEED_1000);
		bmcr = phy_read(phydev, MII_BMCR);

		if (ret || bmcr < 0 || !(bmcr & BMCR_LOOPBACK) ||
		    !phydev->loopback_enabled) {
			int original_error = ret ? ret : -EIO;
			int cleanup_ret = n8_3_disable_phy(phydev);

			if (cleanup_ret) {
				enabled = true;
				pr_err("enable failed (%d), cleanup also failed (%d); helper remains pinned for recovery\n",
				       original_error, cleanup_ret);
			} else {
				enabled = false;
				module_pinned = false;
				module_put(THIS_MODULE);
			}
			ret = original_error;
			goto out_dev;
		}

		enabled = true;
		bmsr = phy_read(phydev, MII_BMSR);
		if (bmsr < 0 || !(bmsr & BMSR_LSTATUS)) {
			ret = bmsr < 0 ? bmsr : -ENOLINK;
			pr_err("loopback BMCR set but BMSR link status is not asserted; leave helper enabled for explicit cleanup\n");
			goto out_dev;
		}

		pr_info("PHY PCS loopback enabled and read back: BMCR=0x%04x BMSR=0x%04x\n",
			bmcr, bmsr);
	} else {
		pr_info("disabling PHY PCS loopback and checking restoration\n");
		ret = n8_3_disable_phy(phydev);
		if (ret) {
			pr_err("disable/restore verification failed: %d; helper remains pinned and loaded\n",
			       ret);
			goto out_dev;
		}

		bmcr = phy_read(phydev, MII_BMCR);
		enabled = false;
		pr_info("PHY PCS loopback disabled: BMCR_after=0x%04x; loopback bit clear; autoneg state restored\n",
			bmcr);

		if (module_pinned) {
			module_pinned = false;
			module_put(THIS_MODULE);
		}
	}

out_dev:
	dev_put(ndev);
out_rtnl:
	rtnl_unlock();
out_mutex:
	mutex_unlock(&n8_3_lock);
	return ret;
}

static int n8_3_param_set_enable(const char *value,
				const struct kernel_param *kp)
{
	bool request_enable;
	int ret;

	(void)kp;
	ret = kstrtobool(value, &request_enable);
	if (ret)
		return ret;

	return n8_3_change_loopback(request_enable);
}

static const struct kernel_param_ops n8_3_enable_ops = {
	.set = n8_3_param_set_enable,
	.get = param_get_bool,
};

module_param_cb(enable, &n8_3_enable_ops, &enabled, 0644);
MODULE_PARM_DESC(enable,
		 "Explicitly enable/disable RTL8211F PCS loopback; defaults to disabled");

static int __init panther_n8_3_init(void)
{
	ready = true;
	pr_info("loaded inert; PHY loopback is OFF; write 1 to parameters/enable to activate\n");
	return 0;
}

static void __exit panther_n8_3_exit(void)
{
	int ret;

	ready = false;
	if (!enabled)
		return;

	/* Emergency best-effort cleanup for forced module removal only. */
	module_pinned = false;
	ret = n8_3_change_loopback(false);
	if (ret)
		pr_emerg("forced unload while PHY cleanup failed (%d); hardware state requires attention\n",
			 ret);
}

module_init(panther_n8_3_init);
module_exit(panther_n8_3_exit);

MODULE_AUTHOR("Panther X2 Project A");
MODULE_DESCRIPTION("N8-3 RTL8211F PHY PCS loopback helper using phylib API");
MODULE_LICENSE("GPL");
MODULE_VERSION("1.0");
