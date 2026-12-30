PC1640 core for @BOARD@
Build @BUILD_DATE@

Amstrad PC1640 FPGA core. Core by rtzor, palimbit.com.


WHAT IT IS

An FPGA recreation of the Amstrad PC1640, the 8086 PC-compatible from 1987
with built-in EGA graphics, written in SystemVerilog: an 8086 CPU at 8 MHz,
640 KiB of RAM, the internal graphics adapter (EGA and its CGA, MDA, Hercules
and Plantronics compatible modes), a 360 KiB floppy drive A: and an
optional drive B: (720 or 360 KiB), an optional 10 or 20 MB hard disk on an
IBM/Xebec-compatible XT controller, Amstrad keyboard and mouse, real-time
clock, PC speaker, an optional AdLib-compatible sound card, an optional 2 MB
EMS board and optional drive sounds.
The graphics adapter has 256 KiB of video memory. The light pen connector of
the PC1640 is not available in this core; programs see a machine with no pen
connected.
[MiSTer] On MiSTer the sound card can also be a Sound Blaster 2.0, and an
[MiSTer] MPU-401 MIDI interface and an 8087 can be fitted.
This project is not affiliated with or endorsed by Amstrad.

The third-party components are the work of their authors.

Treat this as an experimental project for retrocomputing and learning. It is
not ready for production use and is not meant for commercial, industrial or
safety-related designs. As the GPL says, it comes with no warranty of any
kind. If you use it, you do so at your own risk, and the author accepts no
responsibility for the results.


FILES YOU SUPPLY

The BIOS, the ROM of the graphics adapter and any disk images belong to their
owners. They are not in this core and not inside the bitstream; obtain them
yourself under their own terms. The blank hard disk images described below
are the only disk images that come with the core.

- One 48 KiB ROM file: the 16 KiB system BIOS, as a linear image (not
  separate odd and even chip dumps), followed by the 32 KiB ROM of the
  internal graphics adapter.
- Optional: the 4 KiB ROM of the IBM/Xebec-compatible hard disk controller.
- Floppy images: raw 160, 180, 200, 320 or 360 KiB for A:; for B:, 720 KiB
  in the 720K drive or 360 KiB in the 360K drive.
- Optional: a raw 10 or 20 MB hard disk image (HDF, HD2 or IMG).
[MiSTer] - For the Sound Blaster: the 4096-byte program image of its DSP, version
[MiSTer]   2.02 (Creative) or 2.01, as a raw binary (not Intel HEX).

[SiDi] On the SiDi the core is PC1640.RBF and its directory is PC1640. Name
[SiDi] the ROM file PC1640.ROM and the hard disk controller ROM PC1640.R03, or
[SiDi] load them from the menu.
[MiSTer] On MiSTer the core goes in _Computer. Put the ROM file in
[MiSTer] games/PC1640/boot.rom, optionally followed by the 4 KiB hard disk
[MiSTer] controller ROM, or load them from the menu. The Sound Blaster DSP
[MiSTer] image goes in games/PC1640/boot2.rom, or load it with Audio / Load
[MiSTer] DSP firmware (for example a file named SB_DSP.ROM).

A hard disk needs three things: the HD controller enabled in the menu, its
ROM, and a mounted image. Check the write protection before a write you
intend, and use a disposable image for partition and format tests.


FIRST START

[SiDi] Put the ROM files in the root of the SD card. The firmware loads them
[SiDi] when the core starts:
[SiDi] - PC1640.ROM: system BIOS and graphics adapter ROM, 48 KiB
[SiDi] - PC1640.R03: hard disk controller ROM, 4 KiB
[SiDi] It also mounts these images by itself, from the root only: PC1640.HD0
[SiDi] (A:), PC1640.HD1 (B:), PC1640.HD2 (C:) and PC1640.HD3 (settings).
[MiSTer] Put the core in _Computer and these files in games/PC1640:
[MiSTer] - boot.rom: system BIOS and graphics adapter ROM, 48 KiB, optionally
[MiSTer]   followed by the 4 KiB hard disk controller ROM
[MiSTer] - boot2.rom, optional: Sound Blaster DSP image, 4 KiB
[MiSTer] If the hard disk controller ROM is not at the end of boot.rom, choose
[MiSTer] it with Drives / HD controller ROM each time the core starts.
[MiSTer] Choose the disk images from the menu each time the core starts. If
[MiSTer] there is a boot.vhd in that folder, MiSTer mounts it in A: by itself
[MiSTer] and the PC starts from it. Rename it to start from C:.

- With a floppy in A:, the PC starts from A:. To start from the hard disk,
  take the image out of A: (Backspace on its menu line) and choose Reset.
- A blank hard disk image does not start until it has been prepared (see
  below): the BIOS asks for a system disk.
- With the controller fitted and no hard disk image, the BIOS can show 1701.
  The PC still starts from A:.
- Without the controller ROM the PC starts as if it had no hard disk.

If the PC does not start from C:, check that A: is empty, that the
controller is enabled and its ROM (4,096 bytes) loaded, that the image is
10,653,696 or 21,411,840 bytes, and that it holds a system (start from a
floppy and type DIR C:). Choose Reset after each change. The core shows no
message when it rejects a ROM or an image; only the LED of the board signals
it.


BLANK HARD DISK IMAGES

These come with the core, in the folder blank-disks of the package and in
dist/blank-disks of the source.
Each zip holds one raw hard disk image whose bytes are all zero, so it
contains no software:

- PC1640_blank_10MB.zip: PC1640_blank_10MB.hdf, 10,653,696 bytes,
  306 cylinders, 4 heads, 17 sectors per track.
- PC1640_blank_20MB.zip: PC1640_blank_20MB.hdf, 21,411,840 bytes,
  615 cylinders, 4 heads, 17 sectors per track.

Unzip it and mount the .hdf file as Hard disk C:.
[SiDi] Named PC1640.HD2, it is mounted by the firmware when the core starts.
Turn Drives / HD controller on and provide its ROM.
Set Drives / Protect C to Off: with On, the default, nothing can be
written to it. Start DOS from a floppy in A:, run FDISK to create the
primary DOS partition, restart from the floppy and run FORMAT C: /S. The
hard disk then starts DOS by itself.


SETTINGS FILE

The PC keeps the date, the time and its settings in a file of 512 bytes, as
the real one did with batteries. PC1640_blank_settings.zip, which comes with
the core, holds a blank one: PC1640.nvr.
[SiDi] Name it PC1640.HD3 and it is mounted by the firmware when the core
[SiDi] starts, or choose it with Machine / Settings file.
[MiSTer] Choose it once with Machine / Settings file; MiSTer mounts it again
[MiSTer] each time the core starts.
Mounting it restarts the PC. Without a file, or with a blank or damaged one,
the PC starts with the factory settings. A change is written to the file one
to two seconds later: wait two seconds before loading another core.
[MiSTer] The clock starts with the date and the time of the MiSTer, not with
[MiSTer] those in the file.
[SiDi]
[SiDi] The options of the menu are another matter: Save settings keeps them in
[SiDi] PC1640.CFG, in the root of the card. PC1640_SiDi_menu_settings.zip holds
[SiDi] one with the default options. Copy it to the root of the card only if
[SiDi] there is no PC1640.CFG yet: it would replace the options you have saved.
[SiDi] With a USB clock that the firmware supports, the clock starts with its
[SiDi] date and time. Without one it goes on from the time in the file, not
[SiDi] from the real time.


MENU

- Main: Floppy A 360K, Floppy B, Hard disk C:, Reset. A: takes 160 to
  360 KiB images, B: 720 KiB images in the 720K drive and 360 KiB images in
  the 360K drive, Hard disk C: 10 or 20 MB images (HDF, HD2 or IMG).
[MiSTer]   The menu shows Floppy B 720K or Floppy B 360K, as Drive B is set,
[MiSTer]   and neither while it is Off.
[SiDi] - Machine: Load BIOS, Language, Monitor, IGA font, EMS 2 MB, Video
[SiDi]   memory speed, Settings file.
[MiSTer] - Machine: Load BIOS, Language, Monitor, IGA font, EMS 2 MB, 8087,
[MiSTer]   Video memory speed, Settings file. 8087 Yes fits an 8087 in the main board
[MiSTer]   socket; No (the default) leaves the socket empty.
  Video memory speed Original holds each processor access to
  video memory for a minimum time, close to the real machine; Fast leaves
  that hold out, so video memory takes no more time than its own reply.
- Drives: Drive B (720K, 360K or Off), HD controller, Protect A/B/C,
  Disk timing, HD controller ROM. Drive B 720K (the default) is an
  80-cylinder 3.5-inch drive, 360K a 40-cylinder 5.25-inch drive, Off no
  second drive; an image of the other drive's size is not taken as a disk in
  B:. Disk timing Original keeps the timing of the floppy and
  hard disk drives. Fast removes the mechanical waits: the floppy
  controller seeks at once and passes each byte without waiting 32
  microseconds for the disk; the hard disk controller skips seek, head
  settling, rotation, sector time and command overhead. The data are the
  same. Delays the BIOS makes in software stay, and with drive sounds on
  the floppy seeks are silent in Fast.
- Video: Analog output (MiSTer), TV rate, TV framing.
[SiDi] - Audio: AdLib, Speaker, Drive sounds, Floppy volume and HD volume
[SiDi]   (Normal, High, Low or Off). With drive sounds on, A: and a 360K B:
[SiDi]   sound like a 5.25-inch drive and a 720K B: like a 3.5-inch drive.
[MiSTer] - Audio: Speaker, Sound card, SB port, SB IRQ, SB DSP version,
[MiSTer]   Load DSP firmware, MPU-401 330h, Drive sounds, Floppy volume and HD
[MiSTer]   volume (Normal, High, Low or Off). With drive sounds on, A: and a
[MiSTer]   360K B: sound like a 5.25-inch drive and a 720K B: like a 3.5-inch
[MiSTer]   drive.
- About: credits, license and build date, and the version number in
  builds from the release repository.

Applied at reset: Language, Monitor, IGA font, EMS 2 MB and Video
memory speed in Machine, and Drive B in Drives.
[MiSTer] HD controller, in Drives, is applied at reset too.
[SiDi] Changing HD controller, in Drives, restarts the PC.
[MiSTer] Changing 8087 restarts the PC.
The other options apply at once.

[SiDi] The analog output follows scandoubler_disable in mist.ini: TV 15 kHz
[SiDi] when the scandoubler is disabled, VGA 31 kHz otherwise.
[MiSTer] Video, Analog output: VGA scaler (default), TV 15 kHz or VGA 800x600,
[MiSTer] which keeps one pixel clock in every mode but stretches the letters
[MiSTer] unevenly. HDMI is always scaled. With TV 15 kHz it shows the TV
[MiSTer] picture too, and the 720-dot modes may lose columns: use VGA scaler with
[MiSTer] HDMI. forced_scandoubler=1 in MiSTer.ini keeps VGA whatever the menu says.
[MiSTer] A 15 kHz display has no picture until TV 15 kHz is selected: do it
[MiSTer] once with HDMI connected and save the settings.
TV rate and TV framing apply when the analog output is TV 15 kHz.

[MiSTer] Sound card: AdLib (the OPL2 FM chip at 388h), None or Sound Blaster
[MiSTer] (a Sound Blaster 2.0: the DSP at the SB port, 220h or 240h, the same
[MiSTer] OPL2 at port+8 and at 388h, 8-bit DMA and the IRQ of the menu). The
[MiSTer] Sound Blaster has no C/MS chips. All sound settings apply at once.
[MiSTer] SB IRQ: 7 (default), 5 or 3. The Sound Blaster's DMA is always
[MiSTer] channel 1. With the defaults nothing is shared: hard disk controller
[MiSTer] IRQ 5 and DMA 3, Sound Blaster IRQ 7 and DMA 1, MPU-401 IRQ 3. IRQ 7
[MiSTer] is also the printer port's, but only for a program that enables the
[MiSTer] printer interrupt; such a program would share it with the Sound
[MiSTer] Blaster. IRQ 5 is the hard disk controller's while it is on. In DOS
[MiSTer] set SET BLASTER=A220 I7 D1 T3 for the defaults.
[MiSTer] The DSP runs the firmware image you load, kept until the core is
[MiSTer] reloaded. Choose its version in SB DSP version before loading it: the
[MiSTer] image is checked against that version's CRC and refused otherwise.
[MiSTer] Without an accepted image the DSP never answers and programs find no
[MiSTer] Sound Blaster, but the FM ports still work.
[MiSTer] MPU-401 330h: an MPU-401 MIDI interface in UART mode (no intelligent
[MiSTer] mode) at 330h-331h, IRQ 3. While it is On, the MiSTer UART carries
[MiSTer] MIDI instead of the serial port: set UART mode to MIDI (MidiLink) in
[MiSTer] the MiSTer menu. With IRQ 3 also chosen for the Sound Blaster, the two
[MiSTer] share it; keep the Sound Blaster on 7.


LICENSE

Copyright (c) 2026 rtzor (Palimbit).

This core is free software, released under the GNU General Public License,
version 3 or later (GPL-3.0-or-later): https://www.gnu.org/licenses/gpl-3.0
If you distribute this bitstream, you have to offer its source under the same
terms and keep these credits. The source of this version, with its
components, is in PC1640_0.1.0_source.zip, next to this package, and in
https://github.com/Palimbit/palimPC1640, tag v0.1.0.


PALIMBIT COMPONENTS

By rtzor (Palimbit), GPL-3.0-or-later:
- palim8086 0.1.0
[MiSTer] - palim8087 0.1.0
- palimPCPeripherals 0.1.0
- palimPEGA1A 0.1.0
- palimXT-HDC 0.1.0
- palimEMS 0.1.0
- palimDriveSound 0.1.0
[MiSTer] - palimSoundBlaster 0.1.0


THIRD-PARTY COMPONENTS

JTOPL2, the AdLib sound chip core
  By Jose Tejada Gomez (Jotego), https://github.com/jotego/jtopl
  License: GNU GPL version 3 or later (GPL-3.0-or-later).

[MiSTer] JT8051, the 8051 core of the Sound Blaster DSP
[MiSTer]   By Jose Tejada Gomez (Jotego), https://github.com/jotego/jtcores
[MiSTer]   License: GNU GPL version 3 or later (GPL-3.0-or-later).
[MiSTer]   The DSP firmware is not included; you supply it.
[MiSTer]
[MiSTer] MPU-401 in UART mode
[MiSTer]   palim_mpu401_uart of palimPCPeripherals, by rtzor (Palimbit),
[MiSTer]   GPL-3.0-or-later.

Floppy drive sounds
  Derived from "RetroDriveSounds" by Andres del Campo,
  https://github.com/andresdelcampo/RetroDriveSounds (revision 88a3fd4).
  License: Creative Commons Attribution 4.0 International (CC BY 4.0),
  https://creativecommons.org/licenses/by/4.0/
  - 5.25-inch set: recordings of a Panasonic JU-475-5 drive.
  - 3.5-inch set: recordings of an Alps DF354H148F, a 1.44 MB drive, not of
    a 720 KB drive.
  The recordings were modified: cropped, filtered, resampled to 12 kHz and
  quantized. The author does not endorse this core.

Hard disk sound
  Derived from the generic drive_seek.wav of IBMulator by Marco Bortolin,
  https://github.com/barotto/IBMulator (revision 48b5bb7).
  License: GNU GPL version 3 or later (GPL-3.0-or-later).
  The recording was modified: trimmed, filtered, resampled and quantized.

[MiSTer] MiSTer framework
[MiSTer]   Template_MiSTer by Alexey Melnikov (Sorgelig) and contributors,
[MiSTer]   https://github.com/MiSTer-devel/Template_MiSTer
[MiSTer]   License: GNU GPL, version 2 or 3 as each file states; one file is
[MiSTer]   LGPL-3.0-or-later and one carries a permissive notice. Each file
[MiSTer]   keeps its own notice in the source.
