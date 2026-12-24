; Barriers are part of the pre-rendered picture: for each kind and distance the cells that change (tools/tiles.py, patches). They are
; put into MAPBUF before the view is painted, so they cost next to nothing and lasers light them like any wall.

in_barrier:                             ; D = x, E = y -> carry if a ship or bolt there touches it. Keeps DE
        ld hl,BAR_BOX                   ; x0 x1 y0 y1 : radar column, cells, line, lines
        call .entry
        ld a,(hl)
        inc hl
        sub d
        ret p                           ; (positive or zero: no carry, x <= x0)
        ld a,d
        sub (hl)
        inc hl
        or a
        ret p
        ld a,(hl)
        inc hl
        sub e
        or a
        ret p
        ld a,e
        sub (hl)
        or a
        ret p
        scf
        ret
.entry: ld a,(bar_b)
        dec a
        add a,a
        add a,a
        add a,a
        ld c,a
        ld b,0
        add hl,bc
        ret

barrier_cells:
        xor a
        call setbank
        call barrier_cells0
        ld a,7
        jp setbank

barrier_colour:                         ; what is mostly barrier turns yellow, as bright as its tile
        ld de,bar_runs
.l:     ld a,(de)
        inc a
        ret z
        dec a
        inc de
        call attr_addr
        ld a,(de)
        inc de
        add a,l
        ld l,a
        ld a,(de)
        inc de
        ld b,a
.c:     ld a,(hl)
        and $46
        ld (hl),a
        inc l
        djnz .c
        jr .l
bar_b:  db 0
bar_k:  db 0
