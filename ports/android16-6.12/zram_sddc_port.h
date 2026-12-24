/* SPDX-License-Identifier: GPL-2.0-or-later */
/*
 * ports/android16-6.12/zram_sddc_port.h
 * ACK common-android16-6.12 / KMI android16-6 的 SDDC port 实现（主线）
 *
 * 本内核特征：
 *   - zram_table_entry 有真实的 spinlock_t lock
 *   - 槽位锁 = spin_lock(&table[i].lock)
 *   - 外部后处理占用标记 = ZRAM_PP_SLOT（6.12 已删除 ZRAM_UNDER_WB）
 *   - XArray：xas_store() + xas_error()（本内核 xas_store 已导出）
 *   - mutation stamp = u64 平铺数组
 *   - observe_pending = bitmap_zalloc
 *   - zcomp_decompress 需要 comp 参数
 */
#ifndef _ZRAM_SDDC_PORT_H_
#define _ZRAM_SDDC_PORT_H_

#include <linux/xarray.h>
#include <linux/bitmap.h>
#include <linux/vmalloc.h>
#include <linux/slab.h>
#include <linux/spinlock.h>

#include "../zram_drv.h"
#include "zram_sddc.h"

/* ============================================================ 2) flag 映射 */
#define ZRAM_SDDC_PORT_FOREIGN_SLOT_FLAG	ZRAM_PP_SLOT

/* ============================================================ 4) stamp 类型 */
typedef u64 zram_sddc_stamp_t;

/* ============================================================ 1) 槽位锁 */
static inline void zram_sddc_port_slot_lock(struct zram *zram, u32 index)
{
	spin_lock(&zram->table[index].lock);
}

static inline void zram_sddc_port_slot_unlock(struct zram *zram, u32 index)
{
	spin_unlock(&zram->table[index].lock);
}

static inline bool zram_sddc_port_slot_trylock(struct zram *zram, u32 index)
{
	return spin_trylock(&zram->table[index].lock);
}

/* ============================================================ 3) XArray 原语
 * 6.12 的 xas_store() 已导出，用游标 + xas_error() 判分配失败。
 */

static inline bool zram_sddc_port_xa_release_reservation(struct xarray *xa,
							 unsigned long index)
{
	XA_STATE(xas, xa, index);
	bool released = false;

	if (xas_load(&xas) == XA_ZERO_ENTRY) {
		xas_store(&xas, NULL);
		released = !xas_error(&xas);
	}
	return released;
}

static inline void *zram_sddc_port_xa_erase_if(struct xarray *xa,
					      unsigned long index, void *expect)
{
	XA_STATE(xas, xa, index);
	void *removed = NULL;

	if (!expect)
		return NULL;
	if (xas_load(&xas) == expect) {
		xas_store(&xas, NULL);
		if (!xas_error(&xas))
			removed = expect;
	}
	return removed;
}

static inline bool zram_sddc_port_xa_publish_state(struct zram_sddc *sddc,
						   u32 index,
						   struct zram_sddc_slot_state *state)
{
	XA_STATE(xas, &sddc->slot_states, index);
	bool installed = false;

	if (!state)
		return false;
	if (xas_load(&xas) == XA_ZERO_ENTRY) {
		xas_store(&xas, state);
		installed = !xas_error(&xas);
	}
	return installed;
}

static inline bool zram_sddc_port_xa_publish_ref(struct zram_sddc *sddc,
						 struct zram_sddc_ref *ref)
{
	XA_STATE(xas, &sddc->refs, ref->cookie.id);
	bool published = false;

	if (xas_load(&xas) == XA_ZERO_ENTRY) {
		xas_store(&xas, ref);
		published = !xas_error(&xas);
	}
	return published;
}

/* ============================================================ 4) stamp 实现
 * 平铺 u64 数组，直接下标存取。
 */
static inline zram_sddc_stamp_t
zram_sddc_port_stamp_get(struct zram_sddc *sddc, u32 index)
{
	if (!sddc->mutation_seq || index >= sddc->nr_slots)
		return 0;
	return sddc->mutation_seq[index];
}

static inline void zram_sddc_port_stamp_advance(struct zram_sddc *sddc, u32 index)
{
	if (!sddc->mutation_seq || index >= sddc->nr_slots)
		return;
	if (!++sddc->mutation_seq[index])
		sddc->mutation_seq[index]++;
}

static inline int zram_sddc_port_stamp_alloc(struct zram_sddc *sddc,
					     unsigned long nr_slots)
{
	sddc->mutation_seq = vzalloc(array_size(nr_slots,
						sizeof(*sddc->mutation_seq)));
	return sddc->mutation_seq ? 0 : -ENOMEM;
}

static inline void zram_sddc_port_stamp_free(struct zram_sddc *sddc)
{
	vfree(sddc->mutation_seq);
	sddc->mutation_seq = NULL;
}

/* ============================================================ 5) pending 位图 */
static inline int zram_sddc_port_pending_alloc(struct zram_sddc *sddc,
					       unsigned long nr_slots)
{
	sddc->observe_pending = bitmap_zalloc((unsigned int)nr_slots,
					      GFP_KERNEL | __GFP_NOWARN);
	return sddc->observe_pending ? 0 : -ENOMEM;
}

static inline void zram_sddc_port_pending_free(struct zram_sddc *sddc)
{
	bitmap_free(sddc->observe_pending);
	sddc->observe_pending = NULL;
}

/* ============================================================ 6) zcomp 解压 */
static inline int zram_sddc_port_zcomp_decompress(struct zcomp *comp,
						 struct zcomp_strm *zstrm,
						 const void *src,
						 unsigned int src_len,
						 void *dst)
{
	return zcomp_decompress(comp, zstrm, src, src_len, dst);
}

/* ============================================================ 7) KUnit 钩子 */
#if IS_ENABLED(CONFIG_ZRAM_SDDC_KUNIT_TEST)
static inline void zram_sddc_port_test_init(struct zram_sddc_test_ctx *ctx)
{
	unsigned int i;

	/* 6.12 每个表项是真实 spinlock_t，必须显式初始化。 */
	for (i = 0; i < ZRAM_SDDC_TEST_SLOTS; i++)
		spin_lock_init(&ctx->table[i].lock);
	ctx->comp.params = &ctx->zram.params[ZRAM_PRIMARY_COMP];
}
#endif

#endif /* _ZRAM_SDDC_PORT_H_ */
