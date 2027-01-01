#!/bin/bash
set -e

export CROSS_COMPILE=$(pwd)/toolchain/toolchains-gcc-10.3.0/bin/aarch64-buildroot-linux-gnu-
export CC=$(pwd)/toolchain/clang/host/linux-x86/clang-r383902/bin/clang
export CLANG_TRIPLE=aarch64-linux-gnu-
export ARCH=arm64
#export ANDROID_MAJOR_VERSION=r

export KCFLAGS=-w
export CONFIG_SECTION_MISMATCH_WARN_ONLY=y
export CONFIG_DRV_BUILD_IN=Y

# allinone.config gets merged into an existing .config, so seed one on fresh checkouts
mkdir -p out
[ -f out/.config ] || cp arch/arm64/configs/allinone.config out/.config

# KernelSU obeys only our own manager app (bakasu-manager/README.md). This header goes in front of
# KernelSU's apk_sign.c and puts our certificate in place of every one it ships, so the submodule
# itself stays untouched
own=$(grep -xE '0x[0-9a-f]+:[0-9a-f]{64}' bakasu-manager/certificate.txt) || { echo "error: no certificate in bakasu-manager/certificate.txt" >&2; exit 1; }
{
  echo '#include "manager/manager_sign.h"'
  sed -nE 's/^#define EXPECTED_SIZE_(\w+) .*/\1/p' KernelSU/kernel/manager/manager_sign.h | while read -r app; do
    printf '#undef EXPECTED_SIZE_%s\n#undef EXPECTED_HASH_%s\n' "$app" "$app"
    printf '#define EXPECTED_SIZE_%s %s\n#define EXPECTED_HASH_%s "%s"\n' "$app" "${own%:*}" "$app" "${own#*:}"
  done
} > out/own_manager.h

make -C $(pwd) O=$(pwd)/out KCFLAGS=-w CONFIG_SECTION_MISMATCH_WARN_ONLY=y allinone.config
# quiet=quiet_ keeps the CC lines: make 4.4 takes the "s" in CFLAGS_apk_sign.o for make -s
make -C $(pwd) O=$(pwd)/out KCFLAGS=-w CONFIG_SECTION_MISMATCH_WARN_ONLY=y quiet=quiet_ "CFLAGS_apk_sign.o=-include $(pwd)/out/own_manager.h" -j$(nproc)

# the certificates that really ended up in the kernel
trusted=$(${CROSS_COMPILE}strings out/drivers/kernelsu/manager/apk_sign.o | grep -xE '[0-9a-f]{64}' | sort -u)
if [ "$trusted" != "${own#*:}" ]; then
  echo "error: KernelSU should obey only our manager ${own#*:}, but this kernel has: ${trusted:-none}" >&2
  exit 1
fi
echo "KernelSU obeys only our own manager, certificate $own"

cp out/arch/arm64/boot/Image $(pwd)/arch/arm64/boot/Image
