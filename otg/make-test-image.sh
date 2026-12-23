#!/bin/sh
# Build a RAM-only boot.img for testing USB host/device switching.
# Usage: otg/make-test-image.sh <fresh directory from prepare.sh> <static arm64 busybox>
# Needs mkbootimg and unpack_bootimg in /usr/bin. Never flashes anything.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
port=$(cd "${1:?usage: $0 <prepared directory> <busybox>}" && pwd)
busybox=${2:?usage: $0 <prepared directory> <busybox>}

cat "$here/test-image.config" >> "$port/configs/upstream/gta4xl.config"
# The port packs prebuilt programs from tools/. Use our init and busybox; its
# adbd is only a placeholder, but the build script insists on the file.
install -m 755 "$here/test-init" "$port/tools/hwctl-aarch64"
install -m 755 "$busybox" "$port/tools/busybox-aarch64"
install -m 755 "$busybox" "$port/tools/adbd-aarch64"
# tools/magiskboot is a wrapper with its author's mkbootimg path in it.
sed -i -e 's|^AOSP = .*|AOSP = "/usr/bin"|' -e 's|"unpack_bootimg.py"|"unpack_bootimg"|' \
	-e 's|"mkbootimg.py"|"mkbootimg"|' "$port/tools/magiskboot"
# The build script wants the port's own init executable, though we never run it.
chmod 755 "$port/tools/magiskboot" "$port/scripts/upstream/init"

cd "$port"
exec python3 scripts/build-upstream.py --slot boot --no-fallback \
	--variant peripherals --jobs "$(nproc)"
