#!/usr/bin/env python3
"""Assemble the Wi-Fi/Bluetooth driver: Samsung's files plus the port's patches.

Usage: distro/import-scsc.py <port's patches/upstream-wifi> <Samsung kernel tree> <new directory>
"""
import hashlib
import json
import subprocess
import sys
from pathlib import Path

patches, samsung, dest = map(Path, sys.argv[1:])
DIRS = {'core': 'drivers/misc/samsung/scsc', 'wlan': 'drivers/net/wireless/scsc',
        'bt': 'drivers/misc/samsung/scsc_bt', 'include': 'include'}

files = json.loads((patches/'import-sha256.json').read_text())
dest.mkdir()
for name, expected in files.items():
    top, rest = name.split('/', 1)
    data = (samsung/DIRS[top]/rest).read_bytes()
    if hashlib.sha256(data).hexdigest() != expected:
        sys.exit(f'{name} is not the version the port was made from')
    (dest/name).parent.mkdir(parents=True, exist_ok=True)
    (dest/name).write_bytes(data)
for patch in sorted(patches.glob('0*.patch')):
    subprocess.run(['patch', '--batch', '--quiet', '-p1', '-d', str(dest)],
                   stdin=patch.open('rb'), check=True)
print(f'{len(files)} files verified and patched')
