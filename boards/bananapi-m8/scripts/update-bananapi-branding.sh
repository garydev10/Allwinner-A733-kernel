#!/bin/bash
set -euo pipefail

MNT="$1"
BOARD="${2:-bananapi-m8}"

echo "[*] Updating hostname to $BOARD..."
echo "$BOARD" > "$MNT/etc/hostname"
if [ -f "$MNT/etc/hosts" ]; then
  sed -i "s/127\.0\.1\.1.*/127.0.1.1\t$BOARD/g" "$MNT/etc/hosts"
fi

echo "[*] Ensuring user 'bananapi' exists with password 'bananapi'..."
PASS_HASH='$6$saltsalt$ywuPiDY7qoOxSZULgmrA4Q4Jnw1HWHw2c3biUHi1tCLYLHosfQcwD9CZk6b6zvU8RcIX0e9meptkNkvML.Qtp/'
if grep -q "^bananapi:" "$MNT/etc/shadow"; then
  sed -i "s|^bananapi:[^:]*:|bananapi:$PASS_HASH:|g" "$MNT/etc/shadow"
fi
if ! grep -q "^bananapi:" "$MNT/etc/passwd"; then
  PASS_HASH='$6$saltsalt$ywuPiDY7qoOxSZULgmrA4Q4Jnw1HWHw2c3biUHi1tCLYLHosfQcwD9CZk6b6zvU8RcIX0e9meptkNkvML.Qtp/'
  echo "bananapi:x:1000:1000:Banana Pi,,,:/home/bananapi:/bin/bash" >> "$MNT/etc/passwd"
  echo "bananapi:$PASS_HASH:19700:0:99999:7:::" >> "$MNT/etc/shadow"
  echo "bananapi:x:1000:" >> "$MNT/etc/group"
  for grp in sudo adm dialout cdrom floppy audio dip video plugdev users netdev tty disk; do
    if grep -q "^$grp:" "$MNT/etc/group"; then
      sed -i "/^$grp:/s/$/,\bananapi/" "$MNT/etc/group"
      sed -i "/^$grp:/s/:,/:\bananapi/" "$MNT/etc/group"
      sed -i "/^$grp:/s/,,/,/g" "$MNT/etc/group"
    fi
  done
  mkdir -p "$MNT/home/bananapi"
  if [ -d "$MNT/etc/skel" ]; then
    cp -rT "$MNT/etc/skel" "$MNT/home/bananapi" 2>/dev/null || true
  fi
  chown -R 1000:1000 "$MNT/home/bananapi" 2>/dev/null || true
  chmod 750 "$MNT/home/bananapi"
  echo "bananapi ALL=(ALL:ALL) NOPASSWD:ALL" > "$MNT/etc/sudoers.d/010_bananapi-nopasswd"
  chmod 0440 "$MNT/etc/sudoers.d/010_bananapi-nopasswd"
fi

echo "[*] Updating /etc/os-release and /etc/bananapi-release..."
VERSION_VAL="1.0.1-beta"
MODEL_NAME="Banana Pi BPI-M8"

cat << 'OS_RELEASE_EOF' > "$MNT/etc/os-release"
NAME="Banana Pi OS"
VERSION="1.0.1-beta (Noble)"
ID=bananapi
ID_LIKE="ubuntu debian"
PRETTY_NAME="Banana Pi OS 1.0.1-beta (Noble)"
VERSION_ID="1.0.0"
HOME_URL="https://www.banana-pi.org/"
SUPPORT_URL="https://forum.banana-pi.org/"
BUG_REPORT_URL="https://forum.banana-pi.org/"
PRIVACY_POLICY_URL="https://www.banana-pi.org/"
UBUNTU_CODENAME=noble
OS_RELEASE_EOF

cat << BANANAPI_RELEASE_EOF > "$MNT/etc/bananapi-release"
BOARD=bananapi-m8
BOARD_NAME="$MODEL_NAME"
VERSION="$VERSION_VAL"
LINUXFAMILY=sun60iw2
BRANCH=current
ARCH=arm64
IMAGE_TYPE=minimal
DISTRIBUTION_CODENAME=noble
DISTRIBUTION_STATUS=stable
BANANAPI_RELEASE_EOF

if [ -f "$MNT/etc/armbian-release" ]; then
  cp -f "$MNT/etc/bananapi-release" "$MNT/etc/armbian-release"
fi
if [ -f "$MNT/etc/orangepi-release" ]; then
  cp -f "$MNT/etc/bananapi-release" "$MNT/etc/orangepi-release"
fi
if [ -f "$MNT/etc/radxa-release" ]; then
  cp -f "$MNT/etc/bananapi-release" "$MNT/etc/radxa-release"
fi

echo "[*] Updating /etc/issue and /etc/issue.net..."
printf "$MODEL_NAME ($VERSION_VAL) \\l\n\n" > "$MNT/etc/issue"
printf "$MODEL_NAME ($VERSION_VAL)\n" > "$MNT/etc/issue.net"

echo "[+] Updating MOTD /etc/update-motd.d/10-orangepi-header with Banana Pi M8 banner..."
MOTD_HEADER="$MNT/etc/update-motd.d/10-orangepi-header"
if [ -f "$MOTD_HEADER" ]; then
  cat << 'HEADER_EOF' > "$MOTD_HEADER"
#!/bin/bash
THIS_SCRIPT="header"
MOTD_DISABLE=""
[[ -f /etc/default/orangepi-motd ]] && . /etc/default/orangepi-motd
for f in $MOTD_DISABLE; do [[ $f == $THIS_SCRIPT ]] && exit 0; done

. /etc/os-release 2>/dev/null || true
[ -f /etc/bananapi-release ] && . /etc/bananapi-release 2>/dev/null || true

KERNELID=$(uname -r)

echo -e "\e[1;34m"
cat << 'ASCII_BANNER'
  ____                                ____  _   __  __  ___  
 | __ )  __ _ _ __   __ _ _ __   __ _|  _ \(_) |  \/  |( _ ) 
 |  _ \ / _` | '_ \ / _` | '_ \ / _` | |_) | | | |\/| |/ _ \ 
 | |_) | (_| | | | | (_| | | | | (_| |  __/| | | |  | | (_) |
 |____/ \__,_|_| |_|\__,_|_| |_|\__,_|_|   |_| |_|  |_|\___/ 
ASCII_BANNER
echo -e "\e[0m"

printf "Welcome to %s (%s %s) %s\n\n" "${PRETTY_NAME:-$NAME}" "$(uname -o)" "$KERNELID" "$(uname -m)"
HEADER_EOF
  chmod +x "$MOTD_HEADER"
fi
echo "[✓] Banana Pi branding successfully applied."
