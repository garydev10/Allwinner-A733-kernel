with open("/srv/radxa-a7s/build-a7s-v1.8.27-clean.sh", "r") as f:
    text = f.read()

# 1. Version bumps
text = text.replace("VERSION=\"v1.8.27\"", "VERSION=\"v1.8.28\"")
text = text.replace("Radxa-Cubie-A7S_v1.8.26_ubuntu_noble_minimal_linux6.18.64.img.xz", "Radxa-Cubie-A7S_v1.8.27_ubuntu_noble_minimal_linux6.18.64.img.xz")
text = text.replace("vmlinux-v1.8.27-clean", "vmlinux-v1.8.28-clean")

# 2. Bootargs
old_bootargs = "console=ttyS0,115200 console=tty1 loglevel=7 log_buf_len=4M cma=256M cpuidle.off=1 nohz=off net.ifnames=0 regulator_ignore_unused clk_ignore_unused systemd.journald.forward_to_console=1 systemd.show_status=1 initcall_debug"
new_bootargs = "console=tty1 console=ttyS0,115200 loglevel=7 log_buf_len=4M cma=256M cpuidle.off=1 nohz=off net.ifnames=0 regulator_ignore_unused clk_ignore_unused systemd.journald.forward_to_console=1 systemd.show_status=1 initcall_debug deferred_probe_timeout=5"
assert text.count(old_bootargs) == 2, f"Expected 2 bootargs occurrences, got {text.count(old_bootargs)}"
text = text.replace(old_bootargs, new_bootargs)

# 3. Serial agetty
old_agetty_s0 = ExecStart=-/sbin/agetty -o -p -- \\u --autologin radxa --noclear -s %I 115200 vt220
new_agetty_s0 = ExecStart=-/sbin/agetty --autologin root --noclear -s %I 115200 vt220
assert old_agetty_s0 in text, "old_agetty_s0 not found"
text = text.replace(old_agetty_s0, new_agetty_s0)

# 4. TTY1 agetty & Console autologin
old_agetty_tty1 = ExecStart=-/sbin/agetty --noclear --autologin radxa %I dumbnType=idlenRestart=alwaysnRestartSec=1nTTY1_OVERRIDE
new_agetty_tty1 = ExecStart=-/sbin/agetty --autologin root --noclear %I 115200 linux
