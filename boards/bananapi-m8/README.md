# Banana Pi BPI-M8 Image Generation Project

This directory contains all the standalone assets, scripts, configuration, and board-specific device tree files needed to build a bootable Ubuntu Noble image for the **Banana Pi BPI-M8** (Allwinner A733 + AXP318 PMIC + Gigabit Ethernet + PowerVR BXM-4-64 GPU + HDMI).

## Directory Layout

- `build.sh`: Main image build, customization, and release tool
- `build-from-base.sh`: Convenience execution wrapper
- `bootloader/bootloader-bananapi-m8.bin`: Dedicated sector-16 bootloader (SPL + BL31 + U-Boot)
- `dtb/sun60i-a733-bananapi-m8.dtb`: Compiled Device Tree blob with AXP318, GbE, and HDMI
- `dtb/sun60i-a733-bananapi-m8.dts`: Source Device Tree for Banana Pi BPI-M8
- `config/`: U-Boot splash logo, framebuffer console logo, bootsplash, switch-to-tty2 service
- `scripts/u-boot_partition_fix.sh`: Partition table repair and sector-16 bootloader flasher
- `scripts/update-bananapi-branding.sh`: User setup (bananapi/bananapi), MOTD banner, and OS release strings
- `output/`: Target directory for generated .img, .img.xz, and .sha256 files

## How to Build

Run `build.sh` with the target release version:

```bash
cd /srv/banana-pi-m8
./build.sh 1.0.2-beta
```

To automatically create and publish a GitHub release:

```bash
./build.sh 1.0.2-beta --upload
```

### Build Pipeline Steps:
1. Validates base image (`/srv/storage/full_18.img`) ext4 filesystem integrity.
2. Clones base image to target working image.
3. Flashes sector-16 dedicated Banana Pi bootloader (`bootloader-bananapi-m8.bin`).
4. Installs `sun60i-a733-bananapi-m8.dtb` into `/boot` and `/boot/dtb/allwinner/`.
5. Configures bootloader environment files (`bananapiEnv.txt`, `boot.scr`) for BPI-M8 DTB.
6. Sets up `bananapi` user, MOTD header banner, and system identity.
7. Configures Netplan for automatic DHCP on `end0`.
8. Configures VT2 autologin console overrides on `tty1`, `tty2`, and serial `ttyS0`.
9. Validates ext4 filesystem integrity with `e2fsck -fy`.
10. Compresses with multithreaded `xz -T0 -3` and calculates SHA256 checksum in `output/`.
