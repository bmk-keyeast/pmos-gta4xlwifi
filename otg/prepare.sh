#!/bin/sh
# Fetch the pinned SM-P610 mainline port and add the USB host patch and config.
# Usage: otg/prepare.sh <new directory>
set -eu
REPO=https://github.com/Fabio-San/gta4xlwifi-mainline-pmos.git
COMMIT=340ed6ddda4ae9b85b366b1f0cecd5b20ee45e7e

here=$(cd "$(dirname "$0")" && pwd)
dest=${1:?usage: $0 <new directory>}
[ ! -e "$dest" ] || { echo "$dest already exists" >&2; exit 1; }

git init -q "$dest"
git -C "$dest" fetch -q --depth 1 "$REPO" "$COMMIT"
git -C "$dest" checkout -q --detach FETCH_HEAD
cp "$here/0300-gta4xl-usb-otg.patch" "$dest/patches/upstream/"
printf '\n0300-gta4xl-usb-otg.patch\n' >> "$dest/patches/upstream/series"
cat "$here/usb-host.config" >> "$dest/configs/upstream/gta4xl.config"
echo "Prepared $dest"
