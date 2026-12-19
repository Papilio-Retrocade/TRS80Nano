# TRS80Nano on the Papilio Retrocade

TRS-80 Model I (HT1080Z-based MiSTer core) for the Tang Primer 20K Retrocade. Needs FPGA-Companion v2.2.9 or newer.

Build: `gw_sh build_retrocade.tcl` (Gowin 1.9.11.03), run from the repository root. Output: `impl/pnr/trs80nano_retrocade.bin`.

Memory is the 16-bit SDRAM (0x0000-0x37FF ROM, 0x4000+ RAM, 0x10000+ cassette buffer). Video is retimed to 720x480p.
First build: 11.5K LUT (56%), 18 BSRAM, clk_sys Fmax 45.0 MHz against 42.43 MHz.

The Model I ROM is not included. Put a 12 or 14 KB ROM on the SD card and pick it under Storage, Load ROM. Until a ROM is loaded the core shows a test pattern.
Status: builds; not yet tested on the board.
