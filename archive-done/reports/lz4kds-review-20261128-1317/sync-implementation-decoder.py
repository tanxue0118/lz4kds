import pathlib
import re
import subprocess
import sys

root = pathlib.Path(__file__).resolve().parents[2] / 'lz4kds'
relative = 'drivers/block/zram/sddc/lz4kd/lz4kd_decode.c'
source = (root / 'shared/sddc-core/lz4kd/lz4kd_decode.c').read_text(encoding='utf-8')
if not source.endswith('\n'):
    raise SystemExit('decoder missing final newline')
blob = subprocess.check_output(['git', 'hash-object', '--stdin'], input=source.encode()).decode().strip()
header = f'diff --git a/{relative} b/{relative}\n'
replacement = (header + f'new file mode 100644\nindex 0000000..{blob[:7]}\n'
               f'--- /dev/null\n+++ b/{relative}\n@@ -0,0 +1,{len(source.splitlines())} @@\n'
               + ''.join('+' + line for line in source.splitlines(keepends=True)))
for target in sys.argv[1:]:
    candidates = list((root / '_publish/patches/ack' / target).glob('0001-*.patch'))
    if len(candidates) != 1:
        raise SystemExit(f'{target}: expected exactly one patch')
    patch = candidates[0]
    original = patch.read_bytes().decode('utf-8')
    text = original.replace('\r\n', '\n')
    pattern = re.escape(header) + r'new file mode 100644\n.*?(?=^diff --git )'
    text, count = re.subn(pattern, lambda _: replacement, text, flags=re.M | re.S)
    if count != 1:
        raise SystemExit(f'{patch}: expected one decoder section, got {count}')
    if '\r\n' in original:
        text = text.replace('\n', '\r\n')
    patch.write_bytes(text.encode('utf-8'))
    print(f'{target}: decoder blob {blob}')
