#!/bin/bash
# Boot a root image with systemd-nspawn and start GNOME Shell headless in a real
# user session, with software rendering. Leaves the image unchanged. Says
# nothing about the tablet's kernel, GPU or display. Usage: test-rootfs.sh <img>
set -euo pipefail
T=$(mktemp -d)
M=gta4xl
mkdir "$T"/{ro,rw,root}
mount -o loop,ro,noload "$1" "$T/ro"
mount -t tmpfs tmpfs "$T/rw"
mkdir "$T"/rw/{up,work}
mount -t overlay -o "lowerdir=$T/ro,upperdir=$T/rw/up,workdir=$T/rw/work" overlay "$T/root"
systemd-nspawn -q -b -M $M -D "$T/root" --private-network --console=pipe >"$T/console" 2>&1 &
cleanup() {
	machinectl terminate $M 2>/dev/null || true
	wait || true
	umount "$T/root" "$T/rw" "$T/ro"
}
trap cleanup EXIT
in_vm() { timeout 90 systemd-run -q -M $M --pipe --wait "$@"; }

for _ in $(seq 60); do
	state=$(systemctl -M $M is-system-running 2>/dev/null || true)
	case $state in running | degraded) break ;; esac
	sleep 2
done
echo "state: $state"
[ "$state" = running ] || [ "$state" = degraded ] || {
	systemctl -M $M list-jobs --no-pager || true
	tail -40 "$T/console"
	exit 1
}
in_vm systemctl --failed --no-pager --no-legend --plain
in_vm systemctl is-active NetworkManager systemd-logind dbus gdm || true
in_vm bash -c '. /etc/os-release; echo "$PRETTY_NAME"; uname -m; localectl status; id linux; cat /etc/fstab; systemd-analyze'
# Fails if suspend is masked or Waydroid does not start.
in_vm bash -ec 'systemctl is-enabled suspend.target systemd-timesyncd.service; waydroid --version'
in_vm journalctl -b -p err --no-pager -o cat | sort | uniq -c | tail -30

in_vm bash -c 'systemctl --global is-enabled dbus.socket dbus.service pipewire.socket; loginctl --no-legend' || true
in_vm systemctl stop gdm
in_vm loginctl terminate-user linux 2>/dev/null || true
sleep 3
in_vm --uid=linux -p PAMName=login -E LIBGL_ALWAYS_SOFTWARE=1 bash -c '
	gnome-shell --headless --wayland --virtual-monitor 2000x1200 >/tmp/shell.log 2>&1 &
	for i in $(seq 40); do
		sleep 1
		if v=$(gdbus call --session -d org.gnome.Shell -o /org/gnome/Shell \
			-m org.freedesktop.DBus.Properties.Get org.gnome.Shell ShellVersion 2>/dev/null); then
			sleep 5
			kill -0 $! || break
			echo "GNOME Shell runs: $v"
			gsettings get org.gnome.desktop.input-sources sources
			grep -E "CRITICAL|JS ERROR" /tmp/shell.log | head
			exit 0
		fi
	done
	echo "--- session"
	env | grep -E "XDG|DBUS"
	ls -la "/run/user/$(id -u)"
	systemctl --user list-units --no-pager --plain "dbus*" "*.socket"
	systemctl status --no-pager -n 20 "user@$(id -u)"
	cat /etc/pam.d/login /etc/pam.d/system-auth
	echo "--- shell"
	tail -40 /tmp/shell.log
	exit 1' || {
	in_vm journalctl -b --no-pager -o short-monotonic -t systemd-logind -t systemd-run -t '(bash)' -t bash -n 40
	in_vm journalctl -b --no-pager -g 'pam|session|logind' -n 40
	exit 1
}
