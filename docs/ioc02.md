# Olivetti IOC02

The IOC02 is an Olivetti custom part in a 44-pin PLCC, made by SGS / ST. The
same part sits on two boards:

| Board | Marking (owner's photos) | BIOS used here |
|---|---|---|
| PCS 286 | SGS, OLIVETTI IOC02 29113 71BB | REL-1.42 |
| PCS 386SX | ST, OLIVETTI IOC02 B22E9218 MALTA 718B | REL-1.14 |

No data sheet, schematic or service document of the part is known. The model
`rtl/palim_ioc02.sv` is written only from what the two BIOS versions do with
it. Addresses are F000 offsets of the upper 64 KiB of each BIOS image (the
library images `pcs286-bios-1.42-combined.bin` and
`olivetti_pcs386sx_v114_full.bin`). Each image was searched byte by byte for
`IN`/`OUT` with an immediate port of 65h or 68h-6Fh and for `MOV DX` with
these ports, in both 64 KiB halves. Every hit was disassembled; hits inside
data tables (1.42: 55BE, 6D34, 6FE4, 8986, FF16; 1.14: 2C90, 3195, 5E5A,
5FCB, 6985, 69CA, FF16) are not code.

Where the two BIOS versions settle nothing, the model takes the smallest
reading and the table says `unknown`. Functional simulation only; no timing
or board measurement is behind any of this.

## BIOS REL-1.42 (PCS 286)

| F000 | Sequence | What it shows |
|---|---|---|
| 80DC-80F5 | cold start (KBC system flag clear, 8007): 68h <- 1Eh; 6Ah <- A0h; read 61h, 65h <- A0h, 61h <- the value read | latch written with 68h = 1Eh; 65h gets the same value |
| 80F7-8123 | 378h <- 3Ah, read back; 6Ah <- A0h, or A2h when 378h does not read back; 65h <- the same, 61h restored | latch bit 1 follows the printer port probe |
| 8125-8127 | 68h <- 22h | |
| 3C14-3C1A | read 6Ah; bit 2 set: skip the test (3CAF) | the branch between the IOC02 and another controller, see below |
| 3C1D-3C2F | read 68h (BL); 68h <- 1Eh; read 6Ah, XOR 20h (BH) | both saved |
| 3C31-3C4B | 68h <- 55h, read AND 1Fh = 15h; 68h <- AAh, read AND 1Fh = 0Ah (else AH = 1) | 68h bits 4-0 read back |
| 3C4D-3C71 | 68h <- 18h; 6Ah <- 55h, read XOR 20h AND 3Fh = 15h; 6Ah <- AAh, 2Ah (else AH = 2) | latch bits 5-0 read back, bit 5 inverted |
| 3C73-3C87 | 68h <- 00h; 6Ah <- 55h; reading 15h back is AH = 3 | with 68h = 00h the latch takes no write |
| 3C99-3CA7 | 68h <- 1Eh; 6Ah <- BH; 68h <- BL | the value read with 1Eh is restored after the test with 18h |
| 3CAB-3CC5 | AH = 0: POST code 42h; else error "I/O CONTROLLER" (string DF85) | |
| 3CCA-3CED (called at 5013) | [0856h] <- FFh; read 6Ah, bit 2 clear: 68h <- 1Eh; 6Ah <- 00h; 68h <- 06h | latch cleared, 68h set before the device probes |
| 3CEE-3D16 | bit 2 set: [0856h] <- 00h; 68h <- 64h (copy in [0855h]); 65h <- 04h (copy in [0854h]), 61h restored | the other controller: 68h and 65h written only, their values kept in RAM |
| 3D17-3D42 | [0856h] set: DL <- 68h; 68h <- 1Eh; DH <- 6Ah XOR 20h; DX <- (DX OR BX) AND CX; 6Ah <- DH; 68h <- DL | read-modify-write of both registers |
| 3D43-3D72 | [0856h] clear: the same on the RAM copies, written to 65h (61h restored) and 68h | the other controller |
| 3D73-3DA9 (from 51E8) | 1F7h busy for the whole timeout: BX = 0100h, CX = FFFEh (other: FFEFh) | latch bit 0; 68h bit 0 cleared |
| 3DAA-3DD3 (from 527F) | 3F2h <- 00h, 0Ch; 3F4h bit 4 never set: BX = 0800h, CX = FFFFh | latch bit 3 |
| 3DD4-3E0D (from 5016) | 378h does not read back: BX = 2202h (other: 8620h) | latch bits 1 and 5; 68h bit 1 set |
| 3E0E-3E4A (from 501B, when 378h answered) | 278h does not read back: BX = 2200h, CX = FFFDh (other: BX = 8200h, CX = FBDFh) | latch bits 1 and 5; 68h bit 1 cleared |
| 3E4B-3E78 (from 501E) | 3FAh bits 7-3 not all 0: BX = 1004h (other: 1044h) | latch bit 4; 68h bit 2 set |
| 3E79-3EA6 (from 5023, when 3F8h answered) | 2FAh bits 7-3 not all 0: BX = 1000h, CX = FFFBh (other: FFBBh) | latch bit 4; 68h bit 2 cleared |

BIOS 1.42 never touches 6Ch, 69h, 6Bh, 6Dh, 6Eh or 6Fh.

## BIOS REL-1.14 (PCS 386SX)

| F000 | Sequence | What it shows |
|---|---|---|
| 045F-04CC | as 1.42 80DC-8127: 68h <- 1Eh; 6Ah <- A0h; 65h <- A0h (61h restored); 6Ah <- A0h or A2h by the 378h probe; 65h <- the same; 68h <- 22h | |
| 0A47-0A4B | read 6Ah, TEST AL,04h, no branch | the 1.42 branch at 3C14 is gone |
| 0A4B-0B07 | the POST test of 1.42 3C1D-3CAB, step for step | |
| 0B35-0B5B (called at 29E8) | [0856h] <- FFh; read 6Ah, TEST 04h, no branch; 68h <- 1Eh; 6Ah <- 00h; 68h <- 06h | as 1.42 3CCA-3CED, IOC02 path only |
| 0B5C-0B91 | as 1.42 3D17-3D42 (the [0856h] test has no branch) | |
| 0B92-0C9D | the probes of 1.42 3D73-3EA6 with the IOC02 values of BX and CX | |
| 0965-0995 (from 2FDF, end of POST) | 68h <- 68h OR 18h; 6Ch <- 3Ch; 6Ah <- (6Ah OR 04h) XOR 20h; 68h <- 68h AND E7h | latch bit 2 set with 68h bits 4-3 set and bits 2-0 kept |

BIOS 1.14 never reads 6Ch or 65h and never touches 69h, 6Bh, 6Dh, 6Eh or
6Fh.

## The other controller of BIOS 1.42

When 6Ah reads with bit 2 set at 3C14/3CCA, BIOS 1.42 skips the test and
drives a different part: 68h and 65h are written only, their values are kept
in RAM (0854h, 0855h), and the device bits sit elsewhere (65h bits 0, 1-2-7,
3 and 4; 68h bits 2, 4, 5 and 6). The board revision with that part is not
known. On a board with an IOC02, 6Ah reads bit 2 clear after reset and
after every value BIOS 1.42 writes (none sets bit 2), so the BIOS takes the
IOC02 path. BIOS 1.14 drops the branch and the other controller. Both
BIOSes write 65h at cold start with the value just written to 6Ah, which
keeps either part in the same state.

## Register map

| Port | Model | Evidence | Status |
|---|---|---|---|
| 68h | control register, 8 bits, read back as written | bits 4-0: 1.42 3C31-3C4B, 1.14 0A64-0A86. Bits 7-5 are read and written back unchanged (3D17, 0B5C, 0965-098D) | bits 7-5 read back: `unknown` (the test masks them) |
| 68h bits 4-3 | 11 opens the latch for writes | 00h refuses a write (3C73-3C87, 0ABB-0AD7); 18h and 1Eh take it; 1.14 opens with OR 18h and closes with AND E7h, keeping the other bits (0965-098D) | 01 and 10: `unknown`, taken as closed |
| 68h bits 2-0 | settings of the board's devices, stored and output | set to 06h before the probes and changed by them, then left in place: bit 0 cleared when the fixed disk interface does not answer, bit 1 set with the printer port at 378h and cleared at 278h, bit 2 the same for the serial port at 3F8h/2F8h | what they drive: `unknown` |
| 6Ah write | one 8-bit latch, taken only while 68h bits 4-3 = 11 | see above | bits 7-6 stored: `unknown` (the test masks them) |
| 6Ah read | the latch with bit 5 inverted, whatever 68h holds | every read is XORed with 20h and written back as is (3C2B/3CA1, 3D2C/3D38, 0A5E/0AF5, 0B73/0B7F, 097B-0981); reads with 68h = 22h (3C14) and 00h (3C7F) | reads while closed answer: `unknown` |
| 6Ah bits | 0 fixed disk, 1 and 5 printer port, 3 floppy controller, 4 serial port: set by the probes when nothing answers at the standard address; 2 set by 1.14 at the end of the POST | 3D73-3EA6, 0B92-0C9D, 0965-0995 | what they drive: `unknown`; they read as enables of the board's own controllers |
| 6Ch | 8-bit latch, write only, taken whatever 68h holds; a read is not answered | one write of 3Ch by 1.14, inside the open window (0971-0973); never read; never used by 1.42 | `unknown` whether gated, and what it drives |
| 65h | not decoded | both BIOSes copy the 6Ah value to it at cold start and restore 61h after it; 1.42 uses it only for the other controller | `unknown` |
| 69h, 6Bh, 6Dh, 6Eh, 6Fh | not answered | never used | `unknown` |
| Reset | all three registers 00h; 6Ah then reads 20h, bit 2 clear | 1.42 must find bit 2 clear at 3C14 on a board with an IOC02 | values `unknown` |

### One latch, not one register per value of 68h

The BIOS reaches the data port with 68h = 1Eh, 18h, 00h and 22h in 1.42, and
in 1.14 also with 68h = 18h OR whatever bits 2-0 hold after the probes
(18h, 1Ah, 1Ch or 1Eh). Two things point to one latch:

1. 68h bits 2-0 are settings, not an index. 1.42 and 1.14 set 68h to 06h
   before the probes and change bits 0-2 by what the probes find (3D17,
   0B5C), then leave the register at that value for the rest of the session.
   A register index would not be kept as a device setting.
2. BIOS 1.14 sets latch bit 2 at the end of the POST by reading 6Ah, ORing
   04h and writing the result back with 68h = 68h OR 18h (0965-0995). After
   the probes 68h bits 2-0 can be 00h-07h, so the access goes through 18h,
   1Ah, 1Ch or 1Eh. The read-modify-write keeps the probe bits only if all
   four reach the latch that 3D17/0B5C wrote with 1Eh.

The POST test saves the value read with 1Eh before writing test values with
18h and restores it after. That passes with either reading and settles
nothing. With 68h = 00h a write is refused: in the one-latch reading that is
the closed window. 1.42 reads 6Ah with 68h = 22h at 3C14 after a cold start
and finds bit 2 clear, since the latch holds A0h or A2h.

### Unknowns kept as the smallest reading

- What the control bits and the latch bits drive. The model outputs them;
  the board decides. The probe pattern suggests enables (latch) and address
  selects (68h bits 1-2) of the board's fixed disk, floppy, printer and
  serial controllers, which the BIOS turns on only where no card answers.
- Latch bit 2: 1.14 sets it at the end of the POST. In BIOS 1.42 a set bit
  2 at 3C14 means "not an IOC02". The bit could be a mode bit of the part.
- Whether 6Ch is gated by the window, and what it drives.
- Reset values; reads while the window is closed; 68h bits 7-5 and latch
  bits 7-6 read back.
- The pins: the address lines the part decodes and how the board selects it
  (the HT101SX keyboard select covers 060h-06Fh with A0 = 0).

## Interface

| Port | Direction | Function |
|---|---|---|
| clk, reset | in | one clock; reset active high, synchronous |
| cs | in | the board's select of the part for an I/O cycle to 068h-06Fh (no DMA cycle) |
| a[2:0] | in | address bits 2-0 |
| ior, iow | in | read and write strobes, synchronous to clk; one clock of iow writes once |
| d_in | in | data written |
| d_out, d_oe | out | data read; d_oe high while the part answers a read |
| claim | out | the part answers the cycle (read of 68h/6Ah, write of 68h/6Ah/6Ch) |
| control, data, reg_6c | out | the three registers, data as written (not inverted) |

A board selects the part for 068h-06Fh and keeps its other devices off
those addresses; a cycle the part does not claim is a hole of the board.
