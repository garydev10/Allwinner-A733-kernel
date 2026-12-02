# Radxa Cubie A7S Image Generation Project

This directory contains all the standalone assets, scripts, configuration, and board-specific device tree files needed to build a bootable Ubuntu Noble image for the **Radxa Cubie A7S** (Allwinner A733 + AXP318 / AXP8191 PMIC + AIC8800 Wi-Fi 6/BT + MAE0621A GbE).

## Directory Layout

- `build.sh`: Main image build, customization, and release tool
- `bootloader/bootloader-radxa-cubie.bin`: Universal sector-16 bootloader
- `dtb/sun60i-a733-cubie-a7s.dtb`: Compiled Device Tree blob with Type-C DP & AUX DC-bias
- `dtb/sun60i-a733-cubie-a7s.dts`: Source Device Tree
- `drivers/`: AIC8800 USB Wi-Fi 6 and Bluetooth kernel drivers
- `firmware/aic8800D80/`: Wi-Fi 6 firmware binaries and calibration tables
- `config/`: MOTD banner, splash screens, radxaEnv.txt, systemd overrides
- `scripts/aic8800-bringup.sh`: Wi-Fi / Bluetooth initialization script
- `scripts/u-boot_partition_fix.sh`: Partition and bootloader writer
- `schematics/radxa_cubie_a7s_schematic_v1.10.pdf`: Official hardware schematic v1.10
- `output/`: Generated .img, .img.xz, and .sha256 files

## How to Build

Run `build.sh` with the target release version:

```bash
cd /srv/radxa-a7s
./build.sh 1.1.7-beta
```

To automatically create and publish a GitHub release:

```bash
./build.sh 1.1.7-beta --upload
```
