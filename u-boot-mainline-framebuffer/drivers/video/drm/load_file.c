/* SPDX-License-Identifier: GPL-2.0+ */
#include <common.h>
#include <malloc.h>
#include <asm/cache.h>
#include "load_file.h"
#include <command.h>
#include <linux/string.h>
#include <fs.h>
#include <gzip.h>
#include <env.h>
#include <bmp_layout.h>

#include "boot_bmp.h"

static int __unload_file(struct file_info_t *file)
{
	if (file) {
		free(file->name);
		free(file->path);
		free(file->file_addr);
		free(file);
		return 0;
	}
	return -1;
}

static int __print_file_info(struct file_info_t *file)
{
	printf("Splash file: %s (from %s, %u bytes at %p)\n",
	       file->name ? file->name : "none",
	       file->path ? file->path : "none",
	       file->file_size, file->file_addr);
	return 0;
}

static struct file_info_t *create_boot_bmp_file(void)
{
	struct file_info_t *file = NULL;
	unsigned long uncomp_len = 1024 * 1024;
	void *uncomp_buf = NULL;
	unsigned long src_len = boot_bmp_gz_len;
	struct bmp_header *hdr = NULL;

	uncomp_buf = memalign(4096, uncomp_len);
	if (!uncomp_buf) {
		pr_err("memalign failed for splash buffer\n");
		return NULL;
	}

	if (gunzip(uncomp_buf, uncomp_len, (unsigned char *)boot_bmp_gz, &src_len) != 0) {
		pr_err("gunzip embedded boot.bmp failed\n");
		free(uncomp_buf);
		return NULL;
	}

	hdr = (struct bmp_header *)uncomp_buf;

	file = malloc(sizeof(struct file_info_t));
	if (!file) {
		pr_err("malloc failed\n");
		free(uncomp_buf);
		return NULL;
	}

	memset(file, 0, sizeof(struct file_info_t));
	file->file_addr = uncomp_buf;
	file->file_size = (hdr->file_size > 0 && hdr->file_size < uncomp_len) ? hdr->file_size : 380934;
	file->name = strdup("boot.bmp");
	file->path = strdup("embedded_fallback");
	file->unload_file = __unload_file;
	file->print_file_info = __print_file_info;

	flush_dcache_range((ulong)file->file_addr,
			   ALIGN((ulong)(file->file_addr + file->file_size),
				 CONFIG_SYS_CACHELINE_SIZE));

	printf("Loaded embedded Banana Pi boot splash (%u bytes)\n", file->file_size);
	return file;
}

struct file_info_t *load_file(char *name, char *part_name)
{
	char cmd[128];
	struct file_info_t *file = NULL;
	int i = 0, p = 0;
	const char *devs[] = { "0:1", "2:1" };
	const char *candidates[4];
	int cand_count = 0;

	if (name && strlen(name) > 0)
		candidates[cand_count++] = name;
	candidates[cand_count++] = "/boot/boot.bmp";
	candidates[cand_count++] = "/boot.bmp";
	candidates[cand_count++] = "bootlogo.bmp";

	for (i = 0; i < (int)ARRAY_SIZE(devs); i++) {
		for (p = 0; p < cand_count; p++) {
			snprintf(cmd, sizeof(cmd), "size mmc %s %s", devs[i], candidates[p]);
			if (run_command(cmd, 0) == 0) {
				ulong size = env_get_hex("filesize", 0);
				if (size > 0 && size < 16 * 1024 * 1024) {
					file = malloc(sizeof(struct file_info_t));
					if (!file)
						break;
					memset(file, 0, sizeof(struct file_info_t));
					file->file_size = size;
					file->file_addr = memalign(4096, size);
					if (!file->file_addr) {
						free(file);
						file = NULL;
						break;
					}
					ulong load_addr = env_get_ulong("loadaddr", 16, 0x50000000);
					snprintf(cmd, sizeof(cmd), "load mmc %s %lx %s",
						devs[i], load_addr, candidates[p]);
					if (run_command(cmd, 0) == 0) {
						memcpy(file->file_addr, (void *)load_addr, size);
						file->name = strdup(candidates[p]);
						file->path = strdup(devs[i]);
						file->unload_file = __unload_file;
						file->print_file_info = __print_file_info;
						flush_dcache_range((ulong)file->file_addr,
							ALIGN((ulong)(file->file_addr + file->file_size),
							CONFIG_SYS_CACHELINE_SIZE));
						printf("Loaded %s from mmc %s (%u bytes)\n", candidates[p], devs[i], file->file_size);
						return file;
					}
					free(file->file_addr);
					free(file);
					file = NULL;
				}
			}
		}
	}

	return create_boot_bmp_file();
}

int write_file(char *name, char *part_name, void *buf_addr, unsigned int buf_size)
{
	return -1;
}
