; Two depths of starlight. Each seed holds its overscan X at the lower
; edge of the sky and a flight phase. Drift up and away from the axis.
stars:  ld a,(pany)
        rrca
        rrca
        rrca
        ld hl,panx
        add a,(hl)
        ld (.pan),a
        ld a,(scr_or)
        or $40
        ld (.screen),a
        ld a,6
        call setbank
        ld de,mask_buf
        ld a,(frames)
        srl a
        srl a
        ld l,a
        ld h,0
        add hl,hl
        ld b,h
        ld c,l
        add hl,hl
        add hl,bc
        add hl,hl
        add hl,hl                       ; 12 records of 2 bytes
        ld bc,FAR_STARS
        add hl,bc
        ld a,(scr_or)
        or a
        jr z,.far
        ld bc,24
        ldir
        jr .near
.far:   ld b,12
        call .draw
.near:  ld a,(frames)
        and 63
        ld l,a
        ld h,0
        add hl,hl
        ld b,h
        ld c,l
        add hl,hl
        add hl,hl
        add hl,hl
        or a
        sbc hl,bc                       ; 7 records of 2 bytes
        ld bc,NEAR_STARS
        add hl,bc
        ld a,(scr_or)
        or a
        jr nz,.bank7
        ld b,7
        call .draw
        jp seven
.bank7: ld bc,14
        ldir
        call seven
        ld hl,mask_buf
        ld b,19
.draw:  ld a,(cache_page)
        ld c,a
.loop:  ld a,(hl)
        inc hl
.pan EQU $+1
        sub 0
        jr c,.skip
        ld e,a
        ld d,high MAPBUF
        ld a,(de)
        or a
        jr nz,.skip
        ld d,c
        ld a,255
        ld (de),a
        dec hl                          ; scanline is also the high 3 bits of the original cell
        ld a,(hl)
        inc hl
        rlca
        rlca
        rlca
        and 7
.screen EQU $+1
        or 0
        ld d,a
        ld a,(de)
        or (hl)
        ld (de),a
        inc hl
        djnz .loop
        ret
.skip:  inc hl
        djnz .loop
        ret

; Sparse poses are stored in overscan coordinates. Copy a single record
; before touching the back screen, which may occupy the paging window.
sky_pose:
        add a,a
        ld e,a
        ld d,0
        ld hl,sky_table
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ex de,hl
        ld a,6
        call setbank
        ld c,(hl)
        inc hl
        ld b,0
        ld de,mask_buf
        ld a,c
        or a
        jr z,.empty
        ldir
.empty: xor a
        ld (de),a                      ; no occupied cell is at offset 0
        call seven
        ld a,(pany)
        rrca
        rrca
        rrca
        ld hl,panx
        add a,(hl)
        ld ixl,a
        ld hl,mask_buf
        ret

towers: ld a,(pos)
        and 127
        sub 96
        cp 16
        ret nc
        add a,32
        call sky_pose
        ld d,high MAPBUF
.loop:  ld a,(hl)
        or a
        ret z
        inc hl
        sub ixl
        jr c,.skip
        ld e,a
        ld a,(de)
        or a
        jr nz,.skip
        ld a,(hl)
        ld (de),a
.skip:  inc hl
        jr .loop

flyover:
        ld a,(pos)
        and 127
        sub 64
        cp 16
        ret nc
        ld b,a
        ld a,(pos)
        rrca
        rrca
        rrca
        and 16
        or b
        call sky_pose
.loop:  ld a,(hl)
        or a
        ret z
        inc hl
        sub ixl
        jr c,.skip
        ld c,a
        ld b,high MAPBUF
        ld a,(bc)
        or a
        jr nz,.skip
        ld a,(cache_page)
        ld b,a
        ld a,255
        ld (bc),a
        ld a,c
        ld e,a
        ld a,(scr_or)
        or $40
        ld d,a
        ld b,(hl)
        inc hl
.lines: sla b
        jr nc,.next
        ld a,(hl)
        ld (de),a
        inc hl
.next:  inc d
        ld a,b
        or a
        jr nz,.lines
        jr .loop
.skip:  ld b,(hl)
        inc hl
.s:     sla b
        jr nc,.n
        inc hl
.n:     ld a,b
        or a
        jr nz,.s
        jr .loop

sky_table: INCLUDE "../gen/sky.inc"
