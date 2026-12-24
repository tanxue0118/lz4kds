/* SPDX-License-Identifier: GPL-2.0-or-later */

#ifndef __BACKEND_LZ4KDS_H__
#define __BACKEND_LZ4KDS_H__

#include "zcomp.h"

/*
 * Only referenced from zcomp.c inside #if IS_ENABLED(CONFIG_ZRAM_SDDC); the
 * object itself is linked by the Makefile under the same config symbol.
 */
extern const struct zcomp_ops backend_lz4kds;

#endif /* __BACKEND_LZ4KDS_H__ */
