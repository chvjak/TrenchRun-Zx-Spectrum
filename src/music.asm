; Tiny 3-channel AY driver, called from the 50 Hz interrupt (no paging, no alternate registers).
; A = bass, B = lead/arp, C = drums, replaced by sound effects and by the engine when idle.

music_tick:
        ld hl,m_tempo
        dec (hl)
        jr nz,.norow
        ld (hl),6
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
        ld a,13
        ld (m_va),a
.nobass:
        ld a,(m_pat+1)
        call .fetch
        jr z,.nolead
        call .period
        ld (ayr+2),de
        ld a,12
        ld (m_vb),a
.nolead:
        ld a,(m_pat+2)
        call .fetch
        jr z,.norow
        ld (m_drum),a
        xor a
        ld (m_dt),a
.norow:
        ld hl,m_va                      ; envelopes
        call .decay
        ld (ayr+8),a
        ld hl,m_vb
        call .decay
        ld (ayr+9),a
        ld c,%00111000                  ; mixer: tones on, noise off
        ld a,(sfx)
        or a
        jp nz,.sfx
        ld a,(m_drum)
        or a
        jp z,.engine
        ld b,a
        ld hl,m_dt
        ld a,(hl)
        inc (hl)
        dec b
        jr z,.kick
        dec b
        jr z,.snare
        ld b,a                          ; hat
        ld a,1
        ld (ayr+6),a
        ld a,9
        sub b
        sub b
        sub b
        jr c,.dend
        ld c,%00011100
        jp .setc
.snare: ld b,a
        ld a,9
        ld (ayr+6),a
        ld hl,280
        ld (ayr+4),hl
        ld a,14
        sub b
        sub b
        jr c,.dend
        ld c,%00011000
        jp .setc
.kick:  cp 8
        jr nc,.dend
        ld b,a
        add a,2
        ld h,a
        ld l,0
        ld (ayr+4),hl
        ld a,15
        sub b
        jr .setc
.dend:  xor a
        ld (m_drum),a
.engine:                                ; hum: pitch follows speed
        ld a,(speed)
        cpl
        ld l,a
        ld h,0
        add hl,hl
        ld de,300
        add hl,de
        ld (ayr+4),hl
        ld a,(eng_vol)
        jr .setc
.sfx:   ld b,a                          ; 1 laser, 2 blast, 3 scrape, 4 beep
        ld hl,sfx_t
        ld a,(hl)
        inc (hl)
        ld e,a
        dec b
        jr z,.boost
        dec b
        jr z,.hit
        dec b
        jr z,.scrape
        cp 8
        jr nc,.send
        ld hl,90
        ld (ayr+4),hl
        ld a,12
        jr .setc
.boost: cp 7                            ; laser: a fast falling chirp
        jr nc,.send
        add a,a
        add a,a
        add a,a
        add a,a
        add a,a
        add a,38
        ld l,a
        ld h,0
        ld (ayr+4),hl
        ld a,13
        sub e
        jr .setc
.hit:   cp 20
        jr nc,.send
        ld (ayr+6),a
        ld h,a
        ld l,80
        ld (ayr+4),hl
        srl a
        neg
        add a,15
        ld c,%00011000
        jr .setc
.scrape:cp 3
        jr nc,.send
        ld a,20
        ld (ayr+6),a
        ld a,10
        ld c,%00011100
        jr .setc
.send:  xor a
        ld (sfx),a
        jr .engine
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
.decay: ld a,(hl)
        or a
        ret z
        dec (hl)
        srl a
        add a,2
        ret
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
m_va:    db 0
m_vb:    db 0
m_drum:  db 0
m_dt:    db 0
sfx:     db 0
sfx_t:   db 0
eng_vol: db 0
ayr:     ds 11
