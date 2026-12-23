#!/bin/bash
# Build an ext4 root image. Run as root on arm64 Fedora (a privileged container
# does). Usage: distro/build-rootfs.sh fedora|arch <modules.tar> <output.img>
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
distro=$1 modules=$(realpath "$2") out=$(realpath "$3")
R=/var/tmp/root
SIZE=7G		# grows to the whole partition on first boot
mkdir "$R"
mount --bind "$R" "$R"	# pacman wants the root to be a mount point
trap 'umount -R "$R" 2>/dev/null || true' EXIT

mounts() {
	mkdir -p "$R"/{proc,sys,dev,run}
	mount -t proc proc "$R/proc"
	mount -t sysfs -o ro sysfs "$R/sys"
	mount --rbind --make-rslave /dev "$R/dev"
	mount -t tmpfs tmpfs "$R/run"
}

case $distro in
fedora)
	mounts
	# Without weak dependencies, systemd-pam (user sessions) must be named.
	dnf -y -q --installroot="$R" --use-host-config --releasever=44 \
		--setopt=install_weak_deps=False --setopt=tsflags=nodocs \
		--exclude='kernel*' --exclude=linux-firmware install \
		@core systemd-pam gdm gnome-shell gnome-bluetooth gnome-session-wayland-session gnome-control-center \
		gnome-keyring nautilus ptyxis gnome-text-editor firefox xdg-user-dirs-gtk \
		xdg-desktop-portal-gnome mesa-dri-drivers mesa-libGL mesa-libEGL \
		NetworkManager-wifi wpa_supplicant wireless-regdb bluez pipewire-pulseaudio \
		wireplumber iio-sensor-proxy zram-generator openssh-server dconf kmod sudo \
		e2fsprogs glibc-langpack-ko glibc-langpack-en google-noto-sans-cjk-vf-fonts \
		google-noto-sans-fonts ibus-hangul usbutils waydroid
	dnf -y -q --installroot="$R" clean all
	;;
arch)
	# HTTP only, so check the builder's signature.
	url=http://os.archlinuxarm.org/os/ArchLinuxARM-aarch64-latest.tar.gz
	curl -fsSL --retry 3 -o /var/tmp/alarm.tar.gz "$url"
	curl -fsSL --retry 3 -o /var/tmp/alarm.sig "$url.sig"
	export GNUPGHOME=/var/tmp/gpg
	mkdir -m 700 "$GNUPGHOME"
	gpg --batch --keyserver hkps://keyserver.ubuntu.com \
		--recv-keys 68B3537F39A313B3E574D06777193F152BDBE6A6
	gpg --batch --status-fd 1 --verify /var/tmp/alarm.sig /var/tmp/alarm.tar.gz |
		grep -q 'VALIDSIG .*68B3537F39A313B3E574D06777193F152BDBE6A6'
	bsdtar -xpf /var/tmp/alarm.tar.gz -C "$R"
	rm /var/tmp/alarm.tar.gz
	mounts
	mv "$R/etc/resolv.conf" "$R/etc/resolv.conf.orig"
	cp /etc/resolv.conf "$R/etc/resolv.conf"
	# pacman's sandbox needs Landlock, which this kernel does not have.
	sed -i -e '/^\[options\]/a DisableSandbox\nIgnorePkg = linux-aarch64 linux-firmware' \
		"$R/etc/pacman.conf"
	chroot "$R" /bin/bash -euxo pipefail -c '
		pacman-key --init
		pacman-key --populate archlinuxarm
		pacman -Rns --noconfirm linux-aarch64
		pacman -Syu --noconfirm --needed gdm gnome-shell gnome-control-center \
			evolution-data-server gnome-keyring nautilus gnome-console gnome-text-editor firefox \
			xdg-user-dirs-gtk xdg-desktop-portal-gnome mesa networkmanager \
			wpa_supplicant wireless-regdb bluez bluez-utils pipewire-pulse \
			wireplumber iio-sensor-proxy zram-generator openssh dconf kmod sudo \
			e2fsprogs noto-fonts noto-fonts-cjk ibus-hangul usbutils waydroid
		userdel -r alarm
		systemctl disable systemd-networkd
		gpgconf --homedir /etc/pacman.d/gnupg --kill all
		rm -rf /var/cache/pacman/pkg/*'
	rm "$R/etc/resolv.conf"
	mv "$R/etc/resolv.conf.orig" "$R/etc/resolv.conf"
	chroot "$R" systemctl enable systemd-resolved
	;;
*)
	echo "unknown distribution: $distro" >&2
	exit 1
	;;
esac

tar -xf "$modules" -C "$R" --keep-directory-symlink
# Motion sensor (screen rotation) firmware, published in the LineageOS kernel.
fw="$R/usr/lib/firmware/sensorhub"
mkdir -p "$fw"
for n in shub_bl shub_exynos9611_gta4xl; do
	curl -fsSL --retry 3 -o /var/tmp/$n.ihex "https://raw.githubusercontent.com/LineageOS/android_kernel_samsung_gta4xl/8d1f7a68b0d0eef5aa6a12479429333e27482673/firmware/sensorhub/$n.fw.ihex"
	objcopy -I ihex -O binary /var/tmp/$n.ihex "$fw/$n.fw"
done
sha256sum -c - <<EOF
f557ce69d0bc586312b7140aa88c47679d9766fedb4709a3e2ef14742dc456b7  $fw/shub_bl.fw
fd9048544c65c1e1eade71c30a0be1b518135272cb22574ad6a359641fa5c624  $fw/shub_exynos9611_gta4xl.fw
EOF
cp -r "$here/rootfs/." "$R/"
chmod 755 "$R"/usr/local/bin/gta4xl-*
install -m 755 "$here/setup-root.sh" "$R/setup-root.sh"
chroot "$R" /setup-root.sh "$distro"
rm "$R/setup-root.sh"

umount -R "$R"
trap - EXIT
du -sh "$R"
# Recovery's 4.14 kernel has to mount this too, hence no orphan_file.
truncate -s "$SIZE" "$out"
mkfs.ext4 -q -F -L gta4xl-linux -O ^orphan_file -d "$R" "$out"
e2fsck -fn "$out"
