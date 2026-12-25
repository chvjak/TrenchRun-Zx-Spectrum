; Light of lasers and blasts. tools/tiles.py worked out which canvas cells a light at a given place reaches: the far ones get its
; colour, the near ones also change to their pre-rendered lit twins.

LIGHTS EQU 2
TWIN_MAX EQU 48                         ; lit twins per picture, ~300 T each; what is over only gets the tint
lights: ld a,(light_n)
        or a
        ret z
        ld b,a
        ld a,TWIN_MAX
        ld (twins),a
        ld ix,light_tab
.l:     push bc
        push ix
        call light1
        pop ix
        ld de,4
        add ix,de
        pop bc
        djnz .l
        ret

add_light:                              ; D = x, E = y, C = z, A = hue; the first LIGHTS win. Keeps IX IY DE
        ld b,a
        ld a,(light_n)
        cp LIGHTS
        ret nc
        inc a
        ld (light_n),a
        dec a
        add a,a
        add a,a
        ld hl,light_tab
        add a,l
        ld l,a
        jr nc,.k
        inc h
.k:     ld (hl),d
        inc hl
        ld (hl),e
        inc hl
        ld (hl),c
        inc hl
        ld (hl),b
        ret

light1: ld hl,.zbins                    ; list number = (x bin*3 + y bin)*6 + z bin
        ld b,0
        ld a,(ix+2)
.z:     cp (hl)
        jr c,.zok
        inc hl
        inc b
        jr .z
.zok:   ld a,b
        cp 6
        ret nc
        ld (.zb),a
        ld a,(ix+2)
        call section_at
        cp S_NARROW
        ld a,(ix+0)
        jr z,.narrow
        ld bc,(-48&255)*256+48
        call clamp8
        add a,50
        call .div20
        jr .xok
.narrow:
        ld bc,(-28&255)*256+28
        call clamp8
        add a,30
        call .div20
        cp 3
        jr c,.n
        ld a,2
.n:     add a,5
.xok:   ld c,a                          ; *3
        add a,a
        add a,c
        ld c,a
        ld a,(ix+1)
        cp 36
        jr c,.y
        inc c
        cp 60
        jr c,.y
        inc c
.y:     ld a,c                          ; *6
        add a,a
        add a,c
        add a,a
.zb EQU $+1
        add a,0
        ld e,a
        ld d,0
        ld hl,MASKS
        add hl,de
        add hl,de
        ld a,(ix+3)                     ; colours: tint, twin with black paper, twin with white ink
        ld (.tint),a
        or $40
        ld (.c0),a
        and 7
        add a,a
        add a,a
        add a,a
        or $47
        ld (.c1),a
        xor a
        call setbank
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ld de,mask_buf
        ld bc,MASK_MAX
        ldir
        ld a,7
        call setbank
        ld hl,mask_buf
        ld a,(pany)                     ; canvas row -> window row
        neg
        add a,(hl)
        inc hl
        ld (.r),a
        push hl                         ; attribute address of that row, which may lie above the view
        ld l,a
        rlca
        sbc a,a
        ld h,a
        DUP 5
        add hl,hl
        EDUP
        ex de,hl
        xor a
        call attr_addr
        add hl,de
        ld (.ra),hl
        pop hl
.seg:   ld d,(hl)
        inc hl
        ld e,(hl)                       ; E = cells
        inc hl
        ld a,e
        inc a
        ret z
        ld a,d
        ld (.kind),a
        rlca
        jr nc,.same
        push hl
        ld hl,(.ra)
        ld bc,32
        add hl,bc
        ld (.ra),hl
        ld hl,.r
        inc (hl)
        pop hl
.same:
.r EQU $+1
        ld c,0                          ; C = row
        ld a,e
        or a
        jr z,.seg
        ld a,(panx)
        ld b,a
        ld a,d
        and 63
        sub b
        ld d,a                          ; D = first column, signed
        ld a,c
        cp CROWS
        jr nc,.seg
        bit 7,d
        jr z,.l0
        ld a,e
        add a,d
        jr nc,.seg                      ; all left of the window
        jr z,.seg
        ld e,a
        ld d,0
.l0:    ld a,d
        cp VCOLS
        jp nc,.seg
        add a,e
        sub VCOLS+1
        jr c,.fit
        ld a,VCOLS
        sub d
        ld e,a
.fit:   push hl
.ra EQU $+1
        ld hl,0
        ld a,l
        add a,d
        ld l,a
.kind EQU $+1
        ld a,0
        bit 6,a
        jr nz,.twins
        ld b,e
.tint EQU $+1
        ld a,0
.t:     ld (hl),a
        inc l
        djnz .t
        pop hl
        jp .seg
.over:  pop hl
        jp .seg
.twins: ld a,(twins)
        sub e
        jr c,.over
        ld (twins),a
        push hl                         ; attribute address
        ld a,c
        rrca
        rrca
        rrca
        ld l,a
        and $E0
        or d
        ld ixl,a
        ld a,l
        and 3
        add a,high MAPBUF
        ld ixh,a                        ; IX = map cell
        ld a,(pany)
        add a,c
        cp SPLIT
        ld a,0
        jr c,.lib
        inc a
.lib:   ld (.lb),a
        ld a,c
        call row_addr
        ld a,l
        add a,d
        ld l,a                          ; HL = screen
        ld a,e
        ex af,af'
        push ix
        pop bc
        ex (sp),hl                      ; HL = attributes, stack: screen
        ld a,(.lb)
        or a
        ld d,HOT0
        jr z,.hot
        ld d,HOT1
.hot:
        ld ixl,e
        push bc
.a:     ld a,(bc)
        inc c
        cp d                            ; tiles from D on turn white-hot
.c0 EQU $+1
        ld a,0
        jr c,.k
.c1 EQU $+1
        ld a,0
.k:     ld (hl),a
        inc l
        dec ixl
        jr nz,.a
        pop bc                          ; map
        push bc
        exx
        pop bc
        exx
        pop hl                          ; screen
        ex af,af'
        ld ixl,a
        ld a,(.lb)
        add a,a
        add a,high TADR
        ld ixh,a
        ld b,h
        ld (.sp),sp
        ld sp,tile_sp
.cell:  exx
        ld a,(bc)
        inc c
        ld l,a
        ld a,ixh
        ld h,a
        ld a,(hl)
        inc h
        ld h,(hl)
        ld l,a
        ld de,TWINS-TILES
        add hl,de
        ld sp,hl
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
        dec ixl
        jp nz,.cell
.sp EQU $+1
        ld sp,0
        pop hl
        jp .seg
.lb:    db 0
.zbins: db 16,23,33,47,63,82,255
.div20: ld h,a                          ; A*13/256
        ld l,0
        ld b,a
        ld e,a
        ld a,13
        call mul8
        ld a,h
        ret

clamp8: bit 7,a                         ; A signed into B..C (B < 0 < C)
        jr nz,.neg
        cp c
        ret c
        ld a,c
        ret
.neg:   cp b
        ret nc
        ld a,b
        ret

; Colour cells r1..r2, c1..c2 (signed, inclusive), clipped to the view
rect:   ld a,(.r1)
        or a
        jp p,.a
        xor a
.a:     ld c,a
        ld a,(.r2)
        or a
        ret m
        cp CROWS
        jr c,.b
        ld a,CROWS-1
.b:     sub c
        ret c
        inc a
        ld b,a                          ; B rows from C
        ld a,(.c1)
        or a
        jp p,.c
        xor a
.c:     ld d,a
        ld a,(.c2)
        or a
        ret m
        cp VCOLS
        jr c,.d
        ld a,VCOLS-1
.d:     sub d
        ret c
        inc a
        ld e,a                          ; E cells from D
        ld a,c
        call attr_addr
        ld a,l
        add a,d
        ld l,a
.col EQU $+1
        ld a,0
.l:     push bc
        push hl
        ld b,e
.f:     ld (hl),a
        inc l
        djnz .f
        pop hl
        ld bc,32
        add hl,bc
        pop bc
        djnz .l
        ret
.r1:    db 0
.r2:    db 0
.c1:    db 0
.c2:    db 0

L_CYAN EQU 5
L_AMBER EQU 6
twins:     db 0
light_n:   db 0
light_tab: ds LIGHTS*4
mask_buf EQU MAPBUF+CROWS*32            ; behind the cells of the view
        ASSERT CROWS*32+MASK_MAX <= 768
bar_runs EQU $BDC0                      ; row, column, cells of the yellow parts; behind the jump of the interrupt
        ASSERT RUN_MAX <= 64
