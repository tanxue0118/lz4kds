/* SPDX-License-Identifier: GPL-2.0-or-later */
/*
 * ports/android15-6.6/zram_sddc_port.h
 * ACK common-android15-6.6 / KMI android15-8 的 SDDC port 实现
 *
 * 本内核特征：
 *   - zram_table_entry 只有 unsigned long flags，无 lock 成员
 *   - 槽位锁 = bit_spin_lock(ZRAM_LOCK, &flags)
 *   - 外部后处理占用标记 = ZRAM_UNDER_WB
 *   - XArray：删除 __xa_erase，预约发布 __xa_store（务必保留，勿改成 __xa_insert）
 *   - mutation stamp = u32 + 按需分块惰性分配（本内核专属优化）
 *   - observe_pending = vzalloc
 *   - zcomp_decompress 无 comp 参数
 *
 * 注：自动导出符号受 CONFIG_TRIM_UNUSED_KSYMS=y 裁剪，
 *     xas_store 未导出，所以只能用 __xa_store / __xa_erase。
 */
#ifndef _ZRAM_SDDC_PORT_H_
#define _ZRAM_SDDC_PORT_H_

#include <linux/xarray.h>
#include <linux/bit_spinlock.h>
#include <linux/vmalloc.h>
#include <linux/slab.h>
#include <linux/spinlock.h>

#include "../zram_drv.h"
#include "zram_sddc.h"

/* ============================================================ 2) flag 映射 */
#define ZRAM_SDDC_PORT_FOREIGN_SLOT_FLAG	ZRAM_UNDER_WB

/* ============================================================ 4) stamp 类型
 *
 * 6.6 的 zram_table_entry 没有 gen 字段，用 u32 把占用压到最小；
 * 分块惰性分配把 22 GiB 的元数据从 44 MiB 降到 22.6 KiB 指针表 + 按需 4 KiB 块。
 */
typedef u32 zram_sddc_stamp_t;

#define ZRAM_SDDC_MUTATION_CHUNK_BITS	10U
#define ZRAM_SDDC_MUTATION_CHUNK	(1U << ZRAM_SDDC_MUTATION_CHUNK_BITS)
#define ZRAM_SDDC_MUTATION_CHUNKS(nr)	(DIV_ROUND_UP((nr), ZRAM_SDDC_MUTATION_CHUNK))

/* ============================================================ 1) 槽位锁 */
static inline void zram_sddc_port_slot_lock(struct zram *zram, u32 index)
{
	bit_spin_lock(ZRAM_LOCK, &zram->table[index].flags);
}

static inline void zram_sddc_port_slot_unlock(struct zram *zram, u32 index)
{
	bit_spin_unlock(ZRAM_LOCK, &zram->table[index].flags);
}

static inline bool zram_sddc_port_slot_trylock(struct zram *zram, u32 index)
{
	return bit_spin_trylock(ZRAM_LOCK, &zram->table[index].flags);
}

/* ============================================================ 3) XArray 原语
 *
 * 6.6 必须用 __xa_store 做“预约发布”：
 *   - xas_store() 未导出（TRIM_UNUSED_KSYMS 裁掉），编译能过但加载会报未知符号
 *   - __xa_insert() 会在“正好是自己那条预约”上报 -EBUSY，KUnit 三个用例失败
 * 这两条是本内核踩过的坑，改动时不要覆盖。
 */

static inline bool zram_sddc_port_xa_release_reservation(struct xarray *xa,
							 unsigned long index)
{
	return __xa_erase(xa, index) == XA_ZERO_ENTRY;
}

static inline void *zram_sddc_port_xa_erase_if(struct xarray *xa,
					      unsigned long index, void *expect)
{
	if (!expect)
		return NULL;
	if (__xa_erase(xa, index) != expect)
		return NULL;
	return expect;
}

static inline bool zram_sddc_port_xa_publish_state(struct zram_sddc *sddc,
						   u32 index,
						   struct zram_sddc_slot_state *state)
{
	if (!state)
		return false;
	return !xa_is_err(__xa_store(&sddc->slot_states, index, state,
				     GFP_ATOMIC));
}

static inline bool zram_sddc_port_xa_publish_ref(struct zram_sddc *sddc,
						 struct zram_sddc_ref *ref)
{
	return !xa_is_err(__xa_store(&sddc->refs, ref->cookie.id, ref,
				    GFP_ATOMIC));
}

/* ============================================================ 4) stamp 实现
 * 分块惰性分配：只预分配“块指针表”，每个块在首次观察该 slot 时才 kzalloc。
 */
static inline zram_sddc_stamp_t *
zram_sddc_port_stamp_chunk(struct zram_sddc *sddc, u32 index)
{
	u32 chunk = index >> ZRAM_SDDC_MUTATION_CHUNK_BITS;

	if (!sddc->mutation_seq ||
	    chunk >= ZRAM_SDDC_MUTATION_CHUNKS(sddc->nr_slots))
		return NULL;
	return sddc->mutation_seq[chunk];
}

static inline zram_sddc_stamp_t
zram_sddc_port_stamp_get(struct zram_sddc *sddc, u32 index)
{
	zram_sddc_stamp_t *chunk = zram_sddc_port_stamp_chunk(sddc, index);

	/* 未观察过的块读作 0，与新预约 slot 的初值一致，调用方无需特殊处理。 */
	if (!chunk)
		return 0;
	return chunk[index & (ZRAM_SDDC_MUTATION_CHUNK - 1)];
}

static inline zram_sddc_stamp_t *
zram_sddc_port_stamp_ensure(struct zram_sddc *sddc, u32 index)
{
	u32 chunk = index >> ZRAM_SDDC_MUTATION_CHUNK_BITS;
	zram_sddc_stamp_t *p, *old;

	if (!sddc->mutation_seq ||
	    chunk >= ZRAM_SDDC_MUTATION_CHUNKS(sddc->nr_slots))
		return NULL;

	p = sddc->mutation_seq[chunk];
	if (p)
		return p;

	p = kzalloc(sizeof(*p) * ZRAM_SDDC_MUTATION_CHUNK, GFP_ATOMIC);
	if (!p)
		return NULL;
	/* 竞态下别的 observer 可能已装了自己的块，保留它的、丢掉自己的。 */
	old = cmpxchg(&sddc->mutation_seq[chunk], NULL, p);
	if (old) {
		kfree(p);
		return old;
	}
	return p;
}

static inline void zram_sddc_port_stamp_advance(struct zram_sddc *sddc, u32 index)
{
	zram_sddc_stamp_t *chunk = zram_sddc_port_stamp_ensure(sddc, index);
	zram_sddc_stamp_t *stamp;

	if (!chunk)
		return;
	stamp = &chunk[index & (ZRAM_SDDC_MUTATION_CHUNK - 1)];
	if (!++*stamp)
		(*stamp)++;
}

static inline int zram_sddc_port_stamp_alloc(struct zram_sddc *sddc,
					     unsigned long nr_slots)
{
	sddc->mutation_seq = vzalloc(array_size(
				ZRAM_SDDC_MUTATION_CHUNKS(nr_slots),
				sizeof(*sddc->mutation_seq)));
	return sddc->mutation_seq ? 0 : -ENOMEM;
}

static inline void zram_sddc_port_stamp_free(struct zram_sddc *sddc)
{
	u32 n, i;

	if (!sddc->mutation_seq)
		return;
	n = (u32)ZRAM_SDDC_MUTATION_CHUNKS(sddc->nr_slots);
	for (i = 0; i < n; i++)
		kfree(sddc->mutation_seq[i]);
	vfree(sddc->mutation_seq);
	sddc->mutation_seq = NULL;
}

/* ============================================================ 5) pending 位图
 *
 * 用 vzalloc 而不是 bitmap_zalloc：22.14 GiB ≈ 725 KB 位图，
 * bitmap_zalloc 走 kmalloc 需要 order-8 连续物理页，开机早期几乎拿不到。
 */
static inline int zram_sddc_port_pending_alloc(struct zram_sddc *sddc,
					       unsigned long nr_slots)
{
	sddc->observe_pending = vzalloc(BITS_TO_LONGS(nr_slots) *
					sizeof(unsigned long));
	return sddc->observe_pending ? 0 : -ENOMEM;
}

static inline void zram_sddc_port_pending_free(struct zram_sddc *sddc)
{
	vfree(sddc->observe_pending);
	sddc->observe_pending = NULL;
}

/* ============================================================ 6) zcomp 解压 */
static inline int zram_sddc_port_zcomp_decompress(struct zcomp *comp,
						 struct zcomp_strm *zstrm,
						 const void *src,
						 unsigned int src_len,
						 void *dst)
{
	/* 6.6 的 zcomp_decompress() 不接受 comp，comp 由 zstrm->ops 隐含。 */
	(void)comp;
	return zcomp_decompress(zstrm, src, src_len, dst);
}

/* ============================================================ 7) KUnit 钩子 */
#if IS_ENABLED(CONFIG_ZRAM_SDDC_KUNIT_TEST)
static inline void zram_sddc_port_test_init(struct zram_sddc_test_ctx *ctx)
{
	/* 6.6 的位锁由零值 flags 隐式初始化，无需额外动作。 */
	(void)ctx;
}
#endif

#endif /* _ZRAM_SDDC_PORT_H_ */
