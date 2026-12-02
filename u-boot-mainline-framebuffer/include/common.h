#ifndef _COMPAT_COMMON_H
#define _COMPAT_COMMON_H

#include <display_options.h>
#include <config.h>
#include <linux/types.h>
#include <linux/string.h>
#include <linux/kernel.h>
#include <linux/printk.h>
#include <linux/delay.h>
#include <linux/bitops.h>
#include <linux/bug.h>
#include <linux/errno.h>
#include <log.h>
#include <stdio.h>
#include <memalign.h>
#include <command.h>
#include <asm/io.h>
#include <asm/cache.h>
#include <time.h>

#ifndef WARN_ON
#define WARN_ON(x) ({ int __ret = !!(x); if (__ret) { printf(WARN: %sn, #x); } __ret; })
#endif
#ifndef WARN_ON_ONCE
#define WARN_ON_ONCE(x) WARN_ON(x)
#endif

typedef void (interrupt_handler_t)(void *);

#endif
#ifndef get_timer_masked
#define get_timer_masked() get_timer(0)
#endif
#ifndef __wrn
#define __wrn(fmt, ...) printf(WARN:  fmt, ##__VA_ARGS__)
#endif
#include <env.h>
#ifndef ofnode_is_available
#define ofnode_is_available(node) ofnode_is_enabled(node)
#endif
#ifndef dev_get_uclass_platdata
#define dev_get_uclass_platdata(dev) dev_get_uclass_plat(dev)
#endif
#ifndef video_uc_platdata
#define video_uc_platdata video_uc_plat
#endif
#ifndef DM_GET_DRIVER
#define DM_GET_DRIVER(name) DM_DRIVER_GET(name)
#endif
#ifndef cmd_tbl_s
#define cmd_tbl_s cmd_tbl
#endif
#ifndef DISPLAY_FLAGS_SYNC_POSEDGE
#define DISPLAY_FLAGS_SYNC_POSEDGE 0
#define DISPLAY_FLAGS_SYNC_NEGEDGE 0
#endif
#include <bmp_layout.h>
#ifndef get_hosc
#define get_hosc() 24000000
#endif
#ifndef devm_kzalloc
#define devm_kzalloc(dev, size, flags) calloc(1, size)
#endif
#include <irq_func.h>
#ifndef irq_enable
#define irq_enable(irq) do {} while (0)
#endif
#ifndef of_periph_clk_config_setup
#define of_periph_clk_config_setup(x) do {} while (0)
#endif
