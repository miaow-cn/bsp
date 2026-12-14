# FK743M5-XIH6: U-Boot / Linux

STM32H743XIH6 (Cortex-M7, no MMU, 2 MiB on-chip Flash).
Sources: [U-Boot v2026.10](u-boot/) / [Linux v7.3](linux/).
See [pin_connection.csv](docs/pin_connection.csv) for board wiring.

## Board prerequisites

- Console: USART1, PA9/TX, PA10/RX, 115200 8N1.
- SDRAM: W9825G6KH-6I, 32 MiB, 16-bit, 13 row bits, 9 column bits, 4 internal banks, at `0xC0000000`.
- QSPI: W25Q64JVSSIQ, 8 MiB; CLK=PF10/AF9, NCS=PG6/AF10, IO0..3=PF8/AF10, PF9/AF10, PF7/AF9, PF6/AF9. Bus 0, CS 0, quad transfers. No flash partitions or persistent environment are configured.
- TF card: SDMMC1, 4-bit, 3.3 V. No card-detect GPIO.
- User LED: blue, PC13, active-low. Blinks at 2 Hz (250 ms on/off) after U-Boot initialization, before autoboot and the command prompt. Blinking stops when U-Boot hands off to the OS.
- Display, touch, camera, networking, and USB are not enabled by this port.

Board: [board/fanke/fk743m5-xih6](u-boot/board/fanke/fk743m5-xih6/).
Device tree: [DTS](u-boot/arch/arm/dts/stm32h743-fk743m5-xih6.dts), [U-Boot additions](u-boot/arch/arm/dts/stm32h743-fk743m5-xih6-u-boot.dtsi).

## Clocks

STM32H743 revision V, LDO/VOS0.

| Clock | Frequency | Source |
| --- | --- | --- |
| HSE | 25 MHz | External crystal |
| HSI | 64 MHz | Internal RC |
| CSI / I/O compensation | 4 MHz | Internal RC |
| PLL1 VCO | 960 MHz | HSE / 5 * 192 |
| PLL1 P / Q / R | 480 / 240 / 480 MHz | PLL1 VCO / 2, / 4, / 2 |
| PLL2 VCO | 800 MHz | HSE / 5 * 160 |
| PLL2 R | 200 MHz | PLL2 VCO / 4 |
| SYSCLK / CPU / SysTick input | 480 MHz | PLL1 P |
| AXI / AHB1/2/3/4 / Flash interface | 240 MHz | CPU / 2 |
| APB1/2/3/4 | 120 MHz | AHB / 2 |
| APB timers, including TIM5 | 240 MHz | APB * 2 |
| TIM5 counter | uboot 1 MHz; linux 240MHz | TIM5 / 240; TIM5 |
| USART1 | 120 MHz | APB2 |
| FMC kernel | 200 MHz | PLL2 R |
| SDRAM SDCLK | 100 MHz | FMC / 2 |
| QUADSPI kernel | 240 MHz | AHB3 |
| QSPI flash SCK | 120 MHz | QUADSPI / 2 |
| SDMMC1 kernel | 200 MHz | PLL2 R |
| SD card clock | 400 kHz init; 25 / 50 MHz negotiated | SDMMC1 / 500; / 8 or / 4 |
| PLL2 P/Q, PLL3, LSE/LSI, HSI48 | Disabled | - |
| Display, touch, camera, networking, USB | Disabled | - |

## Setup

Fedora 45

```bash
sudo -A dnf install git make gcc gcc-c++ gcc-arm-linux-gnu binutils-arm-linux-gnu \
  bc bison flex dtc openssl-devel openssl3-libs gnutls-devel ncurses-devel elfutils-libelf-devel \
  python3 python3-devel python3-setuptools python3-pyelftools swig \
  perl findutils diffutils cpio gzip xz lz4 zstd \
  perl-English perl-ExtUtils-MakeMaker
```

U-Boot's host signing tools need the `ENGINE_*` API removed in OpenSSL 4. Fedora's OpenSSL 3 development packages conflict with `openssl-devel`, so extract them locally instead of replacing the system package. Run once from the project root:

```bash
bash tools/setup-host-openssl3.sh
```

Install the [SEGGER Linux package](https://www.segger.com/downloads/jlink/) and its USB udev rules.

## Build

### u-boot

In VSCode, run task `uboot config` once to initialize or reset the board configuration. Then run task `uboot build` to build.
Task `uboot clean` removes build outputs but keeps `.config`. `uboot distclean` also removes `.config`; run `uboot config` again before building.

Or run from the project root manually to build.

```bash
export ARCH=arm CROSS_COMPILE=arm-linux-gnu-
export U="$PWD/build/uboot" K="$PWD/build/linux"
export KDT='st/<LINUX_DTS_BASENAME>'

make -C u-boot O="$U" fk743m5-xih6_defconfig
make -C u-boot O="$U" HOSTCFLAGS="-I\"$PWD/build/host-openssl3/usr/include\"" \
 HOSTLDFLAGS="-L\"$PWD/build/host-openssl3/usr/lib64\"" -j"$(nproc)"
```

### linux

Run VSCode task `linux config` once to initialize or reset the board configuration, then `linux build`.
Task `linux clean` keeps `.config`; `linux distclean` also removes it.

Or run from the project root:

```bash
export ARCH=arm CROSS_COMPILE=arm-linux-gnu-
export K="$PWD/build/linux"

make -C linux O="$K" fk743m5-xih6_defconfig
make -C linux O="$K" -j"$(nproc)" zImage st/stm32h743-fk743m5-xih6.dtb
```

Outputs: `build/linux/arch/arm/boot/zImage`, `build/linux/arch/arm/boot/dts/st/stm32h743-fk743m5-xih6.dtb`, and `build/linux/vmlinux`.

The kernel runs in SDRAM (no MMU, no XIP). U-Boot must initialize SDRAM and the clock tree described above; Linux preserves PLL/CPU/bus clocks and protects the FMC clock. Linux uses TIM5 at 240 MHz without U-Boot's 1 MHz prescaler; its SysTick driver uses CPU / 8 (60 MHz), obtained from RCC. A 1 MiB uncached DMA pool occupies `0xC1F00000..0xC1FFFFFF`.

Enabled peripherals: USART1 (`ttySTM0`, 115200 8N1), SDMMC1 (4-bit, up to 50 MHz), W25Q64 QSPI NOR (quad, up to 120 MHz, no partitions), and PC13 blue LED (heartbeat).
External initramfs and SD-card ext4 rootfs are supported but not supplied. Userspace must target ARMv7-M no-MMU (FDPIC ELF or bFLT), not standard ARM Linux ELF. Pass `console=ttySTM0,115200 rdinit=/init` for initramfs, or `console=ttySTM0,115200 root=/dev/mmcblk0p2 rootwait rw` for an ext4 rootfs on SD partition 2.

### buildroot



## Flash

### u-boot @ onchip flash

Run VSCode task `uboot flash`. 
Or flash manually:

```bash
JFlashExe -openprj${workspaceFolder}/jlink/u-boot.jflash \
 -open${workspaceFolder}/build/uboot/u-boot-dtb.bin,0x08000000 \
 -auto -exit
```

Connect the console with `picocom -b 115200 <TTY_DEVICE>`; press Space to interrupt autoboot.

### kernel + dtb @ sdram


### kernel + dtb @ qspi flash
