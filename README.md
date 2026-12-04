# Allwinner A733 (`sun60iw2`) Linux 6.18 Kernel, Mainline U-Boot & Image Builder

Unified source tree and GitHub Actions CI builder for Allwinner A733 boards running **Linux 6.18.64 (`sun60iw2`)** with our custom **mainline U-Boot 2026.01-rc1 HDMI framebuffer bootloader** (`u-boot-mainline-framebuffer/`).

> [!WARNING]
> ## Warranty & Liability Disclaimer
>
> **THE SOFTWARE, BOOTLOADERS, KERNEL BUILDS, DEVICE TREES, AND DISK IMAGES IN THIS REPOSITORY ARE PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED**, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE, AND NON-INFRINGEMENT.
>
> These builds are experimental and actively developed for Allwinner A733 hardware. **Flashing bootloaders, kernels, or images carries inherent risk** (including boot failure, hardware damage, or data loss). **Use entirely at your own risk** — always back up your data before flashing. In no event shall the authors or contributors be liable for any claim, damages, or other liability arising from the use of these files.

## Supported Boards

| Board | Bootloader | Display Status | Wi-Fi / Storage | Latest Release |
|---|---|---|---|---|
| **Radxa Cubie A7A** | Mainline U-Boot (`radxa-cubie-a7a_defconfig`) | Native HDMI (`boot.bmp` splash, `/dev/fb0`, Plymouth spinner, `tty1` autologin, quiet `tty2` console) | `AIC8800D80` USB (`sunxi-ehci` rebind), `25 MHz` MMC fix | [`radxa-cubie-a7a-v1.0.0-final`](https://github.com/jonas5/Allwinner-A733-kernel/releases/tag/radxa-cubie-a7a-v1.0.0-final) |
| **Radxa Cubie A7S** | Mainline U-Boot (`radxa-cubie-a7s_defconfig`) | Type-C DP Alt Mode (`lane_invert = <0 0 0 0>`, `combo0_get_phys_lane()` reverse fix, `TCON4` scanout verified; passive USB-C→DP cable test pending) | `AIC8800D80` USB (`sunxi-ehci` rebind), `25 MHz` MMC fix | [GitHub Releases](https://github.com/jonas5/Allwinner-A733-kernel/releases) |
| **Banana Pi BPI-M8** | Mainline U-Boot (`u-boot-mainline-framebuffer`) | Native HDMI (`boot.bmp` splash, Plymouth framebuffer spinner, `tty2`/`tty1` split) | `AIC8800` Wi-Fi, SD/eMMC | [GitHub Releases](https://github.com/jonas5/Allwinner-A733-kernel/releases) |

> **Note:** **Orange Pi 4 Pro** support will be integrated later once the mainline bootloader and display pipeline work for the three boards above is finalized.

---

## Repository Layout

- **`a733-allwinner-kernel/`** — Custom Linux `6.18.64-sun60iw2` BSP driver overrides (`bsp/drivers/drm/`, `bsp/drivers/phy/`) and kernel defconfig (`config/a733_linux6.18_defconfig`).
- **`u-boot-mainline-framebuffer/`** — Custom U-Boot `2026.01-rc1` source tree with `sunxi-drm` HDMI splash / framebuffer support and board defconfigs (`radxa-cubie-a7a_defconfig`, `radxa-cubie-a7s_defconfig`).
- **`boards/`** — Per-board DTBs, boot logos (`boot.bmp`, `logo.bmp`), MOTD headers, TF-A `bl31.bin`, and image customization scripts:
  - `boards/radxa-a7a/` (`build-a7a-v1.0.0-final.sh`)
  - `boards/radxa-a7s/` (`build-v1843.sh` / `aic8800-start.sh`)
  - `boards/bananapi-m8/` (`build-bpi-m8-v1.5.1-clean.sh`)
- **`drivers/extra/dp/`** — Reference 6.6 BSP DisplayPort driver sources (retained for Type-C DP Alt Mode cross-checking).
- **`.github/workflows/build-a733-image.yml`** — Multi-board / multi-distro GitHub Actions CI workflow.

---

## Key Fixes Included

- **DRM `/dev/fb0` Emulation (`sunxi_drm_drv.c`)**: Added `DRM_FBDEV_DMA_DRIVER_OPS` and `drm_client_setup()` so `/dev/fb0` and `fbcon` initialize reliably even if HDMI HPD is not asserted at probe time.
- **Plymouth Boot Splash & Clean Console Split**: `console=ttyS0,115200 console=tty2 loglevel=0 quiet vt.global_cursor_default=0` keeps `tty1` silent during boot while `plymouth-bootsplash.service` renders the animated framebuffer spinner until `getty@tty1` hands off cleanly.
- **USB 2.0 `sunxi-ehci` Enumeration (`AIC8800D80`)**: Rebinds `4101000.ehci0-controller` and `4200000.ehci1-controller` on boot (`aic8800-start.sh`) to recover from early `-110` (`-ETIMEDOUT`) probe races, bringing up `a69c:8d81` (`wlan0`).
- **SD Card I/O Stability**: Clamps `mmc@4020000` `max-frequency` to `25000000` (25 MHz) and strips conflicting `sd-uhs-*` / `vqmmc-supply` nodes on Radxa boards to prevent SD timeouts/reboots under heavy `apt` writes.
- **Type-C DP Alt Mode (`radxa-cubie-a7s`)**: Sets `lane_invert = <0 0 0 0>`, enables all 4 ComboPHY lanes, and fixes `combo0_get_phys_lane()` for `TYPEC_ORIENTATION_REVERSE`.

---

## Building from Source / GitHub CI

### Option 1: GitHub Actions CI
Run **Actions → Build A733 Allwinner Image (Multi-Board / Multi-Distro)** (`workflow_dispatch`) and select:
- **Board**: `radxa-a7a`, `radxa-a7s`, or `bananapi-m8`
- **Release**: `noble`, `trixie`, or `bookworm`
- **Flavour**: `minimal`, `server`, or `desktop-xfce`

### Option 2: Compile U-Boot Mainline Framebuffer Locally
```bash
cd u-boot-mainline-framebuffer
make ARCH=arm CROSS_COMPILE=aarch64-linux-gnu- radxa-cubie-a7a_defconfig
make ARCH=arm CROSS_COMPILE=aarch64-linux-gnu- BL31=../boards/radxa-a7a/bootloader/mainline-uboot/bl31.bin -j$(nproc)
```

### Option 3: Compile Linux 6.18 Kernel Locally
```bash
# Copy a733-allwinner-kernel/bsp/drivers/* and config/a733_linux6.18_defconfig into your linux-6.18.y tree
export BSP_TOP="$(pwd)/bsp/"
export ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- LOCALVERSION=""
make -j$(nproc) Image
```

---

## Support

<a href="https://buymeacoffee.com/jonas5" target="_blank"><img src="https://cdn.buymeacoffee.com/buttons/v2/default-yellow.png" alt="Buy Me A Coffee" height="46" style="height: 46px !important;"></a>
