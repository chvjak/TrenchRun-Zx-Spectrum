; Barriers are part of the pre-rendered picture: for each kind and distance the cells that change (tools/tiles.py, patches). They are
; put into MAPBUF before the view is painted, so they cost next to nothing and lasers light them like any wall.

find_barrier:                           ; the one in sight -> bar_b (1.. or 0), bar_k = distance in views (4 z steps each)
        ld hl,phase
        ld a,(way)
        rrca
        rrca
        and 7
        jr z,.next
        ld b,a
        ld a,BAR_HERE
        sub (hl)
        cp BAR_NEAR
        jp p,.set
.next:  ld a,(way+1)
        rrca
        rrca
        and 7
        ld b,a
        ld a,VIEWS+BAR_HERE
        sub (hl)
.set:   ld (bar_k),a
        ld a,b
        ld (bar_b),a
        ret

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

pass_barrier:                           ; called once per picture: is it beside the ship now?
        ld a,(bar_b)
        or a
        ret z
        ld a,(bar_k)
        cp BAR_NEAR
        ret nz
        ld a,(shipx+1)
        ld d,a
        ld a,(shipy+1)
        ld e,a
        call in_barrier
        ld a,2
        jp c,damage
        ld hl,(score)
        ld de,5
        add hl,de
        ld (score),hl
        ld (dirty),a
        ret

barrier_cells:
        ld hl,bar_runs
        ld (hl),255
        ld (.run),hl
        ld a,(bar_b)
        or a
        ret z
        dec a                           ; list number = b*22 + k - near
        ld e,a
        ld a,BAR_VIEWS
        call mul8
        ld a,(bar_k)
        sub BAR_NEAR
        ld e,a
        ld d,0
        add hl,de
        add hl,hl
        ld de,PATCHES
        add hl,de
        xor a
        call setbank
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ld a,(pany)
        neg
        add a,(hl)
        inc hl
        ld c,a                          ; C = window row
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
        jr nz,.go
        ld a,7
        jp setbank
.go:    ld e,b                          ; next span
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
.left:  cp 32
        jr nc,.skip
        ld d,a                          ; D = column
        add a,b
        sub 33
        jr c,.fit
        ld a,32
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
        and 1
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
