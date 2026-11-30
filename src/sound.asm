; =============================================================================================
;  SOUND and ENVELOPE on the 480Z's 1-bit speaker.
;
;  Four channels as on the BBC Micro (0 = noise, 1-3 = tones), each with a queue of 4 notes.
;  The sequencer runs 100 times a second from the clock interrupt. One voice sounds at a time:
;  by default the lowest-numbered tone channel that is playing (channel 1 usually has the tune),
;  then noise; the others keep time silently. *FX210,3 cycles between them every 6 cs instead. CTC channel 0 makes the tone: it interrupts every TC*16 cycles and the speaker
;  flips every K interrupts (PTAB). Pitch envelopes are followed; amplitude only decides
;  whether a note is heard.
; =============================================================================================

CH_SIZE EQU 32
; channel record
C_ACT   EQU 0               ; 1 while a note (or rest) is under way
C_AMP   EQU 1               ; amplitude (0 = silent, negative = loud, 1-16 = envelope)
C_PIT   EQU 2               ; current pitch
C_REML  EQU 3               ; centiseconds left (FFFF = until flushed)
C_REMH  EQU 4
C_EST   EQU 5               ; envelope section 0-2, 3 = finished
C_ECNT  EQU 6               ; steps left in the section
C_ETIM  EQU 7               ; centiseconds to the next step
C_EPTR  EQU 8               ; (2) envelope data
C_QN    EQU 10              ; notes queued
C_QH    EQU 11              ; queue head 0-3
C_Q     EQU 12              ; 4 x (amp, pitch, dur lo, dur hi)

snd_reset:                  ; stop everything
        di
        ld hl,sndch
        ld b,CH_SIZE*4
.c:     ld (hl),0
        inc hl
        djnz .c
        xor a
        ld (sndact),a
        ei
        jp tone_off

snd_flush:                  ; A = channel 0-3: drop its queue and current note
        call chptr
        di
        ld (ix+C_ACT),0
        ld (ix+C_QN),0
        ei
        ret

chptr:  and 3               ; IX = channel A's record
        rrca
        rrca
        rrca                ; *32
        ld e,a
        ld d,0
        ld ix,sndch
        add ix,de
        ret

snd_free:                   ; A = channel -> A = free queue places
        call chptr
        ld a,4
        sub (ix+C_QN)
        ret

; OSWORD 7: IX -> channel(2), amplitude(2), pitch(2), duration(2)
sound:  ld a,(ix+0)
        ld (s_chan),a
        ld a,(ix+2)
        ld (s_amp),a
        ld a,(ix+4)
        ld (s_pit),a
        ld a,(ix+6)
        ld (s_dur),a
        ld a,(s_chan)
        and 10h             ; flush?
        jr z,snd_q
        ld a,(s_chan)
        call snd_flush
snd_q:  ld a,(s_chan)       ; wait for room in the queue
        call chptr
.w:     ld a,(ix+C_QN)
        cp 4
        jr c,snd_add
        push ix
        call G_TRAP         ; allows Escape
        pop ix
        jr .w
snd_add:                    ; queue (s_amp, s_pit, s_dur) on channel IX
        ld a,(s_dur)        ; duration: 1/20 s units -> centiseconds (255 = for ever)
        cp 255
        ld hl,0FFFFh
        jr z,.d
        or a
        jr nz,.d1
        inc a
.d1:    ld l,a
        ld h,0
        ld d,h
        ld e,l
        add hl,hl
        add hl,hl
        add hl,de           ; *5
.d:     di
        ld a,(ix+C_QH)
        add a,(ix+C_QN)
        and 3
        add a,a
        add a,a
        add a,C_Q
        ld e,a
        ld d,0
        push ix
        pop iy
        add iy,de
        ld a,(s_amp)
        ld (iy+0),a
        ld a,(s_pit)
        ld (iy+1),a
        ld (iy+2),l
        ld (iy+3),h
        inc (ix+C_QN)
        ld a,1
        ld (sndact),a
        ei
        ret

bell:   ld a,3              ; VDU 7: SOUND 3,-15,101,6 if there is room
        ld (s_chan),a
        ld a,0F1h
        ld (s_amp),a
        ld a,101
        ld (s_pit),a
        ld a,6
        ld (s_dur),a
        ld a,3
        call chptr
        ld a,(ix+C_QN)
        cp 4
        ret nc
        jr snd_add

; OSWORD 8: IX -> n, then 13 bytes: T, PI1-3, PN1-3, AA, AD, AS, AR, ALA, ALD
envelope:
    IFDEF LITE
        ret                 ; lite: envelopes are accepted and ignored
    ELSE
        ld a,(ix+0)
        dec a
        and 15
        ld l,a
        ld h,0
        ld d,h
        ld e,l
        add hl,hl
        add hl,de           ; *3
        add hl,hl
        add hl,hl
        add hl,de           ; *13
        ld de,envs
        add hl,de
        ex de,hl
        push ix
        pop hl
        inc hl
        ld bc,13
        ldir
        ret
    ENDIF

; ---- the sequencer: 100 times a second, from the clock interrupt ------------------------------
snd_cs: ld ix,sndch
        ld b,4
        xor a
        ld (s_live),a
.ch:    push bc
        ld a,(ix+C_ACT)
        or a
        jr z,.idle
        ld l,(ix+C_REML)    ; count the note down
        ld h,(ix+C_REMH)
        ld a,h
        and l
        inc a
        jr z,.env           ; FFFF: for ever
        dec hl
        ld (ix+C_REML),l
        ld (ix+C_REMH),h
        ld a,h
        or l
        jr nz,.env
        ld (ix+C_ACT),0     ; finished
.idle:  ld a,(ix+C_QN)
        or a
        jr z,.next
        call snd_start
.env:   ld a,(ix+C_AMP)
        or a
        jr z,.next          ; a rest
    IFNDEF LITE
        bit 7,a
        call z,snd_env      ; 1-16: envelope
    ENDIF
        ld hl,s_live
        inc (hl)
.next:  ld de,CH_SIZE
        add ix,de
        pop bc
        djnz .ch
        ; choose the voice
        ld a,(s_live)
        or a
        jr nz,.some
        ld a,0FFh
        ld (s_cur),a
        call tone_off
        ld a,(sndch+C_QN)   ; anything still to come?
        ld hl,sndch+C_ACT
        or (hl)
        ld hl,sndch+CH_SIZE+C_QN
        or (hl)
        ld hl,sndch+CH_SIZE+C_ACT
        or (hl)
        ld hl,sndch+2*CH_SIZE+C_QN
        or (hl)
        ld hl,sndch+2*CH_SIZE+C_ACT
        or (hl)
        ld hl,sndch+3*CH_SIZE+C_QN
        or (hl)
        ld hl,sndch+3*CH_SIZE+C_ACT
        or (hl)
        ld (sndact),a
        ret
.some:  ld a,(discio)        ; a disc call is using CTC 0: time the notes but keep quiet
        or a
        jr nz,.mute
        ld a,(sndstyle)     ; 0 melody priority, 1 off, 2 Electron, 3 arpeggio
        cp 1
        jr nz,.on
.mute:  ld a,0FFh           ; off: notes are timed but not heard
        ld (s_cur),a
        jp tone_off
.on:
    IFNDEF LITE
        cp 3
        jr z,.multi
        cp 2
        ld hl,PRIO0         ; channels in order of priority, 0FFh at the end
        jr nz,.pr
    ENDIF
        ld hl,PRIO2         ; Electron style (always, in the lite build): 1, then noise
.pr:    ld a,(hl)
        inc hl
        cp 0FFh
        jr z,.quiet
        push hl
        push af
        call chptr
        pop af
        pop hl
        ld b,a
        ld a,(ix+C_ACT)
        or a
        jr z,.pr
        ld a,(ix+C_AMP)
        or a
        jr z,.pr
        ld a,b
        push af
        jr .found
.quiet: ld a,0FFh
        ld (s_cur),a
        jp tone_off
    IFNDEF LITE
.multi: ld hl,s_arp         ; every 6 cs move to the next sounding channel
        inc (hl)
        ld a,(hl)
        cp 6
        jr c,.keep
        ld (hl),0
        ld a,(s_sel)
        inc a
        and 3
        ld (s_sel),a
.keep:  ld a,(s_sel)        ; from s_sel, the first channel that is sounding
        ld b,4
.f:     push af
        call chptr
        ld a,(ix+C_ACT)
        or a
        jr z,.nf
        ld a,(ix+C_AMP)
        or a
        jr nz,.found
.nf:    pop af
        inc a
        and 3
        djnz .f
        ret
    ENDIF
.found: pop af
        ld (s_sel),a
        ld c,a              ; channel
        ld b,(ix+C_PIT)
        ld a,(s_cur)
        cp c
        jr nz,.set
        ld a,(s_curp)
        cp b
        ret z
.set:   ld a,c
        ld (s_cur),a
        ld a,b
        ld (s_curp),a
        jp tone_set         ; C = channel, B = pitch

snd_start:                  ; take the next note from the queue
        ld a,(ix+C_QH)
        add a,a
        add a,a
        add a,C_Q
        ld e,a
        ld d,0
        push ix
        pop iy
        add iy,de
        ld a,(iy+0)
        ld (ix+C_AMP),a
        ld a,(iy+1)
        ld (ix+C_PIT),a
        ld a,(iy+2)
        ld (ix+C_REML),a
        ld a,(iy+3)
        ld (ix+C_REMH),a
        ld a,(ix+C_QH)
        inc a
        and 3
        ld (ix+C_QH),a
        dec (ix+C_QN)
        ld (ix+C_ACT),1
    IFDEF LITE
        ret
    ELSE
        ld a,(ix+C_AMP)     ; envelope: start its pitch sections
        or a
        ret z
        bit 7,a
        ret nz
        dec a
        and 15
        ld l,a
        ld h,0
        ld d,h
        ld e,l
        add hl,hl
        add hl,de
        add hl,hl
        add hl,hl
        add hl,de
        ld de,envs
        add hl,de
        ld (ix+C_EPTR),l
        ld (ix+C_EPTR+1),h
        ld (ix+C_EST),0
        inc hl
        inc hl
        inc hl
        inc hl
        ld a,(hl)           ; PN1
        ld (ix+C_ECNT),a
        ld (ix+C_ETIM),1
        ret

snd_env:                    ; one centisecond of the pitch envelope
        dec (ix+C_ETIM)
        ret nz
        ld l,(ix+C_EPTR)
        ld h,(ix+C_EPTR+1)
        ld a,(hl)           ; T
        and 7Fh
        jr nz,.t
        inc a
.t:     ld (ix+C_ETIM),a
        ld c,3              ; at most 3 empty sections in a row
.sec:   ld a,(ix+C_EST)
        cp 3
        jr c,.in
        bit 7,(hl)          ; all done: repeat unless T bit 7
        ret nz
        ld (ix+C_EST),0
        push hl
        inc hl
        inc hl
        inc hl
        inc hl
        ld a,(hl)
        pop hl
        ld (ix+C_ECNT),a
        ld a,(ix+C_EST)
.in:    ld a,(ix+C_ECNT)
        or a
        jr nz,.step
        inc (ix+C_EST)      ; next section
        ld a,(ix+C_EST)
        cp 3
        jr nc,.nx
        push hl
        add a,4
        ld e,a
        ld d,0
        add hl,de
        ld a,(hl)           ; PN of the new section
        pop hl
        ld (ix+C_ECNT),a
.nx:    dec c
        jr nz,.sec
        ret
.step:  dec (ix+C_ECNT)
        ld a,(ix+C_EST)
        inc a
        ld e,a
        ld d,0
        add hl,de
        ld a,(hl)           ; PI of this section
        add a,(ix+C_PIT)
        ld (ix+C_PIT),a
        ret

    ENDIF

; ---- the tone generator ----------------------------------------------------------------------------
PRIO0:  DB 1,2,3,0,0FFh      ; melody priority: the lowest-numbered tone channel, noise last
PRIO2:  DB 1,0,0FFh         ; Electron style: channel 1, else noise

tone_set:                   ; C = channel (0 = noise), B = pitch
        ld a,c
        or a
        jr z,.noise
        ld l,b
        ld h,0
        add hl,hl
        ld de,PTAB
        add hl,de
        ld e,(hl)           ; TC
        inc hl
        ld d,(hl)           ; K
        xor a
        jr .go
.noise: ld a,b              ; noise: three rates (3 and 7 follow channel 1 - as rate 1 here)
        and 3
        ld e,20
        jr z,.n1
        ld e,40
        dec a
        jr z,.n1
        ld e,80
.n1:    ld d,1
        ld a,1
.go:    di
        ld (tmode),a
        ld a,1
        ld (toneon),a
        ld a,d
        ld (tk),a
        ld (tcnt),a
        ld a,87h            ; interrupt, timer, prescaler 16, constant follows, reset
        out (CTC0),a
        ld a,e
        out (CTC0),a
        ei
        ret

tone_off:                   ; (only when the tone is on: CTC 0 is the disc link's clock, and
        ld a,(toneon)       ; resetting it on every tick would upset a transfer)
        or a
        ret z
        di
        xor a
        ld (toneon),a
        ld a,03h
        out (CTC0),a
        ld a,47h            ; back to the disc link's clock
        out (CTC0),a
        ld a,01h
        out (CTC0),a
        xor a
        ld (spk),a
        ld a,(FW_CTL2)
        and 0DFh
        out (P_CTL2),a
        ei
        ret
