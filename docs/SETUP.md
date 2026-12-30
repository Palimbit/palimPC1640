# External files and first boot

This repository supplies source, not an original Amstrad BIOS, graphics
adapter ROM, hard disk option ROM or disk, nor a binary that contains them.
Obtain those files separately under their own terms.

## Where the files go

**SiDi.** Put these files in the root of the SD card. The firmware loads
them when the core starts:

- `PC1640.ROM`: system BIOS and graphics adapter ROM, 48 KiB
- `PC1640.R03`: hard disk controller ROM, 4 KiB

The firmware tries each ROM name in the current folder first and then in the
root, so an old copy in another folder can be the one it loads. It also
mounts these disk images by itself, from the root only:

- `PC1640.HD0`: A:
- `PC1640.HD1`: B:
- `PC1640.HD2`: the hard disk, C:
- `PC1640.HD3`: the settings file

**MiSTer.** Put `PC1640.rbf` in `_Computer` and these files in
`games/PC1640`:

- `boot.rom`: system BIOS and graphics adapter ROM, 48 KiB, optionally
  followed by the 4 KiB hard disk controller ROM
- `boot2.rom`, optional: Sound Blaster DSP image, 4 KiB

If the hard disk controller ROM is not at the end of `boot.rom`, choose it
with Drives / HD controller ROM each time the core starts.

Choose the disk images from the core menu each time the core starts. If there
is a `boot.vhd` in that folder, MiSTer mounts it in A: by itself and the PC
starts from it. Rename it to start from C:.

## What to expect at the first start

- With a floppy in A:, the PC starts from A:. To start from the hard disk,
  take the floppy image out of A: (Backspace on its menu line) and choose
  Reset.
- A blank hard disk image does not start. The BIOS asks for a system disk
  until the image has been prepared with `FDISK` and `FORMAT C: /S` (see
  below).
- With the controller fitted and no hard disk image, the BIOS can show
  `1701`. The PC still starts from A:.
- Without the controller ROM the PC starts as if it had no hard disk.

## If the PC does not start from C:

1. Check that A: is empty.
2. Check the controller: set Drives / HD controller to On, with its ROM
   loaded. The ROM file is 4,096 bytes.
3. Check the image: 10,653,696 or 21,411,840 bytes. The core does not mount
   any other size.
4. Check that the image holds a system. Start DOS from a floppy and type
   `DIR C:`.
5. Choose Reset after each change.

The core shows no message on the screen when it rejects a hard disk
controller ROM or a disk image; only the LED of the board signals it.

## SiDi

The core is `PC1640.RBF` and its machine directory is `PC1640`.

- `PC1640.ROM`: the 16 KiB system BIOS followed by the 32 KiB ROM of the
  internal graphics adapter, 48 KiB in all. The firmware loads it when the
  core starts. The BIOS has to be the linear image, not separate odd and even
  chip dumps.
- `PC1640.R03`, optional: the 4 KiB ROM of the IBM/Xebec-compatible hard disk
  controller.

Where the firmware looks for these files, and whether it remembers a file
chosen from the menu, depends on the firmware version installed on the board.

Drive A accepts raw images of 160, 180, 200, 320 and 360 KiB; the optional
drive B, 720 KiB images as the 720K drive and 360 KiB images as the 360K
drive (Drives / Drive B). A hard disk needs three things: the controller enabled in
the menu, its option ROM, and a compatible 10 or 20 MB image. Check the write
protection setting before a write you intend, and use a disposable image for
partition and format tests.

The stock firmware of the board is used unchanged.

## MiSTer

The core is `_Computer/PC1640.rbf` and the ROM file is
`games/PC1640/boot.rom`: the same 48 KiB image as on the SiDi, optionally
followed by the 4 KiB hard disk controller ROM. Floppy and hard disk images
are mounted from the core menu.

The MiSTer build runs its SDRAM at 48 MHz and the SiDi build at 96 MHz. That
difference is deliberate.

## Blank hard disk images

`dist/blank-disks` holds empty hard disk images, zipped, one raw image in
each:

- `PC1640_blank_10MB.zip`: `PC1640_blank_10MB.hdf`, 10,653,696 bytes, 306
  cylinders, 4 heads, 17 sectors per track.
- `PC1640_blank_20MB.zip`: `PC1640_blank_20MB.hdf`, 21,411,840 bytes, 615
  cylinders, 4 heads, 17 sectors per track.

Every byte is zero, so they hold no software and nobody else's copyright,
and they are published with the core. These are the sizes the core mounts.
The build copies them next to the bitstream, and
`tools/make_blank_disks.py --check` verifies that each holds one image of
the right size, all zeros, and that the zip is the one the script makes. It also
checks the zip with the menu settings for the SiDi, described below.

1. Unzip the image. On the SiDi, name it `PC1640.HD2` and the firmware
   mounts it when the core starts (where it looks depends on the firmware,
   as for the ROM files), or choose it with Hard disk C:. On MiSTer, choose
   it with Hard disk C:.
2. Turn Drives / HD controller on and provide its ROM (see above).
3. Set Drives / Protect C to Off. With On, the default, nothing can be
   written to the image.
4. Start DOS from a floppy in A:, run `FDISK` to create the primary DOS
   partition, restart from the floppy and run `FORMAT C: /S`. The hard disk
   then starts DOS by itself.

## Settings file

The clock chip of the real machine keeps the date, the time and the settings
of the PC with batteries. The core keeps them in a file of 512 bytes, Machine /
Settings file (image slot 3). `dist/blank-disks/PC1640_blank_settings.zip` holds
a blank one, `PC1640.nvr`, all zeros.

- SiDi: name it `PC1640.HD3` and the firmware mounts it when the core starts, as
  it does with the hard disk image, or choose it from the menu.
- MiSTer: choose it once from the menu; MiSTer mounts the same file each time
  the core starts. A file `games/PC1640/boot3.vhd` is mounted without choosing it.

The PC restarts when a file is mounted, and its processor waits until the file
has been read. A blank file, one of another size, one of another machine or a
damaged one (it has a check byte) is not used: the PC starts with the factory
settings, and a file of 512 bytes is then written with the first change.
Without a file everything works as before and nothing is kept when the core is
loaded again. Reset never loses the settings.

The core writes the file one to two seconds after the PC last changed a setting,
the date or the time, so wait two seconds before loading another core.
The BIOS writes the date and the time to bytes 14-19 of the chip every 14
seconds; that alone is not written to the card. It goes with the next change.
The BIOS also writes the equipment byte twice at each start, so expect up to two
writes to the card for each start of the PC.
The first time that the board gives after loading the core sets the clock, with
or without a file, and the later ones are ignored: a date or a time set in DOS
stays until the core is loaded again. A MiSTer gives the time when it loads the
core. A SiDi gives it only with a USB clock that its firmware supports; without
one the clock goes on from the time in the file, which does not know how long
the core was not running.
Drive B in the menu decides whether the settings say that there is a drive B,
also after loading a file that says otherwise.
The three Amstrad cores use the same format, `rtl/storage/palim_battery_rtc.sv`
of `palimPCPeripherals`, each with its own place in the file.

The options of the menu are not in that file. On the SiDi, Save settings keeps
them in `PC1640.CFG`, in the root of the card.
`dist/blank-disks/PC1640_SiDi_menu_settings.zip` holds one with the default options,
the same as starting without the file. Copy it to the root of the card only if
there is no `PC1640.CFG` yet: it would replace the options you have saved. On
MiSTer the options go to `config/PC1640.CFG`, and this zip is not used.

## Restarting from the keyboard

To restart from the keyboard, press Ctrl+Alt with the Del key of the numeric
keypad. The other Del key acts as the delete key of the Amstrad keyboard and
does not restart the machine. Without a numeric keypad, use Reset in the menu.

## Menu

The menu is the same on both boards and uses the same option bits, except
the sound cards of the Audio page, the 8087 and Analog output, which only
MiSTer has:

| Page | Options |
| --- | --- |
| Main | Floppy A 360K, Floppy B, Hard disk C: images; MiSTer shows Floppy B 720K or Floppy B 360K (two entries for image slot 1, H0 and H2) as Drive B is set and neither while it is Off |
| Machine (applied at reset) | Load BIOS, Language, monitor, IGA font, EMS 2 MB; on MiSTer also 8087, which restarts the PC when changed; Settings file (NVR, on SiDi also HD3; image slot 3), which restarts the PC when mounted |
| Drives | Drive B (720K, 360K, Off; status bits 28-27), HD controller (both at reset; on SiDi changing HD controller restarts the PC), Protect A, Protect B, Protect C, HD controller ROM |
| Video | Analog output (MiSTer only, status bits 41:40), TV rate, TV framing |
| Audio (SiDi) | AdLib, Speaker, Drive sounds, Floppy volume, HD volume |
| Audio (MiSTer) | Speaker, Sound card, SB port, SB IRQ, SB DSP version, Load DSP firmware, MPU-401 330h, Drive sounds, Floppy volume, HD volume |
| About | Core, license and third-party components, build date |

### Drive B

Drive B is status bits 28-27 in menu order 720K (the default), 360K and Off;
3 is read as Off. Bit 6, which was Drive B On/Off, is reserved and no longer
read, so a setting saved with Drive B Off comes back as 720K once. The
setting is taken while the CPU is in reset (`pc1640_menu_board`). 720K is
an 80-cylinder, two-sided, 9-sector drive (737,280-byte images); 360K a
40-cylinder one (368,640-byte images, the first 720 sectors of the 720K
layout). An image of the other size is not a disk for that drive: drive B
then reads as empty. Off is a machine with one drive: the floppy controller
(`palim_fdc765`, input `no_drive`) never sees TRACK 00 on unit 1, so
RECALIBRATE of drive B ends with ST0 71h after 77 step pulses, and the
equipment byte the core writes to the CMOS shows one drive. READY stays high
for drive B in all three settings: the core holds the 765 RDY pin high
(R171) and the same pin serves both units. How the PC1640 main board wires
RDY for drive B is not legible in the scanned Technical Reference, so this
follows the PC1512 (Technical Reference 1.12.1 item 4). On a MiSTer,
`FORMAT B: /S` of MS-DOS 3.20 formatted a disk in a 720K drive B and `CHKDSK`
found no errors in it.

To keep the SiDi menu below 1024 bytes with this option, BIOS language is
called Language (as on the PC1512) and Floppy B has no colon, on both boards.

### 8087 (MiSTer)

Machine / 8087 is status bit 29: No (the default) leaves the main board
socket empty, as the PC1640 was sold; Yes fits an 8087 (`vendor/palim8087`).
Changing it restarts the PC at once (`pc1640_ndp_option`), as on the PC1512
and PC2086 cores; the socket takes the new setting during that reset. The
other Machine options wait for the next reset. With No the 8087 is
held in reset and drives no line, so the machine is the same as without the
socket. The SiDi menu does not use bit 29 and the SiDi build has no socket.
The ROS finds the 8087 itself and records it in the Status-1 byte (Technical
Reference 1.8.2 and 1.8.4); the core does not set that bit.

### Sound cards (MiSTer)

The PC1640 has no sound card of its own; on MiSTer the menu fits cards in
its expansion slots. Their option bits are above 31, so the SiDi menu does
not see them, and MiSTer does not use bit 3, the SiDi's AdLib. Bit 37 is
reserved. The Sound Blaster's 8-bit DMA is always channel 1.

| Option | Values (first is the default) | Status bits | Notes |
| --- | --- | --- | --- |
| Sound card | AdLib, None, Sound Blaster | 33-32 | AdLib: OPL2 at 388h. Sound Blaster 2.0: DSP at the SB port, the same OPL2 at port+8 and at 388h; no C/MS chips |
| SB port | 220h, 240h | 34 | |
| SB IRQ | 7, 5, 3 | 36-35 | 5 is also the HD controller's, 3 the MPU-401's; 7 is shared only with a program that enables the parallel port's interrupt |
| SB DSP version | 2.02, 2.01 | 39 | the CRC-32 the loaded image must have |
| Load DSP firmware | ROM or BIN file, 4096 bytes | | also `games/PC1640/boot2.rom` |
| MPU-401 330h | Off, On | 38 | UART mode, IRQ 3; while On the MiSTer UART carries MIDI (MidiLink) instead of COM1 |

All sound settings apply at once. The interrupt lines of the main board are
IRQ 0 timer, 1 keyboard, 2 real-time clock and graphics adapter, 4 serial
port, 6 floppy controller and 7 parallel port; IRQ 5 belongs to the HD
controller when it is on, and IRQ 3 is free. DMA channel 0 is the memory
refresh, 2 the floppy controller, 3 the HD controller, and 1 is free. The
mouse has no interrupt. The parallel port raises IRQ 7 only while a program
sets its interrupt enable bit (control register bit 4); the BIOS leaves it
clear.

With the defaults nothing is shared: HD controller IRQ 5 and DMA 3, Sound
Blaster IRQ 7 and DMA 1, MPU-401 IRQ 3. A program that enables the printer
interrupt would share IRQ 7 with the Sound Blaster. In DOS the defaults are
`SET BLASTER=A220 I7 D1 T3`.

The About page shows the credits, the license, the third-party components in
the build and the build date (and, in the release repository, the version
number). The text is in `rtl/pc1640_about.vh` for both boards; each board
names the third-party modules compiled in its own build. The MiSTer About
page, like every MiSTer menu page, holds at most 15 rows: on a page whose
only selectable entry is Back, a longer page puts Back below the 16-row OSD
and the MiSTer menu hangs. `tools/prepare.py` checks the rows of every page
(`tools/menu_rows.py`) and stops the build if one is longer.
`PC1640_README.txt`, which the build writes next to the bitstream, has the
full credits and licenses and the port and interrupt settings on both
boards.

Reset is at the end of the main page, and the menu title line shows the
build date.

## Video output

There is no output at the PC1640's own line rate (21.8 kHz on the ECD in
its 350-line modes): the core shows the picture at 31 kHz or at 15 kHz.
On MiSTer the analog output is chosen in the menu, Video, Analog output:

- VGA scaler, the default: HDMI and the analog output show the MiSTer scaler, which
  takes the core's own picture. `video_mode` and the other settings of
  `MiSTer.ini` give the rate of both. With `vsync_adjust=1` the MiSTer
  program changes the pixel clock when the PC1640 changes mode, for example
  between the BIOS and DOS, and on one VGA monitor the picture trembled after
  that. `vsync_adjust=0` in a `[PC1640]` section avoided it.
- TV 15 kHz: the analog output gives 625 lines at 50 Hz or 525 lines at
  60 Hz (TV rate), RGB, from the frame converter, with the sync that
  `MiSTer.ini` selects (`composite_sync`). HDMI then shows this TV picture
  through the scaler.
- VGA 800x600: the analog output gives 800x600 at 60 Hz from the frame
  converter, with a 40 MHz clock that does not change with the PC1640's
  modes. The rates are those of VESA (37.88 kHz, 60.32 Hz); both sync pulses
  are negative, because the framework always sends them so, where VESA has
  them positive. The 640 dots of a line are stretched to 800 without
  smoothing, so some columns of a letter are wider than others, and now and
  then a frame is repeated or skipped. HDMI then shows this picture through
  the scaler. Its picture has not been seen on a monitor
  yet with this version.

`forced_scandoubler=1` in `MiSTer.ini` turns TV 15 kHz into
VGA scaler whatever the menu says: use it if a saved TV 15 kHz setting leaves a VGA monitor
without a picture. A display that only takes 15 kHz has no picture until TV
15 kHz is selected: do it once with HDMI connected and save the settings.
Status bits 21-20, which were an earlier Analog output option, are reserved
and not read, so old settings files start in VGA.

On the SiDi the analog output follows `mist.ini`, and the menu has no option
for it: TV when `scandoubler_disable` is set, otherwise VGA, 800x600 at 60 Hz
from the frame converter. Its TV output puts composite sync on HSYNC.

On both boards, TV framing Safe keeps the TV picture inside black margins;
Full uses the whole visible area. Pictures of up to 240 lines are shown line
for line, centred; taller ones are rescaled. Safe is 640 pixels wide, so the
720-dot modes lose one column in nine; Full keeps them all, but repeats one
column in eight in the 640-dot modes. On MiSTer this is also seen on HDMI
while TV 15 kHz is selected.

The MiSTer startup and fault screen is always shown through the scaler. With
TV 15 kHz selected and only an analog display, that screen is not seen: the
display stays black until the BIOS is loaded and the PC runs. If it stays
black, connect HDMI to read the message.

The PC1640 main board has a light pen header, PL8, a 6-way strip near the
expansion slots (Technical Reference 1.18). The core does not bring it out: it
ties `lightpen=0` and `lightpen_button_n=1` on both boards, so the light pen
registers (CRTC 10h/11h, 3BAh/3DAh bits 1-2) read as they do with no pen
connected.

Every pixel sent to an analog output lasts the same time: TV pixels are
13.5 MHz exactly (a 54 MHz clock divided by four on MiSTer, a 13.5 MHz
clock on the SiDi) and SiDi VGA pixels 40 MHz. All video clocks come from
integer PLL settings.

## Before relying on it

Check on your board the ROM load, the POST, a DOS boot, reading and writing
files, changing images, the menu and the sound. Simulation, synthesis, timing
analysis and behaviour on a board are separate things, and only the first
three are covered by this repository.
