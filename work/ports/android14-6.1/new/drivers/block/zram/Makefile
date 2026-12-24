# SPDX-License-Identifier: GPL-2.0-only
zram-y	:=	zcomp.o zram_drv.o

zram-$(CONFIG_ZRAM_SDDC) += \
	sddc/zram_sddc.o \
	sddc/zram_sddc_codec.o \
	sddc/lz4kd/lz4kd_encode.o \
	sddc/lz4kd/lz4kd_encode_delta.o \
	sddc/lz4kd/lz4kd_decode.o

# Start with the scalar implementation; NEON can be added after the ACK
# integration has a bit-for-bit regression suite.

obj-$(CONFIG_ZRAM)	+=	zram.o

zram-$(CONFIG_ZRAM_SDDC_KUNIT_TEST) += sddc/zram_sddc_codec_test.o
