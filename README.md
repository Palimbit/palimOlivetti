# palimOlivetti

**License: [GPL-3.0-or-later](LICENSE).** Copyright (c) 2026 rtzor (Palimbit).
It is free software, and any core that includes it has to be distributed with
its source under the same terms.

Models of Olivetti custom parts for FPGA recreations of Olivetti personal
computers, written in SystemVerilog. A part is here when the same part sits
on more than one board; each module is one part, named after it.

## Version

0.1.0

The tag `v0.1.0` of this repository marks the commit of this version. Its RTL is
the one of commit `8b7ea54` of `palimOlivetti-dev`, the development repository.

## What is in it

| Module | Part | Function |
| --- | --- | --- |
| `palim_ioc02` | Olivetti IOC02 (44-pin PLCC, SGS/ST) | The I/O control part of the PCS 286 and PCS 386SX boards: the control register at 68h, the data latch at 6Ah (written only while the control register opens it, read with bit 5 inverted) and the write-only register at 6Ch |

No data sheet of the IOC02 is known. The model follows what BIOS REL-1.42
(PCS 286) and REL-1.14 (PCS 386SX) do with the part, address by address;
[docs/ioc02.md](docs/ioc02.md) has the register map, the BIOS evidence and
the points the BIOS leaves open, which take the smallest reading.

Not modelled, or not known:

- What the register bits drive. The BIOS treats the latch bits as enables of
  the board's fixed disk, floppy, printer and serial controllers and three
  control bits as their address choices, but nothing confirms it. The
  module outputs the registers; the board decides what, if anything, they
  drive.
- The pins and timing of the part, and the address lines it decodes. The
  board selects the part for 068h-06Fh; the part answers 68h, 6Ah and (write
  only) 6Ch.
- Reset values (taken as 00h), port 65h (not decoded), and the other unknowns
  listed in the docs.

## Using it in a core

`component.json` lists the files. The board drives `cs` for an I/O cycle to
068h-06Fh, `a` with address bits 2-0, and one-clock `ior`/`iow` strobes
synchronous to `clk`; it takes `d_out` while `d_oe` is high, and treats a
cycle without `claim` as a hole of its own decode. `control`, `data` and
`reg_6c` are the registers as written.

## Checking

You need Python 3.10 or later and Icarus Verilog 12 or later.

```sh
python tools/test_ioc02.py --iverilog iverilog --vvp vvp --output <new dir>
```

It runs `tests/ioc02_tb.sv`: the IOC02 sequences of both BIOS versions, run
against the module the way the BIOS runs them and over every outcome of the
BIOS device probes, with the BIOS decisions checked; every value of the
control register; the decode of 060h-06Fh and 065h; reset. Then mutants of
the module, which the bench must reject. `--reference <file>` also runs a
module with the same behaviour and an access/done bus side by side on random
accesses. Everything is simulation; fit, timing and board tests belong to
the cores that use the module.

This project is not affiliated with or endorsed by Olivetti, SGS-Thomson or
STMicroelectronics. Their names and part numbers are used only to say which
parts the modules are meant to be compatible with.

## How it was made

This component was made with generative AI through agentic development: AI
coding agents did the work under the author's direction.

## Experimental, no warranty

Treat this as an experimental project for retrocomputing and learning. It is
not ready for production use and is not meant for commercial, industrial or
safety-related designs.

As the GPL says, it comes with no warranty of any kind. If you use it, you do
so at your own risk, and the author accepts no responsibility for the results.

## License

Copyright (c) 2026 rtzor (Palimbit).

palimOlivetti is released under the
[GNU General Public License, version 3 or later](LICENSE)
(GPL-3.0-or-later).

Development happens in a private repository, `palimOlivetti-dev`.
