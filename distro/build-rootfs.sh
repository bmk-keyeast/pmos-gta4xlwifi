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
	dnf -y -q --installroot="$R" --use-host-config --releasever=44 \
		--setopt=install_weak_deps=False --setopt=tsflags=nodocs \
		--exclude='kernel*' --exclude=linux-firmware install \
		@core gdm gnome-shell gnome-session-wayland-session gnome-control-center \
		gnome-keyring nautilus ptyxis gnome-text-editor firefox xdg-user-dirs-gtk \
		xdg-desktop-portal-gnome mesa-dri-drivers mesa-libGL mesa-libEGL \
		NetworkManager-wifi wpa_supplicant wireless-regdb bluez pipewire-pulseaudio \
		wireplumber iio-sensor-proxy zram-generator openssh-server dconf dbus-daemon kmod sudo \
		e2fsprogs glibc-langpack-ko glibc-langpack-en google-noto-sans-cjk-vf-fonts \
		google-noto-sans-fonts ibus-hangul usbutils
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
			gnome-keyring nautilus gnome-console gnome-text-editor firefox \
			xdg-user-dirs-gtk xdg-desktop-portal-gnome mesa networkmanager \
			wpa_supplicant wireless-regdb bluez bluez-utils pipewire-pulse \
			wireplumber iio-sensor-proxy zram-generator openssh dconf kmod sudo \
			e2fsprogs noto-fonts noto-fonts-cjk ibus-hangul usbutils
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
cp -r --no-preserve=ownership "$here/rootfs/." "$R/"
chmod 755 "$R"/usr/local/sbin/gta4xl-*
install -m 755 "$here/setup-root.sh" "$R/setup-root.sh"
chroot "$R" /setup-root.sh "$distro"
rm "$R/setup-root.sh"

# Does GNOME start on this root? No GPU needed: headless with software GL.
cat >"$R/smoke.sh" <<'EOF'
export XDG_RUNTIME_DIR=/tmp/xdg HOME=/home/linux LIBGL_ALWAYS_SOFTWARE=1
mkdir -m 700 $XDG_RUNTIME_DIR
timeout 40 dbus-run-session -- sh -c '
	gnome-shell --headless --wayland --virtual-monitor 2000x1200 >/tmp/shell.log 2>&1 &
	for i in $(seq 30); do
		sleep 1
		gdbus call --session -d org.gnome.Shell -o /org/gnome/Shell \
			-m org.freedesktop.DBus.Properties.Get org.gnome.Shell ShellVersion && exit 0
	done 2>/dev/null
	tail -30 /tmp/shell.log
	exit 1'
EOF
mount -t tmpfs tmpfs "$R/tmp"
chmod 1777 "$R/tmp"
chroot --userspec=1000:1000 "$R" bash /smoke.sh
umount "$R/tmp"
rm -rf "$R/smoke.sh" "$R"/home/linux/{.cache,.local,.config}

umount -R "$R"
trap - EXIT
du -sh "$R"
# Recovery's 4.14 kernel has to mount this too, hence no orphan_file.
truncate -s "$SIZE" "$out"
mkfs.ext4 -q -F -L gta4xl-linux -O ^orphan_file -d "$R" "$out"
e2fsck -fn "$out"
