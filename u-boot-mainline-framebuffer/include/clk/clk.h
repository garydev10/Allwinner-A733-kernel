#ifndef _CLK_CLK_H_
#define _CLK_CLK_H_
#include <clk.h>
#include <malloc.h>

static inline struct clk *aw_clk_get_by_name(struct udevice *dev, const char *id)
{
    struct clk *c = (struct clk *)calloc(1, sizeof(*c));
    if (!c) return NULL;
    if (clk_get_by_name(dev, id, c) == 0)
        return c;
    free(c);
    return NULL;
}
#define clk_get_by_name(dev, id) aw_clk_get_by_name(dev, id)
#ifndef clk_prepare_enable
#define clk_prepare_enable(clk) (clk ? clk_enable(clk) : 0)
#endif

#endif
