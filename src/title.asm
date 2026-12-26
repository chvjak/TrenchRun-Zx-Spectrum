; HL = 16 scanlines of title artwork and 64 attributes. DE = first
; pixel address. The two character rows must share a screen third.
draw_logo:
        push de
        ld a,2
.row:   push af
        ld a,8
.line:  push de
        ld bc,32
        ldir
        pop de
        inc d
        dec a
        jr nz,.line
        ld a,d
        sub 8
        ld d,a
        ld a,e
        add a,32
        ld e,a
        pop af
        dec a
        jr nz,.row
        pop de
        ld a,d
        and $80
        ld b,a
        ld a,d
        rrca
        rrca
        rrca
        and 3
        or $58
        or b
        ld d,a
        ld bc,64
        ldir
        ret
