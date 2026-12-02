import re

with open('/srv/radxa-a7s/build-a7s-v1.8.12-clean.sh', 'r') as f:
    text = f.read()

# 1. Update version to v1.8.13
text = text.replace('VERSION="v1.8.12"', 'VERSION="v1.8.13"')
text = text.replace('vmlinux-v1.8.12-clean', 'vmlinux-v1.8.13-clean')

# 2. Add module installation step right after copying clean kernel Image
kernel_install_target = '''echo "[*] Step 4b: Overwriting with clean kernel Image..."
cp -f "" "/boot/vmlinux-6.18.64-sun60iw2"
cp -f "" "/boot/Image"'''

kernel_install_replacement = '''echo "[*] Step 4b: Overwriting with clean kernel Image..."
cp -f "" "/boot/vmlinux-6.18.64-sun60iw2"
cp -f "" "/boot/Image"

echo "[*] Step 4c: Installing unified kernel modules (vermagic 6.18.64-sun60iw2)..."
(
  cd /srv/kernel/orangepi-build/kernel/linux-6.18.y
  make ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- BSP_TOP=bsp/ LOCALVERSION="-sun60iw2" modules_install INSTALL_MOD_PATH=""
)'''

assert kernel_install_target in text, "kernel_install_target not found"
text = text.replace(kernel_install_target, kernel_install_replacement)

# 3. Replace Step 6 module driver copies
step6_pattern = re.compile(r'echo "\[\*\] Step 6: Installing Kernel Drivers.*?(?=if \[ -d "$\{SCRIPT_DIR\}/firmware" \]; then)', re.DOTALL)

step6_replacement = '''echo "[*] Step 6: Installing Kernel Drivers (dwmac-sun60iw2, maxio, reboot_fix, aic8800)..."
KMOD_DIR="/lib/modules/6.18.64-sun60iw2"
mkdir -p "/kernel/drivers/net/phy" "/kernel/drivers/watchdog" "/kernel/drivers/net/wireless/aic8800" "/kernel/drivers/net/ethernet/stmicro/stmmac"
[ -f "" ] && cp -f "" "/kernel/drivers/net/phy/maxio.ko"
[ -f "" ] && cp -f "" "/kernel/drivers/watchdog/sunxi_reboot_fix.ko"
[ -f "/drivers/dwmac-sun60iw2.ko" ] && cp -f "/drivers/dwmac-sun60iw2.ko" "/kernel/drivers/net/ethernet/stmicro/stmmac/dwmac-sun60iw2.ko"
if [ -d "/drivers" ]; then
  cp -f "/drivers/"*.ko "/kernel/drivers/net/wireless/aic8800/" 2>/dev/null || true
fi

# Compatibility symlink so both -dirty and -sun60iw2 paths resolve
ln -sf 6.18.64-sun60iw2 "/lib/modules/6.18.64-dirty"

chroot "" depmod -a 6.18.64-sun60iw2 2>/dev/null || true

'''

text = step6_pattern.sub(step6_replacement, text)

# 4. In Step 7: replace dwmac-sun60iw2 with sunxi_stmmac in /etc/modules
text = text.replace('dwmac-sun60iw2', 'sunxi_stmmac')

# 5. Add Step 7b: Netplan & NetworkManager DHCP config, enable ssh service
netplan_block = '''MODS_EOF

echo "[*] Step 7b: Configuring Netplan & NetworkManager DHCP..."
rm -rf "/etc/netplan/"* 2>/dev/null || true
cat << 'NETPLAN_EOF' > "/etc/netplan/01-netcfg.yaml"
network:
  version: 2
  renderer: NetworkManager
  ethernets:
    eth0:
      dhcp4: true
      dhcp6: true
      optional: true
    end0:
      dhcp4: true
      dhcp6: true
      optional: true
NETPLAN_EOF
chmod 600 "/etc/netplan/01-netcfg.yaml"

# Mask wait-online units to ensure instant boot
ln -sf /dev/null "/etc/systemd/system/systemd-networkd.service" 2>/dev/null || true
ln -sf /dev/null "/etc/systemd/system/systemd-networkd-wait-online.service" 2>/dev/null || true
ln -sf /dev/null "/etc/systemd/system/NetworkManager-wait-online.service" 2>/dev/null || true

# Enable ssh service for password login (radxa / root)
chroot "" systemctl enable ssh 2>/dev/null || true
'''

text = text.replace('MODS_EOF\n', netplan_block)

with open('/srv/radxa-a7s/build-a7s-v1.8.13-clean.sh', 'w') as f:
    f.write(text)

print('SUCCESS: /srv/radxa-a7s/build-a7s-v1.8.13-clean.sh generated successfully!')
