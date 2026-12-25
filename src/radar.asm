; Radar, 96 px wide, 4 units on 3 px across. Above: map of the canyon from the ship (below) to 500 z steps ahead, a line per 4.
; Below: cross-section as seen from behind the ship. Same x in both. Rock green, barriers yellow, pods red, ship white. What comes
; nearer lights up: faint dots, dither, texture, then bright and solid; it fades quickly as the ship passes it.
; The map scrolls a line per picture, so each of the two screens moves by 2: only what differs is drawn, and marks wipe the 2 lines above.
RAD_COL EQU 20
RAD_ROWS EQU 21                         ; score and hull are below it
MAP_N   EQU 128
MAP_BOT EQU MAP_N-1
MAP_LIVE EQU 9                          ; lines at the ship that are redrawn completely
SEC_Y   EQU 129
SEC_FLOOR EQU 165
SEC_Z   EQU 47                          ; lines ahead that the cross-section shows

radar:  ld a,(scr_or)
        ld (rock_line.or),a
        ld hl,map_new
        ld a,(hl)
        or a
        jr z,.moved
        dec (hl)
        xor a                           ; a new canyon: every line
        jr .from
.moved: ld a,(phase)                    ; the first two lines of each section that differs from the one before
        add a,MAP_BOT-16
        ld c,a
        ld b,16                         ; B = sections*16 + line
        ld hl,way
.g:     ld a,(hl)
        inc hl
        xor (hl)
        and 3
        jr z,.same
        push hl
        ld a,c
        cp MAP_N-MAP_LIVE
        call c,map_line
        inc b
        dec c
        ld a,c
        cp MAP_N-MAP_LIVE
        call c,map_line
        dec b
        inc c
        pop hl
.same:  ld a,c
        sub 16
        ld c,a
        ld a,b
        add a,16
        ld b,a
        cp WAY_N*16
        jr c,.g
        ld a,MAP_N-MAP_LIVE
.from:  ld c,a
        ld a,(phase)
        add a,MAP_BOT
        sub c
        ld b,a
.f:     ld a,c
        call map_line
        call wipe
        dec b
        inc c
        ld a,c
        cp MAP_N
        jr c,.f
        ld a,SHIP_Z                     ; cross-section
        call section_at
        call rock
        ld b,d                          ; IX = cells 10, 11
        ld c,e
        push bc
        pop ix
        ld iyh,e                        ; narrow: IY = 8, 9, BC = 2, 3, the rest of the rock like IX
        ld iyl,0
        ld c,e
        ld b,0
        ld de,0
        ld (.sp),sp
        ld a,(scr_or)
        or $50
        ld h,a
        ld l,(SEC_Y/8&7)*32+RAD_COL+12
        ld a,5
.x:     ex af,af'                       ; an interrupt spoils the word below SP: cells 0, 1 at worst, which are drawn afterwards
        ld a,iyh
        or a
        jr nz,.narrow
        DUP 8
        ld sp,hl
        push ix
        push de
        push de
        push de
        push de
        inc h
        EDUP
.xn:    ld a,h                          ; next row of cells
        sub 8
        ld h,a
        ld a,l
        add a,32
        ld l,a
        ex af,af'
        dec a
        jp nz,.x
        jr .xe
.narrow:
        DUP 8
        ld sp,hl
        push ix
        push iy
        push de
        push de
        push bc
        inc h
        EDUP
        jp .xn
.xe:
.sp EQU $+1
        ld sp,0
        ld a,(scr_or)
        or $50
        ld h,a
        ld l,(SEC_Y/8&7)*32+RAD_COL
        ld a,(rock_line.c0)
        ld c,a
        ld d,iyh
        ld e,5
.cr:    ld b,8
.cl:    ld (hl),c
        inc l
        ld (hl),d
        dec l
        inc h
        djnz .cl
        ld a,h
        sub 8
        ld h,a
        ld a,l
        add a,32
        ld l,a
        dec e
        jr nz,.cr
        ld a,(scr_or)                   ; the line above it
        or $50
        ld h,a
        ld l,(SEC_Y/8&7)*32+RAD_COL
        ld b,12
.xl:    ld (hl),255
        inc l
        djnz .xl
        ld a,(scr_or)                   ; floor
        or $55
        ld h,a
        ld a,3
.fl:    ld l,(SEC_FLOOR/8&7)*32+RAD_COL
        ld b,12
.fc:    ld (hl),255
        inc l
        djnz .fc
        inc h
        dec a
        jr nz,.fl
        ld a,(scr_or)                   ; colours: 10 cells with PUSH, then the 2 that an interrupt may have spoilt
        or $58
        ld h,a
        ld l,32
        push hl
        ld (.sp2),sp
        ld bc,32
        ld de,$0404
        ld a,RAD_ROWS
.ar:    ld sp,hl
        DUP 5
        push de
        EDUP
        add hl,bc
        dec a
        jr nz,.ar
.sp2 EQU $+1
        ld sp,0
        pop hl
        ld l,RAD_COL
        ld bc,31
        ld a,RAD_ROWS
.al:    ld (hl),e
        inc l
        ld (hl),e
        add hl,bc
        dec a
        jr nz,.al

        ld a,WAY_N-1                    ; barriers, far to near
.b:     ld (.i),a
        ld e,a
        ld d,0
        ld hl,way
        add hl,de
        ld b,(hl)
        add a,a
        add a,a
        add a,a
        add a,a
        add a,VIEWS/2
        ld hl,phase
        sub (hl)
        jr z,.nb
        cp MAP_N-3
        jr nc,.nb                       ; too far, or behind
        ld c,a
        ld a,b
        and $1C                         ; number*4
        jr z,.nb
        ld l,a
        ld h,0
        add hl,hl
        ld de,BAR_BOX-8+4
        add hl,de
        ld d,(hl)                       ; column, cells, line, lines
        inc hl
        ld e,(hl)
        inc hl
        push hl
        ld a,c
        ld (.k),a
        ld a,MAP_BOT-3
        sub c
        ld c,a
        ld hl,0
        ld (pat),hl
        ld b,2
        call block
        ld a,(.k)
        call level
        ld b,3
        call block
        pop hl
.k EQU $+1
        ld a,0
        cp SEC_Z
        jr nc,.nb
        ld c,(hl)
        inc hl
        ld b,(hl)
        call block
.nb:
.i EQU $+1
        ld a,0
        dec a
        jp p,.b

        ld ix,far_tab                   ; pods
        ld b,NFAR
.fo:    push bc
        ld a,(ix+0)
        or a
        ld a,(ix+3)
        call nz,mark
        ld de,8
        add ix,de
        pop bc
        djnz .fo
        ld ix,obj_tab
        ld b,NOBJ
.o:     push bc
        ld a,(ix+0)
        or a
        jr z,.no
        ld a,(ix+3)
        rrca
        rrca
        and 63
        call mark
.no:
        ld de,8
        add ix,de
        pop bc
        djnz .o
        ld a,(lost)
        or a
        ret nz
        ld a,8
        call level
        ld a,(shipx+1)
        ld d,a
        ld a,(shipy+1)
        ld l,a
        ld c,MAP_BOT-SHIP_Z/4-1
        ld a,$07
        ld b,3
        ld e,$FE
        jr both

no_radar:                               ; dark
        ld bc,RAD_COL
.r:     push bc
        call cell_addr
        ld b,12
        xor a
        call attr_run
        pop bc
        inc b
        ld a,b
        cp RAD_ROWS
        jr c,.r
        ret

mark:                                   ; IX = pod, A = lines ahead
        ld (.l),a
        ld c,a
        ld a,MAP_BOT-4
        sub c
        ld c,a
        ld a,(ix+1)
        ld d,a
        add a,20
        cp 41
        jr c,.x                         ; on the floor
        ld b,48                         ; on the wall
        ld a,(ix+5)
        cp S_NARROW
        jr nz,.w
        ld b,24
.w:     bit 7,d
        ld d,b
        jr z,.x
        xor a
        sub b
        ld d,a
.x:     ld a,(ix+0)
        cp T_BOOM
        ld e,$F8
        jr nz,.live
        ld hl,0                         ; a blast: gone from the map
        ld (pat),hl
        ld b,7
        jp blip
.live:  inc c
        inc c
        ld a,1
        ld (blip.trail),a
.l EQU $+1
        ld a,0
        push af
        sub 3
        call level
        pop af
        ld b,5
        ld l,(ix+2)
        cp SEC_Z
        ld a,$02
        jp nc,blip

both:                                   ; mark on the map (first line C) and in the cross-section (height L)
        push af
        push bc
        push de
        push hl
        call blip
        pop hl
        pop de
        pop bc
        srl l                           ; height*3/8
        srl l
        ld a,l
        srl a
        add a,l
        ld l,a
        ld a,SEC_FLOOR-2
        sub l
        ld c,a
        pop af

blip:                                   ; D = x, C = first line, B = lines, E = pixels, A = colour
        ld (.col),a
        ld a,d
        sra a
        sra a
        ld h,a
        ld a,d
        sub h
        add a,48-3
        ld d,a                          ; first pixel
        and 7
        neg
        add a,8
        ld (.n),a
        ld a,(pat)
        call .shift
        ld (.even),hl
        ld a,(pat+1)
        call .shift
        ld (.odd),hl
        ld a,d
        rrca
        rrca
        rrca
        and 15
        ld d,a
        ld hl,.trail
        ld a,(hl)
        or a
        jr z,.nt
        ld (hl),0
        dec c                           ; the 2 lines above, on the map
        ld a,c
        call .none
        dec c
        ld a,c
        call .none
        inc c
        inc c
.nt:    ld e,2
.col EQU $+1
        ld a,0
        call rad_attr
        ld a,c
        jr .line
.p:     ld a,c
        and 7
        jr z,.cell
        inc h
        jr .put
.cell:  ld a,(.col)
        call rad_attr
        ld a,c
.line:  call rad_line
        ld a,l
        add a,d
        ld l,a
.put:   push bc
        bit 0,c
.even EQU $+1
        ld bc,0
        jr z,.e
.odd EQU $+1
        ld bc,0
.e:     ld (hl),b                       ; replaces what is there: stands out from a barrier
        ld a,d
        cp 10                           ; do not touch the rock at the right edge
        jr z,.edge
        inc l
        ld (hl),c
        dec l
.edge:
        pop bc
        inc c
        djnz .p
        ret
.none:  call rad_line
        ld a,l
        add a,d
        ld l,a
        ld (hl),0
        ld a,d
        cp 10
        ret z
        inc l
        ld (hl),0
        ret
.trail: db 0
.shift: and e
        ld l,a
        ld h,0
.n EQU $+1
        ld a,0
.sh:    add hl,hl
        dec a
        jr nz,.sh
        ret

map_line:                               ; line C of the map, B = sections*16 + views from here to it. Keeps BC
        ld a,b
        rrca
        rrca
        rrca
        rrca
        and 15
        ld hl,way
        add a,l
        ld l,a
        jr nc,.h
        inc h
.h:     ld a,(hl)
        and 3
        call rock

rock_line:                              ; rock at both ends of line C: D outer right, E next to it, .c0 outer left. HL = its third cell
        ld a,c                          ; the table starts at the view's first line
        sub VROW*8
        ld l,a
        ld h,high SCRHI
        ld a,(hl)
        inc h
        ld l,(hl)
.or EQU $+1
        or 0
        ld h,a
        ld a,l
        add a,RAD_COL
        ld l,a
.c0 EQU $+1
        ld (hl),0
        inc l
        ld (hl),e
        inc l
        ld (hl),e
        add a,9
        ld l,a
        ld (hl),e
        inc l
        ld (hl),e
        inc l
        ld (hl),d
        ret

wipe:                                   ; the 6 cells between, after rock_line
        ld a,l
        sub 8
        ld l,a
        xor a
        DUP 5
        ld (hl),a
        inc l
        EDUP
        ld (hl),a
        ret

rock:                                   ; A = kind of section -> D, E, rock_line.c0. The leftmost pixel stays black, next to the view
        ld de,$0700
        ld l,$70
        or a
        jr z,.s
        dec a
        jr z,.n
        ld d,$1F
        ld l,$7C
        jr .s
.n:     ld de,$FFFF
        ld l,$7F
.s:     ld a,l
        ld (rock_line.c0),a
        ret

level:                                  ; A = distance in lines -> pattern and brightness. Keeps BC DE
        cp 3
        jr c,.on                        ; passing: 2, 1, 0
        ld h,3
        cp 15
        jr c,.set
        dec h
        cp 35
        jr c,.set
        dec h
        cp 70
        jr c,.set
        dec h
.set:   ld a,h
.on:    ld hl,pats
        add a,a
        add a,l
        ld l,a
        jr nc,.c
        inc h
.c:     ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ld (pat),hl
        inc a
        ld a,0
        jr nz,.d
        ld a,$40
.d:     ld (glow),a
        ret

block:                                  ; cells of a barrier: D = column, E = cells, C = line, B = lines
        ld a,$06
        call rad_attr
        ld a,c
        jr .line
.l:     ld a,c
        and 7
        jr z,.cell
        inc h
        jr .put
.cell:  ld a,$06
        call rad_attr
        ld a,c
.line:  call rad_line
        ld a,l
        add a,d
        ld l,a
.put:   ld a,(pat)
        bit 0,c
        jr z,.e
        ld a,(pat+1)
.e:     push hl
        push bc
        ld b,e
.c:     ld (hl),a
        inc l
        djnz .c
        pop bc
        pop hl
        inc c
        djnz .l
        ret

rad_attr:                               ; colour A for E cells from column D at line C. Keeps BC DE
        push bc
        ld b,a
        ld a,(glow)
        or b
        ld b,a
        ld a,c
        add a,a
        add a,a
        and $E0
        add a,RAD_COL
        add a,d
        ld l,a
        ld a,c
        rlca
        rlca
        and 3
        or $58
        ld h,a
        ld a,(scr_or)
        or h
        ld h,a
        ld c,e
.l:     ld (hl),b
        inc l
        dec c
        jr nz,.l
        pop bc
        ret

rad_line:                               ; A = screen line -> HL = its first byte in the radar. Keeps BC DE
        ld l,a
        and 7
        ld h,a
        ld a,(scr_or)
        or h
        ld h,a
        ld a,l
        and $C0
        rrca
        rrca
        rrca
        or $40
        or h
        ld h,a
        ld a,l
        add a,a
        add a,a
        and $E0
        add a,RAD_COL
        ld l,a
        ret
pats:   db $88,$22, $AA,$55, $77,$DD, $FF,$FF
pat:    dw 0
glow:   db 0
