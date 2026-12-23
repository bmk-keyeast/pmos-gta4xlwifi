#!/bin/sh
# Runs inside the new root, after its packages and distro/rootfs are in place.
set -eu
distro=$1

echo "gta4xl-$distro" >/etc/hostname
echo LANG=ko_KR.UTF-8 >/etc/locale.conf
ln -sf ../usr/share/zoneinfo/Asia/Seoul /etc/localtime
if [ -f /etc/locale.gen ]; then
	printf 'ko_KR.UTF-8 UTF-8\nen_US.UTF-8 UTF-8\n' >/etc/locale.gen
	locale-gen
fi

# Logins need pam_systemd to get a user session.
if command -v authselect >/dev/null; then
	echo "authselect before: $(authselect current 2>&1 | tr '\n' ' ')"
	grep -c pam_systemd /etc/pam.d/system-auth || true
	authselect select local --force --nobackup
	grep pam_systemd /etc/pam.d/system-auth
fi

id linux >/dev/null 2>&1 || useradd -m -u 1000 -s /bin/bash linux
echo 'linux:linux' | chpasswd
passwd -l root
for g in wheel video input audio render; do
	getent group "$g" >/dev/null && usermod -aG "$g" linux
done
echo '%wheel ALL=(ALL:ALL) ALL' >/etc/sudoers.d/wheel
chmod 440 /etc/sudoers.d/wheel

cat >/etc/gdm/custom.conf <<'EOF'
[daemon]
AutomaticLoginEnable=true
AutomaticLogin=linux
EOF
dconf update
[ ! -f /etc/selinux/config ] || sed -i 's/^SELINUX=.*/SELINUX=disabled/' /etc/selinux/config

for m in /usr/lib/modules/*; do depmod "${m##*/}"; done
systemctl set-default graphical.target
systemctl enable gdm NetworkManager bluetooth gta4xl-fbcon
systemctl disable sshd
systemctl mask sleep.target suspend.target hibernate.target hybrid-sleep.target \
	NetworkManager-wait-online.service
# No netfilter in this kernel.
[ ! -f /usr/lib/systemd/system/firewalld.service ] || systemctl mask firewalld
systemd-analyze verify --man=no /etc/systemd/system/gta4xl-*.service

# Unique per tablet: made again on first start.
rm -f /etc/ssh/ssh_host_* /var/lib/dbus/machine-id
: >/etc/machine-id
