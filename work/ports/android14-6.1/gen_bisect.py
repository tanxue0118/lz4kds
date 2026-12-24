#!/usr/bin/env python3
"""Generate 0002: gate SDDC behind a module parameter, default OFF.

Purpose: bisect build. If the device boots and stays up with SDDC disabled,
the fault is in the SDDC similarity/delta layer; if it still reboots, the fault
is in the zcomp/codec wiring or the zram hook layer.
"""
import difflib
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REL = "drivers/block/zram/sddc/zram_sddc.c"
SRC = os.path.join(HERE, "new", REL.replace("/", os.sep))
OUT = os.path.join(HERE, "out", "0002-sddc-gate-bisect.patch")

OLD_A = """int zram_sddc_create(struct zram *zram, unsigned long nr_pages)
{
	struct zram_sddc *sddc;
	unsigned int i;

	if (!zram)
		return -EINVAL;
"""

NEW_A = """/*
 * Bisect switch: with sddc=0 the driver keeps the lz4kds single-page codec and
 * skips the whole similarity/delta layer.  Default is off in this build so a
 * device that crashes with SDDC on can still boot and report.
 */
static bool zram_sddc_enabled;
module_param_named(sddc, zram_sddc_enabled, bool, 0644);
MODULE_PARM_DESC(sddc, "SDDC similarity/delta layer (1=on, 0=lz4kds single-page only)");

int zram_sddc_create(struct zram *zram, unsigned long nr_pages)
{
	struct zram_sddc *sddc;
	unsigned int i;

	if (!zram)
		return -EINVAL;
	if (!zram_sddc_enabled) {
		pr_info("%s: SDDC disabled (zram.sddc=0), ordinary lz4kds only\\n",
			zram->disk->disk_name);
		return 0;
	}
"""


def main() -> int:
    old = open(SRC, encoding="utf-8").read()
    if old.count(OLD_A) != 1:
        raise SystemExit("anchor not found exactly once")
    new = old.replace(OLD_A, NEW_A)

    body = list(difflib.unified_diff(old.splitlines(), new.splitlines(),
                                     fromfile=f"a/{REL}", tofile=f"b/{REL}",
                                     n=3, lineterm=""))
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, "w", encoding="utf-8", newline="\n") as fh:
        fh.write(f"diff --git a/{REL} b/{REL}\n")
        fh.write("\n".join(body) + "\n")
    print(f"patch: {OUT} ({os.path.getsize(OUT)} bytes)")
    print("\n".join(body))
    return 0


if __name__ == "__main__":
    sys.exit(main())
