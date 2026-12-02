# Radxa Cubie A7A Workspace & Build Pipeline

This directory contains all the standalone assets, scripts, configuration, and board-specific device tree files needed to build a bootable image for the **Radxa Cubie A7A** (Allwinner A733 + AXP318 PMIC + Gigabit Ethernet + PowerVR BXM-4-64 GPU + HDMI).

## Directory Layout

- `build.sh`: Main image build, customization, and release tool (uses local `/srv/radxa-a7a/dtb/sun60i-a733-cubie-a7a.dtb`)
- `build-from-base.sh`: Convenience execution wrapper
- `bootloader/`:
  - `bootloader-radxa-cubie.bin`: Universal sector-16 bootloader (SPL + BL31 + U-Boot 2018.07)
  - `bootloader-radxa-cubie-a7a-verified.bin`: Verified working sector-16 raw header (18,178,048 bytes, MD5 \`d81dc9f00b9030f658e95207a82553fb\`)
  - `mainline-uboot/`: Newly compiled native 64-bit Mainline U-Boot 2024.07 + ARM Trusted Firmware (TF-A BL31):
    - \`bl31.bin\` (TF-A BL31 debug monitor for sun60i_a733)
    - \`sunxi-spl.bin\` (SPL eGON header for AArch64)
    - \`u-boot.bin\` (64-bit U-Boot binary)
    - \`u-boot.dtb\` (Mainline U-Boot Device Tree)
    - \`u-boot-sunxi-with-spl.bin\` (Combined SPL + U-Boot)
    - \`u-boot-sunxi-with-spl.fit.fit\` (Flat Image Tree containing BL31 + U-Boot + DTB)
    - \`radxa-cubie-a7a-mainline-uboot-64bit.tar.gz\` (Full archive package)
    - \`SHA256SUMS\` (Integrity checksums)
- `dtb/`:
  - `sun60i-a733-cubie-a7a.dtb`: Verified working Device Tree blob (MD5 \`9b47a743e84989576d1f681bfefc12b1\`) with AXP318 PMIC, RTL8211F Gigabit Ethernet, and HDMI
  - `sun60i-a733-cubie-a7a.dts`: Decompiled / flat source Device Tree for dtc
  - `sun60i-a733-radxa-a7a.dts`: Mainline U-Boot source Device Tree
  - `sun60i-a733-radxa-a7a.dtb`: Mainline U-Boot compiled Device Tree
- `config/`: U-Boot splash logo, framebuffer console logo, radxaEnv.txt, systemd overrides
- `drivers/`: Out-of-tree kernel modules (DWMAC ethernet, AIC8800 Wi-Fi/BT)
- `firmware/`: Hardware firmware blobs (AIC8800D80 Wi-Fi 6 / BT 5.2)
- `scripts/`: Bring-up services and repair utilities
- `schematics/`: Official Radxa Cubie A7A v1.10 schematics
- `output/`: Generated images and bootloader binaries

## How to Build

Run `build.sh` with the target release version:

```bash
cd /srv/radxa-a7a
./build.sh 1.1.5-beta
```

To automatically create and publish a GitHub release:

```bash
./build.sh 1.1.5-beta --upload
```
