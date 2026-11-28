; ---- MOS variables -----------------------------------------------------------------------------
; VDU
vmode:  DB 0
tcols:  DB 40
trows:  DB 24
wl:     DB 0                ; text window
wb:     DB 23
wr:     DB 39
wt:     DB 0
cx:     DB 0                ; text cursor (cx then cy: read as a word)
cy:     DB 0
vqn:    DB 0                ; VDU parameters still to come
vqc:    DB 0                ; the VDU code waiting for them
vqp:    DW 0
vqb:    DS 9
vflags: DB 0                ; bit 0 VDU 5, bit 1 cursor off, bit 2 VDU 21
cshown: DB 0
csave:  DB 0

; graphics
gtype:  DB 0                ; 0 none, 1 EHR, 2 HR, 3 MR
gcmask: DB 1                ; colours - 1
gnative: DB 0
hmode:  DB HM_OFF           ; HRG mode byte (memory closed)
hopen:  DB 0                ; 0 closed, 1 open, 2 paced (open in frame blanks only)
popen:  DB 0
wpage:  DB 0
dpage:  DB 0
xsh:    DB 2
ymul:   DB 3
ysh:    DB 4
gwmax:  DW 319
ghmax:  DB 191
gwl:    DW 0                ; graphics window (device)
gwb:    DW 0
gwr:    DW 0
gwt:    DW 0
orgx:   DW 0
orgy:   DW 0
gx:     DW 0                ; graphics cursor (logical, origin included)
gy:     DW 0
gpx:    DW 0                ; the point before
gpy:    DW 0
nx:     DW 0
ny:     DW 0
pk:     DB 0
ccol:   DB 0
cact:   DB 0
ccolb:  DB 0
tfg:    DB 7
tbg:    DB 0
gfgc:   DB 7
gfga:   DB 0
gbgc:   DB 0
gbga:   DB 0
ax:     DW 0
ay:     DW 0
bx:     DW 0
by:     DW 0
cx_:    DW 0
cy_:    DW 0
omitlast: DB 0
lsx:    DB 0
lsy:    DB 0
ldx:    DW 0
ldy:    DW 0
lsteps: DW 0
lerr:   DW 0
llx:    DW 0
lly:    DW 0
sx1:    DW 0
sx2:    DW 0
sy:     DB 0
smask:  DB 0
spl:    DB 0
spr:    DB 0
sb1:    DB 0
sb2:    DB 0
sml:    DB 0
smr:    DB 0
sopen:  DB 0
t0x:    DW 0
t0y:    DW 0
t1x:    DW 0
t1y:    DW 0
t2x:    DW 0
t2y:    DW 0
ty:     DW 0
efill:  DB 0
erx:    DW 0
ery:    DW 0
ecx:    DW 0
ecy:    DW 0
ecxd:   DW 0
ecyd:   DW 0
erxd:   DW 0
eryd:   DW 0
ek:     DW 0
ek2:    DW 0
ehw:    DW 0
ehw2:   DW 0
ein:    DW 0
ery_:   DB 0
md_sign: DB 0
md_c:   DW 0
sq_n:   DS 4
sq_r:   DW 0
sq_t:   DS 4
gglyph: DW 0
gbits:  DB 0

    IFNDEF LITE
; MODE 7
skey:   DB 0                ; current colours: fg slot*4 + bg slot
skeyok: DB 0
rkey16: DB 0
rhx:    DB 0
roff:   DB 0
rdbl:   DB 0
rbands: DS 3
cellpat: DS 8
m7blank: DS 125             ; 1 bit a cell: all black on the screen now
slotc:  DS 4                ; teletext colour in each palette slot (FF free)
m7dirty: DS 4               ; 1 bit a row: to be drawn
m7dt:   DW 0                ; when they started waiting
m7t0:   DW 0
m7ivl:  DW 20               ; how long they may wait
colmiss: DB 0
slotsav: DS 4
ccount: DS 16
rc0:    DB 0
rc1:    DB 0
rrow:   DB 0
rkind:  DB 0
rtop:   DB 0
rh:     DB 0
rband:  DW 0
rptr:   DW 0
rcol:   DB 0
rch:    DB 0
rmos:   DB 0
rmsep:  DB 0
rtype:  DB 0
rline:  DB 0
sgfx:   DB 0
ssep:   DB 0
shold:  DB 0
sheld:  DB 0
sheldsep: DB 0
sdbl:   DB 0
sconc:  DB 0
sbg:    DB 0
sfg:    DB 7
m7kind: DS 25
m7buf:  DS 1000
    ENDIF

