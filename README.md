# FK743M5-XIH6: U-Boot / Linux / Buildroot

STM32H743XIH6 (Cortex-M7, no MMU, 2 MiB on-chip flash, 32 MiB SDRAM).
Sources: [U-Boot v2026.10](u-boot/) / [Linux v7.3](linux/) / [Buildroot 2026.11](buildroot/).

Board: [fk743m5-xih6](https://item.taobao.com/item.htm?id=756924691137).

## Clocks

STM32H743 revision V, LDO/VOS0. U-Boot configures PLL1/2/3 and initializes SDRAM. Linux reads the inherited rates through the RCC driver.

| Clock | Frequency | Source |
| --- | --- | --- |
| HSE | 25 MHz | External crystal |
| HSI | 64 MHz | Internal RC |
| CSI / I/O compensation | 4 MHz | Internal RC |
| USB FS | 48 MHz | HSI48 (RC48) |
| PLL1 VCO | 960 MHz | HSE / 5 * 192 |
| PLL1 P / Q / R | 480 / 240 / 480 MHz | PLL1 VCO / 2, / 4, / 2 |
| PLL2 VCO | 800 MHz | HSE / 5 * 160 |
| PLL2 R | 200 MHz | PLL2 VCO / 4 |
| PLL3 VCO | 330 MHz | HSE / 25 * 330 |
| PLL3 R / LTDC pixel clock | 33 MHz | PLL3 VCO / 10 |
| SYSCLK / CPU | 480 MHz | PLL1 P |
| Linux SysTick input | 60 MHz | CPU / 8 |
| AXI / AHB1/2/3/4 / Flash interface | 240 MHz | CPU / 2 |
| APB1/2/3/4 | 120 MHz | AHB / 2 |
| TIM5 and TIM12 inputs | 240 MHz | APB1 * 2 |
| TIM5 counter | U-Boot 1 MHz; Linux 240 MHz | TIM5 / 240; TIM5 |
| USART1 | 120 MHz | APB2 |
| FMC kernel | 200 MHz | PLL2 R |
| SDRAM SDCLK | 100 MHz | FMC / 2 |
| QUADSPI kernel | 240 MHz | AHB3 |
| QSPI flash SCK | 120 MHz | QUADSPI / 2 |
| SDMMC1 kernel | 200 MHz | PLL2 R |
| SD card clock | 400 kHz init; 25 / 50 MHz negotiated | SDMMC1 / 500; / 8 or / 4 |
| PLL2 P/Q, PLL3 P/Q | Not enabled at boot | - |

## Peripherals

- USB FS serial console in U-Boot and Linux. 
- USART1 is available in Linux as `/dev/ttySTM0`.
- SDMMC1: 4-bit, up to 50 MHz.
- W25Q64 QSPI NOR: quad mode, up to 120 MHz.
- Blue status LED: Linux heartbeat.
- GT911 touch, camera, and Ethernet are not enabled.
See [pin_connection.csv](docs/pin_connection.csv) for board wiring.

## Setup

Fedora 45

Clone recursively:

```bash
git clone --branch fk743m5-xih6 --recurse-submodules https://github.com/miaow-cn/bsp.git
```

```bash
sudo -A dnf install git make gcc gcc-c++ gcc-arm-linux-gnu binutils-arm-linux-gnu \
  bc bison flex dtc openssl-devel openssl3-libs gnutls-devel ncurses-devel elfutils-libelf-devel \
  python3 python3-devel python3-setuptools python3-pyelftools swig \
  perl findutils diffutils cpio gzip xz lz4 zstd util-linux dosfstools mtools e2fsprogs \
  perl-English perl-ExtUtils-MakeMaker perl-open
```

U-Boot's host signing tools need the `ENGINE_*` API removed in OpenSSL 4. Fedora's OpenSSL 3 development packages conflict with `openssl-devel`, so extract them locally instead of replacing the system package. Run once from the project root:

```bash
./tools/setup-host-openssl3.sh
```

Install the [SEGGER Linux package](https://www.segger.com/downloads/jlink/) and its USB udev rules.

## Build

### U-Boot

In VSCode, run `uboot config` once, then `uboot build`.
`uboot clean` keeps `.config`; after `uboot distclean`, run `uboot config` again.

Or run from the project root:

```bash
export ARCH=arm CROSS_COMPILE=arm-linux-gnu-
export U="$PWD/build/uboot"

make -C u-boot O="$U" fk743m5-xih6_defconfig
make -C u-boot O="$U" HOSTCFLAGS="-I\"$PWD/build/host-openssl3/usr/include\"" \
 HOSTLDFLAGS="-L\"$PWD/build/host-openssl3/usr/lib64\"" -j"$(nproc)"
```

Outputs in `build/uboot/`: `u-boot-dtb.bin` (image with DTB), `u-boot` (ELF), and `tools/mkimage` (host image tool).

### Linux

In VS Code, run `linux config` once, then `linux build`.
`linux clean` keeps `.config`; after `linux distclean`, run `linux config` again.

Or run from the project root:

```bash
export ARCH=arm CROSS_COMPILE=arm-linux-gnu-
export K="$PWD/build/linux"

make -C linux O="$K" fk743m5-xih6_defconfig
make -C linux O="$K" -j"$(nproc)" zImage st/stm32h743-fk743m5-xih6.dtb
```

Outputs in `build/linux/`: `arch/arm/boot/zImage`, `arch/arm/boot/dts/st/stm32h743-fk743m5-xih6.dtb`, and `vmlinux`.

### Buildroot

In VS Code, run `buildroot config` once, then `buildroot build`.
`buildroot clean` keeps `.config`; after `buildroot distclean`, run `buildroot config` again.

Or run from the project root:

```bash
B="$PWD/build/buildroot"

make -C buildroot O="$B" fk743m5-xih6_defconfig
make -C buildroot O="$B" -j"$(nproc)"
```

Outputs in `build/buildroot/images/`: `rootfs.cpio.gz` (initramfs) and `rootfs.ext4` (root filesystem).

## Flash

Flash U-Boot to on-chip flash. Load Linux, its DTB, and initramfs into SDRAM for development, or boot them from SD or QSPI NOR. Use SD for normal operation.

### u-boot @ onchip flash

Connect the board using jlink and run VSCode task `uboot flash`. 

Or run from the project root:

```bash
JFlashExe "-openprj$PWD/jlink/u-boot.jflash" \
 "-open$PWD/build/uboot/u-boot-dtb.bin,0x08000000" \
 -auto -exit
```

### kernel + initramfs + dtb @ sdram

> Loading to sdram is for development purposes.

1. Connect the J-Link and the board's USB-C console. Press Space during autoboot to enter the U-Boot prompt.
2. In VSCode, run `linux load sdram` (kernel and DTB), then `buildroot load sdram` (initramfs).
3. After both tasks succeed, run `run bootcmd_sdram` at the U-Boot prompt.

### kernel + rescuefs + dtb + rootfs @ sd card

Run `pack images` (or `bash tools/pack-boot-images.sh`) after building all three components:

- `build/images/sdcard.img`: MBR, 128 MiB bootable FAT32 `boot`, then the ext4 `rootfs`.
- `build/images/rescue.itb`: rescue FIT with the kernel, DTB, and Buildroot initramfs. It is also copied onto the SD boot partition.

Unmount the card's partitions, then run VSCode task `flash sdcard` or the command below. Replace `/dev/sdX` with the verified **whole SD card device**; this erases it and expands the ext4 partition.

```sh
sudo tools/make-sd-image.sh </path/to/sdcard/device>
```
It writes the image to the sdcard, then expands partition 2 and the ext4 inside it to the sdcard capacity.

### kernel + rescuefs + dtb @ qspi flash

Follow the steps in kernel + rescuefs + dtb + rootfs @ sd card to make an SD card with the rescue image.
Insert the SD card to the board, power on and press Space during autoboot to enter the U-Boot prompt. Then run:

```bash
if fatload mmc 0:1 ${spi_addr_r} /rescue.itb && iminfo ${spi_addr_r} && sf probe 0; then sf update ${spi_addr_r} 0 ${filesize}; fi
```

## Boot

U-Boot tries these targets in order:
1. SD p1 `/extlinux/extlinux.conf`: read-write ext4 by default, or rescue cpio.
2. QSPI NOR: rescue FIT at offset `0`, maximum `4 MiB`.
3. SDRAM: raw zImage, DTB, and initramfs loaded by J-Link.
4. U-Boot prompt if none boot.

Use a data-capable cable on the board's USB-C port. The Linux host sees a `/dev/ttyACM*` device for the U-Boot prompt. The USB device re-enumerates when Linux takes over; reopen it for kernel logs and the login prompt.
