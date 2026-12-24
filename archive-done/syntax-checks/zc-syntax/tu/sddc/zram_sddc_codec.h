/* SPDX-License-Identifier: GPL-2.0-or-later */
#ifndef _ZRAM_SDDC_CODEC_H_
#define _ZRAM_SDDC_CODEC_H_



struct zram_sddc_codec;

bool zram_sddc_codec_available(void);
struct zram_sddc_codec *zram_sddc_codec_create(void);
void zram_sddc_codec_destroy(struct zram_sddc_codec *codec);

int zram_sddc_codec_compress(struct zram_sddc_codec *codec,
		const void *src, unsigned int src_len, void *dst,
		unsigned int *dst_len);
int zram_sddc_codec_decompress(struct zram_sddc_codec *codec,
		const void *src, unsigned int src_len, void *dst,
		unsigned int *dst_len);

int zram_sddc_codec_compress_delta(struct zram_sddc_codec *codec,
		const void *ref, unsigned int ref_len, const void *src,
		unsigned int src_len, void *dst, unsigned int *dst_len,
		unsigned int out_limit);
int zram_sddc_codec_decompress_delta(struct zram_sddc_codec *codec,
		const void *src, unsigned int src_len, const void *ref,
		unsigned int ref_len, void *dst, unsigned int *dst_len);
/*
 * Restore an ordinary stream into the codec's private delta window. The
 * returned pointer remains valid while the owning zcomp stream is locked and
 * until another delta operation uses the same codec.
 */
int
zram_sddc_codec_decompress_delta_borrowed(struct zram_sddc_codec *codec,
		const void *src, unsigned int src_len, const void *ref,
		unsigned int ref_len, const void **restored,
		unsigned int *restored_len);

#endif /* _ZRAM_SDDC_CODEC_H_ */

