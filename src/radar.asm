; Radar: a cross-section of the canyon as seen from behind the ship, 64 x 48 px, 2 units a pixel. Rock, girders (yellow), pods (red),
; ship (white). What is near is drawn larger. Redrawn on two pictures (one per screen), then left alone for two.
RAD_ROW EQU 17
RAD_COL EQU 12
RAD_NEAR EQU 70                         ; z

radar:  ld a,(frames)
        and 2
        ret nz
        ld a,SHIP_Z                     ; rock: two bytes on the left, mirrored on the right
        call section_at
        cp S_NARROW
        ld de,$C000
        ld bc,$0003
        jr nz,.wide
        ld de,$FFFC
        ld bc,$3FFF
.wide:  ld (.l),de
        ld (.r),bc
        xor a
.line:  push af
        call rad_line
.l EQU $+1
        ld de,0
        ld (hl),d
        inc l
        ld (hl),e
        inc l
        xor a
        ld (hl),a
        inc l
        ld (hl),a
        inc l
        ld (hl),a
        inc l
        ld (hl),a
        inc l
.r EQU $+1
        ld de,0
        ld (hl),d
        inc l
        ld (hl),e
        pop af
        inc a
        cp 48
        jr c,.line
        ld a,RAD_ROW-VROW
        call attr_addr
        ld b,6
.at:    ld a,RAD_COL
        add a,l
        ld l,a
        ld a,8
.ac:    ld (hl),$07
        inc l
        dec a
        jr nz,.ac
        ld a,l
        add a,32-RAD_COL-8
        ld l,a
        djnz .at
        ld ix,obj_tab
        ld b,NOBJ
.o:     push bc
        ld a,(ix+0)
        dec a
        cp T_BEAM
        jr nc,.n                        ; empty, blast
        ld c,(ix+2)
        ld d,(ix+1)
        cp T_BEAM-1
        ld a,(ix+3)
        jr z,.beam
        cp RAD_NEAR
        ld b,7
        ld e,$FE
        jr c,.big
        ld b,4
        ld e,$78
.big:   ld a,$42
        call blip
        jr .n
.beam:  cp RAD_NEAR
        ld b,5
        jr c,.thick
        ld b,2
.thick: call bar
.n:     ld de,8
        add ix,de
        pop bc
        djnz .o
        ld a,(shipx+1)
        ld d,a
        ld a,(shipy+1)
        ld c,a
        ld b,3
        ld e,$FE
        ld a,$47

blip:                                   ; D = x, C = y in the canyon, B = lines, E = pixels, A = colour
        ld (.col),a
        ld a,d
        sra a
        add a,32-3                      ; first pixel
        ld d,a
        and 7
        ld l,e
        ld h,0
        ld e,a
        ld a,8
        sub e
.sh:    add hl,hl                       ; HL = pixels over two cells
        dec a
        jr nz,.sh
        ld (.bits),hl
        ld a,d
        rrca
        rrca
        rrca
        and 7
        ld d,a                          ; column
        call top
.p:     ld a,c
        cp 48
        ret nc
        call rad_line
        ld a,l
        add a,d
        ld l,a
        push hl
        push bc
.bits EQU $+1
        ld bc,0
        ld a,(hl)
        or b
        ld (hl),a
        ld a,h                          ; attribute of the same cell
        and $80
        or $5A
        ld h,a
.col EQU $+1
        ld b,0
        ld (hl),b
        ld a,c
        or a
        jr z,.one
        ld a,d
        cp 7
        jr z,.one
        inc l
        ld (hl),b
        ld a,c
        pop bc
        pop hl
        inc l
        or (hl)
        ld (hl),a
        jr .q
.one:   pop bc
        pop hl
.q:     inc c
        djnz .p
        ret

top:                                    ; C = height, B = lines -> C = first radar line
        srl c
        ld a,b
        srl a
        add a,c
        ld c,a
        ld a,47
        sub c
        jr nc,.y
        xor a
.y:     ld c,a
        ret

bar:    call top                        ; girder at height C, B lines, from wall to wall
        ld a,(ix+5)
        cp S_NARROW
        ld de,8                         ; D = first cell, E = cells
        jr nz,.l
        ld de,2*256+4
.l:     ld a,c
        call rad_line
        ld a,l
        add a,d
        ld l,a
        push bc
        ld b,h
        ld c,e
.c:     ld a,(hl)
        or $EE
        ld (hl),a
        ld a,h
        and $80
        or $5A
        ld h,a
        ld (hl),$46
        ld h,b
        inc l
        dec c
        jr nz,.c
        pop bc
        inc c
        djnz .l
        ret

rad_line:                               ; A = radar line -> HL = its first byte; keeps BC DE
        ld l,a
        and 7
        ld h,a
        ld a,(scr_or)
        or $50
        or h
        ld h,a
        ld a,l
        and $38
        add a,a
        add a,a
        add a,(RAD_ROW-16)*32+RAD_COL
        ld l,a
        ret
