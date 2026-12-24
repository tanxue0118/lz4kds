// SPDX-License-Identifier: GPL-2.0-or-later

#include <linux/kernel.h>
#include <linux/string.h>
#include <linux/err.h>
#include <linux/slab.h>
#include <linux/wait.h>
#include <linux/sched.h>
#include <linux/cpu.h>
#include <linux/crypto.h>
#include <linux/vmalloc.h>

#include "zcomp.h"

#include "backend_lzo.h"
#include "backend_lzorle.h"
#include "backend_lz4.h"
#include "backend_lz4hc.h"
#if IS_ENABLED(CONFIG_ZRAM_SDDC)
#include "backend_lz4kds.h"
#endif
#include "backend_zstd.h"
#include "backend_deflate.h"
#include "backend_842.h"

static const struct zcomp_ops *backends[] = {
#if IS_ENABLED(CONFIG_ZRAM_BACKEND_LZO)
	&backend_lzorle,
	&backend_lzo,
#endif
#if IS_ENABLED(CONFIG_ZRAM_BACKEND_LZ4)
	&backend_lz4,
#endif
#if IS_ENABLED(CONFIG_ZRAM_BACKEND_LZ4HC)
	&backend_lz4hc,
#endif
#if IS_ENABLED(CONFIG_ZRAM_SDDC)
	&backend_lz4kds,
#endif
#if IS_ENABLED(CONFIG_ZRAM_BACKEND_ZSTD)
	&backend_zstd,
#endif
#if IS_ENABLED(CONFIG_ZRAM_BACKEND_DEFLATE)
	&backend_deflate,
#endif
#if IS_ENABLED(CONFIG_ZRAM_BACKEND_842)
	&backend_842,
#endif
	NULL
};

static void zcomp_strm_free(struct zcomp *comp, struct zcomp_strm *zstrm)
{
	comp->ops->destroy_ctx(&zstrm->ctx);
	vfree(zstrm->local_copy);
	vfree(zstrm->buffer);
	zstrm->local_copy = NULL;
	zstrm->buffer = NULL;
	zstrm->comp = NULL;
}

static int zcomp_strm_init(struct zcomp *comp, struct zcomp_strm *zstrm)
{
	int ret;

	/*
	 * The delta entry points only get the per-CPU stream, so the owning
	 * comp has to be reachable from it. Set before any call that may end
	 * up in zcomp_strm_free().
	 */
	zstrm->comp = comp;

	ret = comp->ops->create_ctx(comp->params, &zstrm->ctx);
	if (ret)
		return ret;

	zstrm->local_copy = vzalloc(PAGE_SIZE);
	/*
	 * allocate 2 pages. 1 for compressed data, plus 1 extra for the
	 * case when compressed size is larger than the original one
	 */
	zstrm->buffer = vzalloc(2 * PAGE_SIZE);
	if (!zstrm->buffer || !zstrm->local_copy) {
		zcomp_strm_free(comp, zstrm);
		return -ENOMEM;
	}
	return 0;
}

static const struct zcomp_ops *lookup_backend_ops(const char *comp)
{
	int i = 0;

	while (backends[i]) {
		if (sysfs_streq(comp, backends[i]->name))
			break;
		i++;
	}
	return backends[i];
}

bool zcomp_available_algorithm(const char *comp)
{
	return lookup_backend_ops(comp) != NULL;
}

/* show available compressors */
ssize_t zcomp_available_show(const char *comp, char *buf)
{
	ssize_t sz = 0;
	int i;

	for (i = 0; i < ARRAY_SIZE(backends) - 1; i++) {
		if (!strcmp(comp, backends[i]->name)) {
			sz += scnprintf(buf + sz, PAGE_SIZE - sz - 2,
					"[%s] ", backends[i]->name);
		} else {
			sz += scnprintf(buf + sz, PAGE_SIZE - sz - 2,
					"%s ", backends[i]->name);
		}
	}

	sz += scnprintf(buf + sz, PAGE_SIZE - sz, "\n");
	return sz;
}

struct zcomp_strm *zcomp_stream_get(struct zcomp *comp)
{
	local_lock(&comp->stream->lock);
	return this_cpu_ptr(comp->stream);
}

void zcomp_stream_put(struct zcomp *comp)
{
	local_unlock(&comp->stream->lock);
}

int zcomp_compress(struct zcomp *comp, struct zcomp_strm *zstrm,
		   const void *src, unsigned int *dst_len)
{
	struct zcomp_req req = {
		.src = src,
		.dst = zstrm->buffer,
		.src_len = PAGE_SIZE,
		.dst_len = 2 * PAGE_SIZE,
	};
	int ret;

	ret = comp->ops->compress(comp->params, &zstrm->ctx, &req);
	if (!ret)
		*dst_len = req.dst_len;
	return ret;
}

int zcomp_decompress(struct zcomp *comp, struct zcomp_strm *zstrm,
		     const void *src, unsigned int src_len, void *dst)
{
	struct zcomp_req req = {
		.src = src,
		.dst = dst,
		.src_len = src_len,
		.dst_len = PAGE_SIZE,
	};

	return comp->ops->decompress(comp->params, &zstrm->ctx, &req);
}

bool zcomp_supports_delta(const struct zcomp *comp)
{
	return comp && comp->ops && comp->ops->compress_delta &&
		comp->ops->decompress_delta;
}

/*
 * Delta variants.
 *
 * Unlike zcomp_compress()/zcomp_decompress(), callers of these only hold a
 * per-CPU stream (they got it from zcomp_stream_get() and did not keep the
 * comp around), so the owning comp is read back from zstrm->comp - filled in
 * by zcomp_strm_init(). ops/params are taken from it and the scratch buffer is
 * the stream's own 2-page ->buffer, same as the non-delta paths.
 */
int zcomp_compress_delta(struct zcomp_strm *zstrm, const void *ref,
			 unsigned int ref_len, const void *src,
			 unsigned int src_len, unsigned int *dst_len,
			 unsigned int out_limit)
{
	const struct zcomp *comp = zstrm->comp;

	if (!comp || !comp->ops->compress_delta)
		return -EOPNOTSUPP;
	if (!dst_len || !zstrm->buffer)
		return -EINVAL;

	*dst_len = 2 * PAGE_SIZE;
	return comp->ops->compress_delta(comp->params, &zstrm->ctx, ref, ref_len,
					 src, src_len, zstrm->buffer, dst_len,
					 out_limit);
}

int zcomp_decompress_delta(struct zcomp_strm *zstrm, const void *src,
			   unsigned int src_len, const void *ref,
			   unsigned int ref_len, void *dst,
			   unsigned int *dst_len)
{
	const struct zcomp *comp = zstrm->comp;

	if (!comp || !comp->ops->decompress_delta)
		return -EOPNOTSUPP;
	if (!dst || !dst_len)
		return -EINVAL;

	*dst_len = PAGE_SIZE;
	return comp->ops->decompress_delta(comp->params, &zstrm->ctx, src,
					   src_len, ref, ref_len, dst, dst_len);
}

/*
 * Same as zcomp_decompress_delta() but the backend may hand back its own
 * per-CPU window instead of copying into zstrm->buffer. When the backend has
 * no such callback we degrade to the copying path and point *restored at the
 * stream buffer.
 */
int zcomp_decompress_delta_borrowed(struct zcomp_strm *zstrm, const void *src,
				    unsigned int src_len, const void *ref,
				    unsigned int ref_len, const void **restored,
				    unsigned int *restored_len)
{
	const struct zcomp *comp = zstrm->comp;
	int ret;

	if (!restored || !restored_len)
		return -EINVAL;

	*restored = NULL;
	*restored_len = PAGE_SIZE;

	if (!comp || !comp->ops->decompress_delta)
		return -EOPNOTSUPP;

	if (comp->ops->decompress_delta_borrowed)
		return comp->ops->decompress_delta_borrowed(comp->params,
				&zstrm->ctx, src, src_len, ref, ref_len,
				restored, restored_len);

	ret = zcomp_decompress_delta(zstrm, src, src_len, ref, ref_len,
				     zstrm->buffer, restored_len);
	if (!ret)
		*restored = zstrm->buffer;
	return ret;
}

int zcomp_cpu_up_prepare(unsigned int cpu, struct hlist_node *node)
{
	struct zcomp *comp = hlist_entry(node, struct zcomp, node);
	struct zcomp_strm *zstrm;
	int ret;

	zstrm = per_cpu_ptr(comp->stream, cpu);
	local_lock_init(&zstrm->lock);

	ret = zcomp_strm_init(comp, zstrm);
	if (ret)
		pr_err("Can't allocate a compression stream\n");
	return ret;
}

int zcomp_cpu_dead(unsigned int cpu, struct hlist_node *node)
{
	struct zcomp *comp = hlist_entry(node, struct zcomp, node);
	struct zcomp_strm *zstrm;

	zstrm = per_cpu_ptr(comp->stream, cpu);
	zcomp_strm_free(comp, zstrm);
	return 0;
}

static int zcomp_init(struct zcomp *comp, struct zcomp_params *params)
{
	int ret;

	comp->stream = alloc_percpu(struct zcomp_strm);
	if (!comp->stream)
		return -ENOMEM;

	comp->params = params;
	ret = comp->ops->setup_params(comp->params);
	if (ret)
		goto cleanup;

	ret = cpuhp_state_add_instance(CPUHP_ZCOMP_PREPARE, &comp->node);
	if (ret < 0)
		goto cleanup;

	return 0;

cleanup:
	comp->ops->release_params(comp->params);
	free_percpu(comp->stream);
	return ret;
}

void zcomp_destroy(struct zcomp *comp)
{
	cpuhp_state_remove_instance(CPUHP_ZCOMP_PREPARE, &comp->node);
	comp->ops->release_params(comp->params);
	free_percpu(comp->stream);
	kfree(comp);
}

struct zcomp *zcomp_create(const char *alg, struct zcomp_params *params)
{
	struct zcomp *comp;
	int error;

	/*
	 * The backends array has a sentinel NULL value, so the minimum
	 * size is 1. In order to be valid the array, apart from the
	 * sentinel NULL element, should have at least one compression
	 * backend selected.
	 */
	BUILD_BUG_ON(ARRAY_SIZE(backends) <= 1);

	comp = kzalloc(sizeof(struct zcomp), GFP_KERNEL);
	if (!comp)
		return ERR_PTR(-ENOMEM);

	comp->ops = lookup_backend_ops(alg);
	if (!comp->ops) {
		kfree(comp);
		return ERR_PTR(-EINVAL);
	}

	error = zcomp_init(comp, params);
	if (error) {
		kfree(comp);
		return ERR_PTR(error);
	}
	return comp;
}
