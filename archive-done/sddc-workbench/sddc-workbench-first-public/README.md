# Crystal SDDC — first public implementation snapshot

This folder contains the SDDC code as it first appears in the public Crystal Hybridswap kernel history, together with the preceding LZ4KD codec commit and the integration patches.

## Provenance

- `crystal_sddc.c`, `crystal_sddc.h`, and `DESIGN.md`: `whitewhale0612/android_kernel_common_oneplus_sm8750-C16`, commit [`8d64a0e7cd215403b536764f3df871320bce5c2f`](https://github.com/whitewhale0612/android_kernel_common_oneplus_sm8750-C16/commit/8d64a0e7cd215403b536764f3df871320bce5c2f), commit subject `crystal_hybridswap: port SDDC`, authored by `whitewhale0612`. The files in `drivers/.../sddc/` are copied from this commit.
- LZ4KD ordinary/delta codec: preceding commit [`a276cf10e7d122d89ef6ac0d44a6057de0b1185d`](https://github.com/whitewhale0612/android_kernel_common_oneplus_sm8750-C16/commit/a276cf10e7d122d89ef6ac0d44a6057de0b1185d), subject `crystal_hybridswap: port LZ4KD compression algorithm`. LZ4KD source headers identify Huawei Technologies Co., Ltd. copyright and `BSD-3-Clause OR GPL-2.0` SPDX terms.
- Exact integration patches are retained under `patches/` to show the associated zram changes and their original context.
- The current Wcoom repository is a fork of the whitewhale kernel repository. Wcoom is a convenient mirror for the pinned source path, not the earliest author/repository identified by the commit history.

## Important distinction

This is the earliest public **Crystal SDDC port** found in the kernel history, not proof of an untouched Huawei SDDC source tree. Its own commit calls the change a port. The SDDC implementation is integrated with the Crystal HybridSwap zram structures and paths; it is not a standalone, kernel-version-independent library. The Huawei-authored LZ4KD codec is a separately identifiable source component.

The earlier `sddc-workbench/` remains the later Xiaomi houji Linux 6.1 adaptation at `9b223f005da12d39167515c37828395f412e31f9`. It is kept separately for comparison; neither directory changes the other.

## Layout

- `drivers/crystalfrostwork/crystal_hybridswap/sddc/`: the first-public Crystal snapshot of SDDC, tests, design, codec wrapper, and LZ4KD source.
- `patches/0001-lz4kd-port.patch`: original LZ4KD integration commit patch.
- `patches/0002-crystal-sddc-first-port.patch`: original Crystal SDDC integration commit patch.
- `SHA256SUMS`: hashes of downloaded source and patch files.

Start kernel-version adaptation by separating the SDDC state machine from its Crystal zram hooks and putting those hooks behind an adapter. Keep this source snapshot unchanged; make version-specific changes in separate commits and validate against the included tests.