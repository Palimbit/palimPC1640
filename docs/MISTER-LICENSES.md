# MiSTer framework license review

The source reference is [Template_MiSTer](https://github.com/MiSTer-devel/Template_MiSTer/tree/5dda37366d02b04b8448da7b322235c1831af811)
at `5dda37366d02b04b8448da7b322235c1831af811`. The original intake record in
`LICENSES/MiSTer-framework-provenance.json` is preserved as history.

## File this project modifies

`f2sdram_safe_terminator.sv`, by bellwood420, ends an open burst on a DDR3
port at a reset. It follows the words that the DDR3 port takes, not the ones the master offers, and passes nothing on until the first reset after the FPGA is configured is over.
Without the change a reset can leave the port in the middle of a burst, and
the HDMI picture is then stored a few bytes out of place. The change is by
rtzor (Palimbit), December 2026, under the terms of the file, and is noted
below its copyright line. SHA-256:

- upstream, with the line endings kept here: `605cd81a43eb94eb34b4917455e7a4a2dbd87b2616ab8a026fb24f3cd9664d86`
- here: `9fbc58e82fb971fae0ba607ae72f5b3c5010293edddf3766960dde6bc7554a81`

The other framework files are used unchanged.

## Explicit grants

- `hps_io.sv`, `ddr_svc.sv` and `scandoubler.v` state GPL-3.0-or-later.
- Marked ALSA, arcade-video, audio, filter, ADC, SPDIF, top-level, freezer and
  YC modules state GPL-2.0-or-later. Their later-version option permits a
  GPLv3 combination; their original notices remain unchanged.
- `sd_card.sv` states **LGPL-3.0-or-later**, despite two later boilerplate lines
  abbreviating the name as GPL. This review follows its actual permission
  clause. Both GPLv3 and the additional LGPLv3 terms are supplied in LICENSES.
- `ascal.vhd` retains TEMLIB's 2018-2020 custom permissive notice. It is not
  silently labelled MIT or GPL. The notice requests bug/enhancement mail; it
  does not specify a source-contribution requirement.
- Alexey Melnikov/Sorgelig, Till Harbaum, Ludvig Strigeus, Grabulosaure,
  bellwood420, TEMLIB, Ultra-Embedded.com and Mike Simone retain the authorship
  actually stated in their files. The manifest preserves those lines and
  flags files with only project-level attribution.

## Unversioned and project-level GPL

`hq2x.sv`, `video_cleaner.sv`, `video_freak.sv` and `video_mixer.sv` say GPL
and refer to `COPYING`, without an express version or later-version option in
their headers. Other framework files have no local license header and rely on
the upstream project context. The upstream root contains a GPLv2 text named
`LICENSE`; this candidate retains it at `boards/mister/FRAMEWORK-LICENSE` and
also provides `boards/mister/COPYING` for the original references.

These are recorded as `LicenseRef-MiSTer-GPL-Unversioned` or
`LicenseRef-MiSTer-Project-GPL`. Neither identifier is a new license or a
decision to relicense those files. GPLv2 section 9 discusses works that do
not specify a version, but a license copy's application template is not by
itself a file-specific grant. This review does not infer a definitive
GPL-2.0-only or GPL-2.0-or-later permission from GitHub's detected badge.
The intended GPLv3 combined release remains subject to resolving that scope
from an authoritative applicable grant or rights-holder clarification.
No author has been contacted or consent invented.

## Intel/Altera generated files

Generated PLL/reconfiguration files carry separate Intel/Altera restrictions,
including use for Intel/Altera programmable devices and references to other
applicable agreements. Their notices are retained verbatim. They are recorded
as `LicenseRef-Intel-Altera-Generated-IP`, including generated companion files
in the same IP units. A root GPL license cannot remove those conditions.

The fact that MiSTer targets an Intel FPGA does not by itself establish rights
to redistribute every generated source or a GPL exception. Final source and
binary release clearance needs the applicable vendor agreement and permission
scope, or an authorized separate regeneration/distribution arrangement. No
vendor file has been removed, rewritten or claimed to be GPL by this review.

## Verification and release limits

The retained 57 upstream `sys/` inputs and the framework license were compared
with that exact upstream revision. Source differences are limited to line
endings; no functional framework modification was found in those 58 files.
That comparison is from before the change above.
PC1640-specific `pc1640-sys.tcl` is a separate authored integration file.
`LICENSES/MiSTer-source-comparison.json` records original and local hashes.
PC1640 adapter adaptations retain their independent provenance record.

These checks correct attribution and missing license texts. They do not clear
the unresolved grant/vendor boundaries, authorize publication, or establish
new hardware, fit or timing results. The BIOS and the video ROM are the
user's files and are outside this review.
