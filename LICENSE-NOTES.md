# Licence notes for TRS80Nano

This branch combines files under different licences. Every original header is kept.

**Resolved on this branch:** `rtl/cmd_loader.sv`, `rtl/keyboard.sv` and `rtl/z80_regset.sv`
used to carry a header that granted use for non-commercial purposes only (Mike Stirling /
Sorgelig for the keyboard, Stephen Eddy and theflynn49 for the loader and register set).
That clause is not compatible with GPL-3.0. All three files have been replaced by new
GPL-3.0-or-later modules with the same names and port lists, written from the file
formats, the Model I keyboard matrix and the T80 register port; no code was taken from
the old files. The combined work is GPL-3.0-or-later.

| Files | Author | Terms |
|---|---|---|
| `rtl/trs80.vhd`, `rtl/videoctrl.vhd` | Jozsef Laszlo (HT1080Z) | BSD-style, header kept |
| `rtl/T80/*` | Daniel Wallner, Sorgelig | BSD-style, header kept |
| `rtl/keyboard.sv` | Papilio Labs (new, 2026) | GPL-3.0-or-later |
| `rtl/ym2149.sv` | MikeJ, Sorgelig | BSD-style, header kept |
| `rtl/cmd_loader.sv`, `rtl/z80_regset.sv` | Papilio Labs (new, 2026) | GPL-3.0-or-later |
| `rtl/fdc1771/*`, `rtl/dpram.v` | Till Harbaum, Stephen Eddy, Frank Bruno | GPL-3.0-or-later |
| `rtl/micro_rs232.vhd` | see header | GPL-2.0-or-later |
| `TRS-80.sv` (MiSTer top, to be replaced) | Alan Steremberg | no licence text in header |

Upstream: MiSTer-devel/TRS-80_MiSTer, itself based on HT1080Z.

## ROMs and software

No Tandy / Radio Shack ROM, DOS or software is part of this branch. The upstream
history contains `releases/BOOT.ROM`; it was removed from the tree here. The owner
supplies a 12 KB or 14 KB Model I ROM.

## Character glyph table

The glyph table inside `rtl/videoctrl.vhd` is under that file's BSD-style header. The
letters, digits and punctuation are in Jozsef Laszlo's original HT1080Z core (MiST,
2016-17); the symbols at 0x00-0x1F and small font tweaks were added by David Shadoff
in the MiSTer port (Mar 24, 2020, commit b1c034f upstream). Neither gives a source for
the shapes; they follow the common 5x7 character-generator font of the period. No
character ROM image is part of this repository.

## Retrocade board layer (retro/)

New files (sdram16.v, video_out.v, sd_loader.v, sysctrl_trs.v, kbd_map.v, testpat.v, pll.v, trs80nano.sv) are GPL-3.0-or-later.
Copied with their original headers: retro/misc/* (FPGA Companion / MiSTeryNano / NanoApple2 modules) and retro/hdmi/* (HDMI by Sameer Puri, adapted).
No ROM, DOS image, tape image or character ROM is part of this repository or its releases. The owner supplies the Model I ROM.
