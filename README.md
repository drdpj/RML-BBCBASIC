# A 480Z edition of R. T. Russell's BBC BASIC (Z80)

*An unofficial edition, not made or endorsed by R. T. Russell or the BBC.*

R. T. Russell's BBC BASIC (Z80) version 5, unchanged, with a machine-dependent layer written for the Research Machines
LINK 480Z: the BBC Micro's screen modes, MODE 7 teletext, graphics, SOUND/ENVELOPE, TIME, INKEY(-n) and the
common OS calls, on the 480Z's own hardware. It runs under RM's CP/M 2.2F.

There was a 480Z version of BBC BASIC in the 1980s; it has been lost. This is a new edition, made by adding a
480Z layer to his interpreter in the place his design provides for one.

This repository is a fork of [rtrussell/BBCZ80](https://github.com/rtrussell/BBCZ80). His generic CP/M and Acorn
Z80 Second Processor editions are still here as he left them (`src/`, `bin/cpm`, `bin/acorn`; his README is
`README-BBCZ80.md`); the 480Z edition is added beside them. Ready-built files are in `bin/rml480z`.

There are two builds from the same source:

| | `BBCBASIC.COM` (full) | `BBCLITE.COM` (lite) |
|---|---|---|
| MODE 7 | teletext drawn on the HRG board, 25 rows, colour | same as MODE 6, as on an Acorn Electron |
| Sound | four channels on the one speaker: the tune (lowest channel) is heard, pitch envelopes | one voice, like an Electron |
| Memory for programs (`HIMEM-PAGE`) | 27,648 bytes | 23,296 bytes |
| Needs | a 128K or 256K 480Z with the last 16K of drive M: free | any 480Z with the HRG board for graphics |

The full build keeps its screen code, teletext renderer, fonts and screen buffers (about 10K) in a 16K RAM block
of its own, paged in at 8000h when needed, which is why it has more room for programs than the lite build.

## Requirements

- A LINK 480Z with the HRG colour graphics board (RGB option), and RM CP/M 2.2F.
- For `BBCBASIC.COM`: 128K or 256K of RAM. The extra RAM is CP/M's silicon disc, drive M:. BBC BASIC borrows the
  RAM holding the **last 16K of M:**: at start-up it checks that no file uses that part, then marks it as in use in
  CP/M's allocation map, so M: keeps working (16K smaller) while BASIC runs. If the space is in use, it says so
  and returns to CP/M; make room on M: or use `BBCLITE`. After `*BYE` the next warm boot gives the space back.
- `BBCLITE.COM` touches nothing outside the TPA, so it runs on any 480Z.

## Using it

```
A>BBCBASIC
A>BBCBASIC PROGNAME       (CHAINs PROGNAME.BBC)
>*BYE                     (back to CP/M; *QUIT too)
```

It starts in MODE 3 (80 columns). Programs are saved as `.BBC` files, as with every Z80 BBC BASIC. `*CAT`, `*DIR`
and `*.` list the `.BBC` files (`*DIR *.*` lists everything). A program typed into a text file (lines ending in CR;
CR LF is fine) can be typed in with `*EXEC FILE.TXT`.

The disc made by `make disc` is cut down to what boots CP/M, plus PIP and STAT, with both BASICs and three demos:

```
>CHAIN "TELETEXT"         (full build: a teletext page)
>CHAIN "GRAPHICS"         (MODE 1, MODE 2 and the 480Z's MODE 12)
>CHAIN "MUSIC"            (chords and an envelope)
```

The demos' text is in `demos/*.TXT`; `make demos` turns them into `.BBC` files by having BBC BASIC itself type
and save them in MAME (`tools/mkbbc.py`).

`make diagdisc` makes the same disc with two more programs for tracking down problems on real hardware:
`BBCGEN.COM`, R. T. Russell's generic CP/M edition unchanged (CP/M console only, no graphics), and `BBCNOIRQ.COM`,
the lite build without the 480Z MOS's interrupt hooks (no TIME, INKEY(-n) or SOUND).

## Screen modes

The 480Z's text screen is 24 rows of 40 or 80 characters in its own font, drawn over the HRG picture. The HRG
picture is 192 lines high and covers the top 19 text rows; the last rows of text are below it.

| MODE | Text | Graphics (HRG) | Colours | Coordinates |
|---|---|---|---|---|
| 0 | 80 x 24 | 640 x 192 | 2 | BBC: 1280 x 1024 |
| 1 | 40 x 24 | 320 x 192 | 4 | BBC |
| 2 | 40 x 24 | 160 x 96 | 16 | BBC |
| 3 | 80 x 24 | none | | |
| 4 | 40 x 24 | 320 x 192 | 2 | BBC |
| 5 | 40 x 24 | 160 x 96 | 4 | BBC |
| 6 | 40 x 24 | none | | |
| 7 | 40 x 25 teletext (full build) | drawn on 320 x 192 | 8 (4 at once) | |
| 8 | 40 x 24 | 640 x 192 | 2 | 480Z: 1280 x 768 |
| 9 | 40 x 24 | 320 x 192 | 4 | 480Z |
| 10 | 40 x 24 | 160 x 96 | 16, two pages | 480Z |
| 11 | 80 x 24 | 640 x 192 | 2 | 480Z |
| 12 | 80 x 24 | 320 x 192 | 4 | 480Z |
| 13 | 80 x 24 | 160 x 96 | 16, two pages | 480Z |

- **BBC modes 0-6** map the BBC's 1280 x 1024 onto the HRG's 192 (or 96) lines, so BBC programs draw in the right
  places; circles come out a little squat, because the HRG picture is wider for its height than a BBC screen.
- **480Z modes 8-13** use 1280 x 768: exactly 4 units a line (8 in the 160 x 96 modes) and 2, 4 or 8 a pixel across,
  so nothing is lost to rounding and circles are round. In the 160 x 96 modes the HRG has two pages:
  `*FX112,1` or `2` chooses the page drawn on, `*FX113,1` or `2` the page shown, for flicker-free animation.
- Text is the 480Z's own text, in white (`COLOUR` sets the background used by `CLS`, which clears the graphics
  too). The graphics don't scroll with the text. `VDU 5` draws text on the HRG at the graphics cursor, in colour.
- MODE numbers above 13 are taken modulo 8, and 128-255 are the same as 0-127 (there is no shadow memory).

### MODE 7

The full build draws MODE 7 on the HRG in 320 x 192 with a teletext font: 25 rows of 40 cells, each 8 pixels wide
and 7 or 8 lines high. Everything a BBC program writes is kept and shown with the SAA5050's rules: alphanumeric and
graphics colours, contiguous and separated graphics, hold graphics, double height, conceal, new and black
background, and the BBC's characters (`#`, the long dash, `£`, arrows, fractions, `÷`). Reading the screen with
`OSBYTE 135` returns what was written.

Two limits come from the hardware:

- **Four colours at once.** The HR mode has four palette entries. Black always has one; the other three go to the
  colours that cover most of the screen. Others are drawn in the nearest colour. The choice is made again when
  the screen is cleared or scrolled, and when the program waits for a key.
- **Speed.** The HRG has no hardware scrolling and no auto-incrementing address, so a full redraw is about 15,000
  port writes. When the screen scrolls, the drawing is deferred and done in one go, at most every few tenths of a
  second or when the program waits for a key: fast output updates in steps rather than line by line. A screenful of
  full lines scrolls through at about 8 lines a second; MODE 7 pages that are drawn rather than scrolled are quick.

## VDU codes

All of VDU 0-31 and 127 are handled. Graphics: `VDU 24` (window), `25` (PLOT), `29` (origin), `16` (CLG),
`18` (GCOL with actions 0-4), `19` (palette: physical colours 0-7; 8-15 are shown steady), `20`. Text: `VDU 28`,
`26`, `30`, `31`, `4`/`5`, `12`, `21`/`6`, `23,1` (cursor on/off). `VDU 23` character definitions, `VDU 2`/`3`
(printer) and `14`/`15` (paged mode) are accepted and ignored (`Ctrl-P` turns the printer on and off).

PLOT: lines (0-63, including omit-last-point; dotted lines are drawn solid), points (64-71), triangles (80-87),
rectangles (96-103), parallelograms (112-119), circles and filled circles (144-159), ellipses and filled ellipses
(192-207), and so `MOVE`, `DRAW`, `LINE`, `CIRCLE`, `ELLIPSE`, `RECTANGLE` and `FILL`-less shapes from BASIC V.
`POINT(x,y)` reads the HRG. Flood fill, arcs, sectors, segments and block copy are not supported.

## Keyboard

- The arrow keys move the cursor in the line editor. `GET` and `INKEY` return 136-139 for them
  (left, right, down, up), as BBC BASIC for Windows does. Delete deletes. Other editing keys: `Ctrl-F`/`Ctrl-N`
  start/end of line, `Ctrl-E` delete to end, `Ctrl-U` delete to start, `Ctrl-R` delete character, `Ctrl-Q`
  insert/overtype. ESC is Escape.
- `INKEY(-n)` works for every key the 480Z has: the BBC key numbers are mapped to the 480Z's keys (COPY is
  REPEAT, TAB is LINE FEED). The firmware keeps F1-F4 to itself, so they only work with `INKEY(-n)`.
- Keys typed while a program is printing are kept (up to 16) for `GET`/`INKEY`, as on a BBC Micro. Russell's
  CP/M code reads them to look for Escape and kept only the last one.

## Sound

`SOUND` and `ENVELOPE` work as on the BBC Micro, on the 480Z's speaker: four channels with queues of four notes
(`ADVAL(-5)` to `ADVAL(-8)` give the free places), durations in twentieths of a second, pitch in quarter
semitones (53 is middle C), channel 0 noise. Pitch envelopes are followed; amplitude only decides whether a note is
heard. `VDU 7` beeps.

The tone generator shares CTC channel 0 with the disc link's clock, so a note goes quiet while the program reads or
writes a file (it keeps its timing). There is one 1-bit speaker, so one note sounds at a time. `*FX210` chooses which:

| `*FX210,n` | |
|---|---|
| 0 | melody priority (the full build's default): the lowest-numbered tone channel that is playing, then noise; the other channels keep time silently. Channel 1 usually carries the tune |
| 1 | silent (notes still take their time) |
| 2 | as an Acorn Electron: channel 1, or noise when channel 1 is quiet (the lite build always works this way) |
| 3 | arpeggio: cycle between the channels that are playing, 6 cs each, so chords are heard as broken chords |

## OS calls

- `TIME` counts centiseconds (from a 125 Hz CTC interrupt). `TIME$` is not available (the 480Z has no clock).
- `OSBYTE` (`*FX` and `CALL &FFF4`): 0, 15, 21, 112, 113, 128 (ADVAL), 134 (POS/VPOS), 135 (character at the cursor
  and MODE), 210.
- `OSWORD` (`CALL &FFF1` with the block at `X%+256*Y%`): 1 and 2 (TIME), 7 (SOUND), 8 (ENVELOPE), 9 (POINT).
- `CALL &FFEE` (OSWRCH), `&FFE3` (OSASCI), `&FFE7` (OSNEWL), `&FFE0` (OSRDCH) work with `A%`.
- `INKEY(-256)` returns 0.

## Building

```
make            # build/BBCBASIC.COM and build/BBCLITE.COM
make disc       # build/BBCBASIC-480Z.IMD: your CP/M 2.2F system disc (SYSDISK) cut down, with both BASICs
make diagdisc   # build/BBCDIAG-480Z.IMD: the same plus BBCGEN.COM and BBCNOIRQ.COM
make demos      # demos/*.BBC from demos/*.TXT (needs MAME)
```

You need Python 3, [sjasmplus](https://github.com/z00m128/sjasmplus) (`SJASM`) and, for the disc,
[cpmdw](https://github.com/drdpj/DiskWranglerCore) and an RM CP/M 2.2F system disc image of your own (`SYSDISK`,
copied and never changed; the copy keeps only the system tracks, CCP.SPR, the disc's label file, PIP and STAT). `SJASM` and `SYSDISK` can be set in a `local.mk`. `make bin` copies the two .COM files to `bin/rml480z`.

R. T. Russell's sources are written for SLR's Z80ASM and LINK under CP/M. `tools/slr2sjasm.py` turns the modules
into one sjasmplus source, each module's own symbols renamed so they don't clash. `make check` uses it to build
his generic CP/M edition and compares it with his `bin/cpm/BBCBASIC.COM`: they are the same byte for byte.

The build is:

| File | What it is |
|---|---|
| `src/MAIN, EXEC, EVAL, ASMB, MATH, DATA.Z80` | the interpreter, unchanged |
| `src/CMOS480.Z80` | from Russell's `CMOS.Z80` (CP/M files and line editor), changed: console output goes to the VDU driver, `INKEY(-n)` to the key matrix, `*FX` added, `*RESET` keeps the M: reservation, keys typed during output queued |
| `src/RML.Z80` | from Russell's `ACORN.Z80` (the Tube edition): parses `MOVE`, `PLOT`, `SOUND` etc. and calls the 480Z MOS |
| `src/DIST480.Z80` | from Russell's `DIST.Z80`: start-up and the line editor's key table |
| `src/mos.asm` | the 480Z MOS: interrupts, clock, keyboard, sound, OSBYTE/OSWORD, the RAM bank |
| `src/vdu.asm`, `m7.asm`, `gfx.asm` | VDU driver, teletext renderer, graphics (the banked part, `bankpart.asm`) |
| `tools/mkfont.py` | the teletext font (drawn for this project) |
| `tools/mktables.py` | pitch, key map and teletext tables |

## Testing

`tools/runprog.sh PROG.TXT OUT SECONDS` boots a copy of the system disc in MAME's `rm480z`, starts BBC BASIC,
`*EXEC`s the program and saves a snapshot (`tools/mame480z.py`, `tools/harness.lua`; set `RM480Z_MAME` and
`RM480Z_ROMS` in `local.env`). `test/progs` has the test programs. MAME writes a disc back as 80 tracks with
every other one empty; `tools/imdfix.py` puts it back to 40 so that cpmdw can read the files. `DEMO_HRGCHECK=1` counts any HRG access the
real board would refuse (memory closed and not in a blank) and palette writes outside the frame blank: none in the
tests. Tested in MAME (ROS 2.2 and ROS 1.2D, 256K) and on a real 256K LINK 480Z with ROS 1.2D, the HRG colour
board and an RMFloppyEmu disc unit: `SELFTEST` passes, and every mode, the demos, files and sound work.

The real HRG board differs from MAME's model in ways that matter, all handled the way RM's own BASIC does it:
the mode bytes have bit 0 set (47h, 57h, 77h); a pixel is read and written straight after the start of a line
blank with interrupts off; and in 320x192 (and MODE 7) alternate columns show palette entries n+4, n+8 or n+12,
in 640x192 every other entry, so each colour is written to all of them. Bulk drawing opens the memory only in the
frame blank, so the picture doesn't blank.

## How it works

- **Text** is written straight to the 480Z's text RAM (`OUT (C)` with C = row, B = column), not through CP/M.
- **HRG**: ports 38h (row), 39h (byte), 3Ah (mode, palette), 3Bh (data). The board only takes the CPU's accesses
  with its memory "open" (which blanks the graphics) or in a line or frame blank. Single pixels and characters are
  written in line blanks; big fills and teletext redraws open the memory, so the graphics blink briefly.
- **Interrupts**: CP/M 2.2F runs in IM 2 with its vectors at FC00h. CTC channel 1 (free under CP/M) becomes a
  125 Hz clock for `TIME` and the sound sequencer; channel 0 (the disc link's baud rate, which the BIOS sets
  before every disc access) makes the tones; the keyboard interrupt is chained, to keep a matrix of keys held
  down for `INKEY(-n)`. Everything is put back by `*BYE`.
- **Memory**: under CP/M the 16K slots hold RAM blocks 1, 2, 3 and 0 (not 0-3), and the firmware keeps a copy of
  the map at FF7Ah-FF7Dh that it sets the slots from again in its interrupt handlers; the bank switch changes the
  copy as well as the hardware. The silicon disc's track n is RAM block n (tracks 0-4 are reserved), so the last
  16K of M: is block 7 on a 128K machine and block 15 on a 256K one.

## Licence and acknowledgements

- BBC BASIC (Z80) is Copyright (c) R. T. Russell, released under the zlib licence (`licence.txt`);
  <https://github.com/rtrussell/BBCZ80>. His files are unchanged; the 480Z edition's copies of three of them
  (`src/CMOS480.Z80`, `src/RML.Z80`, `src/DIST480.Z80`) are marked as altered and stay under his licence.
- The 480Z additions (`src/*.asm`, `tools/`, `demos/`, `test/`, `Makefile`) are Copyright (c) 2026 Daniel Jameson,
  GPL-3.0-or-later (`LICENSE`).
- "BBC BASIC" is the name of R. T. Russell's interpreter, used here only to say what this is. He uses the name
  with the BBC's permission, which he notes does not pass to derived or forked works, so this project is not
  called BBC BASIC: it is an unofficial 480Z edition of his BBC BASIC (Z80), not made or endorsed by him or the
  BBC. The interpreter's own sign-on message is his and unchanged.
- Hardware details come from MAME's `rm480z` driver (Robin Sergeant), RM's 480Z documentation and the 480Z's ROMs.
- No Research Machines software or ROM contents are included; the CP/M system disc and MAME's ROMs are your own.
