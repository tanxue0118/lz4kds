"""Extract base files from the ACK git object store for patch regeneration."""
import subprocess
import sys
from pathlib import Path

ACK = Path(r'D:\download\ProcessKill\lz4kds\_publish\work\ack-android15-6.6')
TMP = Path(r'D:\download\ProcessKill\lz4kds\work\sddc-fix')

FILES = [
    'arch/arm64/configs/gki_defconfig',
    'drivers/block/zram/Kconfig',
    'drivers/block/zram/Makefile',
    'drivers/block/zram/zcomp.c',
    'drivers/block/zram/zcomp.h',
    'drivers/block/zram/zram_drv.c',
    'drivers/block/zram/zram_drv.h',
]

for f in FILES:
    for sub in ('base', 'new'):
        dest = TMP / sub / f
        dest.parent.mkdir(parents=True, exist_ok=True)
        if dest.exists():
            print(f'  keep {sub:4s} {dest.stat().st_size:7d} B  {f}')
            continue
        r = subprocess.run(['git', '-C', str(ACK), 'show', f'HEAD:{f}'],
                           capture_output=True)
        if r.returncode != 0:
            print(f'FAIL {sub} {f}: {r.stderr.decode(errors="replace")[:150]}')
            sys.exit(1)
        dest.write_bytes(r.stdout)
        print(f'  {sub:4s} {len(r.stdout):7d} B  {f}')
