#!/bin/sh
# Build boot.img and the matching kernel modules for the Fedora/Arch images.
# Usage: distro/build-boot.sh <new work directory> <static arm64 busybox>
# Leaves <work>/boot.img and <work>/modules.tar.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
busybox=$(realpath "${2:?usage: $0 <new work directory> <busybox>}")
# Samsung's Wi-Fi/Bluetooth sources, the revision the port was made from.
KERNEL=https://github.com/LineageOS/android_kernel_samsung_gta4xl.git
KERNEL_COMMIT=8d1f7a68b0d0eef5aa6a12479429333e27482673

sh "$here/../otg/prepare.sh" "$1"
port=$(cd "$1" && pwd)
cp "$here/0310-exynos9610-backlight-blank.patch" "$port/patches/upstream/"
echo 0310-exynos9610-backlight-blank.patch >>"$port/patches/upstream/series"
sh "$here/../otg/make-test-image.sh" "$port" "$busybox" "$here/boot-init" "$here/kernel.config"
cp "$port/artifacts/boot-upstream-peripherals-nofallback.img" "$port/boot.img"

git init -q "$port/downstream"
git -C "$port/downstream" sparse-checkout set --no-cone /drivers/misc/samsung/scsc/ \
	/drivers/misc/samsung/scsc_bt/ /drivers/net/wireless/scsc/ /include/scsc/
git -C "$port/downstream" remote add origin "$KERNEL"
git -C "$port/downstream" fetch -q --depth 1 --filter=blob:none origin "$KERNEL_COMMIT"
git -C "$port/downstream" checkout -q --detach "$KERNEL_COMMIT"
python3 "$here/import-scsc.py" "$port/patches/upstream-wifi" "$port/downstream" "$port/scsc"

m() {
	make -C "$port/sources/linux-7.3" O="$port/build/kernel-upstream" ARCH=arm64 \
		LLVM=1 -j"$(nproc)" INSTALL_MOD_PATH="$port/modules/usr" "$@"
}
m modules
m modules_install
m M="$port/scsc" modules
m M="$port/scsc" modules_install
rm -f "$port"/modules/usr/lib/modules/*/build
tar -C "$port/modules" --owner=0 --group=0 -cf "$port/modules.tar" .
