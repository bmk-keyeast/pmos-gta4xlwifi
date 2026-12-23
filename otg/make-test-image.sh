#!/bin/sh
# Build a boot.img. By default the RAM-only one for testing USB host/device
# switching; distro/build-boot.sh passes its own init and config instead.
# Usage: otg/make-test-image.sh <fresh directory from prepare.sh> <static arm64 busybox> [init] [config]
# Never flashes anything.
set -eu
MKBOOTIMG_TAG=android-15.0.0_r1
MKBOOTIMG_COMMIT=c40a04c0620c5a0dab87497857805b8d9b8a827a
here=$(cd "$(dirname "$0")" && pwd)
port=$(cd "${1:?usage: $0 <prepared directory> <busybox>}" && pwd)
busybox=${2:?usage: $0 <prepared directory> <busybox>}
init=${3:-$here/test-init}
config=${4:-$here/test-image.config}

cat "$config" >> "$port/configs/upstream/gta4xl.config"
# The port packs prebuilt programs from tools/. Use our init and busybox; its
# adbd is only a placeholder, but the build script insists on the file.
install -m 755 "$init" "$port/tools/hwctl-aarch64"
# Lands in /usr/local/sbin/linux-init: the rescue console for other inits.
install -m 755 "$here/test-init" "$port/scripts/upstream/init"
install -m 755 "$busybox" "$port/tools/busybox-aarch64"
install -m 755 "$busybox" "$port/tools/adbd-aarch64"
# tools/magiskboot is a wrapper with its author's mkbootimg path in it.
git -c advice.detachedHead=false clone -q --depth 1 -b $MKBOOTIMG_TAG \
	https://android.googlesource.com/platform/system/tools/mkbootimg "$port/mkbootimg"
[ "$(git -C "$port/mkbootimg" rev-parse HEAD)" = $MKBOOTIMG_COMMIT ]
sed -i "s|^AOSP = .*|AOSP = '$port/mkbootimg'|" "$port/tools/magiskboot"
chmod 755 "$port/tools/magiskboot"

cd "$port"
exec python3 scripts/build-upstream.py --slot boot --no-fallback \
	--variant peripherals --jobs "$(nproc)"
