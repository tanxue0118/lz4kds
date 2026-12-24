import os
from pathlib import Path
import subprocess
import tempfile

root = Path(__file__).resolve().parents[2]
source = root / 'lz4kds/shared/sddc-core/lz4kd/lz4kd_decode.c'
program = r'''
#include <assert.h>
#include <stdio.h>
#include <string.h>
#define uint_fast32_t host_uint_fast32_t
#include <stdint.h>
#undef uint_fast32_t
static void checked_copy(void *dest, const void *source, size_t len)
{
    uintptr_t d = (uintptr_t)dest, s = (uintptr_t)source;
    assert(d < s ? s - d >= len : d - s >= len);
    memcpy(dest, source, len);
}
#define __builtin_memcpy checked_copy
#include "lz4kd_decode.c"
#undef __builtin_memcpy
static void append_tag(unsigned char **p, unsigned int tag)
{
    *(*p)++ = tag;
    *(*p)++ = tag >> 8;
    *(*p)++ = tag >> 16;
}
static void append_length(unsigned char **p, unsigned int len)
{
    while (len >= 255) {
        *(*p)++ = 255;
        len -= 255;
    }
    *(*p)++ = len;
}
static void test_wire(unsigned int offset, unsigned int len,
                      unsigned int output_slack, bool delta)
{
    unsigned char wire[80] = {0};
    unsigned char output[4200];
    unsigned char *dst = output + 32;
    unsigned char *p = wire + 1;
    unsigned int off_bits = delta ? BLOCK_8KB_LOG2 : BLOCK_4KB_LOG2;
    unsigned int nr_bits = delta ? NR_8KB_LOG2 : NR_4KB_LOG2;
    unsigned int repeat_mask = mask(TAG_BITS_MAX - off_bits - nr_bits);
    unsigned int excess = len - REPEAT_MIN;
    unsigned int lit = delta ? 0 : offset;
    memset(output, 0xf1, sizeof(output));
    for (unsigned int i = 0; i < offset; ++i) {
        unsigned char value = 17 * i + 5;
        if (delta)
            dst[(int)i - (int)offset] = value;
    }
    append_tag(&p, offset | ((excess < repeat_mask ? excess : repeat_mask) << off_bits)
                         | (lit << (TAG_BITS_MAX - nr_bits)));
    for (unsigned int i = 0; i < lit; ++i)
        *p++ = 17 * i + 5;
    if (excess >= repeat_mask)
        append_length(&p, excess - repeat_mask);
    append_tag(&p, 1U << (TAG_BITS_MAX - nr_bits));
    *p++ = 0xa5;
    unsigned int cap = lit + len + 1 + output_slack;
    assert(cap <= 4096 && (delta || p - wire != PATTERN_BYTES_MAX));
    int decoded = delta ? crystal_lz4kd_decode_delta(wire, dst - offset, dst, p - wire, cap)
                        : crystal_lz4kd_decode(wire, dst, p - wire, cap);
    assert(decoded == (int)(lit + len + 1));
    for (unsigned int i = 0; i < lit + len; ++i)
        assert(dst[i] == (unsigned char)(17 * (i % offset) + 5));
    assert(dst[lit + len] == 0xa5 && dst[cap] == 0xf1);
}
int main(void)
{
    unsigned char buffer[4160];
    unsigned int checks = 0;
    for (unsigned int offset = 1; offset < 16; ++offset) {
        for (unsigned int len = 4; len <= 4096; ++len) {
            memset(buffer, 0xf1, sizeof(buffer));
            unsigned char *dst = buffer + 32;
            for (unsigned int i = 0; i < offset; ++i)
                dst[i - (int)offset] = (unsigned char)(17 * i + 5);
            out_repeat(len, offset, dst, dst - offset);
            for (unsigned int i = 0; i < len; ++i)
                assert(dst[i] == (unsigned char)(17 * (i % offset) + 5));
            assert(dst[-(int)offset - 1] == 0xf1 && dst[len] == 0xf1);
            ++checks;
        }
    }
    printf("%u overlap repeat cases passed with checked copies and canaries\n", checks);
    checks = 0;
    for (unsigned int offset = 1; offset <= 32; ++offset)
        for (unsigned int len = 4; len <= 4000; len += 13)
            for (unsigned int slack = 0; slack <= 33; slack += 11) {
                test_wire(offset, len, slack, false);
                test_wire(offset, len, slack, true);
                checks += 2;
            }
    printf("%u ordinary and DELTA decode cases passed\n", checks);
}
'''.replace('dst[i - (int)offset]', 'dst[(int)i - (int)offset]')
with tempfile.TemporaryDirectory(prefix='lz4kd-review-') as directory:
    build = Path(directory)
    linux = build / 'linux'
    linux.mkdir()
    shims = {
        'overflow.h': '#define check_add_overflow __builtin_add_overflow\n',
        'stddef.h': '#include <stddef.h>\n',
        'string.h': '#include <string.h>\n',
        'types.h': '#include <stdbool.h>\n#define likely(x) (x)\n#define unlikely(x) (x)\n',
    }
    for name, text in shims.items():
        (linux / name).write_text(text)
    test = build / 'test.c'
    test.write_text(program)
    exe = build / ('test.exe' if os.name == 'nt' else 'test')
    for optimization in ('-O0', '-O3'):
        print(optimization, flush=True)
        subprocess.run(['gcc', '-std=gnu11', optimization, '-Wall', '-Wextra',
                        '-Werror', '-I', str(build), '-I', str(source.parent),
                        str(test), '-o', str(exe)], check=True)
        subprocess.run([str(exe)], check=True)
