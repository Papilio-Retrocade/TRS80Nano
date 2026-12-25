# TRS80Nano on the Papilio Retrocade

TRS-80 Model I (HT1080Z-based MiSTer core) for the Tang Primer 20K Retrocade. Needs FPGA-Companion v2.2.9 or newer.

Build: `gw_sh build_retrocade.tcl` (Gowin 1.9.11.03), run from the repository root. Output: `impl/pnr/trs80nano_retrocade.bin`.

Memory is the 16-bit SDRAM (0x0000-0x37FF ROM, 0x4000+ RAM, 0x10000+ cassette buffer). Video is retimed to 720x480p.
Build with flash boot: 12,145 logic (59%), 18 BSRAM; clk_sys Fmax 45.55 MHz against 42.43 MHz needed (logs/build-13.log). Before flash boot: 11,546 logic, Fmax 45.65 MHz.

The Model I ROM is not included. Until a ROM is loaded the core shows a test pattern. There are two ways to give it one, and the core boots to `MEMORY SIZE?` on power-up with either:

- **SD card:** put a 12 or 14 KB ROM at `/roms/trs80/level2.rom` (Load ROM has this as its default, and as its start folder with Companion builds that support `dir=`). A different file can still be picked under Storage, Load ROM, and that also restarts the CPU.
- **Flash:** write the ROM to flash at **0x220000** (16 KB slot, a 12 KB ROM padded with 0xFF) with the Papilio Loader (Board Recovery, Install BIOS / System ROMs, "TRS-80 Model I Level II ROM", or `fpga_flash_write`). At power-up the core copies it into SDRAM (about 16 ms, single-bit SPI read, SCK 21 MHz), then lets go of the flash pins (CS pulled up, CLK and DI high-Z) so the bootloader can still write flash while the core runs. The ROM is used if byte 0 is not 0xFF and the first 256 bytes are not all the same value.

The SD ROM wins when both exist: it stops a flash copy that is still running (or keeps it from starting), and restarts the CPU when it arrives, so BASIC may start once from flash and again from SD a moment later. With neither, the test pattern shows. Flash 0x220000 sits above the C64 1541 DOS ROMs (0x200000-0x21FFFF); see `retrocade-hardware/flash-memory-map.md` in papilio-works. Do not use 0x380000 (old Amiga area).
Status: boots a Level II ROM from SD to READY on the board, keyboard and BASIC work. Disk, cassette, CMD and turbo not yet tested.

Notes from the bench:
- Companion v2.2.9 has 6 drive slots (fileselector index 0-5). Disk 0-2, Cassette 3, Program 4, ROM 5. Extension lists in the XML use `;`.
- Upload a ROM with `POST /rom-load?name=x.rom&insert=0`, then pick it in Storage, Load ROM (ROM stays in SDRAM until power-off/reload).
- The Level II ROM asks MEMORY SIZE? and takes a few seconds after Enter; keys typed during that are lost, as on real hardware.
