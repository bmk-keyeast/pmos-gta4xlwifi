#!/system/bin/sh
# Run in LineageOS recovery after flashing the root image. Copies this tablet's
# own Wi-Fi/Bluetooth firmware and addresses into the Linux root.
set -eu
R=/tmp/gta4xl-root V=/tmp/gta4xl-vendor E=/tmp/gta4xl-efs
mkdir -p $R $V $E
cleanup() { sync; for m in $E $V $R; do umount $m 2>/dev/null || true; done; }
trap cleanup EXIT

dev=
for d in /dev/block/mmcblk0 /dev/block/mmcblk0p1 /dev/block/by-name/userdata; do
	# The recovery has no blkid: read the ext4 label itself.
	[ -b "$d" ] && [ "$(dd if="$d" bs=1 skip=1144 count=12 2>/dev/null)" = gta4xl-linux ] && dev=$d && break
done
[ -n "$dev" ] || { echo 'No gta4xl-linux filesystem found'; exit 1; }
mount -t ext4 "$dev" $R
echo "Linux root: $dev"

src=
for d in /vendor/etc/wifi $V/etc/wifi; do
	[ -f $d/mx140.bin ] && src=$d && break
	for b in /dev/block/mapper/vendor /dev/block/mapper/vendor_a; do
		[ -b $b ] && mount -o ro $b $V 2>/dev/null && break
	done
done
[ -n "$src" ] || { echo 'mx140.bin not found: is LineageOS still installed?'; exit 1; }

F=$R/usr/lib/firmware/samsung/gta4xl
mkdir -p $F
cp $src/* $F/
mount -t ext4 -o ro /dev/block/by-name/efs $E
cp $E/wifi/.mac.info $F/mac.txt
cp $E/bluetooth/bt_addr $F/bt_addr
chmod 644 $F/*
ls -l $F
echo 'Firmware installed'
