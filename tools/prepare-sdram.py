#!/usr/bin/env python3
"""Prepare raw J-Link payloads without rebuilding them."""

import argparse
from pathlib import Path
import struct


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("payload", choices=("linux", "rootfs"))
    args = parser.parse_args()
    root = Path(__file__).resolve().parent.parent
    if args.payload == "linux":
        files = [
            ("build/linux/arch/arm/boot/zImage", "build/linux/kernel.bin", 0x400000),
            ("build/linux/arch/arm/boot/dts/st/stm32h743-fk743m5-xih6.dtb",
             "build/linux/board.dtb.bin", 0x10000),
        ]
    else:
        files = [
            ("build/buildroot/images/rootfs.cpio.gz",
             "build/buildroot/initramfs.bin", 0x200000),
        ]
    for source, target, limit in files:
        data = (root / source).read_bytes()
        if not 0 < len(data) <= limit:
            parser.error(f"{source} exceeds its SDRAM slot ({limit} bytes)")
        (root / target).write_bytes(data)
        if args.payload == "rootfs":
            (root / "build/buildroot/initramfs-size.bin").write_bytes(
                struct.pack("<II", len(data), 0x52444C4E))


if __name__ == "__main__":
    main()
