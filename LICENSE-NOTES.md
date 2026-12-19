# Licence notes for TRS80Nano

This branch combines files under different licences. The combined work is
distributed under **GPL-3.0** (see `LICENSE`). Every original header is kept.

| Files | Author | Terms |
|---|---|---|
| `rtl/trs80.vhd`, `rtl/videoctrl.vhd` | Jozsef Laszlo (HT1080Z) | BSD-style, header kept |
| `rtl/T80/*` | Daniel Wallner, Sorgelig | BSD-style, header kept |
| `rtl/keyboard.sv`, `rtl/ym2149.sv` | Mike Stirling / MikeJ, Sorgelig | BSD-style, header kept |
| `rtl/cmd_loader.sv` | Stephen Eddy | BSD-style, header kept |
| `rtl/fdc1771/*`, `rtl/dpram.v` | Till Harbaum, Stephen Eddy, Frank Bruno | GPL-3.0-or-later |
| `rtl/micro_rs232.vhd` | see header | GPL-2.0-or-later |
| `TRS-80.sv` (MiSTer top, to be replaced) | Alan Steremberg | no licence text in header |

Upstream: MiSTer-devel/TRS-80_MiSTer, itself based on HT1080Z.

## ROMs and software

No Tandy / Radio Shack ROM, DOS or software is part of this branch. The upstream
history contains `releases/BOOT.ROM`; it was removed from the tree here. The owner
supplies a 12 KB or 14 KB Model I ROM.

## Open

The character glyph table inside `rtl/videoctrl.vhd` has no source note. Whether it
is original or copied from Tandy's character ROM is not yet established.

## Retrocade board layer (retro/)

New files (sdram16.v, video_out.v, sd_loader.v, sysctrl_trs.v, kbd_map.v, testpat.v, pll.v, trs80nano.sv) are GPL-3.0-or-later.
Copied with their original headers: retro/misc/* (FPGA Companion / MiSTeryNano / NanoApple2 modules) and retro/hdmi/* (HDMI by Sameer Puri, adapted).
No ROM, DOS image, tape image or character ROM is part of this repository or its releases. The owner supplies the Model I ROM.
