; The part of the MOS that runs from BASIC only (never from an interrupt): in the full version it
; lives in its own 16K RAM block, paged in at 8000h by BCALL; in the lite version it is in the TPA.
        INCLUDE "vdu.asm"
    IFNDEF LITE
        INCLUDE "m7.asm"
    ELSE
m7put:                      ; the lite version has no teletext renderer (MODE 7 = MODE 6)
m7cls:
m7get:
m7scrollup:
m7scrolldown:
m7init:
m7rebal:
m7curs_on:
m7curs_off:
m7maybe:
m7flush:
        ret
    ENDIF
        INCLUDE "gfx.asm"
FONT:   INCLUDE "../build/font.inc"
        INCLUDE "../build/nibtab.inc"
        INCLUDE "vars.asm"
