#!/usr/bin/env python3
"""Dump and compare __versions (modversions CRC) tables from two kernel modules."""
import struct
import sys

SHT_STRTAB = 3


def read_elf(path):
    data = open(path, "rb").read()
    if data[:4] != b"\x7fELF":
        raise SystemExit("not ELF: %s" % path)
    is64 = data[4] == 2
    little = data[5] == 1
    e = "<" if little else ">"
    if is64:
        e_shoff = struct.unpack_from(e + "Q", data, 0x28)[0]
        e_shentsize = struct.unpack_from(e + "H", data, 0x3A)[0]
        e_shnum = struct.unpack_from(e + "H", data, 0x3C)[0]
        e_shstrndx = struct.unpack_from(e + "H", data, 0x3E)[0]
    else:
        e_shoff = struct.unpack_from(e + "I", data, 0x20)[0]
        e_shentsize = struct.unpack_from(e + "H", data, 0x2E)[0]
        e_shnum = struct.unpack_from(e + "H", data, 0x30)[0]
        e_shstrndx = struct.unpack_from(e + "H", data, 0x32)[0]

    shdrs = []
    for i in range(e_shnum):
        off = e_shoff + i * e_shentsize
        if is64:
            name, stype, flags, addr, offset, size, link, info, align, entsize = \
                struct.unpack_from(e + "IIQQQQIIQQ", data, off)
        else:
            name, stype, flags, addr, offset, size, link, info, align, entsize = \
                struct.unpack_from(e + "IIIIIIIIII", data, off)
        shdrs.append(dict(name_off=name, type=stype, offset=offset,
                          size=size, link=link, entsize=entsize))

    strtab = shdrs[e_shstrndx]
    strdata = data[strtab["offset"]:strtab["offset"] + strtab["size"]]

    def sname(off):
        end = strdata.find(b"\0", off)
        return strdata[off:end].decode("latin-1")

    for sh in shdrs:
        sh["name"] = sname(sh["name_off"])
    return data, shdrs, is64, e


def versions(path):
    data, shdrs, is64, e = read_elf(path)
    for sh in shdrs:
        if sh["name"] != "__versions":
            continue
        rec = 64 if is64 else 60
        n = sh["size"] // rec
        out = {}
        for i in range(n):
            off = sh["offset"] + i * rec
            if is64:
                crc = struct.unpack_from(e + "Q", data, off)[0]
                name = data[off + 8:off + 8 + 56]
            else:
                crc = struct.unpack_from(e + "I", data, off)[0]
                name = data[off + 4:off + 4 + 56]
            sym = name.split(b"\0")[0].decode("latin-1")
            out[sym] = crc
        return out
    return {}


def main() -> int:
    if len(sys.argv) < 3:
        raise SystemExit("usage: crc_cmp.py A.ko B.ko")
    a_path, b_path = sys.argv[1], sys.argv[2]
    a = versions(a_path)
    b = versions(b_path)
    print("%s : %d versions" % (a_path, len(a)))
    print("%s : %d versions" % (b_path, len(b)))
    if not a or not b:
        print("!! one side has no __versions section")
        return 1

    same = [k for k in a if k in b and a[k] == b[k]]
    diff = [(k, a[k], b[k]) for k in a if k in b and a[k] != b[k]]
    only_a = sorted(set(a) - set(b))
    only_b = sorted(set(b) - set(a))
    print()
    print("identical CRC : %d" % len(same))
    print("CRC mismatch  : %d" % len(diff))
    for k, x, y in diff:
        print("   %-34s 0x%08x vs 0x%08x" % (k, x, y))
    print("only in A     : %d  %s" % (len(only_a), only_a))
    print("only in B     : %d  %s" % (len(only_b), only_b))
    return 0


if __name__ == "__main__":
    sys.exit(main())
