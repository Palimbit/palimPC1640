# palimPC1640

An FPGA recreation of the Amstrad PC1640, the PC-compatible from 1987 with an
8086 at 8 MHz and EGA graphics on the main board. It runs on the SiDi board
and on MiSTer, and is written in SystemVerilog.

**License: [GPL-3.0-or-later](LICENSE).** It is free software, and anything
built from it has to be distributed with its source under the same terms.
Some parts come from other authors and keep their own licenses and credits;
see [License](#license).

Core by rtzor, [palimbit.com](https://palimbit.com). This project is not
affiliated with or endorsed by Amstrad.

## Status

The core starts the original Amstrad BIOS and MS-DOS 3.20 and 3.30 from a
floppy disk or from the hard disk. You can format disks, copy files, keep your
settings and use the Hercules, CGA and EGA modes. It is still an experimental
first version, so keep a copy of any disk image you care about before you let
the PC write to it.

You supply the BIOS, the ROM of the graphics adapter and the ROM of the hard
disk controller yourself. [First start](#first-start) says where each file
goes.

Both bitstreams build from this repository and pass their timing checks, with
one exception on the SiDi that is explained under [Building](#building).

## What has been tried

The bitstreams of version 0.1.0 were built on 30 December 2026, and
[RELEASE.json](RELEASE.json) gives their SHA-256. They differ from the builds
of 28 December in these things:

- After you change a floppy image the drive stays empty for 4 seconds instead
  of 4.5.
- On the MiSTer the HDMI clock is tied to the PLL output that the framework
  reprograms. Before, it could come out at twice the right frequency.
- Port 64h reads 00h, which Windows 2.03 needs to start.
- After a shift the CPU leaves the auxiliary carry flag as the chip does.
- On the MiSTer, `Analog output` has a new value, `VGA 800x600`. Its
  picture has not been seen on a monitor yet with this version.

Most of the longer tests below were made with earlier builds.

**0.1.0 on the MiSTer.** This build started from the hard disk, opened Windows
2.03 with the pointer following the mouse, and went back to DOS. `CHKDSK C:`
found no errors, a game ran as far as the start of play, and the
About page showed `Version 0.1.0` and `Build 261230`. The floppy image in A: was
changed in the middle of a read: DOS gave an error, and with the first image
back and Retry chosen the file came out identical. Each check was made once and
judged from screenshots.
The `VGA 800x600` output has not been seen on a monitor yet with this version.

**How long DOS insists.** With drive B: empty, MS-DOS 3.20 kept trying for up to
3.0 seconds before it gave its error, in 20 reads and writes over two starts of
the PC. That is why the drive now stays empty for 4 seconds after a change.

**Earlier builds on the MiSTer, 25 to 27 December.** Disks of 360 and 720 KiB
were formatted and copied to, copies on the hard disk were compared, and a
program ran from both after being copied to them. The PC kept its settings in
a file and took the date and the time from the MiSTer. The MD80 monitor showed
its text and its greys in their place, and test patterns were shown in the
Hercules, CGA and EGA modes. Reset and Ctrl+Alt+Del worked while a program was
reading the hard disk, and also while a note of the AdLib was sounding.

The disk images were also changed at bad moments. The image of B: was swapped
15 times in the middle of a copy. DOS gave an error in 13 of them, and once
the old disk was back in the drive, Retry finished the copy. In the other 2 it
gave no error and the rest of the copy went to the new disk. Changing or
removing the image of C: restarted the PC. In another test the SD card stopped
answering. The image of C: was removed while DOS was copying to it, and
afterwards both Reset and Ctrl+Alt+Del started the PC from A:. With the MiSTer
program stopped for three seconds, the BIOS gave one error and the reads after
it were good, on A: and on C:. A file of 500,001 bytes copied on the hard disk
matched the original. On the SiDi the card that stops answering has only been
simulated, and without the BIOS.

**On the SiDi.** The author has tried the bitstream of version 0.1.0 on their own
SiDi, and it works well. There is no list of the individual checks, so none is
given here.
Earlier revisions started the original BIOS and MS-DOS in simulation and were
loaded on the board.

## Version

Version 0.1.0, experimental. [RELEASE.json](RELEASE.json) lists the version
and commit of each Palimbit component the core is built from, and the pinned
revisions of the parts by other authors. The menus show the
build date (the `v` line and the last line of the About page), and the About
page also shows the version number.

## How it was made

This core's own code was written with the help of generative AI, through
coding agents directed by the author. The author decides the design, supplies
the documentation and tests the core on the boards. The third-party components
are the work of their authors.

The tests in this repository and in its components are the evidence that it
works.

## Experimental, no warranty

Treat this as an experimental project for retrocomputing and learning. It is
not ready for production use and is not meant for commercial, industrial or
safety-related designs.

As the GPL says, it comes with no warranty of any kind. If you use it, you do
so at your own risk, and the author accepts no responsibility for the results.

## What it emulates

- 8086 CPU at 8 MHz.
- 640 KiB of RAM.
- The internal graphics adapter of the PC1640 (the PEGA1A chip): EGA, and its
  CGA, MDA, Hercules and Plantronics compatible modes, with 256 KiB of video
  memory. The light pen header of the PC1640 main board (PL8) is not brought
  out: on both boards the core ties `lightpen=0` and `lightpen_button_n=1`,
  so the light pen registers (CRTC 10h/11h, 3BAh/3DAh bits 1-2) read as they
  do with no pen connected.
- Floppy drive A, 360 KiB (160 to 360 KiB images), and optional drive B,
  720 KiB or 360 KiB.
- Optional 10 or 20 MB hard disk on an XT controller.
- Amstrad keyboard, mouse and joystick, serial port, parallel port and
  real-time clock with CMOS memory, kept in a settings file.
- PC speaker and an optional AdLib-compatible sound card. On MiSTer the
  sound card is AdLib, None or a Sound Blaster 2.0 (its DSP needs a firmware
  image you supply; IRQ 7 by default, DMA 1); the FM chip is one OPL2 for
  both. An optional MPU-401 MIDI interface in UART mode at 330h, IRQ 3,
  sends MIDI through the MiSTer UART (MidiLink). With the defaults no IRQ or
  DMA channel is shared with the hard disk controller (IRQ 5, DMA 3).
- Optional floppy and hard disk drive sounds, from recordings: A: and a 360K
  B: sound like a 5.25-inch drive, a 720K B: like a 3.5-inch drive.
- Optional 2 MB EMS memory board.
- On MiSTer only, an optional 8087 numeric coprocessor in the main board
  socket (menu Machine, 8087; No, an empty socket, is the default). The
  SiDi has no 8087.

The hard disk controller is an IBM/Xebec-compatible XT card, not the original
Amstrad one.

## What you need to supply

The BIOS, the ROM of the graphics adapter and any disk images belong to their
owners and are not in this repository, nor inside the bitstreams. You load
them when the core starts:

- the 16 KiB system BIOS followed by the 32 KiB graphics adapter ROM, as one
  file,
- optionally the ROM of the hard disk controller, and your disk images.

[docs/SETUP.md](docs/SETUP.md) gives the file names each board expects.

## First start

- SiDi: put `PC1640.ROM` and the other ROM files in the root of the SD card.
  The firmware also mounts `PC1640.HD0` (A:), `PC1640.HD1` (B:),
  `PC1640.HD2` (C:) and `PC1640.HD3` (settings) from the root by itself.
- MiSTer: put the core in `_Computer` and `boot.rom` and the other ROM files
  in `games/PC1640`. Choose the disk images from the menu.
- With a floppy in A:, the PC starts from A:, not from the hard disk.
- A blank hard disk image does not start until it has been prepared with
  `FDISK` and `FORMAT C: /S`.

The file names, and what to check if the PC does not start, are in
[docs/SETUP.md](docs/SETUP.md).

## Components

The core uses eight Palimbit components as Git submodules under `vendor/`:

<!-- component table: tools/component_table.py -->
| Component | What it provides | Version | Commit | Boards | License |
| --- | --- | --- | --- | --- | --- |
| `palim8086` | The 8086 CPU | 0.1.0 | [`afc9178`](https://github.com/Palimbit/palim8086/commit/afc9178a5bd7d0e6b453bccfd64c6071e28b2ca4) | both | GPL-3.0-or-later |
| `palim8087` | The 8087 numeric coprocessor in the optional socket | 0.1.0 | [`77f7bfb`](https://github.com/Palimbit/palim8087/commit/77f7bfb6dd7917fd8ece4e2d34d33ac4489cb193) | MiSTer | GPL-3.0-or-later |
| `palimPCPeripherals` | Interrupt, DMA, timer, serial, clock and floppy controller chips; Amstrad keyboard and mouse; the MPU-401 in UART mode (MiSTer only) | 0.1.0 | [`6cfdd3c`](https://github.com/Palimbit/palimPCPeripherals/commit/6cfdd3c5e23a7458c8e527e6a772bb90eeedb6b1) | both | GPL-3.0-or-later |
| `palimPEGA1A` | The graphics adapter | 0.1.0 | [`890db9e`](https://github.com/Palimbit/palimPEGA1A/commit/890db9efc8133fb63e20779d827866126eee80e2) | both | GPL-3.0-or-later |
| `palimXT-HDC` | The XT hard disk controller | 0.1.0 | [`1d00ef4`](https://github.com/Palimbit/palimXT-HDC/commit/1d00ef424a4477dfce4fe6587e10e1e13398c173) | both | GPL-3.0-or-later |
| `palimEMS` | The EMS memory board | 0.1.0 | [`4c299a7`](https://github.com/Palimbit/palimEMS/commit/4c299a706e89db40f6e3a275a9992d652771229a) | both | GPL-3.0-or-later |
| `palimDriveSound` | The drive sounds | 0.1.0 | [`aec9dc4`](https://github.com/Palimbit/palimDriveSound/commit/aec9dc4f02ed7804a20afb3c1e27d2898df11af4) | both | GPL-3.0-or-later |
| `palimSoundBlaster` | The Sound Blaster DSP microcontroller wiring and its image store | 0.1.0 | [`af4c8fe`](https://github.com/Palimbit/palimSoundBlaster/commit/af4c8fecbf0b654da15167659b2f675abcc5afd9) | MiSTer | GPL-3.0-or-later |

Parts by other authors:

| Part | Author | Revision | Boards | License |
| --- | --- | --- | --- | --- |
| JTOPL2 | Jose Tejada Gomez | [`7ac0c81`](https://github.com/jotego/jtopl/commit/7ac0c819ad274e208206f2acccbbde80aa06ed1a) | both | GPL-3.0-or-later |
| JT8051 | Jose Tejada Gomez | [`f64dbe2`](https://github.com/jotego/jtcores/commit/f64dbe2fd4a93df954d74248bf65b4abe8d97a57) | MiSTer | GPL-3.0-or-later |
| RetroDriveSounds, the floppy drive sounds | Andres del Campo | [`88a3fd4`](https://github.com/andresdelcampo/RetroDriveSounds/commit/88a3fd41050bc7c0f8f9c3240f3a97146d786e4a) | both | CC-BY-4.0 |
| IBMulator, the hard disk sound | Marco Bortolin | [`48b5bb7`](https://github.com/barotto/IBMulator/commit/48b5bb7a4733672e6fbc5c8b0e3b945ed5659e27) | both | GPL-3.0-or-later |
| MiSTer framework | Alexey Melnikov (Sorgelig) and the other authors named in each file | [`5dda373`](https://github.com/MiSTer-devel/Template_MiSTer/commit/5dda37366d02b04b8448da7b322235c1831af811) | MiSTer | GPL, [per file](docs/MISTER-LICENSES.md) |
<!-- end of component table -->

Fetch them with:

```sh
git submodule update --init
```

The components are compiled unchanged. In the release repository the
submodules point to the released components; in the development repository,
to their `-dev` repositories.

The parallel port, the system control ports and the option switches are
those of the PC1640 and live in this repository.

## Building

Everything that is compiled is listed in `config/build-inputs.json` and comes
from this repository or its submodules. No other file is needed, and no ROM
is read during the build.

You need Python 3.10 or later and Intel Quartus Prime Lite 21.1.

```sh
python tools/prepare.py sidi --output build/sidi
python tools/build.py build/sidi --quartus-bin /path/to/quartus/bin64
python tools/prepare.py mister --output build/mister
python tools/build.py build/mister --quartus-bin /path/to/quartus/bin64
```

The menu shows the date of the build. To repeat an earlier one, add its date to
`tools/build.py`, for example `--date 261230`.

`prepare.py` checks every source against its recorded hash and copies it into
a new directory. `build.py` runs synthesis, fitting and timing analysis there
and, only if timing is accepted, writes the bitstream. Next to it, it writes
`PC1640_README.txt`, the user notes from `dist/README.txt` for that board,
with the build date and the full third-party credits; ship it with the
bitstream. Nothing is written to a board or to an SD card.

`python tools/prepare.py sidi --verify-only` checks the sources without
building.

On the SiDi one timing path is covered by an exception instead of being
closed: the SPI data output towards the microcontroller of the board. The
timing script reports it and accepts the build only if every other path
passes.

If you want to change the core, read [CONTRIBUTING.md](CONTRIBUTING.md) first.

## Testing

`python tools/check_lint.py` lints the RTL of both boards with Verilator
`-Wall`, as each one is synthesized, and fails on any warning. It also checks
that no module instance leaves an input unconnected. The waivers are in
`tools/lint.vlt` and in commented `lint_off` regions of the RTL; code by other
authors and the components are not linted here.

The components carry their own tests in their repositories.

`python tools/test_menu_board.py --output build/menu --verilator
/path/to/verilator` simulates the menu options of the main board
(`pc1640_menu_board`): the Drive B setting, the eight languages, and the
switches and links taken while the CPU is in reset. It also runs the MiSTer 8087 option
(`pc1640_ndp_option`): each change of the setting gives one restart of the
PC, a reset alone gives none, and the socket takes the setting only in
reset.

`python tools/test_inputs.py --output build/inputs --verilator
/path/to/verilator` sends PC keyboard codes to the input module of each
board: the two Ctrl keys and the two Alt keys of a PC keyboard act as the
one Ctrl and the one Alt of the Amstrad keyboard, released with the last of
the two, and opening the menu releases the held keys.

`python tools/test_video_benches.py --output build/video --verilator
/path/to/verilator` runs the frame reader of the video output with one and
four video clocks per pixel, the MiSTer crossing of the IGA raster to the
video clock, the colours that each monitor shows for the 64 palette values,
and the SDRAM controller of each board: a scan read has to return every video
memory write accepted before it.

`python tools/test_mister_sound.py --output build/sound --verilator
/path/to/verilator` runs the MiSTer sound cards in the expansion slots: the
port decode of the AdLib and the Sound Blaster on the one OPL2, the DSP image
store, the DSP microcontroller running a small test program written by the
tool (not the DSP firmware) through the reset answer, one DMA byte, the DAC
and the interrupt, and the MPU-401 in UART mode with one MIDI frame.

`python tools/test_slow_card.py --output build/slow-card --verilator
/path/to/verilator` runs
the disk module of each board with a card that takes 1.15 s to give a sector,
and takes C: out during a read and during a write while the host stops for one
second, as the MiSTer menu does. The request has to wait for its sector or for
the change of its image, and the images of the other drives have to stay in. A
transfer that breaks the protocol fails its request, and a restart of the PC or
a mounted image clears the fault. On the SiDi, 48 more cases move a sector after
the disk controller has given it up, or after its image has changed: no other
request may take it. The same benches have to fail on copies that give the
request up after a second, never clear the fault, or take a sector that was not
asked for. It needs no ROM.

`python tools/test_port_sweep.py --output build/<new> --verilator <dir>` runs a
small program on the whole machine that reads the 1,024 I/O ports and writes to
those without a device, byte by byte and then with words at even and odd ports,
also where the two bytes belong to different devices. It has to end, and no port
may raise the fault of the core. Then a forced error of the bus has to raise it, and a reset has to clear
it. The value that a real machine gives when a program reads port 64h is not
documented or measured: this core gives 00h, because Windows 2.03 waits there
until bit 1 is clear. It is a functional simulation, without the BIOS.

`python tools/test_reset_in_flight.py --output build/<new> --verilator <dir>`
joins the disk module of each board with the real floppy and disk controllers
and the arbiter of the core. It resets the PC, or the controller alone, at 192
moments of a sector being read or written on A: and C:, and also lets the card
answer after the time limit of the controller. Both drives have to work
afterwards, and every sector of the images has to hold its data. A copy that
forgets the pending request at the reset has to fail. It is a functional
simulation, without the BIOS.

`python tools/test_dma_verify.py --output build/dma-verify --verilator
/path/to/verilator` runs floppy sector reads through the 8237A,
the DMA byte bridge and the floppy controller, in write mode and in verify
mode (42h, INT 13h function 04h, which the MS-DOS FORMAT command uses). A
verify has to take every byte from the
controller, end normally and write nothing to memory. The same bench has to
fail on a copy of the bridge that ends a verify without the device cycle.
The bench then runs the sequence of FORMAT: a track formatted with the
sector IDs read from memory, its nine sectors verified with EOT = 0 in the
command, as MS-DOS 3.20 does, and the same sectors written and read back.

`python tools/test_ndp_socket.py --output build/ndp --verilator
/path/to/verilator` runs the 8086 and the 8087 socket of the MiSTer build.
On a zero-wait-state memory a short program stores 8087 results to even and
odd addresses, loads an operand the 8087 reads itself, waits with FWAIT and
reads a result back with the CPU; the same program with the socket empty
must leave memory untouched and cause no 8087 bus cycle. It then runs the
two on the machine's CPU bus adapter and RAM read cache with its code
read-ahead, in front of a slow memory port, so that every cycle takes wait
states, with the direct READY path of RAM and ROS reads on and off: FNINIT
and FNSTCW without WAIT must store the control word to an odd address, and
an empty socket must leave it unchanged. Before that the program does I/O, a
string move, the ROS loop that loads the CRTC and the ROS 8087 probe. A
second set runs with a slower memory port, DMA requests on RQ/GT0 and a
timer interrupt, so that code fetches are still on the bus when the CPU
flushes its queue. A third set makes the DMA requests so often that some meet
the 8087 on the bus, and a last bench resets the DMA request adapter and the
8086 at every distance from a request: DMA may take the bus only on the grant
of the 8086. The SDRAM controller is not included.

Each test writes to a new directory under `build/`.

`python tools/test_platform.py --output build/platform --verilator
/path/to/verilator` runs the whole machine as the SiDi builds it, with an
SDRAM model and a model of the board's SPI host, on a small test ROM of this
repository (`sim/pc1640_ems_platform.asm`; it needs NASM): the ROM loaders,
conventional and EMS memory, the hard disk controller by programmed I/O and
DMA, the AdLib timers, floppy drives A and B, and an EGA text screen through
the frame converter. `--live-reload` also loads the hard disk ROM again while
the CPU runs. `--monochrome` selects the MD80 monitor and shows nine-dot text
instead: the picture has to be grey and at the left edge. No BIOS is used, and
there is no simulation of the machine booting one.

`python tools/test_settings.py --board sidi --output build/settings
--verilator /path/to/verilator`, and the same with `--board mister`, runs the
whole machine with the settings file of the clock chip, on a small test ROM of
this repository (`sim/settings/settings_guest.asm`; it needs NASM). The CPU
has to find the settings of the file at its first instruction, a change has to
reach the file once, Reset must keep it, and the core has to find it when it
starts again; blank, damaged and foreign files must leave the factory
settings, and drive B has to follow the menu. The clock chip runs faster than
real. `--control NAME` breaks one line of the RTL in a copy, and the bench
then has to fail for that reason (`--control list` names them). `--bios` does
the same with your own ROM file and the clock at its real speed: the BIOS has
to take the time from the file, keep its settings and notice a wrong checksum
of its own.

Each bench in `sim/` is run by one of these tools.

## What is and is not covered

- The SiDi fit uses 97% of the FPGA, with the compact execution unit, and
  meets timing by a small margin that depends on the placement seed. Small
  changes can make it stop fitting or stop meeting timing;
  [verification/build-20261230.json](verification/build-20261230.json) has
  the current figures, and the earlier records there list the seeds that were
  tried.
- The loaders read the BIOS and the hard disk ROM back from memory and compare
  a CRC with what was received. That catches a bad write to memory; it does
  not tell a correct ROM from a wrong file of the same size.
- Passing timing analysis is not the same as being tested on a board.
- The core is not cycle-exact with a real PC1640, and it has not been compared
  with one on a bench.
- The CPU skips its READY latch on conventional RAM reads, through its
  `ready_direct` input, which shortens those reads.
- With "Video memory speed" in "Original", each CPU access to video memory
  lasts at least 144 clocks of 48 MHz, 3 us. That figure is not in any Amstrad
  document. It was chosen so that TOPBENCH comes close to the one published
  measurement of a real PC1640 that was found,
  [on DOS Days](https://www.dosdays.co.uk/topics/amstrad_pc1640_pt2.php):
  1930 us in the video memory test. The core gives 1837 us on a SiDi, and
  1087 us in "Fast". As the wait was set with this same test, the agreement is
  not an independent proof of fidelity.
- The time to read each line of the picture from memory has been checked with
  the line lengths that the BIOS programs. A program that writes shorter lines
  into the CRTC by hand leaves less time, and that case has not been checked.
- On the MiSTer the SDRAM works at 48 MHz and has to be refreshed every 375
  clocks on average. The longest gap seen in simulation, with the hard disk, a
  floppy and EMS working at the same time, is 364.

## License

Copyright (c) 2026 rtzor (Palimbit) for the project's own work.

palimPC1640 is released under the
[GNU General Public License, version 3 or later](LICENSE)
(GPL-3.0-or-later).

Parts written by other people keep their licenses:

| Part | Author and source | License |
| --- | --- | --- |
| AdLib sound chip core (`rtl/jtopl*.v`) | Jose Tejada Gomez, [jtopl](https://github.com/jotego/jtopl) | GPL-3.0-or-later |
| 8051 microcontroller core of the Sound Blaster DSP (`rtl/jt8051`) | Jose Tejada Gomez, [jtcores](https://github.com/jotego/jtcores) | GPL-3.0-or-later |
| MiSTer framework (`boards/mister/sys`) | Alexey Melnikov (Sorgelig) and the other authors named in each file, [Template_MiSTer](https://github.com/MiSTer-devel/Template_MiSTer) | GPL, per file; see below |
| Floppy drive recordings (in `palimDriveSound`) | Andrés del Campo, [RetroDriveSounds](https://github.com/andresdelcampo/RetroDriveSounds) | CC-BY-4.0 |
| Hard disk recording (in `palimDriveSound`) | Marco Bortolin, [IBMulator](https://github.com/barotto/IBMulator) | GPL-3.0-or-later |

The MiSTer framework is the standard one that every MiSTer core includes. Its
files carry different notices: some say GPL-3.0-or-later, some
GPL-2.0-or-later, one LGPL-3.0-or-later, and some only refer to the GPL
version 2 text of the project. [docs/MISTER-LICENSES.md](docs/MISTER-LICENSES.md)
lists them, together with the PLL and other blocks generated by the Intel
tools. They are distributed here with their original notices.
One file is modified, `f2sdram_safe_terminator.sv`; that document says how.

[NOTICE.md](NOTICE.md) and [docs/LICENSING.md](docs/LICENSING.md) have the
details. If you distribute a bitstream, you have to offer the source it was
built from under these terms and keep the credits.

## Project history

The core was developed privately from October 2026 in the repository
`palimPC1640-dev`, whose history keeps the earlier revisions, their work logs
and tools. Records under `provenance/` and `LICENSES/` written before
20 November 2026 describe earlier revisions and use the module names and the
placeholder license of that time.

The repository `palimPC1640` receives the versions that are released.
