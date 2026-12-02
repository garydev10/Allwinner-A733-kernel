#!/bin/bash
set -euo pipefail

SRC="/srv/storage/local-releases/radxa-cubie-a7s/Radxa-Cubie-A7S_v1.8.44_ubuntu_noble_minimal_linux6.18.64.img.xz"
DTB="/srv/radxa-a7a/dtb/sun60i-a733-cubie-a7a.dtb"
IMG="/srv/kernel/orangepi-build/kernel/linux-6.18.y/arch/arm64/boot/Image"
DST_NAME="Radxa-Cubie-A7A_v1.0.0-final_ubuntu_noble_minimal_linux6.18.64.img"
OUT_REL="/srv/storage/local-releases/radxa-cubie-a7a"
OUT_DL="/srv/storage/downloads/radxa-cubie-a7a"
MNT="/mnt/a7a_v100_final"

echo "[*] Decompressing $SRC..."
xz -dc "$SRC" > "/tmp/$DST_NAME"

LOOP=$(losetup -fP --show "/tmp/$DST_NAME")
cleanup() {
    umount "$MNT" 2>/dev/null || true
    losetup -d "$LOOP" 2>/dev/null || true
    rm -f "/tmp/$DST_NAME"
}
trap cleanup EXIT

mkdir -p "$MNT"
mount "${LOOP}p1" "$MNT"

echo "[*] Installing kernel Image, /boot/board.dtb, and A7A logos..."
cp "$IMG" "$MNT/boot/Image"
cp "$IMG" "$MNT/boot/vmlinux-6.18.64-sun60iw2"
cp "$DTB" "$MNT/boot/board.dtb"
cp /srv/radxa-a7a/boot.bmp "$MNT/boot/boot.bmp"
cp /srv/radxa-a7a/logo.bmp "$MNT/boot/logo.bmp"
fdtput -t u "$MNT/boot/board.dtb" /soc@3000000/mmc@4020000 max-frequency 25000000
for prop in sd-uhs-sdr50 sd-uhs-ddr50 sd-uhs-sdr104 vqmmc-supply; do
    fdtput -d "$MNT/boot/board.dtb" /soc@3000000/mmc@4020000 $prop 2>/dev/null || true
done

echo "[*] Configuring extlinux, quiet tty2/ttyS0 console, and tty1 login..."
for f in "$MNT/boot/extlinux/extlinux.conf" "$MNT/extlinux/extlinux.conf" "$MNT/boot/radxaEnv.txt" "$MNT/boot/boot.cmd"; do
    if [ -f "$f" ]; then
        sed -i "s/verbosity=7/verbosity=0/g" "$f"
        sed -i "s/a7s\.dtb/board.dtb/g; s/sun60i-a733-cubie-a7a\.dtb/board.dtb/g; s/Radxa Cubie A7S/Radxa Cubie A7A/g" "$f"
        sed -i "s/console=tty1/console=tty2/g; s/loglevel=4/loglevel=0 quiet vt.global_cursor_default=0/g; s/systemd\.journald\.forward_to_console=1//g; s/systemd\.show_status=1//g" "$f"
    fi
done
if [ -f "$MNT/boot/boot.cmd" ] && command -v mkimage >/dev/null 2>&1; then
    mkimage -C none -A arm64 -T script -d "$MNT/boot/boot.cmd" "$MNT/boot/boot.scr" >/dev/null
fi

cat << 'SPINNER_PY_EOF' > "$MNT/usr/local/bin/plymouth-bootsplash-spinner"
#!/usr/bin/env python3
"""
Radxa Cubie A7A Framebuffer Boot Splash Spinner Daemon
Reads /boot/logo.bmp or /boot/boot.bmp (authentic Banana Pi logo), centers it on /dev/fb0,
and renders an animated spinning wheel underneath until getty.target is ready.
"""
import sys
import os
import time
import math
import struct
import signal

FB_DEV = "/dev/fb0"
BOOT_BMPS = ["/boot/logo.bmp", "/boot/boot.bmp", "/logo.bmp", "/boot.bmp"]
FBIOGET_VSCREENINFO = 0x4600

def get_fb_info():
    if not os.path.exists(FB_DEV):
        return None
    try:
        import fcntl
        with open(FB_DEV, "rb") as f:
            buf = bytearray(160)
            fcntl.ioctl(f.fileno(), FBIOGET_VSCREENINFO, buf)
            xres, yres, vxres, vyres, xoff, yoff, bpp = struct.unpack("<7I", buf[:28])
            return xres, yres, bpp
    except Exception:
        return None

def load_bmp(bmp_path):
    if not os.path.isfile(bmp_path):
        return None
    try:
        with open(bmp_path, "rb") as f:
            data = f.read()
        if len(data) < 54 or data[:2] != b"BM":
            return None
        offset = struct.unpack("<I", data[10:14])[0]
        w, h, planes, bpp = struct.unpack("<iiHH", data[18:30])
        if bpp not in (24, 32):
            return None
        h_abs = abs(h)
        row_stride = (w * (bpp // 8) + 3) & (~3)
        pixels = []
        raw_pixels = data[offset:]
        for y in range(h_abs):
            actual_y = (h_abs - 1 - y) if h > 0 else y
            row_start = actual_y * row_stride
            row = raw_pixels[row_start : row_start + w * (bpp // 8)]
            pixels.append(row)
        return w, h_abs, bpp, pixels
    except Exception:
        return None

running = True
def sig_handler(signum, frame):
    global running
    running = False

def hide_cursor_and_cls():
    for tty in ["/dev/tty1", "/dev/tty0"]:
        if os.path.exists(tty):
            try:
                with open(tty, "wb", buffering=0) as f:
                    f.write(b"\033[2J\033[H\033[?25l")
            except Exception:
                pass

def show_cursor_and_cls():
    for tty in ["/dev/tty1", "/dev/tty0"]:
        if os.path.exists(tty):
            try:
                with open(tty, "wb", buffering=0) as f:
                    f.write(b"\033[2J\033[H\033[?25h")
            except Exception:
                pass
    try:
        import subprocess
        subprocess.run(["/usr/bin/chvt", "1"], timeout=2)
    except Exception:
        pass

def main():
    global running
    signal.signal(signal.SIGTERM, sig_handler)
    signal.signal(signal.SIGINT, sig_handler)

    hide_cursor_and_cls()

    # Wait up to 10s for /dev/fb0
    for _ in range(300):
        if os.path.exists(FB_DEV):
            break
        time.sleep(0.1)

    fb_info = get_fb_info()
    if not fb_info:
        sys.exit(0)

    fb_w, fb_h, fb_bpp = fb_info
    if fb_bpp not in (24, 32):
        fb_bpp = 32

    bmp_data = None
    for bmp_file in BOOT_BMPS:
        bmp_data = load_bmp(bmp_file)
        if bmp_data:
            break

    if not bmp_data:
        sys.exit(0)

    bmp_w, bmp_h, bmp_bpp, bmp_rows = bmp_data

    start_x = max(0, (fb_w - bmp_w) // 2)
    start_y = max(0, (fb_h - bmp_h) // 2 - 40)

    bytes_per_pixel = fb_bpp // 8
    fb_stride = fb_w * bytes_per_pixel

    try:
        fb_fd = open(FB_DEV, "r+b", buffering=0)
    except Exception:
        sys.exit(0)

    # Clear screen to black
    try:
        fb_fd.seek(0)
        fb_fd.write(b"\x00" * (fb_h * fb_stride))
    except Exception:
        pass

    # Draw static logo centered
    for y in range(min(bmp_h, fb_h - start_y)):
        dest_offset = (start_y + y) * fb_stride + start_x * bytes_per_pixel
        fb_fd.seek(dest_offset)
        row_src = bmp_rows[y]
        if fb_bpp == 32 and bmp_bpp == 24:
            row_32 = bytearray(bmp_w * 4)
            for x in range(min(bmp_w, fb_w - start_x)):
                b = row_src[x*3]
                g = row_src[x*3 + 1]
                r = row_src[x*3 + 2]
                row_32[x*4] = b
                row_32[x*4 + 1] = g
                row_32[x*4 + 2] = r
                row_32[x*4 + 3] = 0xff
            fb_fd.write(row_32)
        elif fb_bpp == bmp_bpp:
            fb_fd.write(row_src[:(fb_w - start_x) * bytes_per_pixel])

    spin_cx = fb_w // 2
    spin_cy = min(fb_h - 45, start_y + bmp_h + 35)
    radius = 20
    dot_count = 12
    dot_r = 3

    start_time = time.time()
    frame = 0
    while running:
        if time.time() - start_time > 20.0:
            running = False
            break
        if os.path.exists("/run/bootsplash-stop") or \
           os.path.exists("/run/systemd/seats/seat0") or \
           os.path.exists("/run/systemd/units/invocation:getty@tty1.service"):
            running = False
            break

        try:
            for pid in os.listdir("/proc"):
                if pid.isdigit():
                    with open(f"/proc/{pid}/cmdline", "rb") as cf:
                        cmd = cf.read()
                        if b"getty" in cmd and b"tty1" in cmd:
                            running = False
                            break
            if not running:
                break
        except Exception:
            pass

        angle_base = frame * (2 * math.pi / dot_count)
        box_top = max(0, spin_cy - radius - dot_r - 2)
        box_bottom = min(fb_h, spin_cy + radius + dot_r + 2)
        box_left = max(0, spin_cx - radius - dot_r - 2)
        box_w = min(fb_w - box_left, (radius + dot_r + 2) * 2)

        for sy in range(box_top, box_bottom):
            fb_fd.seek(sy * fb_stride + box_left * bytes_per_pixel)
            fb_fd.write(b"\x00" * (box_w * bytes_per_pixel))

        for i in range(dot_count):
            dot_angle = angle_base + (i * 2 * math.pi / dot_count)
            alpha = (i + 1) / dot_count
            dx = int(spin_cx + radius * math.cos(dot_angle))
            dy = int(spin_cy + radius * math.sin(dot_angle))
            c = int(255 * alpha)
            pixel_val = bytes([c, c, c, 255]) if fb_bpp == 32 else bytes([c, c, c])

            for py in range(dy - dot_r, dy + dot_r + 1):
                if py < 0 or py >= fb_h:
                    continue
                for px in range(dx - dot_r, dx + dot_r + 1):
                    if px < 0 or px >= fb_w:
                        continue
                    if (px - dx)**2 + (py - dy)**2 <= dot_r**2:
                        fb_fd.seek(py * fb_stride + px * bytes_per_pixel)
                        fb_fd.write(pixel_val)

        frame = (frame + 1) % dot_count
        time.sleep(0.08)

    try:
        fb_fd.seek(0)
        fb_fd.write(b"\x00" * (fb_h * fb_stride))
    except Exception:
        pass
    fb_fd.close()

    show_cursor_and_cls()

if __name__ == "__main__":
    main()
SPINNER_PY_EOF
chmod +x "$MNT/usr/local/bin/plymouth-bootsplash-spinner"

cat << 'SPINNER_SVC_EOF' > "$MNT/etc/systemd/system/plymouth-bootsplash.service"
[Unit]
Description=Radxa Cubie A7A Framebuffer Boot Splash Spinner
DefaultDependencies=no
After=systemd-udevd.service
Before=getty.target systemd-user-sessions.service plymouth-quit.service getty@tty1.service
Conflicts=shutdown.target reboot.target

[Service]
Type=simple
ExecStart=/usr/local/bin/plymouth-bootsplash-spinner
StandardOutput=null
StandardError=null
Restart=no

[Install]
WantedBy=sysinit.target
SPINNER_SVC_EOF

mkdir -p "$MNT/etc/systemd/system/sysinit.target.wants"
ln -sf /etc/systemd/system/plymouth-bootsplash.service "$MNT/etc/systemd/system/sysinit.target.wants/plymouth-bootsplash.service"



echo "[*] Configuring tty1 handoff, MOTD, hostname, and removing WireGuard..."
ln -sf /dev/null "$MNT/etc/systemd/system/plymouth-quit-wait.service"
ln -sf /dev/null "$MNT/etc/systemd/system/plymouth-start.service"
mkdir -p "$MNT/etc/systemd/system/getty@tty1.service.d"
cat << 'TTY1_OVERRIDE' > "$MNT/etc/systemd/system/getty@tty1.service.d/override.conf"
[Unit]
Description=Radxa Cubie A7A Interactive HDMI Console
After=systemd-user-sessions.service rc-local.service plymouth-bootsplash.service

[Service]
ExecStart=
ExecStartPre=-/bin/touch /run/bootsplash-stop
ExecStartPre=-/bin/systemctl --no-block stop plymouth-bootsplash.service
ExecStartPre=-/usr/bin/plymouth quit
ExecStart=-/sbin/agetty --noclear --autologin radxa %I $TERM
Type=idle
Restart=always
RestartSec=1
TTY1_OVERRIDE

cp /srv/radxa-a7a/10-radxa-header "$MNT/etc/update-motd.d/10-radxa-header"
chmod +x "$MNT/etc/update-motd.d/10-radxa-header"
echo "radxa-cubie-a7a" > "$MNT/etc/hostname"
sed -i "s/radxa-cubie-a7s/radxa-cubie-a7a/g" "$MNT/etc/hosts"
rm -f "$MNT/etc/wireguard/wg0.conf" "$MNT/etc/systemd/system/multi-user.target.wants/wg-quick@wg0.service"


sed -i "s/Radxa Cubie A7S/Radxa Cubie A7A/g; s/v1.8.39/v1.0.0-final/g; s/radxa-cubie-a7s/radxa-cubie-a7a/g" "$MNT/etc/issue" "$MNT/etc/issue.net" "$MNT/etc/radxa-release" 2>/dev/null || true

echo "[*] Verifying rootfs image contents..."
test -x "$MNT/usr/local/bin/plymouth-bootsplash-spinner"
test -f "$MNT/etc/systemd/system/plymouth-bootsplash.service"
test -L "$MNT/etc/systemd/system/sysinit.target.wants/plymouth-bootsplash.service"
test ! -e "$MNT/etc/wireguard/wg0.conf"
grep -q "board.dtb" "$MNT/boot/extlinux/extlinux.conf"
grep -q "loglevel=0 quiet" "$MNT/boot/extlinux/extlinux.conf"
! grep -q "console=tty1" "$MNT/boot/extlinux/extlinux.conf"
echo "[✓] Verification checks passed!"

sync
umount "$MNT"
losetup -d "$LOOP"

echo "[*] Compressing and publishing ${DST_NAME}.xz..."
mkdir -p "$OUT_REL" "$OUT_DL"
xz -T0 -6 -c "/tmp/$DST_NAME" > "$OUT_REL/${DST_NAME}.xz"
rm -f "/tmp/$DST_NAME"
cp "$OUT_REL/${DST_NAME}.xz" "$OUT_DL/"
(cd "$OUT_REL" && sha256sum "${DST_NAME}.xz" > "${DST_NAME}.xz.sha256")
cp "$OUT_REL/${DST_NAME}.xz.sha256" "$OUT_DL/"
echo "[✓] Published: $OUT_DL/${DST_NAME}.xz"
