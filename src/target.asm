; Target box: a frame as large as the view closes in on the next pod in sight, then sticks to it until it is hit or gone.

TG_STEPS EQU 9                          ; pictures it takes

target_seen:                            ; draw_obj found a pod in sight: IX, C = size*8, (sx) (sy). Far to near, so the nearest stays. Keeps BC
        ld a,(ix+3)
        cp SHIP_Z+6
        ret c
        ld hl,(sx)
        ld a,(sy+1)
        or h
        ret nz
        ld a,(sy)
        cp VH
        ret nc
        ld h,a
        ld a,l
        ld (tg_x),hl
        ld a,c
        ld (tg_s),a
        ld a,ixl
        or 1                            ; 0 = none
        ld (tg_id),a
        ret

target: ld hl,tg_old
        ld a,(tg_id)
        cp (hl)
        ld (hl),a
        ld hl,tg_k
        jr z,.same
        ld (hl),0
.same:  or a
        ret z
        xor a
        ld (tg_id),a
        ld a,(hl)                       ; how much is left of the way: E/256
        ld e,a
        ld d,0
        cp TG_STEPS
        jr nc,.lock
        inc (hl)
.lock:  ld (tg_drawn),a                ; step actually drawn, before the increment
        ld hl,.left
        add hl,de
        ld e,(hl)
        ld a,(tg_s)                     ; half its size, with a margin
        rrca
        rrca
        ld c,a
        ld b,0
        ld hl,.half
        add hl,bc
        ld a,(hl)
        inc hl
        push hl
        ld hl,tg_x
        ld c,VCOLS*8-1
        call .edges
        ld (.x0),a
        ld a,b
        ld (.x1),a
        pop hl
        ld a,(hl)
        ld hl,tg_y
        ld c,VH-1
        call .edges
        ld (.y0),a
        ld a,b
        ld (.y1),a

        ld a,(.x0)                      ; columns, and the bits at both ends
        ld b,a
        ld c,$FF
        call .bits
        ld (.c0),a
        ld a,c
        ld (.m0),a
        ld a,(.x1)
        ld b,a
        ld c,$7F
        call .bits
        ld hl,.c0
        sub (hl)
        ld (.w),a
        ld a,c
        cpl
        ld (.m1),a
        ld a,(.y0)
        call .hor
        ld a,(.y1)
        call .hor

        ld a,(.m0)                      ; the first bit of one mask, the last of the other
        ld b,a
        srl a
        xor b
        ld (.b0),a
        ld a,(.m1)
        ld b,a
        add a,a
        xor b
        ld (.b1),a
        ld a,(.y0)
        ld c,a
        ld a,(.y1)
        sub c
        ret z
        ld b,a
        ld a,c
        call .addr
        ld a,(.w)
        ld e,a
.v:     ld a,(hl)
.b0 EQU $+1
        or 0
        ld (hl),a
        ld a,l
        add a,e
        ld l,a
        ld a,(hl)
.b1 EQU $+1
        or 0
        ld (hl),a
        ld a,l
        sub e
        ld l,a
        inc h
        ld a,h
        and 7
        jr nz,.in
        push hl                         ; colour the cells just done
        dec h
        call .cells
        pop hl
        ld a,l
        add a,32
        ld l,a
        jr c,.in
        ld a,h
        sub 8
        ld h,a
.in:    djnz .v
        ret
.cells: ld a,h
        and $80
        ld d,a
        ld a,h
        rrca
        rrca
        rrca
        and 3
        or $58
        or d
        ld h,a
        call .white
        ld a,l
        add a,e
        ld l,a
.white: ld a,(hl)                       ; white ink, keep the existing paper
        or $47
        ld (hl),a
        jp stale_cell

.edges: ld d,a                          ; A = half, (HL) = centre, C = last pixel -> A, B = first, last; E/256 of the way still to go
        ld a,(hl)
        add a,d
        jr c,.cut
        cp c
        jr c,.ok
.cut:   ld a,c
.ok:    ld b,a
        ld a,(hl)
        sub d
        jr nc,.pos
        xor a
.pos:   push af
        push bc
        ld a,c
        sub b
        call mul8
        pop bc
        ld a,b
        add a,h
        ld b,a
        pop af
        push bc
        push af
        call mul8
        pop af
        pop bc
        sub h
        ret
.bits:  ld a,b                          ; B = pixel, C shifted right by its place in the cell -> A = column
        and 7
        jr z,.b
.s:     srl c
        dec a
        jr nz,.s
.b:     ld a,b
        rrca
        rrca
        rrca
        and 31
        ret
.addr:  ld l,a                          ; A = line -> HL = cell of the left edge
        ld h,high SCRHI
        ld a,(scr_or)
        or (hl)
        inc h
        ld l,(hl)
        ld h,a
        ld a,(.c0)
        add a,l
        ld l,a
        ret
.hor:   push af
        call .addr
        ld a,(.w)
        ld b,a
        or a
        ld a,(.m0)
        jr z,.last
        or (hl)
        jr .put
.mid:   ld a,$FF
.put:   ld (hl),a
        inc l
        djnz .mid
        ld a,$FF
.last:  ld c,a
        ld a,(.m1)
        and c
        or (hl)
        ld (hl),a
        pop af
        rrca
        rrca
        rrca
        and 31
        call attr_addr
        ld a,(.c0)
        add a,l
        ld l,a
        ld a,(stale_cell.delta)
        add a,h
        ld d,a
        ld e,l
        ld a,(.w)
        inc a
        ld b,a
        ld c,255
.hc:    ld a,(hl)
        or $47
        ld (hl),a
        inc l
        ld a,c
        ld (de),a
        inc e
        djnz .hc
        ret
.left:  db 255,202,155,114,79,51,28,13,3,0
.half:  db 23,20, 19,16, 15,13, 11,10, 8,8, 6,6
.x0:    db 0
.x1:    db 0
.y0:    db 0
.y1:    db 0
.c0:    db 0
.w:     db 0
.m0:    db 0
.m1:    db 0
