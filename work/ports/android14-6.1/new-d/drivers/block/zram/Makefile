# SPDX-License-Identifier: GPL-2.0-only
zram-y	:=	zcomp.o zram_drv.o

# Experiment D: codec only.  zram_sddc.o is deliberately absent so that no
# SDDC hook is linked in and zram_drv.c stays byte-identical to 6.1.
zram-$(CONFIG_ZRAM_SDDC) += \
	sddc/zram_sddc_codec.o \
	sddc/lz4kd/lz4kd_encode.o \
	sddc/lz4kd/lz4kd_encode_delta.o \
	sddc/lz4kd/lz4kd_decode.o

obj-$(CONFIG_ZRAM)	+=	zram.o
