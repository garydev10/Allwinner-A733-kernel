#!/bin/bash
set -euo pipefail

echo "=== [1/7] Decompressing base v1.8.42 image ==="
mkdir -p /mnt/v1843
rm -f /srv/storage/v1.8.43_raw.img
xz -d -k -v -T0 /srv/storage/local-releases/radxa-cubie-a7s/Radxa-Cubie-A7S_v1.8.42_ubuntu_noble_minimal_linux6.18.64.img.xz --stdout > /srv/storage/v1.8.43_raw.img

echo "=== [2/7] Mounting v1.8.43 image ==="
mount -o loop,offset=33554432 /srv/storage/v1.8.43_raw.img /mnt/v1843

echo "=== [3/7] Copying Build #108 Kernel Image and fixed DTB ==="
cp -f /srv/kernel/orangepi-build/kernel/linux-6.18.y/arch/arm64/boot/Image /mnt/v1843/boot/vmlinux-6.18.64-sun60iw2
cp -f /srv/kernel/orangepi-build/kernel/linux-6.18.y/arch/arm64/boot/Image /mnt/v1843/boot/Image
cp -f /srv/kernel/Radxa-Cubie-A7S-kernel/sun60i-a733-cubie-a7s.dtb /mnt/v1843/boot/a7s.dtb
cp -f /srv/kernel/Radxa-Cubie-A7S-kernel/sun60i-a733-cubie-a7s.dtb /mnt/v1843/boot/sun60i-a733-cubie-a7s.dtb
if [ -d /mnt/v1843/boot/dtb-6.18.64-sun60iw2 ]; then
    cp -f /srv/kernel/Radxa-Cubie-A7S-kernel/sun60i-a733-cubie-a7s.dtb /mnt/v1843/boot/dtb-6.18.64-sun60iw2/sun60i-a733-cubie-a7s.dtb
fi
if [ -d /mnt/v1843/boot/dtb/allwinner ]; then
    cp -f /srv/kernel/Radxa-Cubie-A7S-kernel/sun60i-a733-cubie-a7s.dtb /mnt/v1843/boot/dtb/allwinner/sun60i-a733-cubie-a7s.dtb
fi

echo "=== [4/7] Installing updated display-loop.sh keepalive ==="
cat << DSPEOF > /mnt/v1843/usr/local/bin/display-loop.sh
#!/usr/bin/env bash

while [ ! -e /dev/dri/card1 ] && [ ! -e /dev/dri/card0 ]; do
    sleep 1
done

# Wait for Type-C orientation negotiation
for i in {1..30}; do
    if [ -f /sys/class/typec/port0/orientation ] && [ -n "$(cat /sys/class/typec/port0/orientation 2>/dev/null)" ]; then
        break
    fi
    sleep 1
done

if [ -f /sys/devices/virtual/edp/edp/attr/src_max_lane_debug ]; then
    echo 2 > /sys/devices/virtual/edp/edp/attr/src_max_lane_debug
fi
if [ -f /sys/devices/virtual/edp/edp/attr/src_max_rate_debug ]; then
    echo 162 > /sys/devices/virtual/edp/edp/attr/src_max_rate_debug
fi
if [ -f /sys/devices/virtual/edp/edp/attr/bypass_training ]; then
    echo 0 > /sys/devices/virtual/edp/edp/attr/bypass_training
fi

while true; do
    tail -f /dev/null | modetest -M sunxi-drm -s 148@101:1280x720-60 -v
    sleep 1
done
DSPEOF
chmod +x /mnt/v1843/usr/local/bin/display-loop.sh

echo "=== [5/7] Running depmod and syncing ==="
depmod -b /mnt/v1843 6.18.64-sun60iw2
sync
umount /mnt/v1843

echo "=== [6/7] Zeroing free space for minimal xz compression ==="
LOOPDEV=$(losetup -fP --show /srv/storage/v1.8.43_raw.img)
zerofree -v ${LOOPDEV}p1 || true
losetup -d ${LOOPDEV}

echo "=== [7/7] Compressing release image to v1.8.43 ==="
xz -T0 -v -3 /srv/storage/v1.8.43_raw.img
mv -f /srv/storage/v1.8.43_raw.img.xz /srv/storage/local-releases/radxa-cubie-a7s/Radxa-Cubie-A7S_v1.8.43_ubuntu_noble_minimal_linux6.18.64.img.xz

cd /srv/storage/local-releases/radxa-cubie-a7s/
sha256sum Radxa-Cubie-A7S_v1.8.43_ubuntu_noble_minimal_linux6.18.64.img.xz | awk "{print \$1}" > Radxa-Cubie-A7S_v1.8.43_ubuntu_noble_minimal_linux6.18.64.img.xz.sha256

if [ -d /srv/storage/downloads/radxa-cubie-a7s/ ]; then
    cp -f Radxa-Cubie-A7S_v1.8.43* /srv/storage/downloads/radxa-cubie-a7s/
fi

echo "[✓] Golden release v1.8.43 is ready!"
ls -lh /srv/storage/local-releases/radxa-cubie-a7s/Radxa-Cubie-A7S_v1.8.43*
