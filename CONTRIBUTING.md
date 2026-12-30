# Contributing to palimPC1640

## Source files

The core has to build from this repository and its submodules alone.
`config/build-inputs.json` lists every compiled file with its hash, and
`tools/prepare.py` and `tools/build.py` work from that list. When you change
RTL, change the file in the repository and update its hash with `tools/update_manifest.py`.
Do not depend on a file that only exists in a build directory.

Components are compiled unchanged. A change to a component belongs in the
repository of that component.

Standard chips come from `palimPCPeripherals` and are instantiated directly,
without wrappers. A part is shared only when it was the same part in the real
machines. What the PC1640 has of its own, such as the parallel port, the
option switches, the system control and the video, stays in this repository
under a `pc1640_` name.

## Files that are not in the repository

The BIOS, the video ROM, option ROMs and disks belong to each user. Do not add
them to the repository or embed them in a bitstream.

## Tests

Run `tools/check_lint.py` after changing RTL. It has to stay clean.
Say separately what was simulated, what was checked in fit and timing, and what
was tried on a real board, because one does not prove the others.

The SiDi has very little room left. After any change to the RTL, build both
boards again and compare area and timing with the record in `verification/`.
The negative setup slack of `SPI_DO` on the SiDi is a known, accepted exception
that the timing script handles.

## Licenses

The project's own files are GPL-3.0-or-later, copyright rtzor (Palimbit). Files
by other authors keep their license, headers and credits. Do not edit the
notices in `boards/mister/sys` or `rtl/jtopl*.v`.
