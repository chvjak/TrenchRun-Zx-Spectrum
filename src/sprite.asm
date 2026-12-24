; Masked sprites, clipped to the view. Data: db bytes per row, rows, then (keep mask, pixels) pairs; four versions 2 px apart.

draw_spr:                               ; HL -> 4 pointers, (sx) (sy) = centre in view pixels, A = colour of the cells it fills, 0 = none
        ld (.colour),a
        ld (.tab),hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld a,(de)
        ld (.w),a
        inc de
        dec a
        add a,a
        add a,a
        ld c,a
        ld b,0
        ld hl,(sx)
        or a
        sbc hl,bc
        ld (.x),hl
        ld a,l
        and 6
        ld c,a
        ld a,(de)
        ld (.h),a
        push hl
.tab EQU $+1
        ld hl,0
        add hl,bc
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc de
        inc de
        pop hl
        call shr3                       ; column of the first byte
        ld b,a
        ld c,0                          ; C = bytes to skip on the left
        or a
        jp p,.right
        neg
        ld c,a
        ld b,0
.right: ld a,b
        ld (.cx),a
.w EQU $+1
        ld a,0
        sub c
        ret c
        ret z
        ld l,a                          ; L = bytes to draw
        add a,b
        sub 32
        jr c,.fit
        ld h,a                          ; H = skipped on the right
        ld a,l
        sub h
        ret c
        ret z
        ld l,a
.fit:   ld a,l
        ld b,a                          ; entry = .be - 9*n
        add a,a
        add a,a
        add a,a
        add a,b
        neg
        push hl
        ld hl,.be-256
        add a,l
        ld l,a
        jr nc,.e1
        inc h
.e1:    ld (.j),hl
        pop hl
        ld a,(.w)
        sub l
        add a,a
        ld (.skip),a                    ; per row
        ld a,c
        add a,a
        add a,e                         ; first row starts behind the left skip
        ld e,a
        jr nc,.e
        inc d
.e:
.h EQU $+1
        ld a,0
        ld b,a
        srl a
        ld c,a
        ld a,b
        ld b,0
        ld hl,(sy)
        or a
        sbc hl,bc
        ld (.y),hl
        ld b,a                          ; B = rows
        bit 7,h
        jr z,.top
.up:    push bc                         ; above the view: skip rows
        ld a,(.w)
        add a,a
        add a,e
        ld e,a
        jr nc,.u1
        inc d
.u1:    pop bc
        dec b
        ret z
        inc l
        jr nz,.up
.top:   ld a,h
        or a
        ret nz
        ld a,l
        cp VH
        ret nc
        ld c,l                          ; C = line
        ld a,VH
        sub l
        cp b
        jr nc,.rows
        ld b,a
.rows:  ld a,(scr_or)
        ld (.or),a
.row:   push bc
        ld l,c
        ld h,high SCRHI
        ld a,(hl)
.or EQU $+1
        or 0
        ld b,a
        set 7,l
        ld a,(hl)
.cx EQU $+1
        add a,0
        ld l,a
        ld h,b
.j EQU $+1
        jp .b                           ; unrolled: 9 bytes of code per cell
.b:     DUP 7
        ld a,(de)
        inc de
        and (hl)
        ld c,a
        ld a,(de)
        inc de
        or c
        ld (hl),a
        inc l
        EDUP
.be:
.skip EQU $+1
        ld a,0
        add a,e
        ld e,a
        jr nc,.s1
        inc d
.s1:    pop bc
        inc c
        djnz .row
.colour EQU $+1
        ld a,0
        or a
        ret z
        ld (rect.col),a                 ; cells that are mostly inside the box
.x EQU $+1
        ld hl,0
        ld de,4
        add hl,de
        call shr3
        ld (rect.c1),a
        ld b,a
        ld a,(.w)
        dec a
        dec a
        add a,b
        ld (rect.c2),a
.y EQU $+1
        ld hl,0
        ld de,4
        add hl,de
        push hl
        call shr3
        ld (rect.r1),a
        pop hl
        ld a,(.h)
        sub 8
        jr nc,.r
        xor a
.r:     ld e,a
        add hl,de
        call shr3
        ld (rect.r2),a
        jp rect

draw_ship:                              ; at (sx),(sy); always inside the view
        ld hl,(sx)
        ld de,-24
        add hl,de
        ld a,l
        and $FE
        ld (.sx),a
        rrca
        rrca
        rrca
        and 31
        ld (.cx),a
        ld a,(sy)
        sub 13
        ld (.sy),a
        ld a,(scr_or)
        ld (.or),a
        ld a,(roll)
        add a,a
        add a,a
        add a,a
        ld c,a
        ld a,(.sx)
        and 6
        add a,c
        ld l,a
        ld h,0
        ld de,T_SHIP
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc de
        ld a,(de)
        inc de
        ld b,a
        ld a,(.sy)
        ld c,a
.row:   ld a,c
        cp VH
        jr nc,.colour
        push bc
        ld l,c
        ld h,high SCRHI
        ld a,(hl)
.or EQU $+1
        or 0
        ld b,a
        set 7,l
        ld a,(de)
        inc de
        add a,(hl)
.cx EQU $+1
        add a,0
        ld l,a
        ld h,b
        ld a,(de)
        inc de
        ld b,a
.b:     ld a,(de)
        inc de
        and (hl)
        ld c,a
        ld a,(de)
        inc de
        or c
        ld (hl),a
        inc l
        djnz .b
        pop bc
        inc c
        djnz .row
.colour:
        ld a,(roll)                     ; colour map number = roll*16 + shift*4 + (y & 7)/2, one byte per row, bit 7 = first cell
        add a,a
        add a,a
        ld b,a
        ld a,(draw_ship.sx)
        rrca
        and 3
        or b
        add a,a
        add a,a
        ld b,a
        ld a,(draw_ship.sy)
        rrca
        and 3
        or b
        ld l,a
        ld h,0
        ld d,h
        ld e,l
        add hl,hl
        add hl,hl
        add hl,de                       ; *5
        ld de,SHIPCOL
        add hl,de
        ex de,hl
        ld a,(draw_ship.sy)
        rrca
        rrca
        rrca
        and 31
        ld c,a
        ld b,5
.r:     ld a,c
        cp VH/8
        ret nc
        call attr_addr
        ld a,(draw_ship.cx)
        add a,l
        ld l,a
        ld a,(de)
        inc de
.c:     add a,a
        jr nc,.n
        ld (hl),$47
.n:     inc l
        or a
        jr nz,.c
        inc c
        djnz .r
        ret
.sx:    db 0
.sy:    db 0

place:                                  ; D = x, C = y, E = z in the canyon -> (sx),(sy)
        push bc
        push de
        ld a,d
        call sproj
        ld a,(vpx)
        ld e,a
        ld d,0
        add hl,de
        ld (sx),hl
        pop de
        pop bc
        ld a,CAM_Y
        sub c
        call sproj
        ld a,(vpy)
        ld e,a
        ld d,0
        add hl,de
        ld (sy),hl
        ret

draw_beam:                              ; girder across the trench: C = y, E = z
        ld a,e
        ld (.z),a
        ld d,0
        call place
        ld a,(.z)
        ld e,a
        ld a,7
        call proj
        or a
        jr nz,.t
        inc a
.t:     ld e,a
        ld d,0
        ld hl,(sy)
        push hl
        or a
        sbc hl,de
        bit 7,h
        jr z,.y0
        ld hl,0
.y0:    ld a,l
        ld (.top),a
        ld a,h
        pop hl
        or a
        ret nz
        add hl,de
        bit 7,h
        ret nz
        ld a,h
        or a
        jr nz,.y1
        ld a,l
        cp VH
        jr c,.y2
.y1:    ld a,VH-1
.y2:    ld b,a
.top EQU $+1
        ld a,0
        cp b
        ret nc
        ld c,a                          ; lines C..B
        push bc
        ld a,(beam_w)                   ; half the canyon's width there
.z EQU $+1
        ld e,0
        call proj
        ld c,a
        ld a,(vpx)
        ld b,a
        sub c
        jr nc,.l1
        xor a
.l1:    rrca
        rrca
        rrca
        and 31
        ld (.c1),a
        ld a,b
        add a,c
        jr nc,.l2
        ld a,255
.l2:    rrca
        rrca
        rrca
        and 31
        ld hl,.c1
        sub (hl)
        inc a
        ld (.n),a
        add a,a
        neg
        ld e,a
        ld d,255
        ld hl,CHAIN_END
        add hl,de
        ld (.jp),hl
        pop bc
        push bc
        ld a,c                          ; colour
        add a,4
        rrca
        rrca
        rrca
        and 15
        ld (rect.r1),a
        ld a,b
        sub 3
        jr c,.nocol
        rrca
        rrca
        rrca
        and 15
        ld hl,rect.r1
        cp (hl)
        jr nc,.r2
        ld a,(hl)                       ; thin: one row all the same
.r2:    ld (rect.r2),a
        ld a,(.c1)
        ld (rect.c1),a
        ld hl,.n
        add a,(hl)
        dec a
        ld (rect.c2),a
        ld a,$46
        ld (rect.col),a
        call rect
.nocol: pop bc
        ld a,255
        call .line                      ; bright rims
        ld e,$F0                        ; slanted stripes
.l:     inc c
        ld a,c
        cp b
        jr nc,.last
        ld a,e
        rrca
        ld e,a
        call .line
        jr .l
.last:  ld a,255
.line:  push bc                         ; A = byte, C = line; keeps E
        ld d,a
        ld l,c
        ld h,high SCRHI
        ld a,(scr_or)
        or (hl)
        set 7,l
        ld l,(hl)
        ld h,a
.c1 EQU $+1
        ld a,0
        add a,l
        ld l,a
        ld c,d
.jp EQU $+1
        call 0
        pop bc
        ret
.n:     db 0
beam_w: db 0

draw_bolt:                              ; IX -> on, x, y, z, light colour. Two streaks from the wing tips
        ld a,(ix+4)
        and 7
        or $40                          ; ink of its light, black paper
        ld (.col),a
        ld a,(ix+3)
        cp 70
        ld a,(ix+1)
        jr nc,.streak                   ; far away the two are one
        sub 10
        call .streak
        ld a,(ix+1)
        add a,10
.streak:
        ld d,a
        ld c,(ix+2)
        ld e,(ix+3)
        push bc
        push de
        call place
        ld hl,(sx)
        ld (.x1),hl
        ld hl,(sy)
        ld (.y1),hl
        pop de
        pop bc
        ld a,e
        add a,24                        ; length in depth
        ld e,a
        call place                      ; far end; walk from there to the near end in 8 steps
.x1 EQU $+1
        ld hl,0
        ld de,(sx)
        call .eighth
        ld (.dx),hl
.y1 EQU $+1
        ld hl,0
        ld de,(sy)
        call .eighth
        ld (.dy),hl
        ld a,(sx)                       ; 8.8 from here on; the axis is on screen, so 8 bits do for all that is drawn
        ld h,a
        ld l,128
        ld a,(sx+1)
        or a
        ret nz
        ld a,(sy)
        cp VH-3
        ret nc
        ld d,a
        ld e,128
        ld b,8
        ld a,(ix+3)
        cp 20
        jr c,.p
        ld b,4
        cp 48
        jr c,.p
        ld b,2
.p:     push bc                         ; first black cells along the way, then the streak on them
        push de
        push hl
        push bc
        push de
        push hl
        ld a,1
        ld (.clr),a
        call .walk
        pop hl
        pop de
        pop bc
        xor a
        ld (.clr),a
        call .walk
        pop hl
        pop de
        pop bc
        ret
.walk:  push bc
        push de
        push hl
        call .stamp
        pop hl
.dx EQU $+1
        ld bc,0
        add hl,bc
        pop de
        ex de,hl
.dy EQU $+1
        ld bc,0
        add hl,bc
        ex de,hl
        pop bc
        ld a,d
        cp VH-3
        ret nc
        djnz .walk
        ret
.eighth: or a                           ; (HL-DE)*256/8
        sbc hl,de
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ret
.stamp: ld a,h                          ; H = x, D = y: 3 px wide, 3 lines, cell in the bolt's colour
        and 7
        ld c,a
        ld a,h
        rrca
        rrca
        rrca
        and 31
        ld e,a
        ld b,0
        ld hl,dot
        add hl,bc
        ld c,(hl)
        ld l,d
        ld h,high SCRHI
        ld a,(scr_or)
        or (hl)
        set 7,l
        ld l,(hl)
        ld h,a
        ld a,l
        add a,e
        ld l,a
.clr EQU $+1
        ld a,0
        or a
        jr z,.ink
        ld a,h
        and $F8
        ld h,a
        xor a
        DUP 7
        ld (hl),a
        inc h
        EDUP
        ld (hl),a
        jr .c
.ink:   ld b,3
.s:     ld a,(hl)
        or c
        ld (hl),a
        inc h
        ld a,h
        and 7
        jr nz,.in
        dec b                           ; do not cross a cell border
        jr .c
.in:    djnz .s
.c:     ld a,d
        rrca
        rrca
        rrca
        and 31
        call attr_addr
        ld a,l
        add a,e
        ld l,a
.col EQU $+1
        ld (hl),0
        ret
dot:    db $E0,$E0,$70,$38,$1C,$0E,$07,$07
sx:     dw 0
sy:     dw 0
