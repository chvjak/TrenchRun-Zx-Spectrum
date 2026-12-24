; Radar: a cross-section of the canyon as seen from behind the ship, 64 x 48 px, 2 units a pixel. Rock, barrier (yellow), pods (red),
; ship (white). A beam sweeps down and up; behind it its light fades, and marks are bright only while it is near.
RAD_ROW EQU 17
RAD_COL EQU 12

radar:  ld hl,sweep                     ; 0..47 down, 48..95 up
        ld a,(hl)
        add a,2
        cp 96
        jr c,.s
        xor a
.s:     ld (hl),a
        ld c,0                          ; C = 0 moving down, 255 up
        cp 48
        jr c,.down
        neg
        add a,95
        dec c
.down:  ld (beam),a
        ld a,c
        ld (.dir),a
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
        ld c,0
.line:  ld a,(beam)                     ; how far behind the beam is this line?
        sub c
.dir EQU $+1
        xor 0
        cp 12
        ld b,0
        jr nc,.dark
        ld l,a
        ld h,0
        ld de,.fade
        add hl,de
        ld b,(hl)
.dark:  ld a,c
        and 7
.next EQU $+1
        ld hl,0                         ; same cell row: one pixel line down
        jr nz,.same
        ld a,c
        call rad_line
.same:  ld a,h
        inc a
        ld (.next+1),a
        ld a,l
        ld (.next),a
.l EQU $+1
        ld de,0
        ld a,d
        or b
        ld (hl),a
        inc l
        ld a,e
        or b
        ld (hl),a
        inc l
        DUP 4
        ld (hl),b
        inc l
        EDUP
.r EQU $+1
        ld de,0
        ld a,d
        or b
        ld (hl),a
        inc l
        ld a,e
        or b
        ld (hl),a
        inc c
        ld a,c
        cp 48
        jr c,.line
        ld c,0                          ; colours: green, bright where the beam is
.row:   ld a,c
        call bright
        ld a,$04
        jr nc,.dim
        ld a,$44
.dim:   ld d,0
        ld e,8
        call rad_attr
        ld a,c
        add a,8
        ld c,a
        cp 48
        jr c,.row
        ld a,(bar_b)
        or a
        jr z,.pods
        ld hl,BAR_BOX+4                 ; barrier
        call in_barrier.entry
        ld d,(hl)
        inc hl
        ld e,(hl)
        inc hl
        ld c,(hl)
        inc hl
        ld b,(hl)
.bar:   ld a,c
        call rad_line
        ld a,l
        add a,d
        ld l,a
        ld a,c
        rrca
        ld a,$DD
        jr c,.odd
        ld a,$77
.odd:   push de
.bc:    ld (hl),a
        inc l
        dec e
        jr nz,.bc
        pop de
        ld a,$06
        call rad_attr
        inc c
        djnz .bar
.pods:  ld ix,obj_tab
        ld b,NOBJ
.o:     push bc
        ld a,(ix+0)
        dec a
        cp T_FLOOR
        jr nc,.n                        ; empty, blast
        ld d,(ix+1)
        ld c,(ix+2)
        ld b,5
        ld e,$F8
        ld a,$02
        call blip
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
        srl c
        ld a,47+2
        sub c
        sub b
        jr nc,.y
        xor a
.y:     ld c,a
.p:     ld a,c
        cp 48
        ret nc
        call rad_line
        ld a,l
        add a,d
        ld l,a
        ld a,(.bits+1)
        or (hl)
        ld (hl),a
        inc l
        ld e,1
        ld a,(.bits)
        or a
        jr z,.one
        inc e
        or (hl)
        ld (hl),a
.one:
.col EQU $+1
        ld a,0
        call rad_attr
        inc c
        djnz .p
        ret
