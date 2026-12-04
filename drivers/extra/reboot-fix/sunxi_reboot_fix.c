#include <linux/module.h>
#include <linux/kernel.h>
#include <linux/reboot.h>
#include <linux/io.h>
#include <linux/delay.h>

#define SUNXI_WDT_BASE 0x02050000

/* sun55i (Allwinner A733 / sun60iw2) Watchdog Registers */
#define SUN55I_WDT_CTRL       0x0C
#define SUN55I_WDT_CFG        0x10
#define SUN55I_WDT_MODE       0x14
#define SUN55I_WDT_KEY        0x16aa0000
#define SUN55I_RESET_VAL      0x01
#define SUN55I_RESET_MASK     0x03

#define WDT_CTRL_RELOAD       ((1 << 0) | (0x0a57 << 1))
#define WDT_MODE_EN           (1 << 0)

static void __iomem *wdt_base;

static int sunxi_reboot_handler(struct notifier_block *nb, unsigned long action, void *data)
{
    u32 val;
    int i;

    pr_emerg("sunxi_reboot_fix: Triggering A733 hardware watchdog reset (priority 255)...\n");
    if (!wdt_base)
        wdt_base = ioremap(SUNXI_WDT_BASE, 0x40);
    if (!wdt_base)
        return NOTIFY_DONE;

    /* 1. Set whole system reset mode in WDT_CFG with security key */
    val = readl(wdt_base + SUN55I_WDT_CFG);
    val &= ~SUN55I_RESET_MASK;
    val |= SUN55I_RESET_VAL | SUN55I_WDT_KEY;
    writel(val, wdt_base + SUN55I_WDT_CFG);

    /* 2. Set shortest timeout (0.5s = interval 0 in bits 7:4) and enable watchdog */
    val = readl(wdt_base + SUN55I_WDT_MODE);
    val &= ~(0x0F << 4);
    val |= WDT_MODE_EN | SUN55I_WDT_KEY;
    writel(val, wdt_base + SUN55I_WDT_MODE);

    /* 3. Trigger watchdog counter start / reload in WDT_CTRL */
    writel(WDT_CTRL_RELOAD, wdt_base + SUN55I_WDT_CTRL);

    /* Wait for hardware watchdog reset to trigger (0.5s).
     * Do NOT hang indefinitely if watchdog fails; let secondary handlers execute.
     */
    for (i = 0; i < 150; i++) {
        mdelay(10);
        val = readl(wdt_base + SUN55I_WDT_MODE);
        val |= WDT_MODE_EN | SUN55I_WDT_KEY;
        writel(val, wdt_base + SUN55I_WDT_MODE);
    }

    pr_emerg("sunxi_reboot_fix: Watchdog reset timed out, passing to next restart handler...\n");
    return NOTIFY_DONE;
}

static struct notifier_block sunxi_reboot_nb = {
    .notifier_call = sunxi_reboot_handler,
    .priority = 255,  /* Preempts PSCI (129) */
};

static int __init sunxi_reboot_fix_init(void)
{
    wdt_base = ioremap(SUNXI_WDT_BASE, 0x40);
    register_restart_handler(&sunxi_reboot_nb);
    pr_info("sunxi_reboot_fix: Registered A733 hardware watchdog restart handler (priority 255)\n");
    return 0;
}

static void __exit sunxi_reboot_fix_exit(void)
{
    unregister_restart_handler(&sunxi_reboot_nb);
    if (wdt_base)
        iounmap(wdt_base);
}

module_init(sunxi_reboot_fix_init);
module_exit(sunxi_reboot_fix_exit);
MODULE_LICENSE("GPL");
MODULE_DESCRIPTION("Allwinner A733 Hardware Watchdog Reboot Fix");
