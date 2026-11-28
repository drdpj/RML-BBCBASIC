; The banked part of the MOS (full version): assembled to run at 8000h, stored in the .COM file
; after BASIC's data area (where PAGE will be), and copied to its RAM block by bank_setup.
    IFNDEF LITE
BANKIMG:
        DISP 8000h
        INCLUDE "bankpart.asm"
BANK_END:
        ENT
BANKIMG_END:
        ASSERT BANK_END <= 0C000h
    ENDIF
