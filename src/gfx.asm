; =============================================================================================
;  Graphics on the HRG board.
;  Device coordinates: x from the left (0..W-1), y from the bottom (0..H-1).
;  BBC modes map 1280x1024 onto W x 192 (or 96); the 480Z modes 8-13 map 1280x768 exactly
;  (4 units a line, so pixels come out square-ish and no rounding is lost).
; =============================================================================================

PALVAL: DB 00h,40h,80h,0C0h,10h,50h,90h,0D0h   ; BBC colour 0-7 -> 480Z palette value

; ---- HRG mode, memory access, blanks ---------------------------------------------------------
hrg_mode:                   ; A = mode byte (memory closed)
        ld (hmode),a
        out (HC),a
        ret

hrg_open:                   ; open HRG memory (the graphics blank meanwhile)
        ld a,1
        ld (hopen),a
        ld a,(hmode)
        and 0BFh
        out (HC),a
        ret

hrg_close:
        xor a
        ld (hopen),a
        ld (popen),a
        ld a,(hmode)
        out (HC),a
        ret

; Paced bulk access (hopen = 2): the memory is opened only in the frame blank, so the picture
; never blanks; pace (called before each access) waits for the next frame blank when need be.
hrg_paced:
        ld a,(hopen)
        or a
        ret nz              ; already open or paced: carry on as we are
        ld a,2
        ld (hopen),a
        xor a
        ld (popen),a
        ret

pace:   in a,(HC)
        and 2
        jr z,.out
        ld a,(popen)        ; in the frame blank: open if not yet
        or a
        ret nz
.open:  ld a,(hmode)
        and 0BFh
        out (HC),a
        ld a,1
        ld (popen),a
        ret
.out:   ld a,(popen)        ; the blank is over: close, wait for the next one
        or a
        jr z,.w
        ld a,(hmode)
        out (HC),a
        xor a
        ld (popen),a
.w:     in a,(HC)
        and 2
        jr z,.w
        jr .open

hrg_show:                   ; show MR page dpage
        ld a,(gtype)
        cp 3
        ret nz
        ld a,(dpage)
        add a,a
        add a,a
        add a,a
        or HM_MR
        ld (hmode),a
        ld b,a
        ld a,(hopen)
        dec a
        ld a,b
        jr nz,.c
        and 0BFh
.c:     out (HC),a
        ret

vsync:                      ; return at the start of the frame blank
        in a,(HC)
        and 2
        jr nz,vsync
.b:     in a,(HC)
        and 2
        jr z,.b
        ret

hrg_fill:                   ; fill all 192 HRG lines with byte A, memory open
        push af
        call hrg_open
        pop af
        ld e,a
        ld d,0
.r:     ld a,d
        out (HY),a
        ld b,80
        ld c,HD
.c:     dec b
        ld a,b
        out (HX),a
        out (c),e
        jr nz,.c
        inc d
        ld a,d
        cp 192
        jr nz,.r
        jp hrg_close

hrg_clear:                  ; clear the whole graphics screen to logical colour A
        call colbyte
        jr hrg_fill

colbyte:                    ; logical colour A -> A = byte with every pixel that colour
        ld hl,gcmask
        and (hl)
        ld c,a
        ld a,(gtype)
        cp 1
        jr z,.ehr
        cp 2
        jr z,.hr
        ld a,c              ; MR: left pixel bits 5,4,1,0; right 7,6,3,2
        and 0Ch
        add a,a
        add a,a
        ld b,a
        ld a,c
        and 3
        or b
        ld b,a
        add a,a
        add a,a
        or b
        ret
.ehr:   ld a,c
        or a
        ret z
        ld a,0FFh
        ret
.hr:    ld a,c
        and 3
        ld b,a
        add a,a
        add a,a
        or b
        ld b,a
        add a,a
        add a,a
        add a,a
        add a,a
        or b
        ret

; pal_set: C = palette entry, A = BBC colour 0-7 (in the frame blank unless the memory is open)
pal_set:
        push bc
        push de
        push hl
        and 7
        ld e,a
        ld d,0
        ld hl,PALVAL
        add hl,de
        ld a,(hl)
        cpl
        ld e,a
        ; Which entries: on the real board a 320x192 pixel (2 bits) is shown through entries n, n+4,
        ; n+8, n+12 (alternate columns use different ones) and a 640x192 pixel through every other
        ; entry, so the colour goes in all of them. 160x96 uses the 16 entries directly.
        ld b,1              ; B = how many entries, D = step between them
        ld d,0
        ld a,(m7)
        or a
        jr nz,.hr
        ld a,(gtype)
        cp 2
        jr z,.hr
        cp 1
        jr nz,.one
        ld b,8              ; 640x192
        ld d,2
        ld a,c
        and 1
        ld c,a
        jr .one
.hr:    ld b,4              ; 320x192 and MODE 7
        ld d,4
        ld a,c
        and 3
        ld c,a
.one:   di                  ; (as RM's BASIC: nothing may delay the writes past the frame blank)
        ld a,(hopen)
        cp 1
        call nz,vsync
.w:     ld a,e
        out (HY),a
        ld a,c
        and 0Fh
        out (HC),a
        or 80h
        out (HC),a
        and 7Fh
        out (HC),a
        ld a,c
        add a,d
        ld c,a
        djnz .w
        xor a               ; (paced access: the memory is closed now)
        ld (popen),a
        ld a,(hmode)
        ld b,a
        ld a,(hopen)
        dec a
        ld a,b
        jr nz,.c
        and 0BFh
.c:     out (HC),a
        ei
        pop hl
        pop de
        pop bc
        ret

; ---- mode set-up ------------------------------------------------------------------------------
GEOM:   ; per graphics type 1-3: xsh, W lo, W hi, H, ysh BBC, ysh native
        DB 1, low 640, high 640, 192, 4, 2
        DB 2, low 320, high 320, 192, 4, 2
        DB 3, low 160, high 160, 96, 5, 3

gfx_mode:
        ld a,(gtype)
        or a
        jr z,.none
        dec a
        ld e,a
        add a,a
        add a,e
        add a,a
        ld e,a
        ld d,0
        ld hl,GEOM
        add hl,de
        ld a,(hl)
        ld (xsh),a
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        dec de
        ld (gwmax),de       ; W-1
        inc hl
        ld a,(hl)
        dec a
        ld (ghmax),a        ; H-1
        inc hl
        ld b,(hl)
        inc hl
        ld a,(gnative)
        or a
        ld a,3
        jr z,.bbc
        ld b,(hl)
        ld a,1
.bbc:   ld (ymul),a
        ld a,b
        ld (ysh),a
        call vdu26          ; windows, origin, cursors
        call gfx_defcols
        call pal_default
        xor a
        call hrg_fill
        ld a,(hmode)
        jp hrg_mode
.none:  ld a,(m7)           ; text only (MODE 3, 6) or teletext (7)
        or a
        ld a,HM_OFF
        jr z,.off
        ld a,HM_HR
.off:   call hrg_mode
        jp vdu26

gfx_defcols:
        xor a
        ld (tbg),a
        ld (gbgc),a
        ld (gfga),a
        ld (gbga),a
        ld a,(gcmask)
        cp 15
        jr nz,.c
        ld a,7
.c:     ld (tfg),a
        ld (gfgc),a
        ret

DEFPAL4: DB 0,1,3,7         ; black, red, yellow, white
pal_default:
        ld a,(gtype)
        or a
        ret z
        cp 1
        jr z,.two           ; 640x192: black and white
        ld a,(gcmask)
        cp 1
        jr z,.two
        cp 3
        jr z,.four
        ld c,0              ; 16 colours: 0-7, and 8-15 as 0-7 (no flashing)
.s:     ld a,c
        call pal_set
        inc c
        ld a,c
        cp 16
        jr nz,.s
.x:     ret
.two:   ld c,0              ; 2 colours: black and white (pal_set fills the other entries)
        xor a
        call pal_set
        ld c,1
        ld a,7
        jp pal_set
.four:  ld hl,DEFPAL4
        ld c,0
.f:     ld a,(hl)
        call pal_set
        inc hl
        inc c
        ld a,c
        cp 4
        jr nz,.f
        ld a,(gtype)        ; MR with 4 colours: the other 12 entries repeat them
        cp 3
        ret nz
.f2:    ld a,c
        and 3
        ld e,a
        ld d,0
        ld hl,DEFPAL4
        add hl,de
        ld a,(hl)
        call pal_set
        inc c
        ld a,c
        cp 16
        jr nz,.f2
        ret

gwin_full:
        ld hl,0
        ld (gwl),hl
        ld (gwb),hl
        ld hl,(gwmax)
        ld (gwr),hl
        ld a,(ghmax)
        ld l,a
        ld h,0
        ld (gwt),hl
        ret

; ---- coordinates -----------------------------------------------------------------------------
devx:                       ; HL = absolute logical x -> HL = device x
        ld a,(xsh)
        ld b,a
.s:     sra h
        rr l
        djnz .s
        ret

devy:                       ; HL = absolute logical y -> HL = device y (from the bottom)
        ld a,(ymul)
        cp 1
        jr z,.n
        ld d,h
        ld e,l
        add hl,hl
        add hl,de
.n:     ld a,(ysh)
        ld b,a
.s:     sra h
        rr l
        djnz .s
        ret

; ---- VDU 16-19, 24, 29 -------------------------------------------------------------------------
vclg:   ld a,(gtype)
        or a
        ret z
        cp 3                ; whole window, plain colour, not 160x96 (two pages): clear at once
        jr z,.rect
        ld a,(gbga)
        or a
        jr nz,.rect
        ld hl,(gwl)
        ld a,h
        or l
        jr nz,.rect
        ld hl,(gwb)
        ld a,h
        or l
        jr nz,.rect
        ld hl,(gwr)
        ld de,(gwmax)
        or a
        sbc hl,de
        jr nz,.rect
        ld a,(gwt)
        ld hl,ghmax
        cp (hl)
        jr nz,.rect
        ld a,(gbgc)
        jp hrg_clear
.rect:  ld a,(gbgc)
        ld (ccol),a
        ld a,(gbga)
        ld (cact),a
        call colbyte_c      ; the background's pixel pattern (else hspan used the last PLOT's colour)
        ld hl,(gwl)
        ld (ax),hl
        ld hl,(gwb)
        ld (ay),hl
        ld hl,(gwr)
        ld (bx),hl
        ld hl,(gwt)
        ld (by),hl
        jp rectfill

vcol:   ld a,(vqb)          ; COLOUR n
        ld hl,gcmask
        bit 7,a
        jr nz,.bg
        and (hl)
        ld (tfg),a
        ret
.bg:    and (hl)
        ld (tbg),a
        ret

vgcol:  ld a,(vqb+1)        ; GCOL a,c
        ld b,a
        ld a,(vqb)
        ld c,a
        ld hl,gcmask
        ld a,b
        bit 7,a
        jr nz,.bg
        and (hl)
        ld (gfgc),a
        ld a,c
        ld (gfga),a
        ret
.bg:    and (hl)
        ld (gbgc),a
        ld a,c
        ld (gbga),a
        ret

vpal:   ld a,(gtype)        ; VDU 19,l,p,r,g,b
        or a
        ret z
        ld a,(vqb)
        ld hl,gcmask
        and (hl)
        ld c,a
        ld a,(vqb+1)
        cp 16
        ret nc
        jp pal_set

vgwin:  ld a,(gtype)        ; VDU 24,l;b;r;t;
        or a
        ret z
        ld hl,(vqb)
        ld de,(orgx)
        add hl,de
        call devx
        ld (t0x),hl         ; l
        ld hl,(vqb+4)
        ld de,(orgx)
        add hl,de
        call devx
        ld (t1x),hl         ; r
        ld hl,(vqb+2)
        ld de,(orgy)
        add hl,de
        call devy
        ld (t0y),hl         ; b
        ld hl,(vqb+6)
        ld de,(orgy)
        add hl,de
        call devy
        ld (t1y),hl         ; t
        ld hl,(t0x)         ; 0 <= l <= r <= W-1
        bit 7,h
        ret nz
        ld hl,(t1x)
        ld bc,(t0x)
        call cmp16
        ret c
        ld hl,(gwmax)
        ld bc,(t1x)
        call cmp16
        ret c
        ld hl,(t0y)         ; 0 <= b <= t <= H-1
        bit 7,h
        ret nz
        ld hl,(t1y)
        ld bc,(t0y)
        call cmp16
        ret c
        ld a,(ghmax)
        ld l,a
        ld h,0
        ld bc,(t1y)
        call cmp16
        ret c
        ld hl,(t0x)
        ld (gwl),hl
        ld hl,(t1x)
        ld (gwr),hl
        ld hl,(t0y)
        ld (gwb),hl
        ld hl,(t1y)
        ld (gwt),hl
        ret

vorig:  ld hl,(vqb)         ; VDU 29,x;y;
        ld (orgx),hl
        ld hl,(vqb+2)
        ld (orgy),hl
        ret

; ---- VDU 25: PLOT ------------------------------------------------------------------------------
vplot:  ld a,(gtype)
        or a
        ret z
        ld a,(vqb)
        ld (pk),a
        ld hl,(vqb+1)       ; x
        ld de,(vqb+3)       ; y
        bit 2,a
        jr z,.rel
        ld bc,(orgx)
        add hl,bc
        ex de,hl
        ld bc,(orgy)
        add hl,bc
        ex de,hl
        jr .abs
.rel:   ld bc,(gx)
        add hl,bc
        ex de,hl
        ld bc,(gy)
        add hl,bc
        ex de,hl
.abs:   ld (nx),hl
        ld (ny),de
        ld a,(pk)           ; colour and action from bits 0-1
        and 3
        jr z,.move
        cp 1
        jr nz,.n1
        ld a,(gfgc)
        ld (ccol),a
        ld a,(gfga)
        jr .ca
.n1:    cp 3
        jr nz,.n2
        ld a,(gbgc)
        ld (ccol),a
        ld a,(gbga)
        jr .ca
.n2:    ld a,(gcmask)
        ld (ccol),a
        ld a,4              ; logical inverse
.ca:    ld (cact),a
        call colbyte_c
        ld a,(pk)
        and 0F8h
        rrca
        rrca
        rrca                ; group 0-31
        add a,a
        ld e,a
        ld d,0
        ld hl,PLOTJMP
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ld de,.move
        push de
        jp (hl)
.move:  ld hl,(gx)          ; the graphics cursor moves on
        ld (gpx),hl
        ld hl,(gy)
        ld (gpy),hl
        ld hl,(nx)
        ld (gx),hl
        ld hl,(ny)
        ld (gy),hl
        ret

PLOTJMP:
        DW pl_line, pl_line1, pl_line, pl_line1, pl_line, pl_line1, pl_line, pl_line1  ;   0- 63
        DW pl_point, pl_none, pl_tri, pl_none, pl_rect, pl_none, pl_para, pl_none     ;  64-127
        DW pl_none, pl_none, pl_circ, pl_circf, pl_none, pl_none, pl_none, pl_none    ; 128-191
        DW pl_ell, pl_ellf, pl_none, pl_none, pl_none, pl_none, pl_none, pl_none      ; 192-255
pl_none: ret

colbyte_c:                  ; ccolb = byte of the current colour
        ld a,(ccol)
        call colbyte
        ld (ccolb),a
        ret

; device coordinates of the cursor (A), the previous point (B) and the new point (N)
dev_cur:
        ld hl,(gx)
        call devx
        ld (ax),hl
        ld hl,(gy)
        call devy
        ld (ay),hl
        ret
dev_prev:
        ld hl,(gpx)
        call devx
        ld (cx_),hl
        ld hl,(gpy)
        call devy
        ld (cy_),hl
        ret
dev_new:
        ld hl,(nx)
        call devx
        ld (bx),hl
        ld hl,(ny)
        call devy
        ld (by),hl
        ret

pl_point:
        call dev_new
        ld hl,(bx)
        ld de,(by)
        jp pset

pl_line1:                   ; line without its last point
        ld a,1
        jr pl_l
pl_line:
        xor a
pl_l:   ld (omitlast),a
        call dev_cur
        call dev_new
        jp line

pl_rect:
        call dev_cur
        call dev_new
        jp rectfill

pl_tri: call dev_prev
        call dev_cur
        call dev_new
        jp trifill

pl_para:                    ; parallelogram: prev, cur, new and new + prev - cur
        call dev_prev
        call dev_cur
        call dev_new
        call trifill
        ld hl,(bx)
        ld de,(cx_)
        add hl,de
        ld de,(ax)
        or a
        sbc hl,de
        push hl
        ld hl,(by)
        ld de,(cy_)
        add hl,de
        ld de,(ay)
        or a
        sbc hl,de
        ld (ay),hl
        pop hl
        ld (ax),hl
        jp trifill

; circles: centre = cursor, radius = distance to the new point
pl_circf:
        ld a,1
        jr pl_c
pl_circ:
        xor a
pl_c:   ld (efill),a
        ld hl,(nx)
        ld de,(gx)
        or a
        sbc hl,de
        ex de,hl            ; DE = dx
        ld hl,(ny)
        ld bc,(gy)
        or a
        sbc hl,bc           ; HL = dy
        call hypot          ; HL = radius
        ld (erx),hl
        ld (ery),hl
        ld hl,(gx)
        ld (ecx),hl
        ld hl,(gy)
        ld (ecy),hl
        jp ellipse

; ellipses: centre = previous point, x radius to the cursor, y radius to the new point
pl_ellf:
        ld a,1
        jr pl_e
pl_ell: xor a
pl_e:   ld (efill),a
        ld hl,(gx)
        ld de,(gpx)
        or a
        sbc hl,de
        call absh
        ld (erx),hl
        ld hl,(ny)
        ld de,(gpy)
        or a
        sbc hl,de
        call absh
        ld (ery),hl
        ld hl,(gpx)
        ld (ecx),hl
        ld hl,(gpy)
        ld (ecy),hl
        jp ellipse

; ---- pixels ------------------------------------------------------------------------------------
; pset: HL = x, DE = y (device). Plots in the current colour/action, clipped to the window.
pset:   ld bc,(gwl)
        call cmp16          ; HL < BC ?
        ret c
        push hl
        ld bc,(gwr)
        inc bc
        call cmp16
        pop hl
        ret nc
        ex de,hl
        ld bc,(gwb)
        call cmp16
        ex de,hl
        ret c
        ex de,hl
        ld bc,(gwt)
        inc bc
        call cmp16
        ex de,hl
        ret nc
        call pixaddr        ; port row/column set, A = pixel mask
        call mkops
        jp hrmw

; HRG data access as RM's own BASIC does it: unless the memory is open, interrupts off, wait for
; the end and then the start of a line blank, and do the access at once.
hrmw:   ld a,(hopen)        ; read-modify-write: AND D, XOR E
        or a
        jr z,.h
        dec a
        call nz,pace
        jr .o
.h:
        di
.a:     in a,(HC)
        rra
        jr c,.a
.b:     in a,(HC)
        rra
        jr nc,.b
        in a,(HD)
        and d
        xor e
        out (HD),a
        ei
        ret
.o:     in a,(HD)
        and d
        xor e
        out (HD),a
        ret

hwrE:   ld a,(hopen)        ; write E
        or a
        jr z,.h
        dec a
        call nz,pace
        jr .o
.h:
        di
.a:     in a,(HC)
        rra
        jr c,.a
.b:     in a,(HC)
        rra
        jr nc,.b
        ld a,e
        out (HD),a
        ei
        ret
.o:     ld a,e
        out (HD),a
        ret

hrd:    ld a,(hopen)        ; read into A
        or a
        jr z,.h
        dec a
        call nz,pace
        jr .o
.h:
        di
.a:     in a,(HC)
        rra
        jr c,.a
.b:     in a,(HC)
        rra
        jr nc,.b
        in a,(HD)
        ei
        ret
.o:     in a,(HD)
        ret

cmp16:                      ; carry if HL < BC (signed, small values)
        push hl
        or a
        sbc hl,bc
        ld a,h
        pop hl
        rla
        ret

; pixaddr: HL = x, DE = y (device, on screen) -> HRG row and column out; A = pixel mask
pixaddr:
        ld a,(gtype)
        cp 3
        jr z,.mr
        ld a,(ghmax)
        sub e
        out (HY),a
        ld a,(gtype)
        cp 1
        jr z,.ehr
        ld a,l              ; HR: 4 pixels a byte
        and 3
        ld b,a
        srl h
        rr l
        srl h
        rr l
        ld a,l
        out (HX),a
        ld a,3
        inc b
        dec b
        ret z
.h:     add a,a
        add a,a
        djnz .h
        ret
.ehr:   ld a,l
        and 7
        ld b,a
        srl h
        rr l
        srl h
        rr l
        srl h
        rr l
        ld a,l
        out (HX),a
        ld a,80h
        inc b
        dec b
        ret z
.e:     rrca
        djnz .e
        ret
.mr:    ld a,(ghmax)
        sub e
        add a,a
        ld b,a
        ld a,(wpage)
        or b
        out (HY),a
        ld a,l
        and 1
        ld b,a
        srl h
        rr l
        ld a,l
        out (HX),a
        ld a,33h
        dec b
        ret nz
        ld a,0CCh
        ret

; mkops: A = pixel mask -> D = AND mask, E = XOR mask for the current colour byte and action
mkops:  ld b,a
        ld a,(ccolb)
        and b
        ld c,a              ; C = colour bits in the mask
        ld a,(cact)
        or a
        jr z,.set
        dec a
        jr z,.or
        dec a
        jr z,.and
        dec a
        jr z,.eor
        dec a
        jr z,.inv
        ld d,0FFh           ; 5+: no change
        ld e,0
        ret
.set:   ld a,b
        cpl
        ld d,a
        ld e,c
        ret
.or:    ld a,c
        cpl
        ld d,a
        ld e,c
        ret
.and:   ld a,b
        cpl
        or c
        ld d,a
        ld e,0
        ret
.eor:   ld d,0FFh
        ld e,c
        ret
.inv:   ld d,0FFh
        ld e,b
        ret

; ---- horizontal spans ---------------------------------------------------------------------------
; hspan: HL = x1, DE = x2, C = y (device, x in either order). Clipped to the window.
hspan:  call cmp16x         ; x2 < x1: swap
        jr nc,.o
        ex de,hl
.o:     ld a,c
        ld (sy),a
        ld a,(gwb)
        ld b,a
        ld a,c
        cp b
        ret c
        ld a,(gwt)
        cp c
        ret c
        ld bc,(gwl)         ; x1 = max(x1, left)
        call cmp16
        jr nc,.c1
        ld h,b
        ld l,c
.c1:    ex de,hl            ; x2 = min(x2, right)
        ld bc,(gwr)
        inc bc
        call cmp16
        jr c,.c2
        ld hl,(gwr)
.c2:    ex de,hl
        call cmp16x
        ret c               ; nothing left
        ld (sx1),hl
        ld (sx2),de
        ; whole bytes: B1 = first byte, B2 = last, with masks for the pixels in each end byte
        ld a,(gtype)
        ld b,3              ; pixels per byte: 8 (EHR), 4 (HR), 2 (MR) -> shift 3, 2, 1
        ld c,7
        cp 1
        jr z,.g
        dec b
        ld c,3
        cp 2
        jr z,.g
        dec b
        ld c,1
.g:     ld a,l              ; left end: pixel number within the byte
        and c
        ld (spl),a
        ld a,e
        and c
        ld (spr),a
        push bc
.s1:    srl h               ; HL = first byte
        rr l
        djnz .s1
        pop bc
        push hl
.s2:    srl d               ; DE = last byte
        rr e
        djnz .s2
        pop hl
        ld a,l
        ld (sb1),a
        ld a,e
        ld (sb2),a
        ; masks: index into the table for this graphics type
        ld a,(gtype)
        dec a
        add a,a
        add a,a
        add a,a
        add a,a             ; 16 bytes per type: 8 left masks, 8 right masks
        ld e,a
        ld d,0
        ld hl,SPMASK
        add hl,de
        push hl
        ld a,(spl)
        add a,l
        ld l,a
        jr nc,.m1
        inc h
.m1:    ld a,(hl)
        ld (sml),a
        pop hl
        ld a,(spr)
        add a,8
        add a,l
        ld l,a
        jr nc,.m2
        inc h
.m2:    ld a,(hl)
        ld (smr),a
        ; row and first column out
        ld hl,(sx1)
        ld a,(sy)
        ld e,a
        ld d,0
        call pixaddr
        ld a,(sb2)          ; long spans: open the memory (the graphics blink briefly)
        ld hl,sb1
        sub (hl)
        cp 6
        ld a,0
        jr c,.op
        ld a,(hopen)
        or a
        ld a,0
        jr nz,.op
        call hrg_paced
        ld a,1
.op:    ld (sopen),a
        ld a,(sb1)
        ld c,a
        ld a,(sb2)
        cp c
        ld a,(sml)
        jr nz,.first
        ld hl,smr           ; one byte: both ends in it
        and (hl)
        call .wr
        jr .done
.first: call .wr            ; first byte
        ld a,(ccolb)        ; middle bytes: the whole byte
        ld e,a
        ld a,0FFh
        call mkops          ; (uses C)
        ld a,(sb1)
        ld c,a
        ld a,(cact)
        ld h,a
.mid:   inc c
        ld a,(sb2)
        cp c
        jr z,.last
        ld a,c
        out (HX),a
        ld a,h
        or a
        jr nz,.rmw
        call hwrE           ; set: no need to read
        jr .mid
.rmw:   call hrmw
        jr .mid
.last:  ld a,c
        out (HX),a
        ld a,(smr)
        call .wr
.done:  ld a,(sopen)
        or a
        ret z
        jp hrg_close
.wr:    push bc             ; A = mask: read-modify-write the byte at the current column
        push hl
        call mkops
        call hrmw
        pop hl
        pop bc
        ret

; end masks for hspan: per graphics type, 8 left masks (pixel n to the end of the byte), then 8 right
; masks (the start of the byte to pixel n)
SPMASK: DB 0FFh,7Fh,3Fh,1Fh,0Fh,07h,03h,01h, 80h,0C0h,0E0h,0F0h,0F8h,0FCh,0FEh,0FFh   ; EHR: bit 7 = left
        DB 0FFh,0FCh,0F0h,0C0h,0,0,0,0,         03h,0Fh,3Fh,0FFh,0,0,0,0              ; HR: bits 1-0 = left
        DB 0FFh,0CCh,0,0,0,0,0,0,               33h,0FFh,0,0,0,0,0,0                  ; MR: 33h = left

cmp16x:                     ; carry if DE < HL (signed)
        push hl
        push de
        ex de,hl
        or a
        sbc hl,de
        ld a,h
        pop de
        pop hl
        rla
        ret

pixmask:                    ; HL = x -> A = pixel mask only (no port writes)
        ld a,(gtype)
        cp 3
        jr z,.mr
        cp 1
        jr z,.ehr
        ld a,l
        and 3
        ld b,a
        ld a,3
        inc b
        dec b
        ret z
.h:     add a,a
        add a,a
        djnz .h
        ret
.ehr:   ld a,l
        and 7
        ld b,a
        ld a,80h
        inc b
        dec b
        ret z
.e:     rrca
        djnz .e
        ret
.mr:    bit 0,l
        ld a,33h
        ret z
        ld a,0CCh
        ret

; ---- lines -------------------------------------------------------------------------------------
; line from (ax,ay) to (bx,by), device coordinates; omitlast = 1 leaves out the end point
line:   ld hl,(bx)
        ld de,(ax)
        or a
        sbc hl,de
        ld a,1
        jr nc,.x1
        ld a,0FFh
        call neghl
.x1:    ld (lsx),a
        ld (ldx),hl
        ld hl,(by)
        ld de,(ay)
        or a
        sbc hl,de
        ld a,1
        jr nc,.y1
        ld a,0FFh
        call neghl
.y1:    ld (lsy),a
        ld (ldy),hl
        ld de,(ldx)         ; steps = max(dx,dy)
        push hl
        or a
        sbc hl,de
        pop hl
        jr nc,.ny
        ex de,hl
.ny:    ld (lsteps),hl
        srl h
        rr l
        ld (lerr),hl        ; error = steps/2
        ld hl,(ax)
        ld (llx),hl
        ld hl,(ay)
        ld (lly),hl
        ld a,(omitlast)
        or a
        jr z,.lp
        ld hl,(lsteps)      ; one step fewer, and nothing at all for a single point
        ld a,h
        or l
        ret z
        dec hl
        ld (lsteps),hl
.lp:    ld hl,(llx)
        ld de,(lly)
        call pset
        ld hl,(lsteps)
        ld a,h
        or l
        ret z
        dec hl
        ld (lsteps),hl
        ld hl,(ldx)
        ld de,(ldy)
        or a
        sbc hl,de
        jr c,.ymaj
        ; x major
        ld a,(lsx)
        ld hl,(llx)
        call addsgn
        ld (llx),hl
        ld hl,(lerr)
        ld de,(ldy)
        or a
        sbc hl,de
        ld (lerr),hl
        jr nc,.lp
        ld de,(ldx)
        add hl,de
        ld (lerr),hl
        ld a,(lsy)
        ld hl,(lly)
        call addsgn
        ld (lly),hl
        jr .lp
.ymaj:  ld a,(lsy)
        ld hl,(lly)
        call addsgn
        ld (lly),hl
        ld hl,(lerr)
        ld de,(ldx)
        or a
        sbc hl,de
        ld (lerr),hl
        jr nc,.lp
        ld de,(ldy)
        add hl,de
        ld (lerr),hl
        ld a,(lsx)
        ld hl,(llx)
        call addsgn
        ld (llx),hl
        jp .lp

addsgn: inc a               ; HL += 1 (A = 1) or -1 (A = FF)
        jr z,.m
        inc hl
        ret
.m:     dec hl
        ret

neghl:  push af
        xor a
        sub l
        ld l,a
        sbc a,a
        sub h
        ld h,a
        pop af
        ret

absh:   bit 7,h
        ret z
        jr neghl

; ---- filled shapes -----------------------------------------------------------------------------
; rectfill: corners (ax,ay) and (bx,by), device coordinates
rectfill:
        ld hl,(ay)
        ld de,(by)
        call cmp16x
        jr nc,.o
        ex de,hl            ; HL = lower y, DE = upper y
.o:     ld bc,(gwb)
        call cmp16
        jr nc,.l
        ld h,b
        ld l,c
.l:     ex de,hl
        ld bc,(gwt)
        inc bc
        call cmp16
        jr c,.u
        ld hl,(gwt)
.u:     ex de,hl
        call cmp16x
        ret c
        ld b,l
        ld c,e
        ld a,(hopen)
        push af
        call hrg_paced
.r:     push bc
        ld c,b
        ld hl,(ax)
        ld de,(bx)
        call hspan
        pop bc
        ld a,b
        cp c
        jr z,.d
        inc b
        jr .r
.d:     pop af
        or a
        ret nz
        jp hrg_close

; trifill: (cx_,cy_), (ax,ay), (bx,by)
trifill:
        ; sort the points by y into P0 (lowest), P1, P2 (copies in t0x..t2y)
        ld hl,(cx_)
        ld (t0x),hl
        ld hl,(cy_)
        ld (t0y),hl
        ld hl,(ax)
        ld (t1x),hl
        ld hl,(ay)
        ld (t1y),hl
        ld hl,(bx)
        ld (t2x),hl
        ld hl,(by)
        ld (t2y),hl
        ld ix,t0x
        call .sort
        ld ix,t1x
        call .sort
        ld ix,t0x
        call .sort
        ld a,(hopen)
        push af
        call hrg_paced
        ld hl,(t0y)
        ld (ty),hl
.row:   ld hl,(ty)          ; x on the long edge P0-P2
        ld de,(t2y)
        call cmp16x
        jp c,.done
        ld ix,t0x
        ld iy,t2x
        call edgex
        push hl
        ld hl,(ty)          ; x on P0-P1 or P1-P2
        ld bc,(t1y)
        call cmp16
        ld ix,t0x
        ld iy,t1x
        jr c,.lo
        ld ix,t1x
        ld iy,t2x
.lo:    call edgex
        pop de
        ld a,(ty+1)         ; on screen rows only
        or a
        jr nz,.skip
        ld a,(ty)
        ld c,a
        call hspan
.skip:  ld hl,(ty)
        inc hl
        ld (ty),hl
        jr .row
.done:  pop af
        or a
        ret nz
        jp hrg_close
.sort:  ; swap (IX) and (IX+4) if y(IX) > y(IX+4)
        ld l,(ix+2)
        ld h,(ix+3)
        ld c,(ix+6)
        ld b,(ix+7)
        or a
        sbc hl,bc
        ret z
        ld a,h
        rla
        ret c               ; y0 < y1 (signed, small)
        ld b,4
.sw:    ld a,(ix+0)
        ld c,(ix+4)
        ld (ix+4),a
        ld (ix+0),c
        inc ix
        djnz .sw
        ret

; edgex: x at row ty on the edge from (IX) to (IY): xa + (xb-xa)*(ty-ya)/(yb-ya)
edgex:  ld l,(iy+2)
        ld h,(iy+3)
        ld e,(ix+2)
        ld d,(ix+3)
        or a
        sbc hl,de
        ld b,h
        ld c,l              ; BC = yb - ya
        ld a,b
        or c
        jr nz,.n
        ld l,(ix+0)
        ld h,(ix+1)
        ret
.n:     push bc
        ld hl,(ty)
        or a
        sbc hl,de
        ex de,hl            ; DE = ty - ya
        ld l,(iy+0)
        ld h,(iy+1)
        ld c,(ix+0)
        ld b,(ix+1)
        or a
        sbc hl,bc           ; HL = xb - xa
        pop bc
        call muldiv         ; HL = HL*DE/BC (rounded to nearest)
        ld e,(ix+0)
        ld d,(ix+1)
        add hl,de
        ret

; ---- ellipses and circles ----------------------------------------------------------------------
; centre (ecx,ecy) logical absolute, radii erx, ery logical; efill
ellipse:
        ld hl,(ecx)
        call devx
        ld (ecxd),hl
        ld hl,(ecy)
        call devy
        ld (ecyd),hl
        ld hl,(erx)
        call devx
        ld (erxd),hl
        ld hl,(ery)
        call devy
        ld (eryd),hl
        ld a,(hopen)
        push af
        call hrg_paced
        ld hl,0
        ld (ek),hl
        ld hl,(eryd)
        call .hw
        ld (ehw),hl
.k:     ld hl,(ek)          ; row k = 0..ry
        ld de,(eryd)
        call cmp16x
        jr c,.done
        ld hl,(ek)          ; half-width of the next row out (-1 past the top)
        inc hl
        ld de,(eryd)
        call cmp16x
        ld hl,0FFFFh
        jr c,.top
        ld hl,(ek)
        inc hl
        call .hwk
.top:   ld (ehw2),hl
        ld hl,(ek)
        call .rows
        ld hl,(ehw2)
        ld (ehw),hl
        ld hl,(ek)
        inc hl
        ld (ek),hl
        jr .k
.done:  pop af
        or a
        ret nz
        jp hrg_close
.hwk:   ; HL = k -> HL = half-width rx*sqrt(ry^2-k^2)/ry
        ld (ek2),hl
        ld hl,(eryd)
        ld a,h
        or l
        jr nz,.hwn
        ld hl,(erxd)
        ret
.hwn:   ld b,h
        ld c,l
        call mul16          ; ry^2
        ld (sq_t),hl
        ld (sq_t+2),de
        ld hl,(ek2)
        ld b,h
        ld c,l
        call mul16          ; k^2
        ld b,h
        ld c,l
        ld hl,(sq_t)
        or a
        sbc hl,bc
        push hl
        ld b,d
        ld c,e
        ld hl,(sq_t+2)
        sbc hl,bc
        ex de,hl
        pop hl              ; DE:HL = ry^2 - k^2
        call isqrt32
        ld de,(erxd)
        ld bc,(eryd)
        jp muldiv
.hw:    ld hl,0
        jr .hwk
.rows:  ; draw row k above and below the centre
        push hl
        ld de,(ecyd)
        add hl,de
        call .row
        pop hl
        ld a,h
        or l
        ret z
        ex de,hl
        ld hl,(ecyd)
        or a
        sbc hl,de
.row:   ; HL = device y
        ld a,h
        or a
        ret nz
        ld a,l
        ld (ery_),a
        ld a,(efill)
        or a
        jr z,.ol
        ld hl,(ecxd)
        ld de,(ehw)
        or a
        sbc hl,de
        push hl
        ld hl,(ecxd)
        add hl,de
        ex de,hl
        pop hl
        ld a,(ery_)
        ld c,a
        jp hspan
.ol:    ; outline: from min(hw, hw2+1) to hw on each side
        ld hl,(ehw2)
        inc hl
        ld de,(ehw)
        call cmp16x         ; carry if hw < hw2+1
        jr nc,.o1
        ex de,hl
.o1:    ld (ein),hl
        ld hl,(ecxd)        ; right side
        ld de,(ein)
        add hl,de
        push hl
        ld hl,(ecxd)
        ld de,(ehw)
        add hl,de
        ex de,hl
        pop hl
        ld a,(ery_)
        ld c,a
        call hspan
        ld hl,(ecxd)        ; left side
        ld de,(ein)
        or a
        sbc hl,de
        push hl
        ld hl,(ecxd)
        ld de,(ehw)
        or a
        sbc hl,de
        ex de,hl
        pop hl
        ld a,(ery_)
        ld c,a
        jp hspan

; ---- arithmetic --------------------------------------------------------------------------------
mul16:                      ; DEHL = HL * BC (unsigned)
        ex de,hl
        ld hl,0
        ld a,16
.l:     add hl,hl
        rl e
        rl d
        jr nc,.n
        add hl,bc
        jr nc,.n
        inc de
.n:     dec a
        jr nz,.l
        ret

; muldiv: HL = HL * DE / BC, signed, rounded to nearest (|HL*DE| < 2^31, result < 32768)
muldiv: ld a,h
        xor d
        xor b
        ld (md_sign),a
        call absh
        ex de,hl
        call absh
        ex de,hl
        push hl
        ld h,b
        ld l,c
        call absh
        ld (md_c),hl
        pop hl
        ld b,d
        ld c,e
        call mul16          ; DEHL = |a|*|b|
        push hl
        ld hl,(md_c)
        srl h
        rr l
        ld b,h
        ld c,l
        pop hl
        add hl,bc           ; + |c|/2 to round
        jr nc,.r
        inc de
.r:     ld bc,(md_c)
        call div32
        ld a,(md_sign)
        rla
        ret nc
        jp neghl

div32:                      ; HL = DE:HL / BC (unsigned; DE < BC so the quotient fits)
        ld a,16
.l:     add hl,hl
        ex de,hl
        adc hl,hl
        jr c,.ov
        or a
        sbc hl,bc
        jr nc,.one
        add hl,bc
        ex de,hl
        jr .nx
.ov:    or a
        sbc hl,bc
.one:   ex de,hl
        inc l
.nx:    dec a
        jr nz,.l
        ret

; isqrt32: DE:HL -> HL = floor(sqrt)
isqrt32:
        ld (sq_n),hl
        ld (sq_n+2),de
        ld hl,0
        ld (sq_r),hl
        ld b,16
.l:     ld hl,(sq_r)        ; try r + bit
        ld a,b
        dec a
        call .bit           ; DE = 1 << (b-1)
        add hl,de
        push hl
        push bc
        ld b,h
        ld c,l
        call mul16          ; DEHL = t*t
        pop bc
        ex de,hl            ; compare with n: t*t <= n ?
        push bc
        ld bc,(sq_n+2)
        or a
        sbc hl,bc
        jr c,.ok
        jr nz,.no
        ex de,hl
        ld bc,(sq_n)
        or a
        sbc hl,bc
        jr z,.ok
        jr nc,.no
.ok:    pop bc
        pop hl
        ld (sq_r),hl
        djnz .l
        jr .x
.no:    pop bc
        pop hl
        djnz .l
.x:     ld hl,(sq_r)
        ret
.bit:   ld de,1
        or a
        ret z
.b:     sla e
        rl d
        dec a
        jr nz,.b
        ret

; hypot: DE = dx, HL = dy -> HL = sqrt(dx*dx+dy*dy)
hypot:  call absh
        ld a,h
        or l
        jr nz,.h
        ex de,hl
        jp absh
.h:     push hl
        ex de,hl
        call absh
        ld a,h
        or l
        pop de
        jr nz,.b
        ex de,hl
        ret
.b:     push de
        ld b,h
        ld c,l
        call mul16          ; dx^2
        ld (sq_t),hl
        ld (sq_t+2),de
        pop hl
        ld b,h
        ld c,l
        call mul16          ; dy^2
        ld bc,(sq_t)
        add hl,bc
        ex de,hl
        ld bc,(sq_t+2)
        adc hl,bc
        ex de,hl
        jp isqrt32

; ---- POINT (OSWORD 9): block x;y; -> logical colour at +4, 255 if off the screen --------------
point:  ld (ix+4),0FFh
        ld a,(gtype)
        or a
        ret z
        ld l,(ix+0)
        ld h,(ix+1)
        ld de,(orgx)
        add hl,de
        call devx
        push hl
        ld l,(ix+2)
        ld h,(ix+3)
        ld de,(orgy)
        add hl,de
        call devy
        ex de,hl
        pop hl
        ld bc,(gwl)
        call cmp16
        ret c
        push hl
        ld bc,(gwr)
        inc bc
        call cmp16
        pop hl
        ret nc
        ex de,hl
        ld bc,(gwb)
        call cmp16
        ex de,hl
        ret c
        ex de,hl
        ld bc,(gwt)
        inc bc
        call cmp16
        ex de,hl
        ret nc
        push hl
        call pixaddr
        ld c,a              ; mask
        call hrd
        and c
        ld c,a
        pop hl
        ld a,(gtype)
        cp 1
        jr z,.ehr
        cp 2
        jr z,.hr
        bit 0,l             ; MR: right pixel bits 7,6,3,2 -> shift down
        ld a,c
        jr z,.ml
        rrca
        rrca
.ml:    ld b,a              ; bits 5,4,1,0 -> colour b3 b2 b1 b0
        and 3
        ld c,a
        ld a,b
        rrca
        rrca
        and 0Ch
        or c
        jr .st
.hr:    ld a,l
        and 3
        ld b,a
        ld a,c
        jr z,.h2
.h1:    rrca
        rrca
        djnz .h1
.h2:    and 3
        jr .st
.ehr:   ld a,c
        or a
        jr z,.st
        ld a,1
.st:    ld (ix+4),a
        ret

; ---- VDU 5: characters at the graphics cursor ------------------------------------------------------
gcw:                        ; HL = character width in logical units (8 pixels)
        ld a,(xsh)
        ld b,a
        ld hl,8
.s:     add hl,hl
        djnz .s
        ret
gchh:                       ; HL = character height in logical units (8 lines)
        ld a,(ysh)
        ld b,a
        ld hl,8
.s:     add hl,hl
        djnz .s
        ld a,(ymul)
        cp 1
        ret z
        inc hl              ; / 3, rounded up
        inc hl
div16_3:                    ; HL = HL / 3 (unsigned)
        ld de,0
        ld bc,3
.l:     or a
        sbc hl,bc
        jr c,.d
        inc de
        jr .l
.d:     ex de,hl
        ret

gchar:  ld a,c              ; C = character
        sub 32
        jr nc,.c
        ret
.c:     cp 96
        jr c,.c2
        ld a,95             ; 128-255: the block
.c2:    ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,FONT
        add hl,de
        ld (gglyph),hl
        ld a,(gfgc)
        ld (ccol),a
        ld a,(gfga)
        ld (cact),a
        call colbyte_c
        call dev_cur
        ld b,0              ; row
.r:     push bc
        ld hl,(gglyph)
        ld a,b
        add a,l
        ld l,a
        jr nc,.g
        inc h
.g:     ld a,(hl)
        ld (gbits),a
        ld c,0              ; column
.p:     ld a,(gbits)
        add a,a
        ld (gbits),a
        jr nc,.n
        push bc
        ld hl,(ax)
        ld e,c
        ld d,0
        add hl,de
        push hl
        ld hl,(ay)
        ld e,b
        or a
        sbc hl,de
        ex de,hl
        pop hl
        call pset
        pop bc
.n:     inc c
        ld a,c
        cp 8
        jr nz,.p
        pop bc
        inc b
        ld a,b
        cp 8
        jr nz,.r
gright: call gcw
        ld de,(gx)
        add hl,de
        ld (gx),hl
        ret

gleft:  call gcw
        ex de,hl
        ld hl,(gx)
        or a
        sbc hl,de
        ld (gx),hl
        ret
gdown:  call gchh
        ex de,hl
        ld hl,(gy)
        or a
        sbc hl,de
        ld (gy),hl
        ret
gup:    call gchh
        ld de,(gy)
        add hl,de
        ld (gy),hl
        ret
gcr:    ld hl,(gwl)         ; to the left edge of the graphics window
        ld a,(xsh)
        ld b,a
.s:     add hl,hl
        djnz .s
        ld (gx),hl
        ret
ghome:  call gcr
        ld hl,(gwt)         ; top edge: (t+1) lines up, as logical units
        inc hl
        ld a,(ysh)
        ld b,a
.s:     add hl,hl
        djnz .s
        ld a,(ymul)
        cp 1
        jr z,.n
        call div16_3
.n:     dec hl
        ld (gy),hl
        ret
gdel:   ld a,(gbgc)         ; rub out the cell at the graphics cursor
        ld (ccol),a
        xor a
        ld (cact),a
        call colbyte_c
        call dev_cur
        ld hl,(ax)
        ld de,7
        add hl,de
        ld (bx),hl
        ld hl,(ay)
        ld de,7
        or a
        sbc hl,de
        ld (by),hl
        jp rectfill

; ---- cursor ------------------------------------------------------------------------------------
curs_flash:                 ; called while waiting for a key
        ld a,(vflags)
        and 3               ; VDU 5 or cursor off
        ret nz
        ld a,(timelo)       ; flash: on and off for 32 cs each. Only a change of state touches the
        and 20h             ; screen, so polling the keyboard over and over doesn't flicker it
        jp z,curs_off
        ld a,(cshown)
        or a
        ret nz
        ld a,1
        ld (cshown),a
        ld a,(m7)
        or a
        jp nz,m7curs_on
        ld hl,(cx)
        ld b,l
        ld c,h
        in a,(c)
        ld (csave),a
        ld a,5Fh
        out (c),a
        ret

curs_off:
        ld a,(cshown)
        or a
        ret z
        xor a
        ld (cshown),a
        ld a,(m7)
        or a
        jp nz,m7curs_off
        ld hl,(cx)
        ld b,l
        ld c,h
        ld a,(csave)
        out (c),a
        ret
