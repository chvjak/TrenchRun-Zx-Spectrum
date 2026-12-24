; Text and dashboard. Both screens hold it: every change is drawn on two pictures (dirty = 2).

cell_addr:                              ; B = row, C = col -> DE = screen address
        ld a,(scr_or)
        ld d,a
        ld a,b
        and $18
        or $40
        or d
        ld d,a
        ld a,b
        rrca
        rrca
        rrca
        and $E0
        or c
        ld e,a
        ret
print_char:                             ; A = ascii, DE = cell -> next cell; keeps HL
        push hl
        call glyph_at
        ld b,8
        ld c,d
.l:     ld a,(hl)
        ld (de),a
        inc hl
        inc d
        djnz .l
        ld d,c
        inc e
        pop hl
        ret
glyph_at:
        sub 32
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ld bc,FONT
        add hl,bc
        ret
print:  ld a,(hl)
        inc hl
        or a
        ret z
        call print_char
        jr print

attr_run:                               ; DE = screen cell, B = cells, A = colour; keeps DE HL
        push de
        push af
        ld a,d
        and $80
        ld c,a
        ld a,d
        rrca
        rrca
        rrca
        and 3
        or $58
        or c
        ld d,a
        pop af
.l:     ld (de),a
        inc e
        djnz .l
        pop de
        ret

print_mid:                              ; HL = text, B = screen row: centred in the view, C = colour
        ld a,c
        ld (.col),a
        push hl
        ld c,0
.n:     ld a,(hl)
        inc hl
        inc c
        or a
        jr nz,.n
        pop hl
        ld a,c                          ; length+1
        ld (.len),a
        ld a,33
        sub c
        srl a
        dec a
        ld c,a
        call cell_addr
.len EQU $+1
        ld b,0
        inc b
.col EQU $+1
        ld a,0
        call attr_run
        ld a,' '
        call print_char
        call print
        ld a,' '
        jp print_char

show_msg:                               ; HL = text, 2 seconds
        ld (msg_ptr),hl
        ld a,50
        ld (msg_t),a
        ret

draw_text:
        ld a,(demo)
        or a
        jr nz,.title
        ld hl,msg_t
        ld a,(hl)
        or a
        ret z
        dec (hl)
        ld hl,(msg_ptr)
        ld bc,(VROW+2)*256+$46
        jp print_mid
.title: ld hl,txt_name                  ; double size, each letter pair in a laser colour
        ld bc,(VROW+2)*256+8
.c:     ld a,(hl)
        inc hl
        or a
        jr z,.sub
        push hl
        push bc
        call big_char
        pop bc
        pop hl
        inc c
        inc c
        jr .c
.sub:   ld a,(frames)
        and 32
        ld hl,txt_fire
        jr z,.p
        ld hl,txt_keys
.p:     ld bc,(VROW+11)*256+$47
        jp print_mid

big_char:                               ; A = ascii, B = row, C = col
        push af
        push bc
        call cell_addr
        ld a,c
        rrca
        and 3
        ld hl,.cols
        add a,l
        ld l,a
        jr nc,.nc
        inc h
.nc:    ld a,(hl)
        ld b,2
        call attr_run
        pop bc
        push bc
        inc b
        ld a,(hl)
        push af
        call cell_addr
        pop af
        ld b,2
        call attr_run
        pop bc
        call cell_addr
        pop af
        push de
        call glyph_at
        pop de
        ld b,4
        call .half
        ld a,e                          ; next cell row
        add a,32
        ld e,a
        jr c,.third
        ld a,d
        sub 8
        ld d,a
.third: ld b,4
.half:  push bc
        ld c,(hl)
        inc hl
        ld b,4                          ; every bit twice
.x1:    rlc c
        rla
        rrc c
        rla
        rlc c
        djnz .x1
        ld (.b1),a
        ld b,4
.x2:    rlc c
        rla
        rrc c
        rla
        rlc c
        djnz .x2
        ld b,a
.b1 EQU $+1
        ld a,0
        call .put
        inc d
        call .put
        inc d
        pop bc
        djnz .half
        ret
.put:   ld (de),a
        inc e
        push af
        ld a,b
        ld (de),a
        pop af
        dec e
        ret
.cols:  db $45,$43,$44,$47

; ---------------------------------------------------------------- dashboard
hud_all:
        ld a,2
        ld (dirty),a
        ret
hud_step:
        ld hl,dirty
        ld a,(hl)
        or a
        ret z
        dec (hl)
        ld bc,14*256
        call cell_addr
        ld hl,(score)
        call num5
        ld bc,18*256
        call cell_addr
        ld hl,(best)
        call num5
        ld bc,14*256+24
        call cell_addr
        ld a,(sector)
        add a,'0'
        call print_tall
        ld a,'/'
        call print_tall
        ld a,'0'+SECTORS
        call print_tall
        ld bc,18*256+24
        call cell_addr
        ld hl,(kills)
        call num3
        ld bc,22*256                  ; hull: tall bars over two rows
        call .bars
        ld bc,23*256
.bars:  push bc
        call cell_addr
        ld a,(hull)
        ld c,a
        ld b,HULL
.b:     ld a,c
        or a
        ld a,0
        jr z,.e
        dec c
        ld a,$7E
.e:     push de
        push bc
        ld b,7
        inc d
.f:     ld (de),a
        inc d
        djnz .f
        pop bc
        pop de
        inc e
        djnz .b
        pop bc
        call cell_addr
        ld a,(hull)
        cp 3
        ld a,$42
        jr c,.r
        ld a,$45
.r:     ld b,HULL
        jp attr_run

print_tall:                             ; like print_char, two rows high
        push hl
        push de
        call glyph_at
        ld b,8
.l:     ld a,(hl)
        inc hl
        ld (de),a
        inc d
        ld (de),a
        inc d
        ld a,b
        cp 5
        jr nz,.s
        ld a,d                          ; second cell
        sub 8
        ld d,a
        ld a,e
        add a,32
        ld e,a
.s:     djnz .l
        pop de
        inc e
        pop hl
        ret

num5:   ld bc,-10000
        call digit
        ld bc,-1000
        call digit
num3:   ld bc,-100
        call digit
        ld bc,-10
        call digit
        ld a,l
        add a,'0'
        jp print_tall
digit:  ld a,'0'-1
.l:     inc a
        add hl,bc
        jr c,.l
        sbc hl,bc
        jp print_tall

txt_name:   db "GLASSCUT",0
txt_fire:   db "PRESS FIRE",0
txt_sector: db "SECTOR "
.n:         db "1",0
