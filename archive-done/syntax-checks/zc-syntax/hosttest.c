/*
 * Host-side behavioural harness for the zcomp delta entry points.
 * The SDDC codec is mocked so the length/ordering/fallback contracts of
 * zcomp.c + backend_lz4kds.c can be proven without a kernel.
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <assert.h>

#include "prelude.h"

/* ---- mock kernel services used by zcomp.c ---- */
void local_lock(local_lock_t *l) { (void)l; }
void local_unlock(local_lock_t *l) { (void)l; }
void local_lock_init(local_lock_t *l) { (void)l; }
void *alloc_percpu_dummy(size_t sz) { return calloc(1, sz); }
void free_percpu(const void *p) { (void)p; }
bool sysfs_streq(const char *a, const char *b) { return !strcmp(a, b); }
int cpuhp_state_add_instance(int s, struct hlist_node *n)
{ (void)s; (void)n; return 0; }
int cpuhp_state_remove_instance(int s, struct hlist_node *n)
{ (void)s; (void)n; return 0; }
void *vzalloc(unsigned long sz) { return calloc(1, sz); }
void vfree(const void *p) { free((void *)p); }
void *kzalloc(size_t sz, int f) { (void)f; return calloc(1, sz); }
void kfree(const void *p) { free((void *)p); }
int scnprintf(char *buf, size_t size, const char *fmt, ...)
{ (void)buf; (void)size; (void)fmt; return 0; }

#include "zcomp.h"

/* other backends, stubbed so the backends[] registry links */
const struct zcomp_ops backend_lzorle = { .name = "lzo-rle" };
const struct zcomp_ops backend_lzo = { .name = "lzo" };
const struct zcomp_ops backend_lz4 = { .name = "lz4" };
const struct zcomp_ops backend_lz4hc = { .name = "lz4hc" };
const struct zcomp_ops backend_zstd = { .name = "zstd" };
const struct zcomp_ops backend_deflate = { .name = "deflate" };
const struct zcomp_ops backend_842 = { .name = "842" };

/* ---- mock SDDC codec ---- */
struct mock_calls {
	int create, destroy, setup, release;
	int compress, decompress, cdelta, ddelta, dborrowed;
	unsigned int last_out_limit;
	unsigned int last_dst_len_in;
	void *last_ctx_context;
};

static struct mock_calls mk;

struct zram_sddc_codec {
	int dummy;
};

bool zram_sddc_codec_available(void) { return true; }

struct zram_sddc_codec *zram_sddc_codec_create(void)
{
	mk.create++;
	return calloc(1, sizeof(struct zram_sddc_codec));
}

void zram_sddc_codec_destroy(struct zram_sddc_codec *c)
{
	mk.destroy++;
	free(c);
}

int zram_sddc_codec_compress(struct zram_sddc_codec *c, const void *src,
		unsigned int src_len, void *dst, unsigned int *dst_len)
{
	mk.compress++;
	mk.last_dst_len_in = *dst_len;
	mk.last_ctx_context = c;
	(void)src; (void)src_len;
	memset(dst, 0xAA, 64);
	*dst_len = 64;
	return 0;
}

int zram_sddc_codec_decompress(struct zram_sddc_codec *c, const void *src,
		unsigned int src_len, void *dst, unsigned int *dst_len)
{
	mk.decompress++;
	mk.last_dst_len_in = *dst_len;
	mk.last_ctx_context = c;
	(void)src; (void)src_len;
	memset(dst, 0xBB, *dst_len);
	return 0;
}

int zram_sddc_codec_compress_delta(struct zram_sddc_codec *c, const void *ref,
		unsigned int ref_len, const void *src, unsigned int src_len,
		void *dst, unsigned int *dst_len, unsigned int out_limit)
{
	mk.cdelta++;
	mk.last_out_limit = out_limit;
	mk.last_dst_len_in = *dst_len;
	mk.last_ctx_context = c;
	(void)ref; (void)ref_len; (void)src; (void)src_len;
	memset(dst, 0xCC, 100);
	*dst_len = 100;
	return 0;
}

int zram_sddc_codec_decompress_delta(struct zram_sddc_codec *c, const void *src,
		unsigned int src_len, const void *ref, unsigned int ref_len,
		void *dst, unsigned int *dst_len)
{
	mk.ddelta++;
	mk.last_dst_len_in = *dst_len;
	mk.last_ctx_context = c;
	(void)src; (void)src_len; (void)ref; (void)ref_len;
	memset(dst, 0xDD, *dst_len);
	return 0;
}

int zram_sddc_codec_decompress_delta_borrowed(struct zram_sddc_codec *c,
		const void *src, unsigned int src_len, const void *ref,
		unsigned int ref_len, const void **restored,
		unsigned int *restored_len)
{
	mk.dborrowed++;
	mk.last_ctx_context = c;
	(void)src; (void)src_len; (void)ref; (void)ref_len;
	*restored = (const void *)0x1234;
	*restored_len = 512;
	return 0;
}

#include "zcomp.c"
#include "backend_lz4kds.c"

static struct zcomp_params params;

static struct zcomp *make_comp(struct zcomp_strm *strm,
			       const struct zcomp_ops *ops)
{
	struct zcomp *comp = kzalloc(sizeof(*comp), GFP_KERNEL);

	comp->ops = ops;
	comp->params = &params;
	comp->stream = alloc_percpu(struct zcomp_strm);
	memset(strm, 0, sizeof(*strm));
	assert(zcomp_strm_init(comp, strm) == 0);
	return comp;
}

static void drop_comp(struct zcomp *comp, struct zcomp_strm *strm)
{
	zcomp_strm_free(comp, strm);
	free_percpu(comp->stream);
	kfree(comp);
}

static void test_wiring(void)
{
	struct zcomp_strm strm;
	struct zcomp *comp = make_comp(&strm, &backend_lz4kds);

	printf("[1] zstrm->comp == comp (delta reachability)  : %s\n",
	       strm.comp == comp ? "YES" : "NO");
	printf("[1] ctx->context == codec instance           : %s\n",
	       strm.ctx.context != NULL ? "YES" : "NO");
	printf("[1] backend .name                            : %s\n",
	       backend_lz4kds.name);

	params.level = 7; /* stale sysfs "level=" value */
	comp->ops->setup_params(comp->params);
	printf("[1] setup_params clamped stale level 7 ->    : %d\n",
	       params.level);
	assert(params.level == 0);

	printf("[1] zcomp_supports_delta(comp)               : %s\n",
	       zcomp_supports_delta(comp) ? "true" : "false");
	assert(zcomp_supports_delta(comp));

	/* plain compress/decompress: size_t <-> unsigned int bridge */
	{
		unsigned char src[4096];
		unsigned int dst_len = 0;
		int ret;

		memset(src, 2, sizeof(src));
		ret = zcomp_compress(comp, &strm, src, &dst_len);
		printf("[5] zcomp_compress ret=%d dst_len=%u codec_saw=%u\n",
		       ret, dst_len, mk.last_dst_len_in);
		assert(ret == 0 && dst_len == 64 && mk.last_dst_len_in == 8192);

		ret = zcomp_decompress(comp, &strm, src, 64, src);
		printf("[5] zcomp_decompress ret=%d codec_saw=%u\n",
		       ret, mk.last_dst_len_in);
		assert(ret == 0 && mk.last_dst_len_in == 4096);
	}

	drop_comp(comp, &strm);
	printf("[7] destroy_ctx calls                        : %d\n",
	       mk.destroy);
	assert(mk.destroy == 1);
}

static void test_delta_paths(void)
{
	struct zcomp_strm strm;
	struct zcomp *comp = make_comp(&strm, &backend_lz4kds);
	unsigned char ref[4096], src[4096], out[4096];
	unsigned int dst_len;
	const void *restored;
	unsigned int restored_len;
	int ret;

	memset(ref, 1, sizeof(ref));
	memset(src, 2, sizeof(src));

	/* compress_delta: *dst_len seeded to 2*PAGE_SIZE, limit forwarded */
	dst_len = 0xdead;
	ret = zcomp_compress_delta(&strm, ref, sizeof(ref), src, sizeof(src),
				   &dst_len, 1234);
	printf("[2] compress_delta ret=%d out=%u seeded=%u out_limit=%u\n",
	       ret, dst_len, mk.last_dst_len_in, mk.last_out_limit);
	assert(ret == 0 && dst_len == 100);
	assert(mk.last_dst_len_in == 8192 && mk.last_out_limit == 1234);

	/* decompress_delta: *dst_len seeded to PAGE_SIZE */
	dst_len = 0xdead;
	ret = zcomp_decompress_delta(&strm, src, 100, ref, sizeof(ref), out,
				     &dst_len);
	printf("[3] decompress_delta ret=%d seeded=%u out=%u\n",
	       ret, mk.last_dst_len_in, dst_len);
	assert(ret == 0 && mk.last_dst_len_in == 4096 && dst_len == 4096);

	/* borrowed: codec callback honoured when present */
	restored = (const void *)1;
	restored_len = 0;
	ret = zcomp_decompress_delta_borrowed(&strm, src, 100, ref, sizeof(ref),
					      &restored, &restored_len);
	printf("[4] borrowed ret=%d restored=%p len=%u codec_cb=%d\n", ret,
	       restored, restored_len, mk.dborrowed);
	assert(ret == 0 && mk.dborrowed == 1 && restored == (const void *)0x1234);

	/* NULL guards on a delta-capable backend */
	ret = zcomp_decompress_delta_borrowed(&strm, src, 100, ref, sizeof(ref),
					      NULL, &restored_len);
	printf("[4b] borrowed(NULL restored) -> %d (EINVAL=%d)\n", ret, -EINVAL);
	assert(ret == -EINVAL);
	ret = zcomp_decompress_delta(&strm, src, 100, ref, sizeof(ref), NULL,
				     &dst_len);
	printf("[4b] decompress_delta(NULL dst) -> %d\n", ret);
	assert(ret == -EINVAL);
	ret = zcomp_compress_delta(&strm, ref, sizeof(ref), src, sizeof(src),
				   NULL, 10);
	printf("[4b] compress_delta(NULL dst_len) -> %d\n", ret);
	assert(ret == -EINVAL);

	drop_comp(comp, &strm);
}

static void test_borrowed_fallback(void)
{
	static const struct zcomp_ops no_borrow_ops = {
		.compress		= lz4kds_compress,
		.decompress		= lz4kds_decompress,
		.create_ctx		= lz4kds_create,
		.destroy_ctx		= lz4kds_destroy,
		.setup_params		= lz4kds_setup_params,
		.release_params		= lz4kds_release_params,
		.compress_delta		= lz4kds_compress_delta,
		.decompress_delta	= lz4kds_decompress_delta,
		.name			= "lz4kds-noborrow",
	};
	struct zcomp_strm strm;
	struct zcomp *comp = make_comp(&strm, &no_borrow_ops);
	unsigned char ref[4096], src[4096];
	const void *restored = (const void *)1;
	unsigned int restored_len = 0;
	int before = mk.ddelta;
	int ret;

	memset(ref, 1, sizeof(ref));
	memset(src, 2, sizeof(src));

	ret = zcomp_decompress_delta_borrowed(&strm, src, 100, ref, sizeof(ref),
					      &restored, &restored_len);
	printf("[8] fallback ret=%d restored==buffer:%-3s len=%u copied_via_delta=%d\n",
	       ret, restored == strm.buffer ? "YES" : "NO", restored_len,
	       mk.ddelta - before);
	assert(ret == 0 && restored == strm.buffer && restored_len == 4096);
	assert(mk.ddelta - before == 1);
	assert(mk.dborrowed == 1); /* no new backend callback call */

	drop_comp(comp, &strm);
}

static int plain_create(struct zcomp_params *p, struct zcomp_ctx *c)
{
	(void)p;
	c->context = NULL;
	return 0;
}

static void plain_destroy(struct zcomp_ctx *c)
{
	(void)c;
}

static const struct zcomp_ops plain_ops = {
	.create_ctx	= plain_create,
	.destroy_ctx	= plain_destroy,
	.setup_params	= lz4kds_setup_params,
	.release_params	= lz4kds_release_params,
	.name		= "plain",
};

static void test_unsupported(void)
{
	struct zcomp_strm strm;
	struct zcomp *comp = make_comp(&strm, &plain_ops);
	unsigned char ref[4096], src[4096];
	unsigned int dst_len = 0;
	const void *restored = NULL;
	unsigned int restored_len = 0;
	int ret;

	memset(ref, 1, sizeof(ref));
	memset(src, 2, sizeof(src));

	printf("[6] zcomp_supports_delta(no delta ops)       : %s\n",
	       zcomp_supports_delta(comp) ? "true" : "false");
	assert(!zcomp_supports_delta(comp));
	assert(!zcomp_supports_delta(NULL));

	ret = zcomp_compress_delta(&strm, ref, sizeof(ref), src, sizeof(src),
				   &dst_len, 10);
	printf("[6] compress_delta on plain backend          : %d\n", ret);
	assert(ret == -EOPNOTSUPP);

	ret = zcomp_decompress_delta(&strm, src, 100, ref, sizeof(ref), src,
				     &dst_len);
	printf("[6] decompress_delta on plain backend        : %d\n", ret);
	assert(ret == -EOPNOTSUPP);

	ret = zcomp_decompress_delta_borrowed(&strm, src, 100, ref, sizeof(ref),
					      &restored, &restored_len);
	printf("[6] borrowed on plain backend                : %d seeded=%u\n",
	       ret, restored_len);
	assert(ret == -EOPNOTSUPP && restored == NULL && restored_len == 4096);

	/*
	 * NULL guards are reached on a delta-capable backend only: the ops
	 * presence check intentionally runs first (same order as the 6.6
	 * patch), so a plain backend always reports -EOPNOTSUPP.
	 */

	drop_comp(comp, &strm);
}

static void test_registry(void)
{
	int i, ilz4hc = -1, ilz4kds = -1;

	printf("[9] zcomp_available_algorithm(lz4kds)        : %s\n",
	       zcomp_available_algorithm("lz4kds") ? "YES" : "NO");
	assert(zcomp_available_algorithm("lz4kds"));
	assert(!zcomp_available_algorithm("nosuch"));
	assert(lookup_backend_ops("lz4kds") == &backend_lz4kds);

	for (i = 0; backends[i]; i++) {
		if (!strcmp(backends[i]->name, "lz4hc"))
			ilz4hc = i;
		if (!strcmp(backends[i]->name, "lz4kds"))
			ilz4kds = i;
	}
	printf("[9] registry slot lz4hc=%d lz4kds=%d -> %s\n", ilz4hc, ilz4kds,
	       ilz4kds == ilz4hc + 1 ? "immediately after lz4hc, OK"
				     : "WRONG ORDER");
	assert(ilz4kds == ilz4hc + 1);
}

int main(void)
{
	setvbuf(stdout, NULL, _IONBF, 0);

	test_wiring();
	test_delta_paths();
	test_borrowed_fallback();
	test_unsupported();
	test_registry();

	printf("\nALL CHECKS PASSED\n");
	return 0;
}


