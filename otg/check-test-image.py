#!/usr/bin/env python3
"""Check a test boot.img: otg/check-test-image.py <prepared directory>"""
import struct
import sys
from pathlib import Path

BOOT_PARTITION = 61865984  # measured on SM-P610, see HANDOFF.md
port = Path(sys.argv[1])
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
init = (Path(__file__).parent/'test-init').read_bytes()
assert init in (port/'build/upstream-initramfs.cpio').read_bytes(), 'wrong init'

config = (port/'build/kernel-upstream/.config').read_text().splitlines()
for on in ['GTA4XL_SM5713_OTG', 'USB_XHCI_PLATFORM', 'USB_STORAGE', 'USB_HID', 'BLK_DEV_SD',
           'USB_CONFIGFS_ACM', 'FB_SIMPLE', 'FRAMEBUFFER_CONSOLE', 'PSTORE_RAM', 'S3C2410_WATCHDOG']:
    assert f'CONFIG_{on}=y' in config, f'{on} is off'
for off in ['DRM', 'SOUND', 'MEDIA_SUPPORT', 'SCSI_UFSHCD']:
    assert not any(l.startswith(f'CONFIG_{off}=') for l in config), f'{off} is on'
print(f'{image.name}: {new["size"]} bytes, all checks passed')
