/*
 * Micro-benchmark: does replacing the per-page memset of the LZ4KD hash
 * table with a generation-tagged scheme actually help?
 *
 * Baseline (current): crystal_lz4kd_encode() calls
 *     m_set(state, 0, 1U << (HT_LOG2 + 1));      // clears 8 KiB
 * before every page, so ht[] reads as 0 == "points at in0 first byte".
 *
 * Candidate: keep a per-slot generation.  A slot is stale unless its
 * generation matches the current one, in which case it reads as 0 and the
 * lookup behaves exactly as after a memset.  Bumping the generation is O(1).
 *
 * The benchmark drives the real lookup loop over representative page
 * content and reports cycles per page for both schemes, including the
 * clear cost so the comparison is honest.
 */
#include <stdbool.h>
#include <stdint.h>
#include <stddef.h>
#include <string.h>
#include <stdlib.h>
#include <stdio.h>

typedef unsigned char u8;
typedef uint16_t u16;

enum { HT_LOG2 = 12, HT_SIZE = 1 << HT_LOG2 };
enum { STEP_LOG2 = 5, REPEAT_MIN = 4 };

/* ---- baseline table: plain u16, cleared with memset every page ---- */
struct plain_ht {
	u16 slot[HT_SIZE];
};

static inline u16 plain_get(struct plain_ht *t, uint_fast32_t h)
{
	u16 v = t->slot[h];
	return v;
}

static inline void plain_set(struct plain_ht *t, uint_fast32_t h, u16 v)
{
	t->slot[h] = v;
}

/* ---- candidate: slot + generation, no bulk clear ---- */
struct gen_ht {
	u16 slot[HT_SIZE];
	u16 gen[HT_SIZE];
	u16 current;
};

static void gen_reset(struct gen_ht *t)
{
	t->current++;
	if (!t->current) {
		/* generation wrapped: the tags are meaningless, clear both */
		memset(t->slot, 0, sizeof(t->slot));
		memset(t->gen, 0, sizeof(t->gen));
		t->current = 1;
	}
}

static inline u16 gen_get(struct gen_ht *t, uint_fast32_t h)
{
	return t->gen[h] == t->current ? t->slot[h] : 0;
}

static inline void gen_set(struct gen_ht *t, uint_fast32_t h, u16 v)
{
	t->slot[h] = v;
	t->gen[h] = t->current;
}

/* ---- shared lookup loop, mirrors encode_any's inner search ---- */
static inline uint_fast32_t hash4(const u8 *r)
{
	const uint32_t factor = 2654435761U;
	uint32_t v;
	memcpy(&v, r, 4);
	return (uint_fast32_t)((v * factor) >> (32 - HT_LOG2));
}

static inline bool equal4(const u8 *a, const u8 *b)
{
	uint32_t x, y;
	memcpy(&x, a, 4);
	memcpy(&y, b, 4);
	return x == y;
}

/* returns number of successful matches found (keeps work observable) */
static unsigned scan_plain(struct plain_ht *t, const u8 *in, unsigned n)
{
	unsigned found = 0;
	for (unsigned r = 0; r + 4 <= n; r++) {
		uint_fast32_t h = hash4(in + r);
		const u8 *q = in + plain_get(t, h);
		plain_set(t, h, (u16)r);
		if (equal4(q, in + r))
			found++;
	}
	return found;
}

static unsigned scan_gen(struct gen_ht *t, const u8 *in, unsigned n)
{
	unsigned found = 0;
	for (unsigned r = 0; r + 4 <= n; r++) {
		uint_fast32_t h = hash4(in + r);
		const u8 *q = in + gen_get(t, h);
		gen_set(t, h, (u16)r);
		if (equal4(q, in + r))
			found++;
	}
	return found;
}

static inline uint64_t rdtsc(void)
{
	uint32_t lo, hi;
	__asm__ __volatile__("rdtsc" : "=a"(lo), "=d"(hi));
	return ((uint64_t)hi << 32) | lo;
}

static void fill(u8 *p, unsigned n, int kind, unsigned seed)
{
	unsigned s = seed * 1103515245u + 12345u;
	for (unsigned i = 0; i < n; i++) {
		switch (kind) {
		case 0: /* text-like: runs of similar bytes */
			p[i] = (u8)((i / 32) & 0xFF);
			break;
		case 1: /* counter-ish: 4-byte LE counters */
			p[i] = (u8)((i / 4) & 0xFF);
			break;
		case 2: /* random */
			s = s * 1103515245u + 12345u;
			p[i] = (u8)(s >> 16);
			break;
		default: /* zero */
			p[i] = 0;
			break;
		}
	}
}

#define PAGES 2048

int main(void)
{
	const unsigned page = 4096;
	static u8 buf[PAGES][4096];
	static struct plain_ht pt;
	static struct gen_ht gt;
	unsigned checksum_plain = 0, checksum_gen = 0;
	uint64_t t0, t1;

	for (unsigned p = 0; p < PAGES; p++)
		fill(buf[p], page, (int)(p % 4), p);

	/* ---- baseline: memset + plain table ---- */
	t0 = rdtsc();
	for (unsigned p = 0; p < PAGES; p++) {
		memset(pt.slot, 0, sizeof(pt.slot));
		checksum_plain += scan_plain(&pt, buf[p], page);
	}
	t1 = rdtsc();
	double plain_cyc = (double)(t1 - t0) / PAGES;

	/* ---- candidate: generation, no bulk clear ---- */
	memset(&gt, 0, sizeof(gt));
	gt.current = 0;
	t0 = rdtsc();
	for (unsigned p = 0; p < PAGES; p++) {
		gen_reset(&gt);
		checksum_gen += scan_gen(&gt, buf[p], page);
	}
	t1 = rdtsc();
	double gen_cyc = (double)(t1 - t0) / PAGES;

	printf("pages=%d  matches: plain=%u gen=%u %s\n", PAGES,
	       checksum_plain, checksum_gen,
	       checksum_plain == checksum_gen ? "(IDENTICAL)" : "(DIFFER!)");
	printf("memset+plain : %8.1f cycles/page\n", plain_cyc);
	printf("generation   : %8.1f cycles/page\n", gen_cyc);
	printf("delta        : %+8.1f cycles/page (%+.2f%%)\n",
	       gen_cyc - plain_cyc, (gen_cyc / plain_cyc - 1.0) * 100.0);
	return 0;
}
