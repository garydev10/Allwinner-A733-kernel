#!/usr/bin/env python3
import sys
import struct

bootloader_path = "/srv/banana-pi-m8/bootloader/bootloader-bananapi-m8-mainline-uboot.bin"
uboot_path = "/srv/u-boot-a733-framebuffer/u-boot.bin"

with open(uboot_path, "rb") as f:
    uboot_bin = f.read()

assert len(uboot_bin) <= 1196032, f"u-boot.bin ({len(uboot_bin)}) exceeds slot (1196032)!"

with open(bootloader_path, "rb") as f:
    bl_data = bytearray(f.read())

toc1_off = 16785408
magic = bl_data[toc1_off:toc1_off+13]
assert magic == b"sunxi-package", f"Invalid TOC1 magic at offset {toc1_off}: {magic}"

item0_payload_off = toc1_off + 0x800
desc_item0_len_off = toc1_off + 0x40 + 0x44

orig_len = struct.unpack_from("<I", bl_data, desc_item0_len_off)[0]
print(f"[*] Original Item 0 size in descriptor: {orig_len}")

# Clear old slot (1196032 bytes) with zeroes
bl_data[item0_payload_off : item0_payload_off + 1196032] = b"\x00" * 1196032

# Copy new u-boot.bin
bl_data[item0_payload_off : item0_payload_off + len(uboot_bin)] = uboot_bin

# Update length in descriptor
struct.pack_into("<I", bl_data, desc_item0_len_off, len(uboot_bin))
print(f"[*] Updated u-boot length in TOC1 to {len(uboot_bin)} ({hex(len(uboot_bin))})")

# Recalculate checksum
valid_len = struct.unpack_from("<I", bl_data, toc1_off + 0x24)[0]
STAMP_VALUE = 0x5f0a6c39
csum = 0
for i in range(0, valid_len, 4):
    if i == 0x14:
        val = STAMP_VALUE
    else:
        val = struct.unpack_from("<I", bl_data, toc1_off + i)[0]
    csum = (csum + val) & 0xffffffff

struct.pack_into("<I", bl_data, toc1_off + 0x14, csum)
print(f"[*] New TOC1 Checksum: {hex(csum)}")

# Verify:
check = 0
for i in range(0, valid_len, 4):
    if i == 0x14:
        val = STAMP_VALUE
    else:
        val = struct.unpack_from("<I", bl_data, toc1_off + i)[0]
    check = (check + val) & 0xffffffff

assert check == csum, f"Checksum mismatch: {hex(check)} != {hex(csum)}"
print("[*] Checksum verification passed!")

with open(bootloader_path, "wb") as f:
    f.write(bl_data)
print("[*] Successfully saved updated bootloader!")
