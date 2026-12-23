#!/usr/bin/env python3
"""Check a boot.img: otg/check-test-image.py <prepared directory> [test|distro]"""
import struct
import sys
from pathlib import Path

BOOT_PARTITION = 61865984  # measured on SM-P610, see HANDOFF.md
port = Path(sys.argv[1])
distro = sys.argv[2:] == ['distro']
here = Path(__file__).resolve().parent
image = port/'artifacts/boot-upstream-peripherals-nofallback.img'


def parse(path):
    data = path.read_bytes()
    assert data[:8] == b'ANDROID!', path
    (ksize, kaddr, rsize, raddr, ssize, saddr, tags, page, version) = \
        struct.unpack('<9I', data[8:44])
    assert version == 2, version
    dsize, daddr = struct.unpack('<IQ', data[1648:1660])

    def pages(n):
        return (n + page - 1) // page * page
    koff = page
    roff = koff + pages(ksize)
    doff = roff + pages(rsize) + pages(ssize)
    return {'addresses': (kaddr, raddr, saddr, tags, page, daddr),
            'kernel': data[koff:koff + ksize], 'ramdisk': data[roff:roff + rsize],
            'dtb': data[doff:doff + dsize], 'size': len(data)}


new = parse(image)
old = parse(port/'backups/upstream/boot-before-upstream.img')
assert new['addresses'] == old['addresses'], 'load addresses changed'
# S-BOOT merges this one with the dtbo partition before it starts the payload.
assert new['dtb'] == old['dtb'] and b'__symbols__' in new['dtb'], 'outer dtb changed'
assert new['size'] <= BOOT_PARTITION, new['size']

out = port/'build/kernel-upstream/arch/arm64/boot'
for name, path in [('Image', out/'Image'),
                   ('dtb', out/'dts/exynos/exynos9610-gta4xl-peripherals.dtb'),
                   ('initramfs', port/'build/upstream-initramfs.cpio.xz')]:
    assert path.read_bytes() in new['kernel'], f'{name} is not in the uniLoader payload'
cpio = (port/'build/upstream-initramfs.cpio').read_bytes()
assert (here/'test-init').read_bytes() in cpio, 'test-init is not in the initramfs'
if distro:
    assert (here.parent/'distro/boot-init').read_bytes() in cpio, 'boot-init is missing'

config = (port/'build/kernel-upstream/.config').read_text().splitlines()
on_y = ['GTA4XL_SM5713_OTG', 'USB_XHCI_PLATFORM', 'USB_STORAGE', 'USB_HID', 'BLK_DEV_SD',
           'USB_CONFIGFS_ACM', 'FB_SIMPLE', 'FRAMEBUFFER_CONSOLE', 'PSTORE_RAM', 'S3C2410_WATCHDOG']
on_m, off = [], ['DRM', 'SOUND', 'MEDIA_SUPPORT', 'SCSI_UFSHCD']
if distro:
    on_y += ['EXT4_FS', 'SCSI_UFS_EXYNOS9610', 'MMC_DW_EXYNOS', 'CGROUPS', 'FANOTIFY', 'AUTOFS_FS',
             'CGROUP_BPF', 'KCMP', 'HIDRAW']
    on_m = ['DRM', 'DRM_PANFROST', 'DRM_EXYNOS9610', 'CFG80211', 'BT', 'SND_USB_AUDIO', 'ZRAM',
            'BT_HIDP', 'UHID', 'USB_RTL8152', 'USB_NET_AX88179_178A', 'USB_NET_CDCETHER']
    off = ['SND_SOC', 'SND_SOC_EXYNOS9610_ABOX']
for name in on_y:
    assert f'CONFIG_{name}=y' in config, f'{name} is not built in'
for name in on_m:
    assert f'CONFIG_{name}=m' in config or f'CONFIG_{name}=y' in config, f'{name} is off'
for name in off:
    assert not any(l.startswith(f'CONFIG_{name}=') for l in config), f'{name} is on'
if distro:
    # Kconfig drops options with unmet dependencies without a word.
    wanted = {}
    for line in (here.parent/'distro/kernel.config').read_text().splitlines():
        if line.startswith('CONFIG_'):
            wanted[line.split('=', 1)[0]] = line
    lost = [l for l in wanted.values()
            if l not in config and not (l.endswith('=m') and l[:-1] + 'y' in config)]
    assert not lost, f'options that did not take effect: {lost}'
print(f'{image.name}: {new["size"]} bytes, all checks passed')
