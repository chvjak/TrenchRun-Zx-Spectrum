; Masked sprites, clipped to the view. Data: db bytes per row, rows, then (keep mask, pixels) pairs; four versions 2 px apart.

draw_spr:                               ; HL -> 4 pointers, (sx) (sy) = centre in view pixels, A = colour of the cells it fills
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
        sub VCOLS
        jr c,.fit
        ld h,a                          ; H = skipped on the right
        ld a,l
        sub h
        ret c
        ret z
        ld l,a
.fit:   ld a,l
        ld (.width),a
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
.rows:  push bc
        push de
        ld a,c
        add a,b
        dec a
        srl a
        srl a
        srl a
        srl c
        srl c
        srl c
        sub c
        inc a
        ld b,a
        ld a,(.cx)
        ld e,a
.width EQU $+1
        ld d,0
        call stale_rect
        pop de
        pop bc
        ld a,(scr_or)
        ld (.or),a
.row:   push bc
        ld l,c
        ld h,high SCRHI
        ld a,(hl)
.or EQU $+1
        or 0
        ld b,a
        inc h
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

; The sight is always in the view. Its seven ink columns straddle the
; quantized centre and its five active lines span sy-2 to sy+2.
aim_next:
        inc h
        ld a,h
        and 7
        ret nz
        ld a,l
        add a,32
        ld l,a
        ret c
        ld a,h
        sub 8
        ld h,a
        ret

draw_sight:
        ld a,(sx)
        and $FE
        sub 4
        ld e,a
        and 7
        ld l,a
        ld h,0
        ld bc,T_SIGHT
        add hl,bc
        ld c,(hl)
        inc hl
        ld b,(hl)
        ld (.aim),bc
        cp 2
        ld d,1
        jr c,.one
        inc d
.one:   srl e
        srl e
        srl e
        ld a,(sy)
        sub 2
        ld c,a
        ld l,a
        ld h,high SCRHI
        ld a,(scr_or)
        or (hl)
        inc h
        ld l,(hl)
        ld h,a
        ld a,l
        add a,e
        ld l,a
.aim EQU $+1
        call aim0
        ld a,c
        and 4
        ld b,1
        jr z,.line
        inc b
.line:  srl c
        srl c
        srl c
.r:     ld a,c
        call attr_addr
        ld a,l
        add a,e
        ld l,a
        ld a,(hl)
        or $47
        ld (hl),a
        call stale_cell
        bit 1,d
        jr z,.next
        inc l
        ld a,(hl)
        or $47
        ld (hl),a
        call stale_cell
.next:  inc c
        djnz .r
        ret

draw_ship:                              ; at (sx),(sy); always inside the view
        ld hl,(sx)
        ld de,-28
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
        ld a,(roll)
        dec a
        jr nz,.banked
        ld (.level),de
        ld a,(.sy)
        ld l,a
        ld h,high SCRHI
        ld a,(scr_or)
        or (hl)
        inc h
        ld l,(hl)
        ld h,a
        ld a,(.cx)
        add a,l
        ld l,a
        ld bc,$00FF
        ld de,$AA55
.level EQU $+1
        call level0
        jr .colour
.banked:
        ex de,hl
        ld e,(hl)                       ; header and every following pair live in DE
        inc hl                          ; so the interrupt can restore a pushed PC
        ld d,(hl)
        inc hl
        ld (.sp),sp
        ld sp,hl
        ld a,(.sy)
        ld c,a
        add a,d
        ld (.end),a
.row:   ld l,c
        ld h,high SCRHI
        ld a,(hl)
.or EQU $+1
        or 0
        ld b,a
        inc h
        pop de                          ; left skip and byte count
        ld a,e
        add a,(hl)
.cx EQU $+1
        add a,0
        ld l,a
        ld h,b
        ld a,d                          ; relative entry into an unrolled row
        ld (.enter),a
.enter EQU $+1
        jr .blit
.blit:  DUP 8
        pop de                          ; mask, ink
        ld a,(hl)
        and e
        or d
        ld (hl),a
        inc l
        EDUP
.endrow:
        ASSERT .endrow-.blit = 48
        inc c
        ld a,c
.end EQU $+1
        cp 0
        jr nz,.row
.sp EQU $+1
        ld sp,0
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
        push de
        push bc
        ld a,(draw_ship.cx)
        ld e,a
        ld d,8
        ld a,(draw_ship.sy)
        and 7
        cp 7
        ld b,5
        jr nc,.five
        dec b
.five:  call stale_rect
        pop bc
        pop de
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

draw_bolt:                              ; IX -> on, x, y, z, turn at firing
        ld a,(ix+3)
        cp AIM_Z
        ld a,(ix+1)
        jr nc,.streak                   ; far away the two are one
        sub 16
        call .streak
        ld a,(ix+1)
        add a,16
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
.p:     ld a,$FF                        ; no previous cell
        ld (.last_h),a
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
        inc h
        ld l,(hl)
        ld h,a
        ld a,l
        add a,e
        ld l,a
        push hl
        ld a,h
        and $F8
        ld h,a
        ld a,(.last_h)
        cp h
        jr nz,.new
        ld a,(.last_l)
        cp l
        jr z,.same
.new:   ld a,h
        ld (.last_h),a
        ld a,l
        ld (.last_l),a
        xor a
        DUP 7
        ld (hl),a
        inc h
        EDUP
        ld (hl),a
        pop hl
        jr .c
.ink:   ld b,3
.s:     ld a,(hl)
        or c
        ld (hl),a
        inc h
        ld a,h
        and 7
        jr nz,.in
        ret                             ; stop at the edge of the cell
.in:    djnz .s
        ret
.same:  pop hl
        jr .ink
.c:     ld a,d
        rrca
        rrca
        rrca
        and 31
        push hl
        call attr_addr
        ld a,l
        add a,e
        ld l,a
        ld (hl),$40+L_RED
        call stale_cell
        pop hl
        jr .ink
.last_h: db 0
.last_l: db 0
dot:    db $E0,$E0,$70,$38,$1C,$0E,$07,$07
sx:     dw 0
sy:     dw 0
