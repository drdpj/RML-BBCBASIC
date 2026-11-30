; =============================================================================================
;  VDU driver: the BBC Micro's VDU codes on the 480Z.
;  Text goes to the 480Z's own text screen (24 rows of 40 or 80 characters, drawn over the HRG
;  picture), except in MODE 7, where m7.asm draws 25 rows of teletext on the HRG.
; =============================================================================================

; Mode table: text columns, graphics type (0 none, 1 EHR 640x192, 2 HR 320x192, 3 MR 160x96),
; colours - 1, coordinates (0 = BBC 1280x1024, 1 = native 1280x768), HRG mode byte.
MODETAB:
        DB 80, 1,  1, 0, HM_EHR    ; 0
        DB 40, 2,  3, 0, HM_HR     ; 1
        DB 40, 3, 15, 0, HM_MR     ; 2
        DB 80, 0,  1, 0, HM_OFF    ; 3
        DB 40, 2,  1, 0, HM_HR     ; 4
        DB 40, 3,  3, 0, HM_MR     ; 5
        DB 40, 0,  1, 0, HM_OFF    ; 6
        DB 40, 0,  1, 0, HM_HR     ; 7 teletext (drawn on HR)
        DB 40, 1,  1, 1, HM_EHR    ; 8  480Z: 40 columns + 640x192 2 colours
        DB 40, 2,  3, 1, HM_HR     ; 9  480Z: 40 columns + 320x192 4 colours
        DB 40, 3, 15, 1, HM_MR     ; 10 480Z: 40 columns + 160x96 16 colours, 2 pages
        DB 80, 1,  1, 1, HM_EHR    ; 11 480Z: 80 columns + 640x192 2 colours
        DB 80, 2,  3, 1, HM_HR     ; 12 480Z: 80 columns + 320x192 4 colours
        DB 80, 3, 15, 1, HM_MR     ; 13 480Z: 80 columns + 160x96 16 colours, 2 pages
NMODES  EQU 14

; Bytes of parameters for VDU 0-31
VDUPAR: DB 0,1,0,0,0,0,0,0, 0,0,0,0,0,0,0,0
        DB 0,1,2,5,0,0,1,9, 8,5,0,0,4,4,0,2

; ---------------------------------------------------------------------------------------------
;  VDUCH - E = character. Keeps BC, DE, HL, IX, IY.
; ---------------------------------------------------------------------------------------------
vduch:  push bc
        push de
        push hl
        push ix
        push iy
        push de             ; (taking the MODE 7 cursor off redraws a cell, using DE)
        call curs_off
        pop de
        ld a,e
        call vdu
        ld a,(m7defer)      ; MODE 7 rows waiting to be drawn?
        or a
        call nz,m7maybe
        pop iy
        pop ix
        pop hl
        pop de
        pop bc
        ret

vdu:    ld c,a
        ld a,(vqn)
        or a
        jr nz,.param
        ld a,c
        cp 32
        jr c,.ctrl
        ld a,(vflags)
        bit 2,a
        ret nz              ; VDU 21: disabled
        ld a,c
        cp 127
        jp z,vdel
        jp vchar
.ctrl:  ld e,a
        ld d,0
        ld hl,VDUPAR
        add hl,de
        ld a,(hl)
        or a
        ld a,c
        jr z,.go
        ld a,(hl)
        ld (vqn),a
        ld a,c
        ld (vqc),a
        ld hl,vqb
        ld (vqp),hl
        ret
.param: ld hl,(vqp)
        ld (hl),c
        inc hl
        ld (vqp),hl
        ld hl,vqn
        dec (hl)
        ret nz
        ld a,(vqc)
.go:    ld c,a
        cp 6
        jr z,.dis
        ld a,(vflags)
        bit 2,a
        ret nz
        ld a,c
        add a,a
        ld e,a
        ld d,0
        ld hl,VDUJMP
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        jp (hl)
.dis:   ld hl,vflags
        res 2,(hl)
        ret

VDUJMP: DW vnop, vnop, vnop, vnop, vdu4, vdu5, vnop, vdu7
        DW vbs, vtab, vlf, vup, vcls, vcr, vnop, vnop
        DW vclg, vcol, vgcol, vpal, vdu20, vdu21, vdu22, vdu23
        DW vgwin, vplot, vdu26, vnop, vtwin, vorig, vhome, vtabxy
vnop:   ret

vdu4:   ld hl,vflags
        res 0,(hl)
        ret
vdu5:   ld a,(gtype)
        or a
        ret z
        ld hl,vflags
        set 0,(hl)
        ret
vdu21:  ld hl,vflags
        set 2,(hl)
        ret
vdu7:   jp bell

vdu23:  ld a,(vqb)          ; VDU 23,1,n: cursor off (0) / on
        cp 1
        ret nz
        ld a,(vqb+1)
        ld hl,vflags
        res 1,(hl)
        or a
        ret nz
        set 1,(hl)
        ret

; ---- characters --------------------------------------------------------------------------------
vchar:  ld a,(vflags)       ; C = character
        bit 0,a
        jp nz,gchar         ; VDU 5: at the graphics cursor
        ld a,(m7)
        or a
        ld a,c
        jr nz,.m7
        call tput
        jr vtab
.m7:    call m7put
vtab:   ld a,(vflags)
        bit 0,a
        jp nz,gright
        ld a,(cx)
        ld hl,wr
        cp (hl)
        jr nc,.wrap
        inc a
        ld (cx),a
        ret
.wrap:  ld a,(wl)
        ld (cx),a
        jr vlf

vlf:    ld a,(vflags)
        bit 0,a
        jp nz,gdown
        ld a,(cy)
        ld hl,wb
        cp (hl)
        jr nc,.scr
        inc a
        ld (cy),a
        ret
.scr:   jp scrollup

vbs:    ld a,(vflags)
        bit 0,a
        jp nz,gleft
        ld a,(cx)
        ld hl,wl
        cp (hl)
        jr z,.wrap
        jr c,.wrap
        dec a
        ld (cx),a
        ret
.wrap:  ld a,(wr)
        ld (cx),a
vup:    ld a,(vflags)
        bit 0,a
        jp nz,gup
        ld a,(cy)
        ld hl,wt
        cp (hl)
        jr z,.scr
        jr c,.scr
        dec a
        ld (cy),a
        ret
.scr:   jp scrolldown

vcr:    ld a,(vflags)
        bit 0,a
        jp nz,gcr
        ld a,(wl)
        ld (cx),a
        ret

vhome:  ld a,(vflags)
        bit 0,a
        jp nz,ghome
        ld a,(wl)
        ld (cx),a
        ld a,(wt)
        ld (cy),a
        ret

vtabxy: ld a,(vqb)          ; VDU 31,x,y (relative to the text window)
        ld hl,wl
        add a,(hl)
        jr c,.no
        ld hl,wr
        cp (hl)
        jr z,.x
        ret nc
.x:     ld c,a
        ld a,(vqb+1)
        ld hl,wt
        add a,(hl)
        jr c,.no
        ld hl,wb
        cp (hl)
        jr z,.y
        ret nc
.y:     ld (cy),a
        ld a,c
        ld (cx),a
.no:    ret

vdel:   call vbs            ; backspace and rub out
        ld a,(vflags)
        bit 0,a
        jp nz,gdel
        ld c,' '
        ld a,(m7)
        or a
        ld a,c
        jp nz,m7put
        jp tput

; ---- clearing --------------------------------------------------------------------------------
vcls:   ld a,(vflags)
        bit 0,a
        jp nz,vclg
        ld a,(m7)
        or a
        jp nz,m7cls
        ld a,(wt)
        ld c,a
.r:     call clrrow
        ld a,(wb)
        cp c
        jr z,.d
        inc c
        jr .r
.d:     call vhome
        call fullwin        ; whole screen: clear the graphics to the text background too
        ret nz
        ld a,(gtype)
        or a
        ret z
        ld a,(tbg)
        jp hrg_clear

fullwin:                    ; Z if the text window is the whole screen
        ld a,(wl)
        or a
        ret nz
        ld a,(wt)
        or a
        ret nz
        ld a,(tcols)
        dec a
        ld hl,wr
        cp (hl)
        ret nz
        ld a,(trows)
        dec a
        ld hl,wb
        cp (hl)
        ret

; ---- text on the 480Z text screen -------------------------------------------------------------
tput:   ld hl,(cx)          ; A = character at the cursor (cx, cy adjacent)
        ld b,l
        ld c,h
        out (c),a
        ret

readchar:                   ; A = character at the text cursor
        ld a,(m7)
        or a
        jp nz,m7get
        ld hl,(cx)
        ld b,l
        ld c,h
        in a,(c)
        ret

scrollup:
        ld a,(m7)
        or a
        jp nz,m7scrollup
        ld a,(wt)
        ld c,a
.r:     ld a,(wb)
        cp c
        jr z,.last
        ld a,(wr)
        inc a
        ld d,a
        ld a,(wl)
        ld b,a
.c:     inc c
        in a,(c)
        dec c
        out (c),a
        inc b
        ld a,b
        cp d
        jr nz,.c
        inc c
        jr .r
.last:  jr clrrow

scrolldown:
        ld a,(m7)
        or a
        jp nz,m7scrolldown
        ld a,(wb)
        ld c,a
.r:     ld a,(wt)
        cp c
        jr z,clrrow
        ld a,(wr)
        inc a
        ld d,a
        ld a,(wl)
        ld b,a
.c:     dec c
        in a,(c)
        inc c
        out (c),a
        inc b
        ld a,b
        cp d
        jr nz,.c
        dec c
        jr .r

clrrow: ld a,(wr)           ; clear row C of the text window
        inc a
        ld d,a
        ld a,(wl)
        ld b,a
.c:     ld a,' '
        out (c),a
        inc b
        ld a,b
        cp d
        jr nz,.c
        ret

; ---- windows and modes ------------------------------------------------------------------------
vtwin:  ld a,(vqb)          ; VDU 28,l,b,r,t
        ld e,a              ; l
        ld a,(vqb+2)
        ld d,a              ; r
        cp e
        ret c
        ld hl,tcols
        cp (hl)
        ret nc
        ld a,(vqb+1)
        ld c,a              ; b
        ld a,(vqb+3)
        ld b,a              ; t
        ld a,c
        cp b
        ret c
        ld hl,trows
        cp (hl)
        ret nc
        ld a,e
        ld (wl),a
        ld a,d
        ld (wr),a
        ld a,b
        ld (wt),a
        ld a,c
        ld (wb),a
        ld hl,(cx)          ; as the BBC MOS: the cursor stays where it is if it is inside
        ld a,l              ; the new window, else it goes to the window's top left
        cp e                ; (L = cx, H = cy)
        jp c,vhome
        ld a,d
        cp l
        jp c,vhome
        ld a,h
        cp b
        jp c,vhome
        ld a,c
        cp h
        jp c,vhome
        ret

textwin_full:
        xor a
        ld (wl),a
        ld (wt),a
        ld a,(tcols)
        dec a
        ld (wr),a
        ld a,(trows)
        dec a
        ld (wb),a
        ret

vdu26:  call textwin_full
        call gwin_full
        ld hl,0
        ld (orgx),hl
        ld (orgy),hl
        ld (gx),hl
        ld (gy),hl
        ld (gpx),hl
        ld (gpy),hl
        jp vhome

vdu22:  ld a,(vqb)
setmode:
        and 7Fh             ; shadow modes are the same modes here
        cp NMODES
        jr c,.ok
        and 7
.ok:
    IFDEF LITE
        cp 7                ; lite: no teletext - MODE 7 is MODE 6, as on an Acorn Electron
        jr nz,.ok7
        dec a
.ok7:
    ENDIF
        ld (vmode),a
        ld e,a
        add a,a
        add a,a
        add a,e
        ld e,a
        ld d,0
        ld hl,MODETAB
        add hl,de
        ld a,(hl)
        ld (tcols),a
        inc hl
        ld a,(hl)
        ld (gtype),a
        inc hl
        ld a,(hl)
        ld (gcmask),a
        inc hl
        ld a,(hl)
        ld (gnative),a
        inc hl
        ld a,(hl)
        ld (hmode),a
        xor a
        ld (vflags),a
        ld (vqn),a
        ld (m7defer),a      ; MODE 7 rows waiting to be drawn belong to the old screen
        ld (wpage),a
        ld (dpage),a
        ld a,(vmode)
        sub 7
        ld b,24
        jr nz,.n7
        inc b
        inc a
        jr .r
.n7:    xor a
.r:     ld (m7),a
        ld a,b
        ld (trows),a
        ld a,(tcols)        ; 40 or 80 columns
        cp 80
        ld a,(FW_CTL2)
        res 7,a
        jr nz,.c40
        set 7,a
.c40:   ld (FW_CTL2),a
        out (P_CTL2),a
        call textwin_full
        ld c,0              ; clear the whole text screen
.tr:    ld b,80
.tc:    dec b
        ld a,' '
        out (c),a
        jr nz,.tc
        inc c
        ld a,c
        cp 24
        jr nz,.tr
        call gfx_mode       ; graphics state, palette, clear the HRG
        ld a,(m7)
        or a
        call nz,m7init
        xor a
        ld (cx),a
        ld (cy),a
        ret

; osb_vdu: OSBYTE 112, 113, 134, 135 (A = number, L = X)
osb_vdu:
        cp 134
        jr z,.pos
        cp 135
        jr z,.chr
        cp 112
        jr z,.wp
        ld a,l              ; 113: *FX113,n - MR page displayed (1 or 2)
        dec a
        and 1
        ld (dpage),a
        jp hrg_show
.wp:    ld a,l              ; 112: MR page drawn on
        dec a
        and 1
        ld (wpage),a
        ret
.pos:   ld a,(cx)
        ld hl,wl
        sub (hl)
        ld l,a
        ld a,(cy)
        push hl
        ld hl,wt
        sub (hl)
        pop hl
        ld h,a
        ret
.chr:   call curs_off       ; the cursor isn't part of the screen
        call readchar
        ld l,a
        ld a,(vmode)
        ld h,a
        ret

kwbegin:                    ; a key wait is starting (MODE 7)
        call m7flush
        jp m7rebal

vdu20:  call gfx_defcols
        jp pal_default
