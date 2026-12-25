; The canyon, bx3d style: a pre-rendered view is one tile number per cell of a 28 x 24 canvas (tools/canyon.py, tools/tiles.py).
; The screen shows a window of it that follows the ship. A tile number also gives the colour and the twin tile a laser lights up.
; Tiles are read with POP, interrupts on: two spare bytes lie in front of every tile and the interrupt repairs what it overwrites (see isr).

CROWS EQU VH/8

setbank:                                ; A = bank at $C000, keeps the shown screen; trashes BC
.shown EQU $+1
        or $10
        ld bc,$7FFD
        out (c),a
        ret

window:                                 ; the visible cells of view (vpair),(phase) -> MAPBUF, VCOLS in rows of 32
        ld a,(vpair)
        add a,a
        add a,a
        add a,a
        add a,a
        ld hl,phase
        add a,(hl)
        ld c,a
        call .entry
        ld a,(hl)
        rlca
        jr nc,.full
        push hl                         ; stored as what differs from the plain pair with the same section in front: WW or NN
        ld a,(phase)
        bit 6,c
        jr z,.ww
        add a,3*VIEWS
.ww:    call .entry
        call .full
        pop hl
        call .page
        ld a,(pany)
        neg
        add a,(hl)
        inc hl
        ld c,a
        call spans
        ld a,7
        jp setbank
.entry: ld e,a                          ; A = view -> HL = its entry. Keeps BC
        ld d,0
        ld hl,VIEWTAB
        add hl,de
        add hl,de
        add hl,de
        ret
.page:  ld a,(hl)                       ; entry -> HL = address, paged in
        and 7
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        ex de,hl
        jp setbank
.full:  call .page
        ld a,(pany)                     ; *28
        ASSERT COLS = 28
        push hl
        add a,a
        add a,a
        ld e,a
        ld d,0
        ld l,a
        ld h,d
        add hl,hl
        add hl,hl
        add hl,hl
        sbc hl,de
        ld a,(panx)
        ld e,a
        add hl,de
        pop de
        add hl,de
        ld a,COLS-VCOLS
.copy:  ld (.skip),a                    ; HL = first cell, A = cells between two rows
        ld de,MAPBUF
        ld a,CROWS
.r:     DUP VCOLS
        ldi
        EDUP
.skip EQU $+1
        ld bc,0
        add hl,bc
        ex de,hl
        ld c,32-VCOLS
        add hl,bc
        ex de,hl
        dec a
        jp nz,.r
        ld a,7
        jp setbank

upper:                                  ; -> A = window rows that use the upper library
        ld a,(pany)
        ld b,a
        ld a,SPLIT
        sub b
        ret

paint:  call upper
        ld (.left),a
        ld (.sp),sp
        ld sp,tile_sp
        exx
        ld bc,MAPBUF
        ld d,high TADR
        ld h,d
        exx
        xor a
.r:     ld (.row),a
        call row_addr
        ld b,h
        ld ixl,VCOLS/4
.c:     DUP 4                          ; ~200 T a cell
        exx
        ld a,(bc)
        inc c
        ld l,a
        ld a,(hl)
        inc h
        ld h,(hl)
        ld l,a
        ld sp,hl
        ld h,d
        exx
        DUP 3
        pop de
        ld (hl),e
        inc h
        ld (hl),d
        inc h
        EDUP
        pop de
        ld (hl),e
        inc h
        ld (hl),d
        ld sp,tile_sp
        ld h,b
        inc l
        EDUP
        dec ixl
        jp nz,.c
        exx
        ld a,c
        add a,32-VCOLS
        ld c,a
        jr nc,.pg
        inc b
.pg:    exx
        ld hl,.left
        dec (hl)
        jr nz,.lib
        exx
        ld d,high TADR+2
        ld h,d
        exx
.lib:
.row EQU $+1
        ld a,0
        inc a
        cp CROWS
        jp c,.r
.sp EQU $+1
        ld sp,0
        ret
.left:  db 0

attrs:  xor a
        call attr_addr
        ex de,hl
        ld bc,MAPBUF
        ld h,high TATTR
        call upper
        push af
        ld bc,MAPBUF
        call .rows
        inc h
        pop af
        ld l,a
        ld a,CROWS
        sub l
.rows:  ld ixl,a
.r:     DUP VCOLS
        ld a,(bc)
        inc c
        ld l,a
        ld a,(hl)
        ld (de),a
        inc e
        EDUP
        ld a,c
        add a,32-VCOLS
        ld c,a
        jr nc,.p
        inc b
.p:     ld a,e
        add a,32-VCOLS
        ld e,a
        jr nc,.q
        inc d
.q:     dec ixl
        jp nz,.r
        ret

row_addr:                               ; A = view cell row -> HL = first screen byte
        add a,a
        add a,a
        add a,a
        ld l,a
        ld h,high SCRHI
        ld a,(scr_or)
        or (hl)
        inc h
        ld l,(hl)
        ld h,a
        ret

attr_addr:                              ; A = view cell row -> HL
        add a,VROW
        rrca
        rrca
        rrca
        ld h,a
        and $E0
        ld l,a
        ld a,h
        and 3
        or $58
        ld h,a
        ld a,(scr_or)
        or h
        ld h,a
        ret

vpair:  db 0
phase:  db 0
panx:   db 4
pany:   db 2
vpx:    db 128                          ; vanishing point on the screen
vpy:    db 44
