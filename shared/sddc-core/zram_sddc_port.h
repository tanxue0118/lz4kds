/* SPDX-License-Identifier: GPL-2.0-or-later */
/*
 * zram_sddc_port.h —— 共享 SDDC 核心与内核 port 层之间的唯一契约
 *
 * 设计原则（对应 docs/SDDC 优化.md 第 6 节）：
 *   共享核心里只有 SDDC 业务逻辑（REF / ALIAS / DELTA / 索引 / observer /
 *   generation-cookie / 统计 / KUnit 业务用例）。
 *   凡是随内核版本变化的东西，全部收敛到这个头文件声明的原语里，
 *   由 ports/<target>/zram_sddc_port.h 提供实现。
 *
 * 共享核心**只** include 本头文件，不 include 任何内核内部布局头。
 *
 * 5 类内核差异（每类对应下面一组原语）：
 *   1) 槽位锁        ：6.6 = bit_spin_lock；6.12 = spinlock_t
 *   2) 外部占用 flag ：6.6 = ZRAM_UNDER_WB；6.12 = ZRAM_PP_SLOT
 *   3) XArray 发布   ：6.6 = __xa_store；6.12 = xas_store；kmi6 = __xa_insert
 *   4) mutation stamp：6.6 = u32 分块惰性分配；6.12 = u64 平铺
 *   5) zcomp 解压签名：6.6 无 comp 参数；6.12 需 comp
 */
#ifndef _ZRAM_SDDC_PORT_H_
#define _ZRAM_SDDC_PORT_H_

#include <linux/types.h>

struct zram;
struct zram_sddc;
struct zram_sddc_ref;
struct zram_sddc_slot_state;
struct xarray;

/*
 * 每个 port 必须提供的编译期常量与类型。
 * 放在这里只是声明“契约”，真实值由 ports/*/zram_sddc_port.h 定义。
 */
#ifndef ZRAM_SDDC_PORT_FOREIGN_SLOT_FLAG
#error "port 未定义 ZRAM_SDDC_PORT_FOREIGN_SLOT_FLAG（外部后处理占用 slot 的 flag）"
#endif

/* ------------------------------------------------------------------ 1) 槽位锁
 *
 * 语义要求：同一 index 的加锁/解锁必须与 zram_drv.c 的 zram_slot_lock()/
 * zram_slot_unlock() 互斥。6.6 用 table[i].flags 里的位锁，6.12 用
 * table[i].lock 这把真实的 spinlock_t。
 */
void zram_sddc_port_slot_lock(struct zram *zram, u32 index);
void zram_sddc_port_slot_unlock(struct zram *zram, u32 index);
bool zram_sddc_port_slot_trylock(struct zram *zram, u32 index);

/* ------------------------------------------------------- 2) 外部占用 flag
 *
 * 由 port 头以宏形式提供：ZRAM_SDDC_PORT_FOREIGN_SLOT_FLAG
 * 共享核心统一用：
 *     zram_sddc_test_flag(zram, index, ZRAM_SDDC_PORT_FOREIGN_SLOT_FLAG)
 */

/* --------------------------------------------------------- 3) XArray 原语
 *
 * 三个 port 的语义**故意不同**，不可统一：
 *   6.6       ：删除 __xa_erase，预约发布 __xa_store（无条件存 + 自己判预约）
 *   6.12      ：删除 xas_store(NULL)，发布 xas_store(state)，错误用 xas_error
 *   kmi6      ：删除 __xa_erase，预约发布 __xa_insert（-EBUSY 判“被抢先”）
 *
 * 返回 true 表示操作成功；失败语义由各 port 自行实现（都是“放弃本次操作，
 * 不影响既有状态”）。
 */

/* 释放一个尚未被消费的 XA_ZERO_ENTRY 预约；成功释放返回 true。 */
bool zram_sddc_port_xa_release_reservation(struct xarray *xa, unsigned long index);

/* 仅当当前值等于 @expect 时删除；返回被删掉的指针，未删返回 NULL。 */
void *zram_sddc_port_xa_erase_if(struct xarray *xa, unsigned long index,
                                 void *expect);

/* 把 slot_state 发布进 sddc->slot_states（消费自己的预约）；成功返回 true。 */
bool zram_sddc_port_xa_publish_state(struct zram_sddc *sddc, u32 index,
                                     struct zram_sddc_slot_state *state);

/* 把 ref 发布进 sddc->refs（消费自己的预约）；成功返回 true。 */
bool zram_sddc_port_xa_publish_ref(struct zram_sddc *sddc,
                                   struct zram_sddc_ref *ref);

/* ------------------------------------------------------ 4) mutation stamp
 *
 * 每 slot 一个单调递增的“代”标记，用于判定 slot 在观察期间是否被改过。
 *   6.6 ：u32 + 按需分块的惰性分配（22 GiB 只占 22.6 KiB 指针表）
 *   6.12：u64 平铺数组
 *
 * 存储类型与分配策略都属于 port；共享核心只调下面 5 个原语。
 */
int  zram_sddc_port_stamp_alloc(struct zram_sddc *sddc, unsigned long nr_slots);
void zram_sddc_port_stamp_free(struct zram_sddc *sddc);
zram_sddc_stamp_t zram_sddc_port_stamp_get(struct zram_sddc *sddc, u32 index);
void zram_sddc_port_stamp_advance(struct zram_sddc *sddc, u32 index);

/* --------------------------------------------------- 5) observe_pending
 *
 * observe_pending 是“待观察 slot”的位图。
 *   6.6 ：vzalloc（避免 order-8 连续物理页）
 *   6.12：bitmap_zalloc
 */
int  zram_sddc_port_pending_alloc(struct zram_sddc *sddc, unsigned long nr_slots);
void zram_sddc_port_pending_free(struct zram_sddc *sddc);

/* --------------------------------------------------- 6) zcomp 解压入口
 *
 * 6.6 的 zcomp_decompress() 是 (zstrm, src, len, dst)；
 * 6.12 是 (comp, zstrm, src, len, dst)。共享核心统一按带 comp 的形式调用。
 */
int zram_sddc_port_zcomp_decompress(struct zcomp *comp,
                                   struct zcomp_strm *zstrm,
                                   const void *src, unsigned int src_len,
                                   void *dst);

/* ------------------------------------------------ 7) KUnit 测试骨架钩子
 *
 * 共享核心里的业务测试需要构造一个最小的 zram/zram_sddc 上下文；
 * 表项锁的初始化方式与 comp 参数布局随内核版本变化，交给 port 处理。
 */
#if IS_ENABLED(CONFIG_ZRAM_SDDC_KUNIT_TEST)
/* 测试用 comp 的 ops 类型（6.6: zcomp_backend_ops；6.12: zcomp_ops） */
#define ZRAM_SDDC_TEST_OPS_FIELDS \
	.compress_delta   = zram_sddc_test_compress_delta, \
	.decompress_delta = zram_sddc_test_decompress_delta

/* 初始化测试上下文的版本相关部分 */
void zram_sddc_port_test_init(struct zram_sddc_test_ctx *ctx);
#endif

#endif /* _ZRAM_SDDC_PORT_H_ */
