; =============================================================================================
;  MODE 7: teletext drawn on the HRG in high resolution (320x192, 4 colours).
;
;  The screen is kept as 25 rows of 40 bytes (m7buf), exactly what a BBC program wrote, and each
;  row is drawn from it with the SAA5050's rules: control codes 128-159 (or 0-31) take a cell and
;  set colours, graphics, separated/contiguous, hold, double height, conceal, background. A cell is
;  8 pixels wide and 7 or 8 lines high (25 rows in 192 lines).
;
;  The HR mode shows 4 colours at once. Slot 0 is black and slot 1 white; the other two are given
;  to colours as they appear. A colour with no free slot is drawn in the nearest one. Clearing or
;  scrolling the whole screen frees the slots and draws everything again.
; =============================================================================================

m7init:
        ld hl,m7buf
        ld de,m7buf+1
        ld bc,999
        ld (hl),' '
        ldir
        ld hl,m7kind
        ld b,25
.k:     ld (hl),0
        inc hl
        djnz .k
        xor a
        ld (m7defer),a
        ld hl,m7dirty
        ld (hl),a
        inc hl
        ld (hl),a
        inc hl
        ld (hl),a
        inc hl
        ld (hl),a
        ld hl,m7blank       ; the screen is about to be all black
        ld b,125
.b:     ld (hl),0FFh
        inc hl
        djnz .b
        call slot_reset
        xor a
        jp hrg_fill

slot_reset:                 ; slot 0 black, 1 white, 2 and 3 free
        ld hl,slotc
        ld (hl),0
        inc hl
        ld (hl),7
        inc hl
        ld (hl),0FFh
        inc hl
        ld (hl),0FFh
        ld c,0
        ld a,0
        call pal_set
        ld c,1
        ld a,7
        call pal_set
        ld c,2
        xor a
        call pal_set
        ld c,3
        xor a
        jp pal_set

; getslot: A = teletext colour 0-7 -> A = slot 0-3 (assigning a free slot if need be)
getslot:
        push bc
        push hl
        ld c,a
        ld hl,slotc
        ld b,0
.f:     ld a,(hl)
        cp c
        jr z,.got
        inc hl
        inc b
        ld a,b
        cp 4
        jr nz,.f
        ld hl,slotc         ; a free slot?
        ld b,0
.e:     ld a,(hl)
        cp 0FFh
        jr z,.new
        inc hl
        inc b
        ld a,b
        cp 4
        jr nz,.e
        ld hl,slotc         ; the nearest colour: fewest RGB bits different
        ld b,0
        ld e,4              ; best distance so far
        ld d,1
.n:     ld a,(hl)
        xor c
        push hl
        ld hl,BITS3
        add a,l
        ld l,a
        jr nc,.nc
        inc h
.nc:    ld a,(hl)
        pop hl
        cp e
        jr nc,.nx
        ld e,a
        ld d,b
.nx:    inc hl
        inc b
        ld a,b
        cp 4
        jr nz,.n
        ld a,1
        ld (colmiss),a
        ld a,d
        pop hl
        pop bc
        ret
.new:   ld (hl),c
        ld a,c
        ld c,b
        call pal_set
        ld a,b
        pop hl
        pop bc
        ret
.got:   ld a,b
        pop hl
        pop bc
        ret

BITS3:  DB 0,1,1,2,1,2,2,3

; ---------------------------------------------------------------------------------------------
m7rowaddr:                  ; A = row -> HL = m7buf + row*40 (keeps BC, DE)
        push de
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl           ; *8
        ld e,l
        ld d,h
        add hl,hl
        add hl,hl           ; *32
        add hl,de
        ld de,m7buf
        add hl,de
        pop de
        ret

m7get:  ld a,(cy)
        call m7rowaddr
        ld a,(cx)
        add a,l
        ld l,a
        jr nc,.n
        inc h
.n:     ld a,(hl)
        ret

; m7put - A = character at the cursor
m7put:  ld c,a
        ld a,(cy)
        call m7rowaddr
        ld a,(cx)
        add a,l
        ld l,a
        jr nc,.n
        inc h
.n:     ld b,(hl)           ; old
        ld (hl),c
        ld a,c
        and 7Fh
        cp 32
        jr c,.ctl
        ld a,b
        and 7Fh
        cp 32
        jr c,.ctl
        ld a,(cy)           ; ordinary character over ordinary character: just this cell
        call isdirty
        ret nz              ; (unless the row is waiting to be drawn anyway)
        ld a,(cx)
        ld b,a
        ld d,a
        ld a,(cy)
        ld c,a
        jp m7row
.ctl:   ld a,(cy)           ; a control code came or went: the rest of the row, and any rows
        call m7kinds        ; whose double-height state changed (m7kinds marks those dirty)
        ld a,(cy)
        call isdirty
        jr nz,.fl
        ld a,(cx)
        ld b,a
        ld d,39
        ld a,(cy)
        ld c,a
        call m7row
.fl:    ld a,(m7dirty+3)    ; rows below changed: draw them now unless output is being deferred
        ld hl,m7dirty
        or (hl)
        inc hl
        or (hl)
        inc hl
        or (hl)
        ret z
        ld a,(m7defer)
        or a
        ret nz
        jp m7flush

; ---- dirty rows: drawn later, all together --------------------------------------------------
dirtyptr:                   ; A = row -> HL -> its byte in m7dirty, B = its bit
        ld b,a
        rrca
        rrca
        rrca
        and 1Fh
        ld hl,m7dirty
        add a,l
        ld l,a
        jr nc,.n
        inc h
.n:     ld a,b
        and 7
        ld b,1
        ret z
.s:     sla b
        dec a
        jr nz,.s
        ret

isdirty:                    ; A = row -> NZ if waiting to be drawn
        push bc
        push hl
        call dirtyptr
        ld a,(hl)
        and b
        pop hl
        pop bc
        ret

setdirty:                   ; A = row
        push bc
        push hl
        call dirtyptr
        ld a,(hl)
        or b
        ld (hl),a
        ld a,(m7defer)      ; note when deferring began
        or a
        jr nz,.x
        inc a
        ld (m7defer),a
        ld hl,(timelo)
        ld (m7dt),hl
.x:     pop hl
        pop bc
        ret

; m7maybe: draw the dirty rows if they have waited 20 cs or more
m7maybe:
        ld a,(m7defer)
        or a
        ret z
        ld hl,(timelo)
        ld de,(m7dt)
        or a
        sbc hl,de
        ld de,(m7ivl)
        or a
        sbc hl,de
        ret c
m7flush:                    ; draw every dirty row now, with the HRG memory open
        ld a,(m7defer)
        or a
        jr nz,.go
        ld hl,m7dirty       ; (rows can be dirty without deferring, from m7put)
        ld a,(hl)
        inc hl
        or (hl)
        inc hl
        or (hl)
        inc hl
        or (hl)
        ret z
.go:    ld hl,(timelo)
        ld (m7t0),hl
        ld a,(hopen)
        push af
        call hrg_open
        ld a,(m7dirty)      ; all 25 rows, and a colour was missing: choose the colours afresh
        ld hl,m7dirty+1
        and (hl)
        inc hl
        and (hl)
        cp 0FFh
        jr nz,.nopick
        ld a,(m7dirty+3)
        and 1
        jr z,.nopick
        ld a,(colmiss)
        or a
        call nz,m7pick
.nopick:
        ld c,0
.r:     ld a,c
        call isdirty
        jr z,.nx
        push bc
        ld b,0
        ld d,39
        call m7row
        pop bc
.nx:    inc c
        ld a,c
        cp 25
        jr nz,.r
        xor a
        ld hl,m7dirty
        ld (hl),a
        inc hl
        ld (hl),a
        inc hl
        ld (hl),a
        inc hl
        ld (hl),a
        ld (m7defer),a
        ld hl,(timelo)      ; wait twice as long as this took before drawing again
        ld de,(m7t0)        ; (at least 20 cs, at most 2 s)
        or a
        sbc hl,de
        add hl,hl
        ld de,20
        call cmp16x
        jr c,.i1
        ex de,hl
.i1:    ld de,200
        call cmp16x
        jr nc,.i2
        ex de,hl
.i2:    ld (m7ivl),hl
        pop af
        or a
        ret nz
        jp hrg_close

; m7kinds: work out each row's double-height kind (0 normal, 1 upper, 2 lower) from row A on.
; Rows whose kind changes are marked dirty.
m7kinds:
        ld c,a
.r:     ld a,c
        cp 25
        ret z
        ld b,0              ; kind
        or a
        jr z,.top
        ld hl,m7kind-1
        ld e,c
        ld d,0
        add hl,de
        ld a,(hl)
        cp 1
        ld b,2
        jr z,.set
.top:   ld b,0
        ld a,c
        call m7rowaddr
        ld e,40
.s:     ld a,(hl)
        and 7Fh
        cp 13
        jr z,.dh
        inc hl
        dec e
        jr nz,.s
        jr .set
.dh:    ld b,1
.set:   ld hl,m7kind
        ld e,c
        ld d,0
        add hl,de
        ld a,(hl)
        cp b
        jr z,.same
        ld (hl),b
        ld a,c
        call setdirty
.same:  inc c
        jr .r

; ---------------------------------------------------------------------------------------------
;  Draw row C, columns B..D, of the teletext screen
; ---------------------------------------------------------------------------------------------
m7row:
        ld a,b
        ld (rc0),a
        ld a,d
        ld (rc1),a
        ld a,c
        ld (rrow),a
        ld hl,m7kind
        ld e,c
        ld d,0
        add hl,de
        ld a,(hl)
        ld (rkind),a
        ld hl,M7TOP
        add hl,de
        ld a,(hl)
        ld (rtop),a
        inc hl
        sub (hl)
        neg
        ld (rh),a           ; 7 or 8
        cp 8
        ld hl,M7BAND8
        jr z,.b
        ld hl,M7BAND7
.b:     ld (rband),hl
        xor a               ; the row's starting state
        ld (sgfx),a
        ld (ssep),a
        ld (shold),a
        ld (sheld),a
        ld (sdbl),a
        ld (sconc),a
        ld (sbg),a
        ld (skeyok),a
        ld a,7
        ld (sfg),a
        ld a,c
        call m7rowaddr
        ld (rptr),hl
        xor a
        ld (rcol),a
.col:   ld hl,(rptr)
        ld a,(hl)
        inc hl
        ld (rptr),hl
        and 7Fh
        ld (rch),a
        cp 32
        jp nc,.print
        ; ---- control code: set-at effects first
        cp 0Ch
        jr nz,.a1
        xor a
        ld (sdbl),a
        ld (sheld),a
.a1:    ld a,(rch)
        cp 18h
        jr nz,.a2
        ld a,1
        ld (sconc),a
.a2:    ld a,(rch)
        cp 19h
        jr nz,.a3
        xor a
        ld (ssep),a
.a3:    ld a,(rch)
        cp 1Ah
        jr nz,.a4
        ld a,1
        ld (ssep),a
.a4:    ld a,(rch)
        cp 1Ch
        jr nz,.a5
        xor a
        ld (sbg),a
        ld (skeyok),a
.a5:    ld a,(rch)
        cp 1Dh
        jr nz,.a6
        ld a,(sfg)
        ld (sbg),a
        xor a
        ld (skeyok),a
.a6:    ld a,(rch)
        cp 1Eh
        jr nz,.a7
        ld a,1
        ld (shold),a
.a7:    ; the cell shows the held mosaic or a space
        ld a,(shold)
        ld hl,sgfx
        and (hl)
        jr z,.sp
        ld a,(sheld)
        ld (rmos),a
        ld a,(sheldsep)
        ld (rmsep),a
        ld a,2
        jr .cell
.sp:    xor a
.cell:  ld (rtype),a        ; 0 space, 1 alpha, 2 mosaic
        call m7cell
        ; set-after effects
        ld a,(rch)
        or a
        jr z,.next
        cp 8
        jr nc,.b1
        ld (sfg),a          ; alpha colour
        xor a
        ld (skeyok),a
        ld (sgfx),a
        ld (sconc),a
        ld (sheld),a
        jr .next
.b1:    cp 11h
        jr c,.b2
        cp 18h
        jr nc,.b2
        sub 10h
        ld (sfg),a          ; graphics colour
        xor a
        ld (skeyok),a
        ld a,1
        ld (sgfx),a
        xor a
        ld (sconc),a
        jr .next
.b2:    cp 0Dh
        jr nz,.b3
        ld a,1
        ld (sdbl),a
        xor a
        ld (sheld),a
        jr .next
.b3:    cp 1Fh
        jr nz,.next
        xor a
        ld (shold),a
        jr .next
        ; ---- printing character
.print: ld b,a
        ld a,(sgfx)
        or a
        jr z,.alpha
        bit 5,b
        jr z,.alpha         ; 40h-5Fh "blast through" as letters
        ld a,b
        and 1Fh
        bit 6,b
        jr z,.m
        or 20h
.m:     ld (rmos),a
        ld (sheld),a
        ld a,(ssep)
        ld (rmsep),a
        ld (sheldsep),a
        ld a,2
        jr .pc
.alpha: ld a,1
.pc:    ld (rtype),a
        call m7cell
.next:  ld a,(rcol)
        ld hl,rc1
        cp (hl)
        ret nc
        inc a
        ld (rcol),a
        jp .col

; m7cell - draw (or skip, if left of rc0) the current cell
m7cell:
        ld a,(rc0)
        ld b,a
        ld a,(rcol)
        cp b
        ret c
        ld a,(sconc)
        or a
        jr z,.nc
        xor a
        ld (rtype),a
.nc:    ld a,(rkind)        ; on the lower row of double height only double cells show
        cp 2
        jr nz,.k
        ld a,(sdbl)
        or a
        jr nz,.k
        xor a
        ld (rtype),a
.k:     ld a,(skeyok)
        or a
        call z,mkkey
        ; is the cell blank (all background, background black)?
        ld a,(skey)
        and 3
        jr nz,.ink
        ld a,(rtype)
        or a
        jr z,.blank
        dec a
        jr nz,.mos
        ld a,(rch)
        cp ' '
        jr z,.blank
        jr .ink
.mos:   ld a,(rmos)
        or a
        jr nz,.ink
.blank: call blankbit       ; already blank on the screen: nothing to do
        ld a,(hl)
        and b
        ret nz
        ld a,(hl)
        or b
        ld (hl),a
        xor a
        ld (rtype),a
        jr .draw
.ink:   call blankbit
        ld a,b
        cpl
        and (hl)
        ld (hl),a
.draw:  call m7build        ; cellpat = the cell's lines (1 bit a pixel)
        ld a,(skey)         ; nibble -> HR byte table for these colours
        rlca
        rlca
        rlca
        rlca
        ld (rkey16),a
        ld a,(rtop)
        ld (rline),a
        ld a,(rcol)
        add a,a
        ld (rhx),a
        ld hl,cellpat
        ld a,(rh)
        ld b,a
.ln:    push bc
        ld a,(hl)
        inc hl
        push hl
        ld c,a
        rrca
        rrca
        rrca
        rrca
        and 0Fh
        ld b,a
        ld a,(rkey16)
        or b
        ld hl,NIBTAB
        add a,l
        ld l,a
        adc a,h
        sub l
        ld h,a
        ld d,(hl)           ; left 4 pixels
        ld a,c
        and 0Fh
        ld b,a
        ld a,(rkey16)
        or b
        ld hl,NIBTAB
        add a,l
        ld l,a
        adc a,h
        sub l
        ld h,a
        ld e,(hl)           ; right 4 pixels
        ld a,(rline)
        out (HY),a
        inc a
        ld (rline),a
        ld a,(rhx)
        out (HX),a
        ld c,a
        inc c
        ld a,(hopen)
        or a
        call z,hsync
        ld a,d
        out (HD),a
        ld a,c
        out (HX),a
        ld a,e
        out (HD),a
        pop hl
        pop bc
        djnz .ln
        ret

; blankbit: HL -> the byte of m7blank for (rrow, rcol), B = its bit
blankbit:
        ld a,(rrow)
        ld l,a
        add a,a
        add a,a
        add a,l             ; row*5
        ld l,a
        ld a,(rcol)
        ld b,a
        rrca
        rrca
        rrca
        and 1Fh
        add a,l
        ld l,a
        ld h,0
        push de
        ld de,m7blank
        add hl,de
        pop de
        ld a,b
        and 7
        ld b,1
        ret z
.s:     sla b
        dec a
        jr nz,.s
        ret

; mkkey: skey = foreground slot * 4 + background slot for the current colours
mkkey:  push bc
        push hl
        ld a,(sbg)
        call getslot
        ld c,a
        ld a,(sfg)
        call getslot
        cp c
        jr nz,.cols
        ld a,(sfg)          ; same slot as the background: use black or white instead
        ld hl,sbg
        cp (hl)
        jr z,.cols0
        ld a,c
        or a
        ld a,1
        jr z,.cols
        xor a
        jr .cols
.cols0: ld a,c
.cols:  add a,a
        add a,a
        or c
        ld (skey),a
        ld a,1
        ld (skeyok),a
        pop hl
        pop bc
        ret

; m7build: cellpat[0..h-1] = the current cell's pixels, line by line (bit 7 = left)
m7build:
        ld de,cellpat
        ld a,(rtype)
        or a
        jr nz,.nz
        ld b,8
.z:     ld (de),a
        inc de
        djnz .z
        ret
.nz:    ld a,(sdbl)         ; double height: line offset into the doubled cell (top 0, lower h)
        or a
        jr z,.sgl
        ld a,(rkind)
        cp 2
        ld a,0
        jr nz,.top
        ld a,(rh)
.top:   ld (roff),a
        ld a,1
.sgl:   ld (rdbl),a
        ld a,(rtype)
        cp 1
        jr nz,.mos
        ld a,(rch)          ; alpha: HL -> the font
        sub 32
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ld bc,FONT
        add hl,bc
        ld a,(rdbl)
        or a
        jr nz,.adbl
        ld bc,8
        ldir
        ret
.adbl:  ld a,(rh)
        ld b,a
        ld a,(roff)
        ld c,a
.ad:    push hl
        ld a,c
        srl a
        add a,l
        ld l,a
        jr nc,.ad1
        inc h
.ad1:   ld a,(hl)
        ld (de),a
        inc de
        pop hl
        inc c
        djnz .ad
        ret
.mos:   ; the three band bytes
        ld a,(rmos)
        ld c,a
        ld hl,rbands
        ld b,3
.bb:    xor a
        bit 0,c
        jr z,.b1
        ld a,0F0h
.b1:    bit 1,c
        jr z,.b2
        or 0Fh
.b2:    ld (hl),a
        inc hl
        srl c
        srl c
        djnz .bb
        ld a,(rh)
        ld b,a
        ld c,0              ; line
.ml:    ld a,(rdbl)
        or a
        ld a,c
        jr z,.m1
        ld hl,roff
        add a,(hl)
        srl a
.m1:    ld hl,(rband)       ; band of this line
        add a,l
        ld l,a
        jr nc,.m2
        inc h
.m2:    ld a,(hl)
        push af
        and 3
        ld hl,rbands
        add a,l
        ld l,a
        jr nc,.m3
        inc h
.m3:    ld l,(hl)           ; band byte
        pop af
        ld h,a
        ld a,(rmsep)
        or a
        ld a,l
        jr z,.m5
        bit 7,h             ; separated: gaps at the left of each sixel and under each band
        jr z,.m4
        xor a
.m4:    and 77h
.m5:    ld (de),a
        inc de
        inc c
        djnz .ml
        ret

; ---------------------------------------------------------------------------------------------
;  Clearing and scrolling
; ---------------------------------------------------------------------------------------------
m7cls:  call fullwin
        jr nz,.part
        call m7init
        jp vhome
.part:  ld a,(wt)
        ld c,a
.r:     push bc
        call m7clrrow
        pop bc
        ld a,(wb)
        cp c
        jr z,.d
        inc c
        jr .r
.d:     call vhome
        jp m7redraw_win

m7clrrow:                   ; blank row C between wl and wr in the buffer
        ld a,c
        call m7rowaddr
        ld a,(wl)
        ld e,a
        ld d,0
        add hl,de
        ld a,(wr)
        sub e
        inc a
        ld b,a
.c:     ld (hl),' '
        inc hl
        djnz .c
        ret

m7scrollup:
        ld a,(wt)
        ld c,a
.r:     ld a,(wb)
        cp c
        jr z,.last
        ld a,c
        inc a
        call m7rowaddr
        push hl
        ld a,c
        call m7rowaddr
        ex de,hl
        pop hl
        call m7cpyrow
        inc c
        jr .r
.last:  call m7clrrow
        jr m7redraw_win

m7scrolldown:
        ld a,(wb)
        ld c,a
.r:     ld a,(wt)
        cp c
        jr z,.last
        ld a,c
        dec a
        call m7rowaddr
        push hl
        ld a,c
        call m7rowaddr
        ex de,hl
        pop hl
        call m7cpyrow
        dec c
        jr .r
.last:  call m7clrrow
        jr m7redraw_win

m7cpyrow:                   ; copy columns wl..wr of the row at HL to the row at DE
        push bc
        ld a,(wl)
        ld c,a
        ld b,0
        add hl,bc
        ex de,hl
        add hl,bc
        ex de,hl
        ld a,(wr)
        sub c
        inc a
        ld c,a
        ldir
        pop bc
        ret

; Draw the rows of the text window again (whole rows: a row's state runs from its left edge),
; and any rows below whose double-height state changed. With the HRG memory open: fast, but the
; graphics blink.
m7redraw_win:
        ld a,(wt)
        ld c,a
.r:     ld a,c
        call setdirty
        ld a,(wb)
        cp c
        jr z,.k
        inc c
        jr .r
.k:     ld a,(wt)
        call m7kinds
        jp m7maybe

; ---------------------------------------------------------------------------------------------
;  Cursor: a white line along the bottom of the cell
; ---------------------------------------------------------------------------------------------
m7curs_on:
        ld a,7
        call getslot
        ld e,a
        add a,a
        add a,a
        or e
        ld e,a
        add a,a
        add a,a
        add a,a
        add a,a
        or e
        ld e,a              ; slot in all four pixels
        ld a,(cy)
        ld l,a
        ld h,0
        ld bc,M7TOP+1
        add hl,bc
        ld a,(hl)
        dec a
        out (HY),a
        ld a,(cx)
        add a,a
        out (HX),a
        ld c,a
        inc c
        call hsync
        ld a,e
        out (HD),a
        ld a,c
        out (HX),a
        ld a,e
        out (HD),a
        ld a,(cy)           ; the cell is no longer blank
        ld (rrow),a
        ld a,(cx)
        ld (rcol),a
        call blankbit
        ld a,b
        cpl
        and (hl)
        ld (hl),a
        ret

m7curs_off:
        ld a,(cy)
        call isdirty
        ret nz
        ld a,(cx)
        ld b,a
        ld d,a
        ld a,(cy)
        ld c,a
        jp m7row

; ---------------------------------------------------------------------------------------------
;  Choosing the colours: count the cells each colour covers (as foreground of a visible
;  character or mosaic, or as background) and give slots 1-3 to the three most used colours.
; ---------------------------------------------------------------------------------------------
m7pick: ld hl,ccount
        ld b,16
.z:     ld (hl),0
        inc hl
        djnz .z
        xor a
        ld (colmiss),a
        ld hl,m7buf
        ld c,25
.row:   ld d,7              ; fg
        ld e,0              ; bg
        ld b,40
        xor a
        ld (sgfx),a
.cell:  ld a,(hl)
        inc hl
        and 7Fh
        cp 32
        jr nc,.pr
        cp 1Ch              ; control code: set-at, then count the background, then set-after
        jr nz,.c1
        ld e,0
.c1:    cp 1Dh
        jr nz,.c2
        ld e,d
.c2:    push af
        ld a,e
        call .bgc
        pop af
        or a
        jr z,.nx
        cp 8
        jr nc,.c3
        ld d,a
        xor a
        ld (sgfx),a
        jr .nx
.c3:    cp 11h
        jr c,.nx
        cp 18h
        jr nc,.nx
        sub 10h
        ld d,a
        ld a,1
        ld (sgfx),a
        jr .nx
.pr:    push af
        ld a,e
        call .bgc
        pop af
        cp 32
        jr z,.nx
        cp 60h              ; an empty mosaic shows nothing either
        jr nz,.vis
        ld a,(sgfx)
        or a
        jr nz,.nx
.vis:   ld a,d
        call .add
.nx:    djnz .cell
        dec c
        jr nz,.row
        ; the three biggest counts among colours 1-7 (black always has slot 0)
        ld hl,slotc
        ld (hl),0
        ld b,3
.pick:  push bc
        push hl
        ld hl,ccount+2      ; colour 1
        ld c,1
        ld de,0             ; best count
        ld b,0FFh           ; best colour
.f:     push bc
        ld c,(hl)
        inc hl
        ld b,(hl)
        inc hl
        ex de,hl            ; HL = best, BC = this count
        or a
        sbc hl,bc
        add hl,bc
        ex de,hl
        jr nc,.nb           ; best >= this
        ld d,b
        ld e,c
        pop bc
        ld b,c
        jr .nf
.nb:    pop bc
.nf:    inc c
        ld a,c
        cp 8
        jr nz,.f
        pop hl
        inc hl
        ld (hl),b           ; colour (or FF: none left)
        ld a,b
        cp 0FFh
        jr z,.np
        add a,a             ; don't pick it again
        push hl
        ld hl,ccount
        add a,l
        ld l,a
        jr nc,.ad
        inc h
.ad:    ld (hl),0
        inc hl
        ld (hl),0
        pop hl
.np:    pop bc
        djnz .pick
        ld a,(slotc+1)      ; nothing in colour at all: keep white in slot 1
        cp 0FFh
        jr nz,.pal
        ld a,7
        ld (slotc+1),a
.pal:   ld hl,slotc
        ld c,0
.p:     ld a,(hl)
        cp 0FFh
        jr nz,.p1
        xor a
.p1:    call pal_set
        inc hl
        inc c
        ld a,c
        cp 4
        jr nz,.p
        ret
.bgc:   or a                ; count a background colour (not black)
        ret z
.add:   push hl             ; ccount[A]++
        add a,a
        ld hl,ccount
        add a,l
        ld l,a
        jr nc,.a1
        inc h
.a1:    inc (hl)
        jr nz,.a2
        inc hl
        inc (hl)
.a2:    pop hl
        ret

; m7rebal: if a colour had to be approximated, choose the colours again and redraw
m7rebal:
        ld a,(colmiss)
        or a
        ret z
        ld hl,slotc
        ld de,slotsav
        ld bc,4
        ldir
        call hrg_open
        call m7pick
        call hrg_close
        ld hl,slotc
        ld de,slotsav
        ld b,4
.c:     ld a,(de)
        cp (hl)
        jr nz,.redraw
        inc hl
        inc de
        djnz .c
        ret
.redraw:
        ld hl,m7dirty
        ld (hl),0FFh
        inc hl
        ld (hl),0FFh
        inc hl
        ld (hl),0FFh
        inc hl
        ld (hl),1
        ld a,1
        ld (m7defer),a
        call m7flush
        xor a
        ld (colmiss),a
        ret
