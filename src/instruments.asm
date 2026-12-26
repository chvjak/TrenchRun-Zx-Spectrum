; This code shares bank 6 with the instrument font and perspective pictures.
score_glyphs:
        ld hl,(score)
        ld de,mask_buf
        ld bc,-1000
        call .digit
        ld bc,-100
        call .digit
        ld bc,-10
        call .digit
        ld a,l
        jr .glyph
.digit: ld a,-1
.d:     inc a
        add hl,bc
        jr c,.d
        sbc hl,bc
.glyph: push hl
        ld l,a
        ld h,0
        DUP 5
        add hl,hl
        EDUP
        ld bc,NUMBERS
        add hl,bc
        ld bc,32
        ldir
        pop hl
        ret
