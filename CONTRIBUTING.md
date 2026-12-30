# Contributing to palimOlivetti

## What belongs here

A part goes into this repository only when it is the same part on every board
that uses it, as happens with the IOC02 of the PCS 286 and PCS 386SX boards.
Modules carry the `palim_` prefix and the part number (`palim_ioc02`), with no
machine name. Parameters stay generic: none of them, and no port, selects the
behaviour of one machine. The board logic around a part, such as its port
decode or what its outputs drive on a given board, stays in the core that uses
it.

## Sources

No data sheet of these parts is known. The models are written from what the
BIOS code of the machines does with them, and they are clean-room work: please
do not consult, copy or compare with CoreMach, BluMach, 86Box, PCem, MAME,
ao486, z8086, DOSBox or any other emulator or third-party core. No 80286 core
has been used either.

Where the evidence settles nothing, take the smallest reading and mark it
`unknown` in the documents. Cite BIOS code by version and segment:offset.
Comments in the RTL describe the part and its function; where that knowledge
came from goes in the commits, the documents and the verification records.

## Files and claims

The licence is GPL-3.0-or-later, `Copyright (c) 2026 rtzor (Palimbit)`. BIOS and
other ROM images, data sheets, firmware and disk images are never committed,
and neither are local paths, user names or e-mail addresses. Records keep
simulation, fit and timing, and results on a physical board apart.
