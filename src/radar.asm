; Radar, 96 px wide, 4 units on 3 px across. Above: map of the canyon from the ship (below) to 184 z steps ahead, a line per 4.
; Below: cross-section as seen from behind the ship. Same x in both. Rock green, barriers yellow, pods red, ship white. What comes
; nearer lights up: faint dots, dither, texture, then bright and solid; it fades quickly as the ship passes it.
RAD_COL EQU 10
MAP_N   EQU 47
MAP_Y   EQU 105                         ; first screen line
MAP_BOT EQU MAP_Y+MAP_N-1
SEC_Y   EQU 153
SEC_FLOOR EQU 189

; Lines and colours are filled with PUSH, interrupts on: DE is the word an interrupt leaves below SP (see isr), so DE = blank, and the
; two cells left of the radar must stay blank.
radar:  ld (.sp),sp
        ld a,MAP_Y
        call rad_line
        ld a,l
        add a,12
        ld l,a                          ; HL = end of the line
        ld sp,tile_sp
        ld a,(phase)
        add a,MAP_N-1
        ld iyh,a                        ; sections*16 + views from here to the line
        call .kind
        ld iyl,MAP_N
.m:     ld a,iyh
        and 7
        jr z,.gap                       ; gaps in the rock drift by: speed
        bit 7,b
        jp nz,.narrow
        ld sp,hl
        push ix
        DUP 4
        push de
        EDUP
        push bc
.next:  ld sp,tile_sp
        inc h
        ld a,h
        and 7
        jr z,.cell
.n:     ld a,iyh
        dec iyh
        and 15
        call z,.kind
        dec iyl
        jp nz,.m
        jr .below
.gap:   ld sp,hl
        DUP 6
        push de
        EDUP
        jr .next
.narrow:
        ld sp,hl
        push bc
        DUP 4
        push de
        EDUP
        push bc
        dec l                           ; third cell of rock on both sides
        dec l
        dec l
        ld (hl),b
        ld a,l
        sub 7
        ld l,a
        ld (hl),b
        add a,10
        ld l,a
        jr .next
.cell:  ld a,l
        add a,32
        ld l,a
        jr c,.n
        ld a,h
        sub 8
        ld h,a
        jr .n

.below: ld a,SHIP_Z                     ; cross-section: 5 cells high, less the line above it
        call section_at
        call rock
        ld l,(SEC_Y/8&7)*32+RAD_COL+12
        ld a,(scr_or)
        or $51
        ld h,a                          ; from its second line
        ld iyl,5
.s:     ld iyh,8
        ld a,iyl
        cp 5
        jr nz,.sl
        dec iyh
.sl:    ld sp,hl
        bit 7,b
        jr nz,.sn
        push ix
        DUP 4
        push de
        EDUP
        push bc
.sd:    inc h
        dec iyh
        jp nz,.sl
        ld a,h
        sub 8
        ld h,a
        ld a,l
        add a,32
        ld l,a
        dec iyl
        jr nz,.s
        ld a,(scr_or)                   ; floor: the last 3 lines
        or $55
        ld h,a
        ld l,23*32-512+RAD_COL
        ld sp,tile_sp
        ld c,3
        ld a,255
.fl:    ld b,12
.fc:    ld (hl),a
        inc l
        djnz .fc
        ld l,23*32-512+RAD_COL
        inc h
        dec c
        jr nz,.fl
        ld a,(scr_or)                   ; colours
        or $59
        ld h,a
        ld l,(MAP_Y/8-8)*32+RAD_COL+12
        ld de,$0404
        ld bc,32
        ld a,11
.ar:    ld sp,hl
        DUP 6
        push de
        EDUP
        add hl,bc
        dec a
        jr nz,.ar
.sp EQU $+1
        ld sp,0
        jp marks
.sn:    push bc
        DUP 4
        push de
        EDUP
        push bc
        dec l
        dec l
        dec l
        ld (hl),b
        ld a,l
        sub 7
        ld l,a
        ld (hl),b
        add a,10
        ld l,a
        jp .sd

.kind:                                  ; rock of the section that line IYH shows
        ld a,iyh
        rrca
        rrca
        rrca
        rrca
        and 15
        push hl
        ld hl,way
        add a,l
        ld l,a
        jr nc,.kc
        inc h
.kc:    ld a,(hl)
        pop hl
        and 3
rock:                                   ; A = kind of section -> BC = left cells, IX = right ones, DE = 0 between. B bit 7: narrow
        ld de,0
        ld bc,$00E0
        ld ix,$0700
        ret z
        ld c,$F8
        ld ixh,$1F
        dec a
        ret nz
        ld bc,$FFFF
        ret

marks:
        ld a,3                          ; barriers, far to near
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
        cp MAP_N-1
        jr nc,.nb                       ; too far, or behind
        ld c,a
        ld a,b
        and $1C                         ; number*4
        jr z,.nb
        ld b,a
        ld a,c
        call level
        ld a,MAP_BOT-1
        sub c
        ld c,a
        ld l,b
        ld h,0
        add hl,hl
        ld de,BAR_BOX-8+4
        add hl,de
        ld d,(hl)                       ; column, cells, line, lines
        inc hl
        ld e,(hl)
        inc hl
        push hl
        ld b,3
        call block
        pop hl
        ld c,(hl)
        inc hl
        ld b,(hl)
        call block
.nb:
.i EQU $+1
        ld a,0
        dec a
        jp p,.b

        ld ix,obj_tab                   ; pods
        ld b,NOBJ
.o:     push bc
        ld a,(ix+0)
        dec a
        cp T_FLOOR
        jr nc,.no                       ; empty, blast
        ld a,(ix+3)
        srl a
        srl a
        ld c,a
        sub 3
        call level
        ld a,MAP_BOT-2
        sub c
        ld c,a
        ld a,$02
        ld b,5
        ld e,$F8
        ld d,(ix+1)
        ld l,(ix+2)
        call both
.no:    ld de,8
        add ix,de
        pop bc
        djnz .o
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
        ld e,2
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
        inc l
        ld (hl),c
        dec l
        pop bc
        inc c
        djnz .p
        ret
.shift: and e
        ld l,a
        ld h,0
.n EQU $+1
        ld a,0
.sh:    add hl,hl
        dec a
        jr nz,.sh
        ret

level:                                  ; A = distance in lines -> pattern and brightness. Keeps BC DE
        cp 3
        jr c,.on                        ; passing: 2, 1, 0
        ld h,3
        cp 15
        jr c,.set
        dec h
        cp 25
        jr c,.set
        dec h
        cp 35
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
