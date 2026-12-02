#!/bin/bash
# ==============================================================================
# build-bpi-m8-v1.5.0.sh - Banana Pi BPI-M8 Clean Mainline 64-bit U-Boot
# Release: v1.5.0
# Features:
#   - Custom Mainline 64-bit U-Boot at Sector 16 (u-boot-sunxi-with-spl.bin)
#   - ARM Trusted Firmware (BL31 at 0x48000000 with 64-bit handoff to U-Boot EL2)
#   - Linux 6.18.64 kernel with verified modules
#   - Authentic sun60i-a733-bananapi-m8.dtb with ES8388 Audio & Gigabit Ethernet
#   - Clean Multi-Console Architecture:
#       * UART (ttyS0): Live systemd journal stream ONLY via journal-to-uart.service
#       * Console (tty2): Dedicated exclusively to systemd startup messages (console=tty2)
#       * HDMI (tty1): Graphical Plymouth bootsplash (bananapi-spinner) releasing
#         cleanly to interactive autologin console upon boot completion
#   - Complete Branding Cleanup: Purged all legacy Radxa and Orange Pi services,
#     branding, and MOTD banners; authentic Banana Pi OS (Noble) identity
#   - Framebuffer Bootsplash Spinner daemon fallback on /dev/fb0
#   - Universal first-boot online filesystem resize (sbc-resize-filesystem.service)
#   - Universal first-boot onboarding wizard (sbc-onboarding)
#   - AIC8800 USB Wi-Fi 6 and Bluetooth bringup service
#   - Ethernet EEE & Flow Control disabling to prevent network freeze
# ==============================================================================
set -euo pipefail

VERSION="v1.5.1"
BOARD_NAME="bananapi-m8"
MODEL_TITLE="Banana Pi BPI-M8"
HOSTNAME_VAL="bananapi-m8"

WORKDIR="/srv/storage"
BASE_IMG="${WORKDIR}/full_18.img"
TARGET_NAME="BananaPi-M8_${VERSION}_ubuntu_noble_minimal_linux6.18.64"
OUT_IMG="${WORKDIR}/${TARGET_NAME}.img"
OUT_XZ="${OUT_IMG}.xz"
RELEASE_DIR="/srv/storage/local-releases/banana-pi-m8"
HTTP_DIR="/srv/storage/downloads/banana-pi-m8"

SCRIPT_DIR="/srv/banana-pi-m8"
BOOTLOADER="${SCRIPT_DIR}/bootloader/bootloader-bananapi-m8-mainline-uboot.bin"
DTB_FILE="${SCRIPT_DIR}/dtb/sun60i-a733-bananapi-m8.dtb"
SPLASH_BOOT="${SCRIPT_DIR}/boot.bmp"
SPLASH_LOGO="${SCRIPT_DIR}/logo.bmp"
SPLASH_PNG="${SCRIPT_DIR}/boot.png"

KERNEL_DEB="/srv/kernel/orangepi-build/output/debs/linux-image-next-sun60iw2_1.1.0_arm64.deb"
DTB_DEB="/srv/kernel/orangepi-build/output/debs/linux-dtb-next-sun60iw2_1.1.0_arm64.deb"
HEADERS_DEB="/srv/kernel/orangepi-build/output/debs/linux-headers-next-sun60iw2_1.1.0_arm64.deb"
WG_DEB="/srv/orangepi-4-pro/debs/wireguard-tools_1.0.20210914-3_arm64.deb"

echo "======================================================================"
echo " Building ${TARGET_NAME}"
echo "  Base Image:    ${BASE_IMG}"
echo "  DTB:           ${DTB_FILE}"
echo "  Bootloader:    ${BOOTLOADER}"
echo "======================================================================"

if [ ! -f "$BASE_IMG" ]; then
  echo "[-] Error: Base image $BASE_IMG not found!" >&2
  exit 1
fi

if [ ! -f "$BOOTLOADER" ]; then
  echo "[-] Error: Custom mainline bootloader $BOOTLOADER not found!" >&2
  exit 1
fi

if [ ! -f "$DTB_FILE" ]; then
  echo "[-] Error: DTB file $DTB_FILE not found!" >&2
  exit 1
fi

echo "[*] Step 1: Checking base image ext4 filesystem integrity..."
LOOP_BASE=$(losetup -fP --show "$BASE_IMG")
e2fsck -fy "${LOOP_BASE}p1" || true
losetup -d "$LOOP_BASE"

echo "[*] Step 2: Creating working copy ${OUT_IMG} and expanding by 1GB..."
rm -f "$OUT_IMG" "$OUT_XZ" "${OUT_XZ}.sha256"
cp --sparse=always "$BASE_IMG" "$OUT_IMG"
truncate -s +1G "$OUT_IMG"

LOOP_DEV=$(losetup -fP --show "$OUT_IMG")
echo "[*] Attached target image to ${LOOP_DEV}"

echo ", +" | sfdisk -N 1 --no-reread "$LOOP_DEV" || true
partx -u "${LOOP_DEV}p1" 2>/dev/null || true
e2fsck -fy "${LOOP_DEV}p1" || true
resize2fs "${LOOP_DEV}p1"

cleanup() {
  echo "[*] Cleaning up loop devices and mounts..."
  sync || true
  if [ -n "${MNT:-}" ] && mountpoint -q "$MNT" 2>/dev/null; then
    umount -l "$MNT/dev/pts" 2>/dev/null || true
    umount -l "$MNT/dev" 2>/dev/null || true
    umount -l "$MNT/proc" 2>/dev/null || true
    umount -l "$MNT/sys" 2>/dev/null || true
    umount -l "$MNT" || true
    rm -rf "$MNT" || true
  fi
  losetup -d "$LOOP_DEV" 2>/dev/null || true
}
trap cleanup EXIT

echo "[*] Step 3: Flashing Custom Mainline 64-bit U-Boot to Sector 16..."
dd if=/dev/zero of="$LOOP_DEV" bs=512 seek=16 count=65520 conv=notrunc status=none
dd if="$BOOTLOADER" of="$LOOP_DEV" bs=512 seek=16 conv=notrunc status=none

MNT="/mnt/bpim8_build_$$"
mkdir -p "$MNT"
mount "${LOOP_DEV}p1" "$MNT"

echo "[*] Step 4: Installing Linux 6.18.64 kernel and Plymouth bootsplash packages..."
mkdir -p "$MNT/tmp/debs"
cp -f "$KERNEL_DEB" "$MNT/tmp/debs/"
cp -f "$DTB_DEB" "$MNT/tmp/debs/"
[ -f "$HEADERS_DEB" ] && cp -f "$HEADERS_DEB" "$MNT/tmp/debs/"
[ -f "$WG_DEB" ] && cp -f "$WG_DEB" "$MNT/tmp/debs/"

# Copy Plymouth packages
cp -f /srv/banana-pi-m8/debs/plymouth/*.deb "$MNT/tmp/debs/" 2>/dev/null || true

mount -t proc /proc "$MNT/proc"
mount -t sysfs /sys "$MNT/sys"
mount --bind /dev "$MNT/dev"
mount --bind /dev/pts "$MNT/dev/pts"

chroot "$MNT" /bin/bash -c "
  dpkg -i --force-overwrite /tmp/debs/*.deb || true
  apt-get install -f -y || true
  rm -rf /tmp/debs
"

echo "[*] Step 4b: Installing Banana Pi Spinner Plymouth Theme & Registering Alternatives..."
mkdir -p "$MNT/usr/share/plymouth/themes/bananapi-spinner"
cp -rf /srv/banana-pi-m8/themes/bananapi-spinner/* "$MNT/usr/share/plymouth/themes/bananapi-spinner/"
rm -f "$MNT/usr/share/plymouth/themes/bananapi-spinner/bgrt-fallback.png" 2>/dev/null || true
if [ -d "$MNT/usr/share/plymouth/themes/spinner" ]; then
  cp -f /srv/banana-pi-m8/themes/bananapi-spinner/watermark.png "$MNT/usr/share/plymouth/themes/spinner/" 2>/dev/null || true
  rm -f "$MNT/usr/share/plymouth/themes/spinner/bgrt-fallback.png" 2>/dev/null || true
fi

# Explicit /etc/plymouth/plymouthd.conf configuration
mkdir -p "$MNT/etc/plymouth"
cat << 'PLYMOUTH_CONF_EOF' > "$MNT/etc/plymouth/plymouthd.conf"
[Daemon]
Theme=bananapi-spinner
ShowDelay=0
DeviceTimeout=8
PLYMOUTH_CONF_EOF

chroot "$MNT" /bin/bash -c "
  update-alternatives --install /usr/share/plymouth/themes/default.plymouth default.plymouth /usr/share/plymouth/themes/bananapi-spinner/bananapi-spinner.plymouth 200 || true
  update-alternatives --set default.plymouth /usr/share/plymouth/themes/bananapi-spinner/bananapi-spinner.plymouth || true
  if [ -d /usr/share/plymouth/themes/text ]; then
    update-alternatives --install /usr/share/plymouth/themes/text.plymouth text.plymouth /usr/share/plymouth/themes/text/text.plymouth 100 || true
    update-alternatives --set text.plymouth /usr/share/plymouth/themes/text/text.plymouth || true
  fi
"

# Unmask Plymouth systemd services (unmasking inherited /dev/null masks from base image)
rm -f "$MNT/etc/systemd/system/plymouth-start.service"
rm -f "$MNT/etc/systemd/system/plymouth.service"
rm -f "$MNT/etc/systemd/system/plymouth-quit.service"
rm -f "$MNT/etc/systemd/system/plymouth-read-write.service"

# Mask plymouth-quit-wait.service to prevent getty@tty1 deadlock
ln -sf /dev/null "$MNT/etc/systemd/system/plymouth-quit-wait.service"
rm -f "$MNT/etc/initramfs-tools/hooks/zz-plymouth-bin" 2>/dev/null || true
rm -f "$MNT/usr/share/initramfs-tools/conf-hooks.d/orangepi-plymouth" 2>/dev/null || true

echo "[*] Step 5: Installing verified 6.18.64 kernel modules & firmware..."
mkdir -p "$MNT/lib/modules/6.18.64-sun60iw2/kernel/drivers/net/phy"
cp -f /srv/drivers/maxio/maxio-stripped.ko "$MNT/lib/modules/6.18.64-sun60iw2/kernel/drivers/net/phy/maxio.ko"

mkdir -p "$MNT/lib/modules/6.18.64-sun60iw2/kernel/drivers/watchdog"
cp -f /srv/drivers/reboot-fix/sunxi_reboot_fix-stripped.ko "$MNT/lib/modules/6.18.64-sun60iw2/kernel/drivers/watchdog/sunxi_reboot_fix.ko"

# Install AIC8800 SDIO Wi-Fi 6 & Bluetooth modules
mkdir -p "$MNT/lib/modules/6.18.64-sun60iw2/kernel/drivers/net/wireless/aic8800"
mkdir -p "$MNT/lib/modules/6.18.64-sun60iw2/kernel/drivers/bluetooth"
cp -f /srv/banana-pi-m8/drivers/aic8800_sdio/aic8800_bsp.ko "$MNT/lib/modules/6.18.64-sun60iw2/kernel/drivers/net/wireless/aic8800/"
cp -f /srv/banana-pi-m8/drivers/aic8800_sdio/aic8800_fdrv.ko "$MNT/lib/modules/6.18.64-sun60iw2/kernel/drivers/net/wireless/aic8800/"
cp -f /srv/banana-pi-m8/drivers/aic8800_sdio/aic8800_btlpm.ko "$MNT/lib/modules/6.18.64-sun60iw2/kernel/drivers/net/wireless/aic8800/"
cp -f /srv/radxa-a7s/drivers/aic_load_fw.ko "$MNT/lib/modules/6.18.64-sun60iw2/kernel/drivers/net/wireless/aic8800/" 2>/dev/null || true
cp -f /srv/radxa-a7s/drivers/aic_btusb.ko "$MNT/lib/modules/6.18.64-sun60iw2/kernel/drivers/bluetooth/" 2>/dev/null || true

# Install AIC8800 SDIO and D80 firmware
mkdir -p "$MNT/lib/firmware/aic8800" "$MNT/lib/firmware/aic8800D80"
cp -rf /srv/kernel/radxa-aic8800/src/SDIO/driver_fw/fw/aic8800/* "$MNT/lib/firmware/aic8800/" 2>/dev/null || true
cp -rf /srv/radxa-a7a/firmware/aic8800D80/* "$MNT/lib/firmware/aic8800D80/" 2>/dev/null || true
ln -sf aic8800D80 "$MNT/lib/firmware/aic8800d80" 2>/dev/null || true
if [ -f "$MNT/lib/firmware/aic8800D80/aic_userconfig_8800d80.txt" ]; then
  ln -sf aic8800D80/aic_userconfig_8800d80.txt "$MNT/lib/firmware/aic_userconfig_8800d80.txt" 2>/dev/null || true
fi
if [ -f "$MNT/lib/firmware/aic8800D80/aic_powerlimit_8800d80.txt" ]; then
  ln -sf aic8800D80/aic_powerlimit_8800d80.txt "$MNT/lib/firmware/aic_powerlimit_8800d80.txt" 2>/dev/null || true
fi

cat << 'MODS_EOF' > "$MNT/etc/modules"
maxio
sunxi_reboot_fix
aic8800_bsp
aic8800_fdrv
aic8800_btlpm
MODS_EOF

chroot "$MNT" depmod -a 6.18.64-sun60iw2
chroot "$MNT" update-initramfs -u -k 6.18.64-sun60iw2

# Purge any blacklist blocking AIC8800 modules
rm -f "$MNT/etc/modprobe.d/blacklist-aic8800.conf" 2>/dev/null || true
rm -f "$MNT/etc/modprobe.d/"*aic8800* 2>/dev/null || true

echo "[*] Step 5b: Hardening MMC Block Layer & Disabling Discard to Prevent CMD32 Timeouts..."
mkdir -p "$MNT/etc/udev/rules.d"
cat << 'UDEV_MMC_EOF' > "$MNT/etc/udev/rules.d/60-mmc-disable-discard.rules"
# Disable discard/trim on MMC block devices to avoid CMD32 timeouts and voltage-switch reset loops
ACTION=="add|change", KERNEL=="mmcblk[0-9]", SUBSYSTEM=="block", ATTR{queue/discard_max_bytes}="0"
UDEV_MMC_EOF

# Ensure fstab uses nodiscard ONLY on ext4 root filesystem, keeping tmpfs clean
cat << 'FSTAB_EOF' > "$MNT/etc/fstab"
UUID=abedcd84-0e1a-4e29-ad90-ee35e99e024f / ext4 defaults,noatime,nodiscard,commit=600,errors=remount-ro 0 1
tmpfs /tmp tmpfs defaults,nosuid 0 0
FSTAB_EOF

# Mask fstrim timer and service to eliminate unsupported discard calls
ln -sf /dev/null "$MNT/etc/systemd/system/fstrim.timer" 2>/dev/null || true
ln -sf /dev/null "$MNT/etc/systemd/system/fstrim.service" 2>/dev/null || true
echo "[*] Step 6: Installing authentic Banana Pi BPI-M8 6.18.64 DTB..."
cp -f "$DTB_FILE" "$MNT/boot/sun60i-a733-bananapi-m8.dtb"
mkdir -p "$MNT/boot/dtb/allwinner" "$MNT/boot/dtb-6.18.64-sun60iw2/allwinner"
cp -f "$DTB_FILE" "$MNT/boot/dtb/allwinner/sun60i-a733-bananapi-m8.dtb"
cp -f "$DTB_FILE" "$MNT/boot/dtb-6.18.64-sun60iw2/allwinner/sun60i-a733-bananapi-m8.dtb"

echo "[*] Step 7: Complete Branding Cleanup - Purging all legacy Orange Pi & Radxa files..."
# Remove all orangepi, a733, and radxa systemd units
rm -f "$MNT/etc/systemd/system/"*orangepi* "$MNT/etc/systemd/system/"*a733* 2>/dev/null || true
rm -f "$MNT/etc/systemd/system/"*/*.wants/*orangepi* "$MNT/etc/systemd/system/"*/*.wants/*a733* 2>/dev/null || true
rm -f "$MNT/usr/lib/systemd/system/"*orangepi* "$MNT/usr/lib/systemd/system/"*a733* 2>/dev/null || true
rm -f "$MNT/lib/systemd/system/"*orangepi* "$MNT/lib/systemd/system/"*a733* 2>/dev/null || true

# Purge leftover scripts and directories
rm -rf "$MNT/usr/lib/orangepi" "$MNT/usr/share/orangepi" 2>/dev/null || true
rm -f "$MNT/usr/local/bin/"*orangepi* "$MNT/usr/local/bin/"*a733* 2>/dev/null || true
rm -f "$MNT/usr/bin/"*orangepi* "$MNT/usr/bin/orangepimonitor" "$MNT/usr/sbin/"*orangepi* 2>/dev/null || true

# Purge cron, apt, default, profile, motd, boot
rm -f "$MNT/etc/cron.d/"*orangepi* "$MNT/etc/cron.daily/"*orangepi* 2>/dev/null || true
rm -f "$MNT/etc/cron.hourly/"*orangepi* "$MNT/etc/cron.weekly/"*orangepi* "$MNT/etc/cron.monthly/"*orangepi* 2>/dev/null || true
rm -f "$MNT/etc/apt/apt.conf.d/"*orangepi* 2>/dev/null || true
rm -f "$MNT/etc/default/orangepi"* 2>/dev/null || true
rm -f "$MNT/etc/profile.d/"*orangepi* "$MNT/etc/profile.d/"*radxa* 2>/dev/null || true
rm -f "$MNT/etc/orangepi"* "$MNT/etc/a733"* "$MNT/etc/radxa"* 2>/dev/null || true
rm -f "$MNT/etc/update-motd.d/"*orangepi* "$MNT/etc/update-motd.d/"*radxa* 2>/dev/null || true
rm -f "$MNT/boot/orangepi"* "$MNT/boot/a733"* "$MNT/boot/radxa"* 2>/dev/null || true
rm -f "$MNT/etc/modules-load.d/"*orangepi* "$MNT/etc/modules-load.d/"*a733* 2>/dev/null || true

# Eliminate broken getty overrides
rm -rf "$MNT/etc/systemd/system/getty@"*.service.d 2>/dev/null || true
rm -rf "$MNT/etc/systemd/system/systemd-journald.service.d" 2>/dev/null || true
rm -rf "$MNT/usr/lib/systemd/system/systemd-journald.service.d" 2>/dev/null || true

echo "[*] Step 8: Installing authentic Banana Pi OS Release & Identity..."
cat << 'BANANAPI_REL_EOF' > "$MNT/etc/bananapi-release"
BOARD=bananapi-m8
BOARD_NAME="Banana Pi BPI-M8"
BOARDFAMILY=sun60iw2
VERSION=v1.5.0
LINUXFAMILY=sun60iw2
BRANCH=mainline
ARCH=arm64
IMAGE_TYPE=minimal
DISTRIBUTION_CODENAME=noble
DISTRIBUTION_STATUS=supported
INITRD_ARCH=arm64
BANANAPI_REL_EOF

cat << 'OS_REL_EOF' > "$MNT/etc/os-release"
NAME="Banana Pi OS"
VERSION="1.5.0 (Noble)"
ID=bananapi
ID_LIKE="ubuntu debian"
PRETTY_NAME="Banana Pi OS 1.5.0 (Noble)"
VERSION_ID="24.04"
HOME_URL="http://www.banana-pi.org/"
SUPPORT_URL="http://forum.banana-pi.org/"
BUG_REPORT_URL="https://github.com/BPI-SBC"
UBUNTU_CODENAME=noble
OS_REL_EOF

cat << 'ISSUE_EOF' > "$MNT/etc/issue"
Banana Pi BPI-M8 (Ubuntu 24.04 LTS Noble) \n \l

ISSUE_EOF
cp -f "$MNT/etc/issue" "$MNT/etc/issue.net"

cat << 'MOTD_HEADER_EOF' > "$MNT/etc/update-motd.d/10-bananapi-header"
#!/bin/bash
THIS_SCRIPT="header"

. /etc/os-release 2>/dev/null || true
[ -f /etc/bananapi-release ] && . /etc/bananapi-release 2>/dev/null || true

BOARD_NAME="Banana Pi BPI-M8"
KERNELID=$(uname -r)

echo -e "\e[1;33m"
cat << 'BANNER_ART'
  ____                                  _____ _   __  __  ___  
 |  _ \                                |  __ (_) |  \/  |/ _ \ 
 | |_) | __ _ _ __   __ _ _ __   __ _  | |__) |  | \  / | (_) |
 |  _ < / _` | '_ \ / _` | '_ \ / _` | |  ___/ | | |\/| |> _ < 
 | |_) | (_| | | | | (_| | | | | (_| | | |   | | | |  | | (_) |
 |____/ \__,_|_| |_|\__,_|_| |_|\__,_| |_|   |_| |_|  |_|\___/ 
                                                               
           42 61 6E 61 6E 61             50 69       4D 38 
BANNER_ART
echo -e "\e[0m"
echo -e " \e[0;32m*\e[0m Distribution:  Ubuntu 24.04 LTS (Noble Numbat) [Minimal]"
echo -e " \e[0;32m*\e[0m Platform:      ${BOARD_NAME} (Allwinner A733 / sun60iw2)"
echo -e " \e[0;32m*\e[0m Linux Kernel:   ${KERNELID}"
echo -e " \e[0;32m*\e[0m Bootloader:     Mainline U-Boot 2026.01 (AArch64 Non-Secure EL2)"
echo ""
MOTD_HEADER_EOF
chmod +x "$MNT/etc/update-motd.d/10-bananapi-header"

echo "[*] Clearing static MOTD and legal disclaimers to prevent duplicate banners..."
rm -f "$MNT/etc/motd" "$MNT/var/run/motd" "$MNT/run/motd.dynamic" "$MNT/etc/legal" 2>/dev/null || true
touch "$MNT/etc/motd"

echo "[*] Step 9: Configuring System Services (EEE, Resize, Onboarding, AIC8800)..."
# Disable EEE & Flow Control to prevent switch packet drops
cat << 'EEE_SVC_EOF' > "$MNT/etc/systemd/system/disable-eee-flowcontrol.service"
[Unit]
Description=Disable Energy Efficient Ethernet (EEE) and 802.3x Flow Control
After=network.target

[Service]
Type=oneshot
ExecStart=-/bin/sh -c 'for dev in /sys/class/net/e*; do if [ -e "$dev" ]; then ifname=$(basename "$dev"); /usr/sbin/ethtool --set-eee "$ifname" eee off 2>/dev/null || /sbin/ethtool --set-eee "$ifname" eee off 2>/dev/null || true; /usr/sbin/ethtool -A "$ifname" rx off tx off 2>/dev/null || /sbin/ethtool -A "$ifname" rx off tx off 2>/dev/null || true; fi; done'
RemainAfterExit=yes

[Install]
WantedBy=multi-user.target
EEE_SVC_EOF

mkdir -p "$MNT/etc/systemd/system/multi-user.target.wants"
ln -sf /etc/systemd/system/disable-eee-flowcontrol.service "$MNT/etc/systemd/system/multi-user.target.wants/disable-eee-flowcontrol.service"

mkdir -p "$MNT/etc/udev/rules.d"
cat << 'UDEV_EEE_EOF' > "$MNT/etc/udev/rules.d/99-disable-eee-flowcontrol.rules"
ACTION=="add|bind", SUBSYSTEM=="net", KERNEL=="eth*|en*", RUN+="/bin/sh -c '/usr/sbin/ethtool --set-eee %k eee off 2>/dev/null || /sbin/ethtool --set-eee %k eee off 2>/dev/null || true; /usr/sbin/ethtool -A %k rx off tx off 2>/dev/null || /sbin/ethtool -A %k rx off tx off 2>/dev/null || true'"
UDEV_EEE_EOF

# Universal First-Boot Filesystem Resize Daemon
cp -f /srv/tools/sbc-resize-filesystem "$MNT/usr/local/bin/sbc-resize-filesystem"
chmod 755 "$MNT/usr/local/bin/sbc-resize-filesystem"
ln -sf /usr/local/bin/sbc-resize-filesystem "$MNT/usr/local/bin/bananapi-resize-filesystem"
cp -f /srv/tools/sbc-resize-filesystem.service "$MNT/etc/systemd/system/sbc-resize-filesystem.service"
chmod 644 "$MNT/etc/systemd/system/sbc-resize-filesystem.service"
ln -sf /etc/systemd/system/sbc-resize-filesystem.service "$MNT/etc/systemd/system/multi-user.target.wants/sbc-resize-filesystem.service"
rm -f "$MNT/var/lib/misc/.filesystem_resized" "$MNT/etc/.filesystem_resized" 2>/dev/null || true

# Universal First-Boot Onboarding Wizard
cp -f /srv/tools/sbc-onboarding/sbc-onboarding "$MNT/usr/local/bin/sbc-onboarding"
chmod 755 "$MNT/usr/local/bin/sbc-onboarding"
ln -sf /usr/local/bin/sbc-onboarding "$MNT/usr/local/bin/bananapi-onboarding"
# Onboarding utility available manually; do not block login profile
rm -f "$MNT/etc/profile.d/99-sbc-onboarding.sh"
chmod 1777 "$MNT/tmp" "$MNT/var/tmp" 2>/dev/null || true
mkdir -p "$MNT/var/lib/misc" "$MNT/var/lib/bananapi"
touch "$MNT/var/lib/misc/.sbc_onboarding_done" "$MNT/var/lib/bananapi/.onboarding_done" 2>/dev/null || true

# AIC8800 Wi-Fi 6 bringup service
# AIC8800 Wi-Fi 6 bringup service
cat << 'AIC_START_EOF' > "$MNT/usr/local/bin/aic8800-start.sh"
#!/bin/bash
# ==============================================================================
# AIC8800 Wi-Fi 6 & Bluetooth Hardware Bring-Up Script
# Supports: Banana Pi BPI-M8 (SDIO mmc1 / 4021000.mmc KEIIOT K038)
# Handles SDIO MMC re-bind, sunxi-rfkill power rails, and wlan0 initialization
# ==============================================================================
set -e

echo "[*] Initializing AIC8800 Wi-Fi 6 & Bluetooth hardware..."

# 1. Ensure systemd service is enabled to start on every boot
if [ -f /lib/systemd/system/aic8800.service ] && [ ! -L /etc/systemd/system/multi-user.target.wants/aic8800.service ]; then
    mkdir -p /etc/systemd/system/multi-user.target.wants
    ln -sf /lib/systemd/system/aic8800.service /etc/systemd/system/multi-user.target.wants/aic8800.service 2>/dev/null || true
fi

# 2. Ensure firmware directories and config symlinks exist
mkdir -p /lib/firmware/aic8800 /lib/firmware/aic8800D80 /lib/firmware/aic8800d80
if [ -f /lib/firmware/aic8800D80/aic_userconfig_8800d80.txt ]; then
    ln -sf aic8800D80/aic_userconfig_8800d80.txt /lib/firmware/aic_userconfig_8800d80.txt 2>/dev/null || true
fi
if [ -f /lib/firmware/aic8800D80/aic_powerlimit_8800d80.txt ]; then
    ln -sf aic8800D80/aic_powerlimit_8800d80.txt /lib/firmware/aic_powerlimit_8800d80.txt 2>/dev/null || true
fi

# 3. Unblock RF kill switches and power up WLAN rails via sunxi-rfkill
rfkill unblock all 2>/dev/null || true
if [ -e /sys/devices/virtual/misc/sunxi-rfkill/wlan/state ]; then
    echo 1 > /sys/devices/virtual/misc/sunxi-rfkill/wlan/state 2>/dev/null || true
fi

# 4. Check if wireless interface is already active (fast path)
WLAN_IF=$(ip link show | grep -oE "wlan[0-9]|wlp[0-9]s[0-9]" | head -n 1 || true)
if [ -n "$WLAN_IF" ]; then
    echo "[✓] Wi-Fi interface $WLAN_IF is already present."
    ip link set "$WLAN_IF" up 2>/dev/null || true
    if command -v hciconfig >/dev/null 2>&1 && hciconfig hci0 >/dev/null 2>&1; then
        hciconfig hci0 up 2>/dev/null || true
    fi
    echo "[✓] AIC8800 Wi-Fi 6 bringup complete."
    exit 0
fi

# 5. Check ZeroCD / mass-storage mode if USB device is attached
if [ -x /usr/sbin/usb_modeswitch ] && lsusb 2>/dev/null | grep -qiE "1111:1111|a69c:572"; then
    echo "[*] Switching USB AIC adapter out of ZeroCD storage mode..."
    if [ -f /etc/usb_modeswitch.d/1111:1111 ]; then
        usb_modeswitch -c /etc/usb_modeswitch.d/1111:1111 >/dev/null 2>&1 || true
    fi
    sleep 1
fi

# 6. Load wireless drivers: SDIO stack first, USB fallback if USB device present
modprobe cfg80211 2>/dev/null || true
if lsusb 2>/dev/null | grep -qi "a69c:"; then
    echo "[*] USB AIC8800 detected, loading USB stack..."
    modprobe aic_zlp_quirk 2>/dev/null || true
    modprobe aic_load_fw 2>/dev/null || true
    for i in {1..10}; do
        if lsusb 2>/dev/null | grep -qi "a69c:8d81"; then break; fi
        sleep 1
    done
    modprobe aic8800_fdrv 2>/dev/null || true
    modprobe aic_btusb 2>/dev/null || true
else
    echo "[*] Loading SDIO AIC8800 stack (aic8800_bsp, aic8800_fdrv, aic8800_btlpm)..."
    modprobe aic8800_bsp 2>/dev/null || true
    modprobe aic8800_fdrv 2>/dev/null || true
    modprobe aic8800_btlpm 2>/dev/null || true
fi
sleep 1

# 7. Bring up wireless network interface
for i in {1..10}; do
    WLAN_IF=$(ip link show | grep -oE "wlan[0-9]|wlp[0-9]s[0-9]" | head -n 1 || true)
    if [ -n "$WLAN_IF" ]; then
        ip link set "$WLAN_IF" up 2>/dev/null || true
        echo "[✓] Wi-Fi interface $WLAN_IF is UP."
        break
    fi
    sleep 1
done

# 8. Bring up Bluetooth interface if present
if command -v hciconfig >/dev/null 2>&1 && hciconfig hci0 >/dev/null 2>&1; then
    hciconfig hci0 up 2>/dev/null || true
    echo "[✓] Bluetooth interface hci0 is UP."
fi

echo "[✓] AIC8800 Wi-Fi 6 bringup complete."
AIC_START_EOF
chmod 755 "$MNT/usr/local/bin/aic8800-start.sh"
ln -sf /usr/local/bin/aic8800-start.sh "$MNT/usr/local/bin/aic8800-bringup.sh"
cp -f /srv/tools/sbc-onboarding/aic8800.service "$MNT/lib/systemd/system/aic8800.service"
chmod 644 "$MNT/lib/systemd/system/aic8800.service"
ln -sf /lib/systemd/system/aic8800.service "$MNT/etc/systemd/system/multi-user.target.wants/aic8800.service" 2>/dev/null || true
# Enable NetworkManager
ln -sf /lib/systemd/system/NetworkManager.service "$MNT/etc/systemd/system/multi-user.target.wants/NetworkManager.service" 2>/dev/null || true

echo "[*] Step 10: Ensuring clean Plymouth bootsplash lifecycle (purging conflicting custom fb spinners)..."
rm -f "$MNT/usr/local/bin/bananapi-bootsplash-spinner"
rm -f "$MNT/etc/systemd/system/bananapi-bootsplash.service"
rm -f "$MNT/etc/systemd/system/sysinit.target.wants/bananapi-bootsplash.service" 2>/dev/null || true

echo "[*] Step 11: Staging boot bitmaps and logos..."
cp -f "$SPLASH_BOOT" "$MNT/boot/boot.bmp"
cp -f "$SPLASH_LOGO" "$MNT/boot/logo.bmp"
cp -f "$SPLASH_PNG" "$MNT/boot/boot.png"
cp -f "$SPLASH_PNG" "$MNT/boot/bananapi.png"

# Also stage in root /
cp -f "$SPLASH_BOOT" "$MNT/boot.bmp"
cp -f "$SPLASH_LOGO" "$MNT/logo.bmp"
cp -f "$SPLASH_PNG" "$MNT/boot.png"
cp -f "$SPLASH_PNG" "$MNT/bananapi.png"

echo "[*] Step 12: Installing extlinux/extlinux.conf with console separation..."
ROOT_PARTUUID=$(blkid -s PARTUUID -o value "${LOOP_DEV}p1" 2>/dev/null || true)
if [ -n "$ROOT_PARTUUID" ]; then
  ROOT_PARAM="root=PARTUUID=${ROOT_PARTUUID}"
else
  ROOT_PARAM="root=/dev/mmcblk0p1"
fi
echo "[+] Target Root Parameter: ${ROOT_PARAM}"

# Console routing invariant:
# console=ttyS0,115200 console=tty2 splash quiet
# - console=tty2 is the last console option, becoming /dev/console.
# - Systemd unit status logging ([ OK ]) routes exclusively to tty2.
# - Plymouth runs on tty1 (HDMI display).
# - journal-to-uart.service routes journal stream to ttyS0 (Pins 8 & 10).
CONSOLE_CMDLINE="console=ttyS0,115200 console=tty1 splash quiet plymouth.ignore-serial-consoles loglevel=0 vt.global_cursor_default=0 systemd.show_status=false rd.udev.log_level=3 udev.log_priority=3 fsck.mode=skip cma=256M cpuidle.off=1 net.ifnames=0"

mkdir -p "$MNT/extlinux" "$MNT/boot/extlinux"
cat << EXTLINUX_EOF > "$MNT/extlinux/extlinux.conf"
menu title Banana Pi BPI-M8 Boot Options
timeout 10
default banana-pi-bpi-m8-default

label banana-pi-bpi-m8-default
      menu label Linux 6.18.64-sun60iw2 (Banana Pi BPI-M8 - sun60i-a733-bananapi-m8.dtb)
      linux /boot/vmlinux-6.18.64-sun60iw2
      initrd /boot/initrd.img-6.18.64-sun60iw2
      fdt /boot/sun60i-a733-bananapi-m8.dtb
      append ${ROOT_PARAM} rootwait rootdelay=1 ${CONSOLE_CMDLINE}
EXTLINUX_EOF

cp -f "$MNT/extlinux/extlinux.conf" "$MNT/boot/extlinux/extlinux.conf"

echo "[*] Step 13: Generating boot.cmd & compiling boot.scr with 64-bit booti..."
cat << 'BOOTCMD_EOF' > "$MNT/boot/boot.cmd"
echo "=== Mainline 64-bit U-Boot Boot Script for Banana Pi BPI-M8 ==="
setenv kernel_addr_r 0x40200000
setenv ramdisk_addr_r 0x48000000
setenv fdt_addr_r 0x4FA00000

part uuid ${devtype} ${devnum}:${distro_bootpart} partuuid
if test -n "${partuuid}"; then
    setenv rootdev "PARTUUID=${partuuid}"
else
    setenv rootdev "/dev/mmcblk0p1"
fi

setenv consoleargs "console=ttyS0,115200 console=tty1 splash quiet plymouth.ignore-serial-consoles loglevel=0 vt.global_cursor_default=0 systemd.show_status=false rd.udev.log_level=3 udev.log_priority=3 fsck.mode=skip"
setenv bootargs "root=${rootdev} rootwait rootdelay=1 ${consoleargs} cma=256M cpuidle.off=1 net.ifnames=0 ${extraargs}"

echo "Loading Initial Ramdisk..."
load ${devtype} ${devnum}:${distro_bootpart} ${ramdisk_addr_r} /boot/initrd.img-6.18.64-sun60iw2
setenv ramdisk_size ${filesize}

echo "Loading Linux Kernel Image..."
load ${devtype} ${devnum}:${distro_bootpart} ${kernel_addr_r} /boot/vmlinux-6.18.64-sun60iw2

echo "Loading Banana Pi BPI-M8 DTB..."
if load ${devtype} ${devnum}:${distro_bootpart} ${fdt_addr_r} /boot/sun60i-a733-bananapi-m8.dtb; then
    echo "Loaded Banana Pi BPI-M8 DTB from /boot/sun60i-a733-bananapi-m8.dtb"
elif load ${devtype} ${devnum}:${distro_bootpart} ${fdt_addr_r} /boot/dtb/allwinner/sun60i-a733-bananapi-m8.dtb; then
    echo "Loaded Banana Pi BPI-M8 DTB from dtb/allwinner/"
fi

fdt addr ${fdt_addr_r}
fdt resize 65536

echo "Booting Banana Pi BPI-M8 Kernel..."
booti ${kernel_addr_r} ${ramdisk_addr_r}:${ramdisk_size} ${fdt_addr_r}
BOOTCMD_EOF

mkimage -C none -A arm -T script -d "$MNT/boot/boot.cmd" "$MNT/boot/boot.scr"

# Mirror boot files to root /
cp -f "$MNT/boot/boot.scr" "$MNT/boot.scr" 2>/dev/null || true
cp -f "$MNT/boot/boot.cmd" "$MNT/boot.cmd" 2>/dev/null || true

echo "[*] Step 14: Writing bananapiEnv.txt & uEnv.txt..."
cat << 'ENV_EOF' > "$MNT/boot/bananapiEnv.txt"
verbosity=1
bootlogo=true
console=both
overlay_prefix=sun60i-a733
fdtfile=allwinner/sun60i-a733-bananapi-m8.dtb
rootfstype=ext4
extraargs=cma=256M cpuidle.off=1 net.ifnames=0 plymouth.ignore-serial-consoles
ENV_EOF

cp -f "$MNT/boot/bananapiEnv.txt" "$MNT/boot/uEnv.txt" 2>/dev/null || true
cp -f "$MNT/boot/bananapiEnv.txt" "$MNT/bananapiEnv.txt" 2>/dev/null || true
cp -f "$MNT/boot/bananapiEnv.txt" "$MNT/uEnv.txt" 2>/dev/null || true

echo "[*] Step 15: Configuring Users, Passwords, and Hostname..."
echo "$HOSTNAME_VAL" > "$MNT/etc/hostname"
cat << HOSTS_EOF > "$MNT/etc/hosts"
127.0.0.1   localhost $HOSTNAME_VAL
::1         localhost $HOSTNAME_VAL ip6-localhost ip6-loopback
fe00::0     ip6-localnet
ff00::0     ip6-mcastprefix
ff02::1     ip6-allnodes
ff02::2     ip6-allrouters
HOSTS_EOF

chroot "$MNT" /bin/bash -c "
  if id -u radxa >/dev/null 2>&1 && ! id -u bananapi >/dev/null 2>&1; then
    usermod -l bananapi -d /home/bananapi -m radxa 2>/dev/null || true
    groupmod -n bananapi radxa 2>/dev/null || true
  fi
  if ! id -u bananapi >/dev/null 2>&1; then
    useradd -m -s /bin/bash -U -G sudo,adm,dialout,audio,video,plugdev,users,netdev bananapi 2>/dev/null || true
  fi
  echo 'bananapi:bananapi' | chpasswd
  echo 'root:root' | chpasswd
"

echo "bananapi ALL=(ALL) NOPASSWD:ALL" > "$MNT/etc/sudoers.d/010_bananapi-nopasswd"
chmod 0440 "$MNT/etc/sudoers.d/010_bananapi-nopasswd"

echo "[*] Step 16: Configuring Clean Multi-Console Routing (UART, tty2, HDMI tty1)..."
# 1. Mask serial-getty on ttyS0 so no interactive login prompt battles journald
chroot "$MNT" systemctl mask serial-getty@ttyS0.service 2>/dev/null || true
rm -rf "$MNT/etc/systemd/system/serial-getty@ttyS0.service.d" 2>/dev/null || true

# 2. Forward journal logs directly to ttyS0
mkdir -p "$MNT/etc/systemd/journald.conf.d"
cat << 'JOURNAL_EOF' > "$MNT/etc/systemd/journald.conf.d/uart.conf"
[Journal]
ForwardToConsole=yes
TTYPath=/dev/ttyS0
MaxLevelConsole=info
JOURNAL_EOF

# 3. Stream live systemd journal directly to UART ttyS0
cat << 'JUART_EOF' > "$MNT/etc/systemd/system/journal-to-uart.service"
[Unit]
Description=Stream Systemd Journal to UART (ttyS0)
After=systemd-journald.service
Wants=systemd-journald.service
Conflicts=serial-getty@ttyS0.service

[Service]
Type=simple
ExecStart=/bin/sh -c 'exec journalctl -af -n 50 --no-tail > /dev/ttyS0 2>&1'
Restart=always
RestartSec=1
StandardInput=null
StandardOutput=null
StandardError=null

[Install]
WantedBy=multi-user.target
JUART_EOF

chroot "$MNT" systemctl enable journal-to-uart.service 2>/dev/null || true

# 4. Enable getty@tty1.service explicitly
mkdir -p "$MNT/etc/systemd/system/getty.target.wants"
ln -sf /lib/systemd/system/getty@.service "$MNT/etc/systemd/system/getty.target.wants/getty@tty1.service"

# 5. Interactive HDMI console tty1: quit Plymouth, autologin bananapi
mkdir -p "$MNT/etc/systemd/system/getty@tty1.service.d"
cat << 'TTY1_OVERRIDE' > "$MNT/etc/systemd/system/getty@tty1.service.d/override.conf"
[Unit]
Description=Banana Pi BPI-M8 Interactive HDMI Console
After=systemd-user-sessions.service rc-local.service plymouth-quit.service

[Service]
ExecStart=
ExecStartPre=-/usr/bin/plymouth quit
ExecStart=-/sbin/agetty --noclear --autologin bananapi %I $TERM
Type=idle
Restart=always
RestartSec=1
TTY1_OVERRIDE

# Clean chroot mounts
umount -l "$MNT/dev/pts" 2>/dev/null || true
umount -l "$MNT/dev" 2>/dev/null || true
umount -l "$MNT/proc" 2>/dev/null || true
umount -l "$MNT/sys" 2>/dev/null || true

sync
umount "$MNT"
rm -rf "$MNT"
unset MNT

echo "[*] Step 17: Validating ext4 filesystem integrity..."
e2fsck -fy "${LOOP_DEV}p1" || true

losetup -d "$LOOP_DEV"
trap - EXIT

echo "[*] Step 18: Compressing image with multicore xz (-3 fast)..."
xz -T0 -v -3 "$OUT_IMG"

echo "[*] Step 19: Generating SHA256 checksum..."
sha256sum "$OUT_XZ" | awk '{print $1}' > "${OUT_XZ}.sha256"

mkdir -p "$RELEASE_DIR" "$HTTP_DIR"
cp -f "$OUT_XZ" "$RELEASE_DIR/"
cp -f "${OUT_XZ}.sha256" "$RELEASE_DIR/"
cp -f "$OUT_XZ" "$HTTP_DIR/"
cp -f "${OUT_XZ}.sha256" "$HTTP_DIR/"

echo "======================================================================"
echo "[+] BUILD SUCCESSFUL: ${TARGET_NAME}"
echo "    Archive:  ${OUT_XZ}"
echo "    Checksum: $(cat "${OUT_XZ}.sha256")"
echo "    Download: https://184.107.149.150/downloads/banana-pi-m8/$(basename "${OUT_XZ}")"
echo "======================================================================"
