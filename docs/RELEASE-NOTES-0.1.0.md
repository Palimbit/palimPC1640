# palimPC1640 0.1.0

This is the first version of palimPC1640, and it is experimental. It recreates the Amstrad PC1640 of 1987 on SiDi and MiSTer boards.

## What it has

- 8086 at 8 MHz, 640 KiB of RAM.
- The internal graphics adapter, with the EGA modes and those compatible with CGA, MDA, Hercules and Plantronics, on the ECD, CD and MD80 monitors.
- Floppy drive A: of 360 KiB, and an optional B: of 720 or 360 KiB.
- Optional hard disk of 10 or 20 MB.
- Keyboard, mouse, clock and speaker. The settings and the clock are kept in a file.
- Optional AdLib, 2 MB of EMS and the sounds of the drives.
- Only on the MiSTer: optional 8087, Sound Blaster 2.0 and MPU-401 in UART mode.

## What you need

The core comes without ROMs. You supply the BIOS and the ROM of the graphics adapter. To use a hard disk you also need the ROM of its controller, and for the Sound Blaster the image of its DSP. [SETUP.md](SETUP.md) gives the names, the sizes and where each file goes. The package has blank hard disk images and a blank settings file.

## Known limits

### Disks

Do not change a floppy disk while a copy is running. DOS may not notice and go on writing to the new disk, as would presumably happen on a real PC1640. In a test with an earlier build it happened in 2 changes of 15. Once the PC has finished, you can change the disk and then wait about 5 seconds, because the drive stays empty for 4. If DOS gives an error in the middle of a copy, put the old disk back, wait again and answer Retry. If you answer Abort with the new disk in the drive, DOS can damage its directory.

Changing or removing the image of C: restarts the PC. If the SD card stops for more than about two seconds, DOS may show a disk error. Choose Retry: the core keeps working and does not need to be loaded again. On the SiDi this has only been simulated.

With `Disk timing` at `Fast` you hear the motor of the floppy drive, but not the steps of the head.

### Picture on the MiSTer

HDMI shows the core's own picture by default. A 15 kHz display has no picture until you set `Analog output` to `TV 15 kHz` in the menu, with HDMI connected; HDMI then shows the TV picture too. [SETUP.md](SETUP.md) explains it.

### Everything else

Ctrl+Alt+Del only works with the Del key of the numeric keypad, because the Amstrad keyboard has another delete key. There is no light pen: programs see a machine without one.

The core is not cycle-exact, and the 8087 is not complete. Some small details follow what programs expect, because no document has been found that describes them. Both boards pass the timing checks of their build, which is not the same as a test on the board: the [README](../README.md) says what has been tried.

## Bitstreams

Builds of 30 December 2026. SHA-256:

- SiDi: `dc54adba56bc6435a1d0dedd8a69f14599b0b8bcc9c941f433c2abdad2b1b8cc`
- MiSTer: `30bcc93580a7e465635c8a78ac182cbdc1691c344970f56c0dcb8a995e848d00`

License: GPL-3.0-or-later; the parts by other authors keep theirs, listed in [NOTICE.md](../NOTICE.md). It is not affiliated with Amstrad.
