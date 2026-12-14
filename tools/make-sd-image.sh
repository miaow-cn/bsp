#!/usr/bin/env bash
set -euo pipefail

fail() {
    echo "$*" >&2
    exit 1
}

if (( $# < 1 || $# > 2 )); then
    fail "Usage: $0 DEVICE [IMAGE]"
fi

device=$(readlink -f -- "$1")
image=${2:-"$(dirname "$0")/../build/images/sdcard.img"}

if [[ ! -b $device || $(lsblk -dnro TYPE "$device") != disk ]]; then
    fail "Expected a whole disk"
fi
mounts=$(lsblk -nrpo MOUNTPOINTS "$device")
if [[ -n ${mounts//[[:space:]]/} ]]; then
    fail "Device or its partitions are mounted/in use"
fi

# Keep the device open and defer udev probing until expansion finishes.
exec 9<>"$device"
flock -n 9
bytes=$(stat -Lc %s -- "$image")
capacity=$(blockdev --getsize64 "$device")
if (( bytes > capacity )); then
    fail "Image exceeds disk capacity"
fi

dd if="$image" of=/proc/self/fd/9 bs=4M conv=fsync,notrunc status=progress
echo "Image written."

sfdisk --lock=no --no-reread --no-tell-kernel -N 2 "$device" <<< ', +'
blockdev --rereadpt "$device"
if [[ $device == *[0-9] ]]; then
    partition="${device}p2"
else
    partition="${device}2"
fi
resize2fs "$partition"
echo "Rootfs expanded."
