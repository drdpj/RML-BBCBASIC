; =============================================================================================
;  480Z MOS - the machine-dependent layer of BBC BASIC (Z80) for the RML LINK 480Z
;  (128K, HRG colour graphics board, CP/M 2.2F).  sjasmplus syntax.
;
;  It plays the part of the BBC Micro's MOS for the interpreter: a VDU driver with BBC
;  semantics (MODE 0-7 plus the 480Z's own modes 8-13, MODE 7 drawn as teletext on the HRG),
;  graphics (PLOT, lines, triangles, rectangles, circles, ellipses, POINT), SOUND/ENVELOPE on the
;  speaker, TIME, INKEY(-n) from a key matrix kept by a hook on the keyboard interrupt, and
;  OSBYTE/OSWORD/CALL &FFxx for the commonly used calls.
;
;  Symbols named G_xxx are globals shared with the converted BBC BASIC modules.
;
;  Hardware (see README): text RAM is OUT (C) with C = row, B = column. HRG: 38h row, 39h byte
;  column, 3Ah mode/palette, 3Bh data; HRG memory may only be touched with the memory "open"
;  (mode bit 6 clear, which blanks the graphics) or in a line or frame blank.
;  CP/M 2.2F runs in IM 2 with the vectors at I*256; CTC channel 0 = disc link baud rate (the
;  BIOS sets it before each disc access), 1 = free, 2 = keyboard, 3 = keyboard repeat.
;  We use channel 1 as a 125 Hz clock (TIME, sound sequencing) and channel 0 for tones.
;  Interrupt code and everything it touches must lie in 2000h-77FFh, outside every ROM page.
; =============================================================================================

CTC0    EQU 20h
CTC1    EQU 21h
CTC2    EQU 22h
CTC3    EQU 23h
P_CTL2  EQU 1Ah             ; bit 5 speaker, 6 alternate characters, 7 80 columns
P_KBD   EQU 1Bh
P_STAT  EQU 19h
HY      EQU 38h
HX      EQU 39h
HC      EQU 3Ah             ; read: bit 0 line blank, bit 1 frame blank
HD      EQU 3Bh
FW_CTL2 EQU 0FF02h          ; the firmware's copy of port 1Ah

HM_OFF  EQU 66h             ; HRG mode bytes: graphics off, text on
HM_EHR  EQU 47h             ; (bit 0 set, as RM's BASIC does: MAME ignores it, the real board doesn't)
HM_HR   EQU 57h
HM_MR   EQU 77h             ; +08h for page 1

BDOS    EQU 5

DEFMODE EQU 3               ; MODE at start-up (80-column text)

; BCALL target: call into the banked part of the MOS (the full version keeps the VDU driver,
; teletext, graphics, fonts and screen buffers in a 16K RAM block paged in at 8000h).
        MACRO BCALL target
    IFDEF LITE
        call target
    ELSE
        call bk
        DW target
    ENDIF
        ENDM

; ---------------------------------------------------------------------------------------------
;  Start-up and shut-down
; ---------------------------------------------------------------------------------------------
G_MOSINI:
        ld a,(FW_CTL2)
        ld (savctl2),a
        di
        ld a,i
        ld h,a
        ld l,0
        ld (vecbase),hl
        ld de,vecsave
        ld bc,8
        ldir
    IFDEF NOIRQ
        ei                  ; diagnostic build: no interrupt hooks at all
        jr .nohooks
    ENDIF
        ld hl,(vecbase)
        ld de,isr_tone      ; channel 0: tone generator
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ld de,isr_tick      ; channel 1: 125 Hz clock
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ld e,(hl)           ; channel 2: the keyboard, chained to the firmware's handler
        inc hl
        ld d,(hl)
        ld (isr_kchain+1),de
        ld de,isr_key
        ld (hl),d
        dec hl
        ld (hl),e
        ld a,03h
        out (CTC1),a
        ld a,0A7h           ; interrupt, timer, prescaler 256, constant follows, reset
        out (CTC1),a
        ld a,125            ; 4 MHz / 256 / 125 = 125 Hz
        out (CTC1),a
        ei
.nohooks:
    IFNDEF LITE
        call bank_setup     ; find a RAM block for the banked part and copy it there
    ENDIF
        ld a,(defmode)
        BCALL setmode
        ret

G_MOSOFF:
        call snd_reset
G_MOSOFF0:
        di
        ld a,03h
        out (CTC1),a
        out (CTC0),a
        ld a,47h            ; channel 0 as the BIOS leaves it (disc link clock)
        out (CTC0),a
        ld a,01h
        out (CTC0),a
        ld hl,vecsave
        ld de,(vecbase)
        ld bc,8
        ldir
        ei
        ld a,HM_OFF
        out (HC),a
        ld a,(savctl2)
        ld (FW_CTL2),a
        out (P_CTL2),a
        ld c,0
.r:     ld b,80
.c:     dec b
        ld a,' '
        out (c),a
        jr nz,.c
        inc c
        ld a,c
        cp 24
        jr nz,.r
        ld e,0Ch            ; let the firmware clear and home its own cursor
        ld c,2
        call BDOS
        ld e,1Eh
        ld c,2
        jp BDOS

defmode: DB DEFMODE         ; may be patched in the .COM file

; ---------------------------------------------------------------------------------------------
;  Interrupts
; ---------------------------------------------------------------------------------------------
isr_key:                    ; keyboard: note key up/down in the matrix, then the firmware's handler
        push af
        push bc
        push hl
        in a,(P_KBD)        ; reading does not lose the code: the firmware reads it again
        ld c,a
        and 7
        ld b,a
        ld a,1
        jr z,.m
.s:     add a,a
        djnz .s
.m:     ld b,a              ; B = bit mask
        ld a,c
        rrca
        rrca
        rrca
        and 7
        add a,low keymat
        ld l,a
        ld h,high keymat
        ld a,b
        bit 7,c
        jr nz,.up
        or (hl)
        ld (hl),a
        jr .x
.up:    cpl
        and (hl)
        ld (hl),a
.x:     pop hl
        pop bc
        pop af
isr_kchain:
        jp 0                ; patched: the firmware's keyboard handler

isr_tick:                   ; 125 Hz: TIME in centiseconds, and the sound sequencer
        push af
        push hl
        ld hl,tfrac
        ld a,(hl)
        add a,4
        cp 5
        jr c,.f
        sub 5
        ld (hl),a
        ld hl,(timelo)
        inc hl
        ld (timelo),hl
        ld a,h
        or l
        jr nz,.t
        ld hl,(timehi)
        inc hl
        ld (timehi),hl
.t:     ld a,(sndact)
        or a
        jr z,.x
        ei                  ; the tone interrupt may break in
        push bc
        push de
        push ix
        push iy
        call snd_cs
        pop iy
        pop ix
        pop de
        pop bc
.x:     pop hl
        pop af
        ei
        reti
.f:     ld (hl),a
        pop hl
        pop af
        ei
        reti

isr_tone:                   ; CTC 0: toggle the speaker every tk interrupts
        push af
        ld a,(tcnt)
        dec a
        jr nz,.s
        push bc
        ld a,(tmode)
        or a
        jr nz,.n
        ld a,(spk)
        xor 20h
        jr .o
.n:     ld a,(lfsr)         ; noise: a pseudo-random level each time
        add a,a
        jr nc,.n1
        xor 1Dh
.n1:    ld (lfsr),a
        and 20h
.o:     ld (spk),a
        ld b,a
        ld a,(FW_CTL2)
        and 0DFh
        or b
        out (P_CTL2),a
        pop bc
        ld a,(tk)
.s:     ld (tcnt),a
        pop af
        ei
        reti

; ---------------------------------------------------------------------------------------------
;  Keyboard
; ---------------------------------------------------------------------------------------------
; MOSKEY - read a key, waiting up to HL centiseconds. Carry set and A = key, or carry clear on
; time-out. Shows the flashing cursor while it waits.
G_MOSKEY:
        push bc
        push de
        push hl
        call gettime        ; DE:HL = now
        pop bc
        add hl,bc
        ld (kdead),hl       ; low 16 bits of the deadline are enough (waits < 655 s)
        ld a,(m7)
        or a
        jr z,.w
        BCALL kwbegin       ; MODE 7: draw anything deferred, settle the colours
.w:     BCALL curs_flash
        ld c,6
        ld e,0FFh
        call bdos_s
        or a
        jr nz,.k
        call gettime
        ld de,(kdead)
        or a
        sbc hl,de
        bit 7,h
        jr nz,.w
        pop de              ; (the cursor stays as it is: printing takes it off)
        pop bc
        or a
        ret
.k:     call keytr
        pop de
        pop bc
        scf
        ret

keytr:  push bc              ; the 480Z's arrow keys -> 136-139 as BBC BASIC returns them
        push hl
        ld hl,KEYTR
        ld b,4
.tr:    cp (hl)
        inc hl
        jr nz,.tn
        ld a,(hl)
        jr .td
.tn:    inc hl
        djnz .tr
.td:    pop hl
        pop bc
        ret

G_KEYPOL:                   ; A = key waiting (translated) or 0
        push bc
        push hl
        ld a,(m7defer)      ; (called every 20 statements: draw deferred MODE 7 rows)
        or a
        jr z,.n
        BCALL m7maybe
.n:     ld c,6
        ld e,0FFh
        call bdos_s
        pop hl
        pop bc
        or a
        ret z
        jr keytr

KEYTR:  DB 08h,136, 18h,137, 0Ah,138, 0Bh,139  ; left, right, down, up

; KEYNEG - INKEY(-n): HL = -n. Carry clear (TRUE) if the key is down, else carry set and A = 0.
G_KEYNEG:
        ld a,h
        cpl
        or a
        jr nz,.id           ; INKEY(-256) and below
        ld a,l
        cpl                 ; BBC internal key number = n-1
        and 7Fh
        push hl
        ld hl,KEYMAP
        add a,l
        ld l,a
        jr nc,.n
        inc h
.n:     ld a,(hl)
        pop hl
        cp 0FFh
        jr z,.up
        push bc
        ld c,a
        and 7
        ld b,a
        ld a,1
        jr z,.m
.s:     add a,a
        djnz .s
.m:     ld b,a
        ld a,c
        rrca
        rrca
        rrca
        and 7
        push hl
        ld hl,keymat
        add a,l
        ld l,a
        ld a,(hl)
        pop hl
        and b
        pop bc
        jr z,.up
        or a                ; down: carry clear
        ret
.up:    xor a
        scf
        ret
.id:    xor a               ; INKEY(-256): no machine identity
        scf
        ret

; CMOS's BDOS file calls go between these. The disc link's serial clock is CTC 0, which the tone
; generator also uses, so a disc transfer during a note never finished: stop the tone for the call.
G_DSKON:                    ; destroys A, F
        di
        ld a,1
        ld (discio),a
        ld a,0FFh
        ld (s_cur),a
        ei
        jp tone_off
G_DSKOFF:                   ; destroys A, F (the sequencer sounds the tone again at its next tick)
        xor a
        ld (discio),a
        ret

bdos_s:                     ; BDOS call keeping BC, DE, HL, IX, IY
        push bc
        push de
        push hl
        push ix
        push iy
        call BDOS
        pop iy
        pop ix
        pop hl
        pop de
        pop bc
        ret

gettime:                    ; DE:HL = TIME (centiseconds)
        di
        ld hl,(timelo)
        ld de,(timehi)
        ei
        ret

; ---------------------------------------------------------------------------------------------
;  OSBYTE: A = number, L = X, H = Y. Returns L, H.
; ---------------------------------------------------------------------------------------------
G_MOSBY:
        push ix
        push iy
        call osbyte
        pop iy
        pop ix
        ret
osbyte: cp 128
        jp z,adval
        cp 134
        jr z,.pos
        cp 135
        jr z,.chr
        cp 15
        jr z,.flush
        cp 21
        jr z,.flb
        cp 112
        jr z,.wpage
        cp 210
        jr z,.sndst
        cp 113
        jr z,.dpage
        cp 0
        jr z,.ver
        ret
.ver:   ld l,6              ; "OS 6": not a BBC Micro
        ret
.pos:
.chr:
.wpage:
.dpage: BCALL osb_vdu       ; 134 POS/VPOS, 135 character/MODE, 112/113 MR pages
        ret
.flush: ld a,l              ; *FX15,0 all buffers; *FX15,1 the keyboard
        or a
        call z,snd_reset
.flk:   push hl              ; read keys until none is left (through OSKEY, which also takes the
.fl1:   ld hl,0              ; key CMOS may be holding back from its Escape check)
        call G_OSKEY
        jr c,.fl1
        pop hl
        ret
.flb:   ld a,l              ; *FX21,n: 0 keyboard, 4-7 sound channel 0-3
        or a
        jr z,.flk
        sub 4
        cp 4
        ret nc
        jp snd_flush
.sndst: ld a,l              ; *FX210: 0 melody priority, 1 off, 2 Electron style, 3 arpeggio
        ld (sndstyle),a
        ret

adval:                      ; ADVAL(n): L = n
        ld a,l
        cp 0FBh             ; -5..-8: free space in sound queue 0..3
        jr nc,.q1
        cp 0F8h
        jr c,.q0
.q1:    cp 0FFh
        jr z,.kb
        cpl
        sub 4               ; channel 0..3
        cp 4
        jr nc,.q0
        call snd_free
        ld l,a
        ld h,0
        ret
.kb:    ld c,11             ; ADVAL(-1): characters waiting
        call bdos_s
        and 1
        ld l,a
        ld h,0
        ret
.q0:    ld hl,0
        ret

; ---------------------------------------------------------------------------------------------
;  OSWORD: A = number, HL = parameter block.
; ---------------------------------------------------------------------------------------------
G_MOSWD:
        push ix
        push iy
        call osword
        pop iy
        pop ix
        ret
osword: push hl
        pop ix
        cp 1
        jr z,.rdtime
        cp 2
        jr z,.wrtime
        cp 7
        jp z,sound
        cp 8
        jp z,envelope
        cp 9
        jr z,.point
        ret
.point: push hl             ; POINT: the block may be in banked-out memory - copy it
        ld de,pblk
        ld bc,5
        ldir
        ld ix,pblk
        BCALL point
        pop hl
        ld de,4
        add hl,de
        ld a,(pblk+4)
        ld (hl),a
        ret
.rdtime:
        call gettime
        ld (ix+0),l
        ld (ix+1),h
        ld (ix+2),e
        ld (ix+3),d
        ld (ix+4),0
        ret
.wrtime:
        ld l,(ix+0)
        ld h,(ix+1)
        ld e,(ix+2)
        ld d,(ix+3)
        di
        ld (timelo),hl
        ld (timehi),de
        ei
        ret

; ---------------------------------------------------------------------------------------------
;  CALL &FFxx: A = A%, L = X%, H = Y%, IY = address. The interpreter's OSRET collects A, H, L.
; ---------------------------------------------------------------------------------------------
G_OSDISP:
        push af
        push iy
        pop bc
        ld a,c
        cp 0EEh
        jr z,.wrch
        cp 0E3h
        jr z,.asci
        cp 0E7h
        jr z,.newl
        cp 0E0h
        jr z,.rdch
        cp 0F4h
        jr z,.byte
        cp 0F1h
        jr z,.word
        pop af
        ret
.asci:  pop af
        cp 13
        jr z,.nl
        jp G_OSWRCH
.newl:  pop af
.nl:    ld a,10
        call G_OSWRCH
        ld a,13
        jp G_OSWRCH
.wrch:  pop af
        jp G_OSWRCH
.rdch:  pop af
        jp G_OSRDCH
.byte:  pop af
        jp G_MOSBY
.word:  pop af
        jp G_MOSWD

; ---------------------------------------------------------------------------------------------
;  *FX a[,x[,y]] - HL points at the text after "FX"
; ---------------------------------------------------------------------------------------------
G_STARFX:
        call decnum
        push af
        call decnum
        ld l,a
        push hl
        call decnum
        pop hl
        ld h,a
        pop af
        jp G_MOSBY

decnum:                     ; skip spaces and commas, read a decimal number (0-255) into A
        ld a,(hl)
        cp ' '
        jr z,.sk
        cp ','
        jr nz,.d
.sk:    inc hl
        jr decnum
.d:     ld c,0
.l:     ld a,(hl)
        sub '0'
        cp 10
        jr nc,.e
        ld b,a
        ld a,c
        add a,a
        add a,a
        add a,c
        add a,a
        add a,b
        ld c,a
        inc hl
        jr .l
.e:     ld a,c
        ret

; ---------------------------------------------------------------------------------------------
;  Everything the interrupt handlers run or touch comes first: it must stay below 7800h, where
;  the ROM can be paged in. (The rest of the MOS only runs from BASIC, in the CP/M page.)
; ---------------------------------------------------------------------------------------------
        INCLUDE "sound.asm"
        INCLUDE "../build/tables.inc"
        ALIGN 8
keymat: DS 8                ; key matrix: bit set while the key is down
savctl2: DB 0
vecbase: DW 0
vecsave: DS 8
tfrac:  DB 0
timelo: DW 0
timehi: DW 0
kdead:  DW 0
tcnt:   DB 1
tk:     DB 1
tmode:  DB 0
spk:    DB 0
lfsr:   DB 1
    IFNDEF LITE
sndstyle: DB 0              ; *FX210: 0 melody priority, 1 off, 2 Electron style, 3 arpeggio
    ELSE
sndstyle: DB 2              ; lite: a single voice (0 and 2 are the same)
    ENDIF

sndch:  DS CH_SIZE*4
sndact: DB 0
s_chan: DB 0
s_amp:  DB 0
s_pit:  DB 0
s_dur:  DB 0
s_live: DB 0
s_arp:  DB 0
s_sel:  DB 0
s_cur:  DB 0FFh
toneon: DB 1                ; CTC 0 is making a tone (1 at start, so the first tone_off sets it up)
discio: DB 0                ; a BDOS file call is under way (G_DSKON/G_DSKOFF)
s_curp: DB 0
    IFNDEF LITE
envs:   DS 16*13
    ENDIF
ISR_END:
        ASSERT ISR_END < 7800h      ; interrupt code and data must be outside every ROM page

; ---- variables shared with the banked part, and the bank switch ---------------------------------
m7:     DB 0                ; 1 in MODE 7 (teletext on the HRG)
m7defer: DB 0               ; 1 while MODE 7 rows are waiting to be drawn
pblk:   DS 5
G_SCRAP: DS 32              ; scratch block for OSWORD calls from RML.Z80

G_VDUCH:                    ; E = character (from CMOS's WRCH)
        BCALL vduch
        ret

    IFNDEF LITE
; bk: CALL bk / DW target. Page the MOS block in at 8000h, switch to a private stack (BASIC's
; may be in 8000h-BFFFh), call the target with all registers passed through, and undo it all.
bk:     ex (sp),hl
        push af
        ld a,(hl)
        ld (bk_jp+1),a
        inc hl
        ld a,(hl)
        ld (bk_jp+2),a
        inc hl
        pop af
        ex (sp),hl          ; (SP) = return address after the DW
        push af
        ld a,(bkdepth)
        or a
        jr nz,.nest
        inc a
        ld (bkdepth),a
        pop af
        ld (bksp),sp
        ld sp,bkstack
        push af
        ld a,(bkblk)
        call bk_map
        pop af
        call bk_jp
        push af
        ld a,(bknorm)       ; the TPA's own block back
        call bk_map
        xor a
        ld (bkdepth),a
        pop af
        ld sp,(bksp)
        ret
.nest:  pop af
bk_jp:  jp 0

; bk_map: A = RAM block for slot 2 (8000h-BFFFh). The firmware keeps the memory map in a record
; (FF7Ah/FF7Bh, or FF7Ch/FF7Dh) and sets the slots from it again in its interrupt handlers, so
; the record is changed as well as the hardware.
bk_map: push bc
        push hl
        ld hl,(bkrec)
        ld c,a
        di
        ld a,(hl)
        and 0F0h
        or c
        ld (hl),a
        ld a,c
        ld bc,0218h
        out (c),a
        ei
        pop hl
        pop bc
        ret

bkdepth: DB 0
bkblk:  DB 0
bknorm: DB 3                ; slot 2's own block (CP/M: 1, 2, 3, 0 in slots 0-3)
bkrec:  DW 0FF7Bh
bksp:   DW 0
        DS 160
bkstack:

; bank_setup: the banked part goes in the RAM block holding the last 16K of drive M: (the 480Z's
; silicon disc: track n of M: is RAM block n). Those allocation blocks are marked as in use in
; CP/M's allocation vector, so files on M: never reach them; if they are in use already, stop.
bank_setup:
        ld hl,0FF7Bh        ; the firmware's record of the current map (FF7Eh <> 0: FF7Ah)
        ld a,(0FF7Eh)
        or a
        jr nz,.r
        ld hl,0FF7Dh
.r:     ld (bkrec),hl
        ld a,(hl)
        and 0Fh
        ld (bknorm),a
        ld c,25
        call BDOS
        ld (curdsk),a
        ld hl,(1)           ; BIOS SELDSK (WBOOT + 24): is there a drive M: at all?
        ld de,24
        add hl,de
        ld (.sel+1),hl
        ld c,12
        ld e,0
        call .sel
        push hl
        ld a,(curdsk)       ; put the BIOS back on the BDOS's drive
        ld c,a
        ld e,1
        call .sel
        pop hl
        ld a,h
        or l
        jp z,.fail
        call reserve_m
        jp nz,.fail
        di                  ; copy the banked part into its block, seen at 0000h for now
        ld a,(bkblk)        ; (the image itself runs past 8000h)
        ld bc,0018h
        out (c),a
        ld hl,BANKIMG
        ld de,0
        ld bc,BANKIMG_END-BANKIMG
        ldir
        ld hl,(bkrec)       ; slot 0's own block back
        dec hl
        ld a,(hl)
        and 0Fh
        ld bc,0018h
        out (c),a
        ei
        ret
.sel:   jp 0
.fail:  call G_MOSOFF0
        ld de,nobank
        ld c,9
        call BDOS
        rst 0

nobank: DB 13,10,"BBC BASIC needs the last 16K of drive M: to be free",13,10
        DB "(a 128K or 256K LINK 480Z). Make room on M:, or use BBCLITE.",13,10,"$"

; G_MOSRSV / reserve_m: log in drive M:, find its last 16K, mark it used. NZ if it is in use.
G_MOSRSV:
reserve_m:
        ld c,25
        call BDOS
        ld (curdsk),a
        ld c,14             ; select M: (logs it in)
        ld e,12
        call BDOS
        ld c,31             ; DPB
        call BDOS
        push hl
        pop ix
        ld c,27             ; allocation vector
        call BDOS
        push hl
        ld a,(curdsk)
        ld e,a
        ld c,14
        call BDOS
        pop hl              ; HL = ALV
        ld b,(ix+2)         ; BSH: block = 128 << BSH bytes; blocks per 16K = 128 >> BSH
        ld a,128
.b:     srl a
        djnz .b
        ld (bpt),a
        ld e,(ix+5)         ; DSM
        ld d,(ix+6)
        inc de              ; blocks on M:
        push de
        ld a,(bpt)          ; tracks of data = blocks / per-track
        ld c,a
        ld b,0
        ex de,hl
        push de
        ld d,0
        ld e,0
.t:     or a
        sbc hl,bc
        jr c,.td
        inc e
        jr .t
.td:    ld a,e              ; data tracks
        pop hl              ; ALV
        add a,(ix+13)       ; + reserved tracks (OFF) - 1 = the last track = its RAM block
        dec a
        ld (bkblk),a
        pop de              ; blocks on M:
        ld a,(bpt)          ; first block of the last track
        ld c,a
        ld b,0
        ex de,hl
        or a
        sbc hl,bc           ; HL = first block, DE = ALV
        ld a,(bpt)
        ld b,a              ; check them all free, then mark them
        push bc
        push hl
        push de
.ck:    call .bit
        and (hl)
        jr nz,.used
        pop de
        pop hl
        inc hl
        push hl
        push de
        djnz .ck
        pop de
        pop hl
        pop bc
        ld a,(bpt)          ; back to the first
        ld c,a
        ld b,0
        or a
        sbc hl,bc
        ld b,a
.mk:    push hl
        push de
        call .bit
        or (hl)
        ld (hl),a
        pop de
        pop hl
        inc hl
        djnz .mk
        xor a
        ret
.used:  pop de
        pop hl
        pop bc
        or 1
        ret
.bit:   ; block HL in the vector at DE -> HL = byte, A = mask (bit 7 = the first block)
        ld a,l
        and 7
        push af
        srl h
        rr l
        srl h
        rr l
        srl h
        rr l
        add hl,de
        pop af
        push bc
        ld b,a
        ld a,80h
        inc b
.m:     dec b
        jr z,.mx
        rrca
        jr .m
.mx:    pop bc
        ret

curdsk: DB 0
bpt:    DB 0
    ELSE
G_MOSRSV:
        ret
        INCLUDE "bankpart.asm"
    ENDIF
MOS_END:
