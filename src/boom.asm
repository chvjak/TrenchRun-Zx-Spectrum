; Lies in BOOM_BANK in front of the explosion's data: tables of pictures, the pictures, the book of cells (tools/boom.py).

boom_pick:                              ; picture for (over) -> carry if there is one: its place, size and cells for wreck
        ld a,(over)
        inc a
        sub FULL_A                      ; does the next one hide the canyon?
        cp FULL_N
        sbc a,a
        ld (full),a
        ld a,(over)
        dec a
        cp BOOM_N
        ret nc
        add a,a
        ld l,a
        ld de,$C000+BOOM_ROOM
        ld h,0
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ex de,hl
        ld c,(hl)                       ; columns
        inc hl
        ld b,(hl)                       ; rows
        inc hl
        ld (boom_row.at),hl
        ld a,c
        ld (boom_row.w),a
        ld (wreck.w),a
        ld a,b
        ld (wreck.rows),a
        ld a,(ship_sx)                  ; around the ship, whole cells, inside the view
        ld e,a
        ld a,VCOLS
        call .fit
        ld (wreck.col),a
        ld c,b
        ld a,(ship_sy)
        ld e,a
        ld a,CROWS
        call .fit
        ld (wreck.top),a
        scf
        ret
.fit:   sub c                           ; A = cells there are, C = cells wanted, E = pixel -> A = first cell
        ld d,a
        ld a,e
        add a,4
        rrca
        rrca
        rrca
        and 31
        srl c
        sub c
        jr nc,.l
        xor a
.l:     cp d
        ret c
        ld a,d
        ret

boom_row:                               ; the next row -> MAPBUF: per cell 0, or attribute and pixels, or attribute + 128 and pairs
        exx
        ld de,MAPBUF+2                  ; an interrupt writes two bytes in front of what is read
        exx
.at EQU $+1
        ld hl,0
.w EQU $+1
        ld b,0
.c:     ld a,(hl)
        inc hl
        or a
        jr z,.none
        exx
        ld l,a
        ld h,0
        ld c,a
        ld b,h
        add hl,hl
        add hl,hl
        add hl,hl
        cp BOOM_MASKED
        jr nc,.solid
        add hl,hl
        add hl,bc
        ld bc,BOOK1-17
        add hl,bc
        DUP 17
        ldi
        EDUP
        exx
        djnz .c
        jr .x
.solid: add hl,bc
        ld bc,BOOK2-9*BOOM_MASKED
        add hl,bc
        DUP 9
        ldi
        EDUP
        exx
        djnz .c
        jr .x
.none:  ld c,(hl)                       ; that many empty ones
        inc hl
.n:     exx
        ld (de),a
        inc de
        exx
        dec b
        dec c
        jr nz,.n
        inc b
        djnz .c
.x:     ld (.at),hl
        ret
