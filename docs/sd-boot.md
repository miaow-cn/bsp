# SD boot

## Build and package

Build U-Boot and Linux with their own VS Code config/build tasks. Buildroot config/build tasks produce `rootfs.ext4` (256 MiB by default) and the rescue `rootfs.cpio.gz`. Adjust the initial rootfs size through Buildroot's **Filesystem images > ext2/3/4 root filesystem > exact size** after applying the defconfig.

Run `pack images` to package existing artifacts without compiling anything:

- `build/images/sdcard.img`: MBR, 128 MiB bootable FAT32 `boot`, then the ext4 `rootfs`.
- `build/images/rescue.itb`: FIT containing Linux, DTB and rescue cpio.

## Flash and expand

Run `flash sdcard` in VS Code and enter the whole SD card device path.
It flashes the default image without rebuilding it.

Attatch SD card to the host system and keep it unmounted. Below commands erase the selected disk **without confirmation**:

```sh
sudo -A bash tools/make-sd-image.sh </path/to/sdcard/device> [build/images/sdcard.img]
```
The flasher writes the image, then expands partition 2 and ext4 inside it to the sdcard capacity.

## Boot order

Flash the u-boot with jlink. The default boot order is:

1. SD p1 `/extlinux/extlinux.conf`: read-write ext4 by default, or rescue cpio.
2. SPI NOR: rescue FIT at offset `0`, maximum `4 MiB`.
3. SDRAM: raw zImage, DTB and cpio loaded by the jlink.
4. u-boot prompt if none can be started.

At the prompt, run `boot` to try all sources, or `run bootcmd_sdram` to bypass SD and SPI during development.

To install the FIT from SD to NOR:

```text
if fatload mmc 0:1 ${spi_addr_r} /rescue.itb && iminfo ${spi_addr_r} && sf probe 0; then sf update ${spi_addr_r} 0 ${filesize}; fi
```

## SDRAM layout

| Payload | Address | Limit |
| --- | --- | --- |
| SD/FIT kernel load and Linux decompression region | `0xC0008000` | below `0xC0800000` |
| J-Link raw zImage | `0xC0800000` | 4 MiB |
| J-Link DTB | `0xC0C00000` | 64 KiB |
| J-Link cpio length and validity marker | `0xC0C10000` | 8 bytes |
| J-Link raw cpio.gz | `0xC0D00000` | 2 MiB |
| SD/FIT DTB | `0xC1000000` | 64 KiB |
| SD/FIT cpio.gz | `0xC1100000` | 2 MiB |
| SPI FIT staging | `0xC1800000` | 4 MiB |
| Linux DMA pool (reserved) | `0xC1F00000` | 1 MiB |
