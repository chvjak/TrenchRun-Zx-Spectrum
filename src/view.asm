; The canyon, bx3d style: a pre-rendered view is one tile number per cell of a 36 x 27 canvas (tools/canyon.py, tools/tiles.py).
; The screen shows a window of it that follows the ship. A tile number also gives the colour and the twin tile a laser lights up.
; Each screen remembers its background tile IDs. Foreground drawing marks affected cells stale.

CROWS EQU VH/8

seven:  ld a,7                          ; the usual bank
setbank:                                ; A = bank at $C000, keeps the shown screen; trashes BC
        ld (.bank),a
        ld bc,$7FFD
        di                              ; the ISR can change .shown
.shown EQU $+1
        or $10
        ei
        out (c),a
        ret
.bank:  db 7

window:                                 ; the visible cells of view (vpair),(phase) -> MAPBUF, VCOLS in rows of 32
        ld a,(vpair)
        add a,a
        add a,a
        add a,a
        add a,a
        ld hl,phase
        add a,(hl)
        call .entry
        bit 7,(hl)
        jp z,.full
        push hl                         ; patch the matching straight loop
        ld a,(hl)
        and $70
        ld c,a
        ld a,(phase)
        and VIEWS/2-1
        or c
        call .entry
        call .full
        pop hl
        call .page
        ; Common interior of all 25 camera positions. Each offset is
        ; relative to the overscan origin, with a stride of 32 cells.
        ld a,(pany)
        rrca
        rrca
        rrca
        ld de,panx
        ld b,a
        ld a,(de)
        add a,b
        neg
        ld c,a
        sbc a,a
        add a,high MAPBUF
        ld b,a
        ld (.origin),bc
.patch: ld a,(hl)
        inc hl
        or a
        jr z,.edges
        dec a
        ld (.entrypoint),a
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ex de,hl
.origin EQU $+1
        ld bc,0
        add hl,bc
        ex de,hl
.entrypoint EQU $+1
        jr .span
.span:  DUP VCOLS
        ldi
        EDUP
        jr .patch
.edges: ld a,(pany)
        neg
        add a,(hl)
        inc hl
        ld c,a
        call spans
        jp seven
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
        ld a,(pany)                     ; *36
        ASSERT COLS = 36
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
        add hl,de
        ld a,(panx)
        ld e,a
        add hl,de
        pop de
        add hl,de
        jr .copy
.short: ld de,MAPBUF                   ; full-width approach, 0/count for black, 0/0 ends
.sh:    ld a,(hl)
        inc hl
        or a
        jr z,.run
        ld (de),a
        inc de
        jr .sh
.run:   ld a,(hl)
        inc hl
        or a
        jp z,seven
        ld b,a
        xor a
.zero:  ld (de),a
        inc de
        djnz .zero
        jr .sh
.copy:  ld de,MAPBUF
        ld a,CROWS
.r:     DUP VCOLS
        ldi
        EDUP
        ld bc,COLS-VCOLS
        add hl,bc
        ASSERT VCOLS = 32
        dec a
        jp nz,.r
        jp seven

upper:                                  ; -> A = window rows that use the upper library
        ld a,(pany)
        ld b,a
        ld a,SPLIT
        sub b
        ret

paint:  ld a,(scr_or)
        or a
        ld hl,CACHE5
        ld de,split5
        jr z,.page
        ld hl,CACHE7
        ld de,split7
.page:  ld a,h
        ld (cache_page),a
        ld a,(scr_or)
        or $58
        neg
        add a,h
        ld (stale_cell.delta),a
        push hl
        call upper
        ld (.left),a
        ld b,a
        ld a,(de)
        ld c,a
        ld a,b
        ld (de),a
        sub c                           ; rows switching between upper and lower libraries
        jr z,.ready
        jr nc,.invalidate
        neg
        ld c,b
.invalidate:
        ld b,a
        call stale_rows
.ready: pop hl
        ld bc,MAPBUF
        exx
        ld c,high TILES
        ld a,(scr_or)
        or $40
        ld d,a
        ld e,0
        ld ixh,CROWS
.r:     ld b,d                          ; DE = screen, HL = scanline table
        ld h,c
        ld ixl,VCOLS/16
.c:     DUP 16
        exx                             ; BC = next tile, HL = background on this page
        ld a,(bc)
        cp (hl)
        jr nz,1F
        inc a                           ; tile 255 also uses the stale marker
        jr z,2F
        inc c
        inc l
        exx
        jr 3F
2       dec a
1       ld (hl),a
        inc c
        inc l
        exx
        ld l,a
        DUP 7
        ld a,(hl)
        ld (de),a
        inc h
        inc d
        EDUP
        ld a,(hl)
        ld (de),a
        ld h,c
        ld d,b
3       inc e
        EDUP
        dec ixl
        jp nz,.c
        exx
        ld a,c
        or a
        jr nz,.pg
        inc b
        inc h
        exx
        ld a,d                          ; the screen also turns a third at each wrap
        add a,8
        ld d,a
        jr .next
.pg:    exx
.next:  ld hl,.left
        dec (hl)
        jr nz,.lib
        ld c,high TILES+8
.lib:   dec ixh
        jp nz,.r
        ret
.left:  db 0
cache_page: db high CACHE5
split5: db 0
split7: db 0

; A full-screen explosion discards the background on this page.
stale_all:
        ld a,(scr_or)
        or a
        ld hl,CACHE5
        jr z,.go
        ld hl,CACHE7
.go:    ld (hl),255
        ld d,h
        ld e,1
        ld bc,VCOLS*CROWS-1
        ldir
        ret

; Convert an attribute address to a cache byte. Preserve BC, DE and HL.
stale_cell:
        push hl
        ASSERT VROW = 0
.delta EQU $+1
        ld a,0
        add a,h
        ld h,a
        ld (hl),255
        pop hl
        ret

; B rows starting at C, or a clipped rectangle of D columns from E.
stale_rows:
        ld de,VCOLS*256
stale_rect:
        ld a,c
        rrca
        rrca
        rrca
        ld l,a
        and 3
        ld h,a
        ld a,(cache_page)
        add a,h
        ld h,a
        ld a,l
        and $E0
        or e
        ld l,a
        ld a,VCOLS
        sub d
        ld c,a
        add a,a
        add a,c                         ; LD (HL),n + INC L is three bytes
        ld (.enter),a
        ld de,32
.r:     push hl
.enter EQU $+1
        jr .fill
.fill:  DUP VCOLS
        ld (hl),255
        inc l
        EDUP
        pop hl
        add hl,de
        djnz .r
        ret

; Read two map indices with each POP. DE always holds the last word
; beneath SP, including at the first interrupt (see isr in frame.asm).
attrs:  call upper
        ld ixl,a
        ld b,a
        ld a,CROWS
        sub b
        ld ixh,a
        ld a,(scr_or)
        or $58
        ld b,a
        ld c,0
        ld h,high TATTR
        ld de,(MAPBUF-2)
        ld (.sp),sp
        ld sp,MAPBUF
.r:     DUP VCOLS/2
        pop de
        ld l,e
        ld a,(hl)
        ld (bc),a
        inc c
        ld l,d
        ld a,(hl)
        ld (bc),a
        inc c
        EDUP
        jr nz,.p
        inc b
.p:     dec ixl
        jp nz,.r
        inc h
        ld a,ixh
        ld ixl,a
        ld ixh,0
        or a
        jp nz,.r
.sp EQU $+1
        ld sp,0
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
