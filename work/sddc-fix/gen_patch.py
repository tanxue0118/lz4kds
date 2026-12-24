"""由 base/new 重新生成补丁，并用 git apply --check 验证。"""
import subprocess
import sys
from pathlib import Path

TMP = Path(r'D:\download\ProcessKill\lz4kds\work\sddc-fix')
BASE = TMP / 'base'
NEW = TMP / 'new'
OUT = TMP / '0001-zram-lz4kds.patch'

OLD = Path(r'D:\download\ProcessKill\lz4kds\_publish\patches\ack\common-android15-6.6\0001-zram-lz4kds.patch')

# Every file the patch touches, in the original order.
import re
FILES = []
for line in OLD.read_text(encoding='utf-8', errors='replace').splitlines():
    if line.startswith('diff --git '):
        m = re.search(r' b/(.+)$', line)
        if m:
            FILES.append(m.group(1))
print(f'原补丁涉及 {len(FILES)} 个文件')

# Build a pristine scratch tree: base-modified + no new files.
scratch = TMP / '_gen'
if scratch.exists():
    import shutil
    import subprocess as _sp
    _sp.run(['cmd', '/c', 'attrib', '-r', '/s', '/d', str(scratch) + '\\*'],
            capture_output=True)
    shutil.rmtree(scratch, ignore_errors=True)
    if scratch.exists():
        _sp.run(['cmd', '/c', 'rmdir', '/s', '/q', str(scratch)],
                capture_output=True)
scratch.mkdir(parents=True, exist_ok=True)

# Put BASE content for files that exist in base, then copy NEW over everything.
MODIFIED = [f for f in FILES if (BASE / f).exists()]
for f in MODIFIED:
    d = scratch / f
    d.parent.mkdir(parents=True, exist_ok=True)
    d.write_bytes((BASE / f).read_bytes())

# git init so we can produce a proper diff
subprocess.run(['git', 'init', '-q'], cwd=scratch, check=True)
subprocess.run(['git', 'add', '-A'], cwd=scratch, check=True)
subprocess.run(['git', '-c', 'user.email=a@b', '-c', 'user.name=x',
                'commit', '-qm', 'base'], cwd=scratch, check=True)

# Now overlay the NEW tree
for f in FILES:
    src = NEW / f
    if not src.exists():
        print(f'  MISSING in new: {f}')
        sys.exit(1)
    d = scratch / f
    d.parent.mkdir(parents=True, exist_ok=True)
    d.write_bytes(src.read_bytes())

subprocess.run(['git', 'add', '-A'], cwd=scratch, check=True)
diff = subprocess.run(['git', 'diff', '--cached', '--binary', 'HEAD'],
                      cwd=scratch, capture_output=True, check=True)
OUT.write_bytes(diff.stdout)
print(f'生成补丁 {len(diff.stdout)} B -> {OUT}')

# Verify it applies cleanly to a pristine base tree
check = TMP / '_check'
if check.exists():
    import shutil
    import subprocess as _sp2
    _sp2.run(['cmd', '/c', 'attrib', '-r', '/s', '/d', str(check) + '\\*'],
             capture_output=True)
    shutil.rmtree(check, ignore_errors=True)
    if check.exists():
        _sp2.run(['cmd', '/c', 'rmdir', '/s', '/q', str(check)],
                 capture_output=True)
check.mkdir(parents=True, exist_ok=True)
for f in MODIFIED:
    d = check / f
    d.parent.mkdir(parents=True, exist_ok=True)
    d.write_bytes((BASE / f).read_bytes())

r = subprocess.run(['git', 'apply', '-p1', '--check', str(OUT)],
                   cwd=check, capture_output=True)
print('git apply --check:', r.returncode)
if r.returncode != 0:
    print(r.stderr.decode(errors='replace')[:1500])
    sys.exit(1)
print('✅ 新补丁可干净应用到 329f9ae 基线')
