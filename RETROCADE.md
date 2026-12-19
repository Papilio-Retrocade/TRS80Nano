# TRS80Nano on the Papilio Retrocade

TRS-80 Model I (HT1080Z-based MiSTer core) for the Tang Primer 20K Retrocade. Needs FPGA-Companion v2.2.9 or newer.

Build: `gw_sh build_retrocade.tcl` (Gowin 1.9.11.03), run from the repository root. Output: `impl/pnr/trs80nano_retrocade.bin`.

Memory is the 16-bit SDRAM (0x0000-0x37FF ROM, 0x4000+ RAM, 0x10000+ cassette buffer). Video is retimed to 720x480p.
Build: ~11.5K LUT, 18 BSRAM; clk_sys Fmax 43.8 MHz against 42.43 MHz (thin margin, see logs/build-10.log).

The Model I ROM is not included. Put a 12 or 14 KB ROM on the SD card and pick it under Storage, Load ROM. Until a ROM is loaded the core shows a test pattern.
Status: boots a Level II ROM from SD to READY on the board, keyboard and BASIC work. Disk, cassette, CMD and turbo not yet tested.

Notes from the bench:
- Companion v2.2.9 has 6 drive slots (fileselector index 0-5). Disk 0-2, Cassette 3, Program 4, ROM 5. Extension lists in the XML use `;`.
- Upload a ROM with `POST /rom-load?name=x.rom&insert=0`, then pick it in Storage, Load ROM (ROM stays in SDRAM until power-off/reload).
- The Level II ROM asks MEMORY SIZE? and takes a few seconds after Enter; keys typed during that are lost, as on real hardware.
