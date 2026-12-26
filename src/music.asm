; Tiny 3-channel AY driver, called from the 50 Hz interrupt (no paging, no alternate registers).
; A = bass pulse, B = melody, C = percussion, effects and engine.

        INCLUDE "../gen/cue.inc"
ROW_TICKS EQU 5                          ; four rows per beat at 150 BPM

music_tick:
        ld hl,m_tempo
        dec (hl)
        jr nz,.norow
        ld (hl),ROW_TICKS
        ld a,(m_row)
        inc a
        and 15
        ld (m_row),a
        jr nz,.same
        ld hl,(m_seq)                   ; next order: db bass,lead,drum pattern numbers, 255 = loop
        ld a,(hl)
        inc a
        jr nz,.ord
        ld hl,M_ORDER
.ord:   ld de,m_pat
        ldi
        ldi
        ldi
        ld (m_seq),hl
.same:  ld a,(m_pat)
        call .fetch
        jr z,.nobass
        call .period
        ld (ayr+0),de
        xor a
        ld (m_va),a
.nobass:
        ld a,(m_pat+1)
        call .fetch
        jr z,.nolead
        call .period
        ld (ayr+2),de
        xor a
        ld (m_vb),a
.nolead:
        ld a,(m_pat+2)
        call .fetch
        jr z,.norow
        add a,4                        ; percussion comes after the four combat sounds
        ld (m_drum),a
        xor a
        ld (m_dt),a
.norow:
        ld hl,m_va
        ld de,.bass
        call .envelope
        ld (ayr+8),a
        ld hl,m_vb
        ld de,.lead
        call .envelope
        ld (ayr+9),a
        IFNDEF MARCH
        ; Slow drift of a few cents in the sustained voice. Each new
        ; attack reloads its exact pitch, so detuning never accumulates.
        or a
        jr z,.steady
        ld a,(m_vb)
        and 7
        jr nz,.steady
        ld a,(m_vb)
        and 8
        ld hl,(ayr+2)
        jr z,.down
        inc hl
        jr .bend
.down:  dec hl
.bend:  ld (ayr+2),hl
.steady:
        ENDIF
        ld a,(sfx)
        or a
        jr z,.drums
        ld hl,m_drum                    ; discard percussion masked by a shot
        ld (hl),0
        ld hl,sfx_t
        jr .event
.drums: ld a,(m_drum)
        or a
        jr z,.engine
        ld hl,m_dt
.event: ld e,(hl)                       ; byte offset of the next register triple
        inc (hl)
        inc (hl)
        inc (hl)
        dec a
        add a,a
        ld l,a
        ld h,0
        ld bc,.clips
        add hl,bc
        ld c,%00111000
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ld d,0
        add hl,de
        ld a,(hl)                       ; 0 terminates, $80 = noise only, else noise period
        or a
        jr z,.end
        bit 7,a
        jr z,.both
        ld c,%00011100
        jr .noise
.both:  cp 32                           ; 32 = pure tone
        jr z,.noise
        ld c,%00011000
.noise: and 31
        ld (ayr+6),a
        inc hl
        ld a,(hl)
        ld (ayr+4),a
        inc hl
        ld a,(hl)
        and 15
        ld (ayr+5),a
        ld a,(hl)
        rrca
        rrca
        rrca
        rrca
        and 15
        jr .setc
.end:   xor a
        ld (sfx),a
        ld (m_drum),a
.engine:
        ld a,(speed)
        cpl
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        ld de,1060
        add hl,de
        ld (ayr+4),hl
        ld a,30
        ld (ayr+6),a
        ld c,%00011000
        ld a,(eng_vol)
.setc:  ld (ayr+10),a
        ld a,c
        ld (ayr+7),a
        ld hl,ayr                       ; write R0..R10
        xor a
        ld de,$FFBF
        ld c,$FD
.out:   ld b,d
        out (c),a
        ld b,e
        inc b
        outi                            ; B is decremented before it reaches the bus
        inc a
        cp 11
        jr nz,.out
        ret
.envelope:
        ld a,(hl)
        add a,e
        ld e,a
        jr nc,.level
        inc d
.level: ld a,(de)
        or a
        ret z
        inc (hl)
        ret
        IFDEF MARCH
        ; Short bass strokes and a pronounced brass attack with a held body.
.bass:  db 12,13,12,12,11,10,9,8,7,5,4,3,0
.lead:  db 10,13,13,12,12,12,11,11,11,11,11,11,10,10
        db 10,10,10,10,9,9,9,8,8,8,7,7,6,6,5,4,3,2,0
        ELSE
.bass:  db 10,12,13,13,12,12,12,12,11,11,11,11,10,10,10,10,9,9,9,9,8,8,7,7,6,5,4,3,0
.lead:
        db 4,5,6,7,7,8,8,8,9,9,9,9,10,10,10,10
        db 11,11,11,11,11,11,11,11,10,10,10,10
        db 9,9,9,9,9,9,9,9,9,9,8,8,8,8,8,8,7,7,7,7,6,6,5,5,4,3,2,1,0
        ENDIF
.bass_end EQU .lead-.bass-1
.lead_end EQU $-.lead-1
.clips: dw .shot,.blast,.strike,.alert,.thud,.metal,.tick
        ; One interrupt per entry. Pack the level above the 12-bit period.
AYSTEP  MACRO noise,period,volume
        db noise
        dw (volume << 12) | period
        ENDM
.shot:  AYSTEP $83,0,10                 ; short crack with a resonant, gated tail
        AYSTEP 6,312,12
        AYSTEP 5,316,11
        AYSTEP 11,628,10
        AYSTEP 15,665,9
        AYSTEP $95,0,8
        AYSTEP $9A,0,7
        AYSTEP $9E,0,6
        db 0
.blast: AYSTEP $85,0,12
        AYSTEP $8D,0,13
        AYSTEP 20,1430,14
        AYSTEP 26,1830,14
        AYSTEP 31,1960,14
        AYSTEP 28,2060,14
        AYSTEP $9F,0,13
        AYSTEP 29,2120,13
        AYSTEP 31,2110,12
        AYSTEP $9E,0,12
        AYSTEP $9B,0,11
        AYSTEP 27,2090,11
        AYSTEP 31,2140,11
        AYSTEP $9E,0,10
        AYSTEP $98,0,10
        AYSTEP $9B,0,9
        AYSTEP $9F,0,9
        AYSTEP $9C,0,8
        AYSTEP $9D,0,8
        AYSTEP $9F,0,7
        AYSTEP $9F,0,6
        AYSTEP $9F,0,5
        db 0
.strike:AYSTEP $82,0,14                 ; hull impact, secondary clank, low body
        AYSTEP 4,465,14
        AYSTEP 11,472,12
        AYSTEP $97,0,10
        AYSTEP $86,0,13
        AYSTEP 13,1250,13
        AYSTEP 18,1300,12
        AYSTEP 22,1300,11
        AYSTEP 28,1310,10
        AYSTEP $9B,0,9
        AYSTEP $9E,0,8
        AYSTEP $9F,0,7
        db 0
.alert: AYSTEP 32,289,10                ; two measured alarm pulses
        DUP 4
        AYSTEP 32,289,12
        EDUP
        AYSTEP 32,289,9
        AYSTEP 32,289,5
        AYSTEP 32,289,0
        AYSTEP 32,289,0
        DUP 4
        AYSTEP 32,302,12
        EDUP
        AYSTEP 32,302,10
        AYSTEP 32,302,7
        db 0
        IFDEF MARCH
.thud:  AYSTEP 18,990,14
        AYSTEP 28,1550,13
        AYSTEP 31,1800,12
        AYSTEP 31,1870,10
        AYSTEP 31,1900,8
        db 0
.metal: AYSTEP $86,0,13                 ; snare with a short resonant body
        AYSTEP 9,540,12
        AYSTEP $89,0,11
        AYSTEP $8D,0,10
        AYSTEP $91,0,8
        db 0
.tick:  AYSTEP $87,0,10                 ; unaccented stroke
        AYSTEP $8B,0,9
        AYSTEP $8E,0,7
        db 0
        ELSE
.thud:  AYSTEP 25,1550,12
        AYSTEP 30,1980,12
        AYSTEP 31,1990,11
        AYSTEP 31,2000,10
        AYSTEP 31,2010,9
        AYSTEP 31,2020,8
        db 0
.metal: AYSTEP $8F,0,10
        AYSTEP 19,900,10
        AYSTEP 24,912,9
        AYSTEP $9C,0,8
        AYSTEP $9C,0,7
        db 0
.tick:  AYSTEP $8B,0,8
        AYSTEP $90,0,6
        db 0
        ENDIF
.fetch:                                 ; A = pattern -> A = byte at current row, Z if empty
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,M_PATTERNS
        add hl,de
        ld a,(m_row)
        add a,l
        ld l,a
        jr nc,.f1
        inc h
.f1:    ld a,(hl)
        or a
        ret
.period:
        ld l,a
        ld h,0
        add hl,hl
        ld de,M_PERIODS-2
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ret

m_tempo: db 1
m_row:   db 15
m_seq:   dw M_ORDER
m_pat:   db 0,0,0
m_va:    db music_tick.bass_end
m_vb:    db music_tick.lead_end
m_drum:  db 0
m_dt:    db 0
sfx:     db 0
sfx_t:   db 0
eng_vol: db 0
ayr:     ds 11
