#!/usr/bin/env bash
set -euo pipefail

die() { printf '%s\n' "$*" >&2; exit 1; }

(( $# == 0 )) || die "Usage: bash $0"

cd "$(dirname "$0")/.."
linux=build/linux/arch/arm/boot
images=build/buildroot/images
for source in "$linux/zImage" "$linux/dts/st/stm32h743-fk743m5-xih6.dtb" \
              "$images/rootfs.ext4" "$images/rootfs.cpio.gz"; do
    [[ -s $source ]] || die "Missing build artifact: $source"
done
for tool in sfdisk mkfs.vfat mmd mcopy dtc gzip xz; do
    command -v "$tool" >/dev/null || die "Missing host tool: $tool"
done

[[ -x build/uboot/tools/mkimage ]] || die "Build U-Boot first (mkimage is required)."
grep -qx 'CONFIG_RD_XZ=y' build/linux/.config ||
    die "Rebuild Linux with CONFIG_RD_XZ=y for the rescue initramfs."
# Match the reserved raw development slots and SD staging ranges.
(( $(stat -Lc %s "$linux/zImage") <= 0x400000 &&
   $(stat -Lc %s "$linux/dts/st/stm32h743-fk743m5-xih6.dtb") <= 0x10000 )) ||
    die "Boot payload exceeds its SDRAM slot."

mib=$((1024 * 1024))
root_offset=129
root_bytes=$(stat -Lc %s "$images/rootfs.ext4")
(( root_bytes % 512 == 0 )) || die "Root filesystem is not sector aligned."
bytes=$((root_offset * mib + root_bytes))

mkdir -p build/images
tmp=$(mktemp -d -- build/images/.boot-images.XXXXXXXX)
trap 'rm -f -- "$tmp/boot.fat" "$tmp/card.img" "$tmp/rescue.itb" "$tmp/rootfs.cpio.xz"; rmdir -- "$tmp"' EXIT

gzip -dc -- "$images/rootfs.cpio.gz" |
    xz --check=crc32 --lzma2=dict=1MiB -c > "$tmp/rootfs.cpio.xz"
(( $(stat -c %s "$tmp/rootfs.cpio.xz") <= 0x200000 )) ||
    die "Rescue initramfs exceeds its 2 MiB SDRAM slot."
build/uboot/tools/mkimage -D "-I dts -O dtb -p 500 -i $tmp" -f tools/rescue.its "$tmp/rescue.itb"
fit_bytes=$(stat -c %s "$tmp/rescue.itb")
(( fit_bytes <= 0x400000 )) || die "FIT is $fit_bytes bytes; the SPI slot holds 4194304 bytes (4 MiB)."

truncate -s 128M "$tmp/boot.fat"
mkfs.vfat -F 32 -n BOOT "$tmp/boot.fat"
mmd -i "$tmp/boot.fat" ::/extlinux
mcopy -i "$tmp/boot.fat" -- "$linux/zImage" \
    "$linux/dts/st/stm32h743-fk743m5-xih6.dtb" "$tmp/rootfs.cpio.xz" \
    "$tmp/rescue.itb" ::/
mcopy -i "$tmp/boot.fat" -- tools/extlinux.conf ::/extlinux/extlinux.conf

truncate -s "$bytes" "$tmp/card.img"
sfdisk "$tmp/card.img" <<EOF
label: dos
unit: sectors

start=2048, size=262144, type=c, bootable
start=$((root_offset * mib / 512)), size=$((root_bytes / 512)), type=83
EOF
dd if="$tmp/boot.fat" of="$tmp/card.img" bs=1M seek=1 conv=notrunc,sparse status=none
dd if="$images/rootfs.ext4" of="$tmp/card.img" bs=1M seek="$root_offset" conv=notrunc,sparse status=none
mv -T -- "$tmp/rescue.itb" build/images/rescue.itb
mv -T -- "$tmp/card.img" build/images/sdcard.img
printf 'Ready: build/images/sdcard.img and build/images/rescue.itb\n'
