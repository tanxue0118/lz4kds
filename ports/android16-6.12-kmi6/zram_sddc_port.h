/* SPDX-License-Identifier: GPL-2.0-or-later */
/*
 * ports/android16-6.12-kmi6/zram_sddc_port.h
 * ACK common-android16-6.12 / KMI android16-6（kmi6）的 SDDC port 实现
 *
 * 与 android16-6.12 的**唯一实质差异**：XArray 预约发布原语。
 *
 *   android16-6.12       : xas_store() + xas_error()
 *   android16-6.12-kmi6  : __xa_insert()，靠 -EBUSY 判“被别人抢先”
 *
 * 其余（锁 / flag / stamp / pending / zcomp 签名 / KUnit 骨架）与 6.12 一致，
 * 因此这里 #include 6.12 的 port 实现，只覆盖这两处发布原语，
 * 避免同一段代码在两个 port 里各维护一份。
 *
 * __xa_insert() 的语义要求（务必保留）：
 *   - 目标位置已是本项目自己的 XA_ZERO_ENTRY 预约时，__xa_insert 会返回
 *     -EBUSY。因此调用前必须自己判掉“不是我的预约”的情况，
 *     不能把 -EBUSY 一律当失败处理。
 */
#ifndef _ZRAM_SDDC_PORT_H_
#define _ZRAM_SDDC_PORT_H_

/* 先继承 6.12 的全部实现（锁、flag、stamp、pending、zcomp、KUnit 骨架） */
#include "../android16-6.12/zram_sddc_port.h"

/* ---------------------------------------- 覆盖 3) XArray 发布原语（kmi6 专有） */

#undef  zram_sddc_port_xa_publish_state
static inline bool zram_sddc_port_xa_publish_state(struct zram_sddc *sddc,
						   u32 index,
						   struct zram_sddc_slot_state *state)
{
	XA_STATE(xas, &sddc->slot_states, index);
	int err;

	if (!state)
		return false;
	if (xas_load(&xas) != XA_ZERO_ENTRY)
		return false;
	/* 只消费自己的预约：位置已是 XA_ZERO_ENTRY 时 __xa_insert 才可能成功。 */
	err = __xa_insert(&sddc->slot_states, index, state, GFP_ATOMIC);
	return err == 0;
}

#undef  zram_sddc_port_xa_publish_ref
static inline bool zram_sddc_port_xa_publish_ref(struct zram_sddc *sddc,
						 struct zram_sddc_ref *ref)
{
	XA_STATE(xas, &sddc->refs, ref->cookie.id);
	int err;

	if (xas_load(&xas) != XA_ZERO_ENTRY)
		return false;
	err = __xa_insert(&sddc->refs, ref->cookie.id, ref, GFP_ATOMIC);
	return err == 0;
}

#endif /* _ZRAM_SDDC_PORT_H_ */
