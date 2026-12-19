#!/bin/sh
# Writes and pushes /data/local/tmp/inapp.sh to the connected device or emulator (adb root):
#   adb shell "su <app-uid> /data/local/tmp/inapp.sh [-k] 'command' [cwd]"
# runs a command inside the app's own Alpine with the app's proot, the same arguments as
# LinuxEnv.wrap (-k adds --kill-on-exit, as LinuxEnv.run and IDE runs do).
set -eu
PKG=${PKG:-dev.mobsec.app}
ABI=$(adb shell getprop ro.product.cpu.abi | tr -d '\r')
LIB=$(adb shell pm dump "$PKG" | grep -m1 legacyNativeLibraryDir | sed 's/^[^=]*=//' | tr -d '\r')/$([ "$ABI" = arm64-v8a ] && echo arm64 || echo x86_64)
TMP=$(mktemp)
cat > "$TMP" <<SH
#!/system/bin/sh
LIB=$LIB
B=/data/data/$PKG/files/linux
K=""; [ "\$1" = "-k" ] && { K="--kill-on-exit"; shift; }
export LD_LIBRARY_PATH=\$LIB PROOT_LOADER=\$LIB/libproot-loader.so PROOT_TMP_DIR=\$B/tmp HOME=/root USER=root TERM=xterm-256color LANG=C.UTF-8 PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin TMPDIR=/tmp
exec \$LIB/libproot.so \$K --link2symlink -0 -r \$B/alpine -b /dev -b /proc -b /sys -b /dev/urandom:/dev/random -b /data/user/0/$PKG/app_flutter/projects -w "\${2:-/root}" /bin/sh -lc "\$1"
SH
adb push "$TMP" /data/local/tmp/inapp.sh >/dev/null && adb shell chmod 755 /data/local/tmp/inapp.sh && rm "$TMP"
echo "pushed /data/local/tmp/inapp.sh (LIB=$LIB)"
