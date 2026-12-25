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

spans:                                  ; HL = cells to put into MAPBUF (tools/tiles.py, spans), C = window row of the first; its bank is paged in
.seg:   ld a,(hl)
        inc hl
        ld (.kind),a
        rlca
        jr nc,.same
        inc c
.same:  ld b,(hl)                       ; B = cells
        inc hl
        ld a,b
        or a
        jr z,.seg
        inc a
        ret z
   ld e,b                          ; next span
        ld d,0
        push hl
        add hl,de
        ex (sp),hl
        ld a,c
        cp CROWS
        jr nc,.skip
        ld a,(panx)
        ld e,a
.kind EQU $+1
        ld a,0
        and 63
        sub e
        jr nc,.left
        ld e,a                          ; cut on the left: E = -cells
        add a,b
        jr nc,.skip
        jr z,.skip
        ld b,a
        xor a
        sub e
        ld e,a
        ld d,0
        add hl,de
        xor a
.left:  cp VCOLS
        jr nc,.skip
        ld d,a                          ; D = column
        add a,b
        sub VCOLS+1
        jr c,.fit
        ld a,VCOLS
        sub d
        ld b,a
.fit:   ld a,(.kind)
        bit 6,a
        jr z,.plain
        push hl
.run EQU $+1
        ld hl,0
        ld (hl),c
        inc hl
        ld (hl),d
        inc hl
        ld (hl),b
        inc hl
        ld (hl),255
        ld (.run),hl
        pop hl
.plain: push bc
        ld a,c
        rrca
        rrca
        rrca
        ld e,a
        and $E0
        or d
        ld d,a
        ld a,e
        and 3
        add a,high MAPBUF
        ld e,d
        ld d,a
        ld c,b
        ld b,0
        ldir
        pop bc
.skip:  pop hl
        jr .seg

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
