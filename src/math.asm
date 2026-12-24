; ---------------------------------------------------------------- arithmetic
mul8:                                   ; HL = A*E by quarter squares; trashes A BC D
        ld d,a
        add a,e
        ld l,a
        ld a,0
        adc a,high SQ
        ld h,a
        ld c,(hl)
        inc h
        inc h
        ld b,(hl)
        ld a,d
        sub e
        jr nc,.p
        neg
.p:     ld l,a
        ld h,high SQ
        ld a,c
        sub (hl)
        ld c,a
        inc h
        inc h
        ld a,b
        sbc a,(hl)
        ld h,a
        ld l,c
        ret

proj:                                   ; A = distance from the axis, E = z -> A = pixels, 255 = that or more
        ld l,e
        ld h,high SCALE
        bit 7,e
        jr nz,.far
        bit 6,e
        jr nz,.far
        ld e,(hl)
        call mul8
        add hl,hl
        jr c,.sat
        add hl,hl
        jr c,.sat
        ld a,h
        ret
.sat:   ld a,255
        ret
.far:   ld e,(hl)
        call mul8
        ld a,h
        srl a
        ret

sproj:                                  ; A = signed distance, E = z -> HL = signed pixels
        or a
        jp m,.neg
        call proj
        ld l,a
        ld h,0
        ret
.neg:   neg
        call proj
        neg
        ld l,a
        ld h,255
        ret nz
        inc h
        ret

div8:                                   ; DE = A*256/C, C < 100, through 1/C
        ld hl,RECIP
        ld b,0
        add hl,bc
        ld e,(hl)
        ld c,100
        add hl,bc
        push af
        push hl
        call mul8
        pop de
        pop af
        push hl
        ld h,d
        ld l,e
        ld e,(hl)
        call mul8
        pop de
        ld e,d
        ld d,0
        add hl,de
        ex de,hl
        ret

negde:  xor a
        sub e
        ld e,a
        sbc a,a
        sub d
        ld d,a
        ret

shr3:   sra h                           ; HL/8 -> A = L
        rr l
        sra h
        rr l
        sra h
        rr l
        ld a,l
        ret
