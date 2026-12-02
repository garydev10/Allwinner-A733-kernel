#ifndef __SYS_CONFIG_H
#define __SYS_CONFIG_H

#include <linux/types.h>

typedef struct {
    char  gpio_name[32];
    int port;
    int port_num;
    int mul_sel;
    int pull;
    int drv_level;
    int data;
} user_gpio_set_t;

static inline ulong sunxi_gpio_request(user_gpio_set_t *gpio_list, unsigned int group_count_max) { return 0; }
static inline int fdt_get_one_gpio_by_offset(int node_offset, const char *prop_name, user_gpio_set_t *gpio_list) { return -1; }
static inline int gpio_write_one_pin_value(ulong p_handler, int value, const char *gpio_name) { return 0; }

#endif
