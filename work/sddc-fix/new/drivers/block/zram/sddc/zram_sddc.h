/* SPDX-License-Identifier: GPL-2.0-or-later */
#ifndef _ZRAM_SDDC_H_
#define _ZRAM_SDDC_H_

#include <linux/kconfig.h>
#include <linux/errno.h>
#include <linux/string.h>
#include <linux/types.h>

struct zram_sddc;
struct page;
struct zram;

enum zram_sddc_kind {
	ZRAM_SDDC_NONE,
	ZRAM_SDDC_REF,
	ZRAM_SDDC_ALIAS,
	ZRAM_SDDC_DELTA,
};

struct zram_sddc_cookie {
	u32 id;
	u32 generation;
};

struct zram_sddc_snapshot {
	u32 mutation_seq;	/* matches the per-slot u32 mutation stamp */
	struct zram_sddc_cookie ref;
	u8 kind;
};

struct zram_sddc_job_key {
	u32 mutation_seq;	/* matches the per-slot u32 mutation stamp */
	unsigned long handle;
	u32 index;
	u32 size;
	u8 prio;
};

struct zram_sddc_stats_snapshot {
	u64 queued;
	u64 coalesced;
	u64 dropped;
	u64 ineligible;
	u64 shutdown_discarded;
	u64 worker_runs;
	u64 observed;
	u64 stale;
	u64 indexed;
	u64 index_inserted;
	u64 index_replace;
	u64 index_busy_skip;
	u64 refs;
	u64 ref_bytes;
	u64 aliases;
	u64 deltas;
	u64 delta_bytes;
	u64 alias_attempts;
	u64 alias_hits;
	u64 delta_attempts;
	u64 delta_hits;
	u64 delta_matches;
	u64 delta_small_rejects;
	u64 delta_no_gain;
	u64 delta_meta_rejects;
	u64 orphan_refs;
	u64 orphan_ref_bytes;
	u64 delta_match_bytes_max;
	u64 saved_bytes;
	u64 saved_bytes_total;
	u64 conversion_failures;
	u64 decode_failures;
	u64 flatten_failures;
	u64 limit_rejects;
	u64 pending_max;
	u32 pending;
	bool enabled;
};

#if IS_ENABLED(CONFIG_ZRAM_SDDC)
int zram_sddc_create(struct zram *zram, unsigned long nr_pages);
void zram_sddc_stop(struct zram *zram);
void zram_sddc_destroy(struct zram *zram);

enum zram_sddc_kind zram_sddc_slot_free_locked(struct zram *zram,
		u32 index);
void zram_sddc_slot_stored_locked(struct zram *zram, u32 index);
void zram_sddc_job_key_locked(struct zram *zram, u32 index,
		struct zram_sddc_job_key *key);
void zram_sddc_queue_observation(struct zram *zram,
		const struct zram_sddc_job_key *key);
void zram_sddc_requeue_observation(struct zram *zram, u32 index);
bool zram_sddc_slot_allocated_locked(struct zram *zram, u32 index);
bool zram_sddc_slot_managed_locked(struct zram *zram, u32 index);
bool zram_sddc_accounted_size_locked(struct zram *zram, u32 index,
		size_t *size);
void zram_sddc_snapshot_locked(struct zram *zram, u32 index,
		struct zram_sddc_snapshot *snapshot);
bool zram_sddc_snapshot_matches_locked(struct zram *zram, u32 index,
		const struct zram_sddc_snapshot *snapshot);
int zram_sddc_read_page(struct zram *zram, struct page *page, u32 index);
int zram_sddc_flatten(struct zram *zram, u32 index,
		const struct zram_sddc_snapshot *snapshot, void *dst,
		size_t *size);
void zram_sddc_get_stats(struct zram *zram,
		struct zram_sddc_stats_snapshot *stats);
#else
static inline int zram_sddc_create(struct zram *zram,
		unsigned long nr_pages)
{
	return 0;
}

static inline void zram_sddc_stop(struct zram *zram) { }
static inline void zram_sddc_destroy(struct zram *zram) { }
static inline enum zram_sddc_kind
zram_sddc_slot_free_locked(struct zram *zram, u32 index)
{
	return ZRAM_SDDC_NONE;
}
static inline void zram_sddc_slot_stored_locked(struct zram *zram,
		u32 index) { }
static inline void zram_sddc_job_key_locked(struct zram *zram, u32 index,
		struct zram_sddc_job_key *key) { }
static inline void zram_sddc_queue_observation(struct zram *zram,
		const struct zram_sddc_job_key *key) { }
static inline void zram_sddc_requeue_observation(struct zram *zram,
		u32 index) { }
static inline bool zram_sddc_slot_allocated_locked(struct zram *zram,
		u32 index)
{
	return false;
}

static inline bool zram_sddc_slot_managed_locked(struct zram *zram,
		u32 index)
{
	return false;
}

static inline bool zram_sddc_accounted_size_locked(struct zram *zram,
		u32 index, size_t *size)
{
	return false;
}

static inline void zram_sddc_snapshot_locked(struct zram *zram, u32 index,
		struct zram_sddc_snapshot *snapshot)
{
	memset(snapshot, 0, sizeof(*snapshot));
}

static inline bool zram_sddc_snapshot_matches_locked(struct zram *zram,
		u32 index, const struct zram_sddc_snapshot *snapshot)
{
	return true;
}

static inline int zram_sddc_read_page(struct zram *zram,
		struct page *page, u32 index)
{
	return -EAGAIN;
}

static inline int zram_sddc_flatten(struct zram *zram, u32 index,
		const struct zram_sddc_snapshot *snapshot, void *dst,
		size_t *size)
{
	return -EOPNOTSUPP;
}

static inline void zram_sddc_get_stats(struct zram *zram,
		struct zram_sddc_stats_snapshot *stats)
{
	memset(stats, 0, sizeof(*stats));
}
#endif

#endif /* _ZRAM_SDDC_H_ */
