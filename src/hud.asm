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
        sub '0'-1                       ; the font starts with the space, then comes '0'
        jr nc,.k
        xor a
.k:     cp 'A'-'0'+1
        jr c,.d
        sub 'A'-'9'-1                   ; no signs between '9' and 'A'
.d:     ld l,a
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
        ld a,VCOLS+1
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
        ld bc,1*256+2
        call stale_rows
        ld hl,(msg_ptr)
        ld bc,(VROW+2)*256+$46
        jp print_mid
.title: ld bc,2*256+2
        call stale_rows
        ld bc,1*256+CROWS-2
        call stale_rows
        ld a,6
        call setbank
        ld hl,LOGO
        ld de,MAPBUF                    ; window already drawn, reuse its scratch space
        ld bc,576
        ldir
        call seven
        ld hl,MAPBUF
        ld a,(scr_or)
        or $40
        ld d,a
        ld e,64
        call draw_logo
.sub:   ld a,(frames)
        and 32
        ld hl,txt_fire
        jr z,.p
        ld hl,txt_keys
.p:     ld bc,(VROW+CROWS-2)*256+$47
        jp print_mid

        INCLUDE "title.asm"

; ---------------------------------------------------------------- dashboard
hud_all:
        ld a,2
        ld (dirty),a
        ret
hud_step:
        call scope_step
        ld hl,dirty
        ld a,(hl)
        or a
        ret z
        dec (hl)
        ld a,(scr_or)
        or $5A
        ld h,a
        ld l,4*32+1                     ; hull, rows 20 and 21
        ld a,(hull)
        ld c,a
        cp 5
        ld a,$45
        jr nc,.health
        ld a,$42
.health:
        ld b,HULL/2
.bar:   set 5,l                         ; lower half stays lit on an odd hull value
        dec c
        jp p,.lower
        xor a
.lower: ld (hl),a
        res 5,l
        dec c
        jp p,.upper
        xor a
.upper: ld (hl),a
        inc l
        djnz .bar

        ; Use the light-mask scratch area to carry 4x32 bytes from bank 6.
        ld a,6
        call setbank
        call score_glyphs
        call seven
        ld hl,mask_buf
        ld a,(scr_or)
        or $50
        ld d,a
        ld e,4*32+23
        ld b,4
.digit: push bc
        push de
        DUP 2
        ld b,8
1       ld a,(hl)
        inc hl
        ld (de),a
        inc e
        ld a,(hl)
        inc hl
        ld (de),a
        dec e
        inc d
        djnz 1B
        ld a,d
        sub 8
        ld d,a
        set 5,e
        EDUP
        pop de
        inc e
        inc e
        pop bc
        djnz .digit
        ret

; Each screen keeps its own projection number and the cell under its tag.
SCOPE_BUF EQU CACHE5+VCOLS*CROWS
        ASSERT SCOPE_BUF+384 <= $5F00
tg_drawn: db 0
scope5: db 0,0
        ds 8
scope7: db 0,0
        ds 8
scope_step:
        ld ix,scope5
        ld a,(scr_or)
        or a
        jr z,.page
        ld ix,scope7
.page:  ld a,(ix+1)
        or a
        jr z,.view
        ld e,a
        ld a,(scr_or)
        or $5A
        ld d,a
        ld a,$42
        ld (de),a
        ld a,d
        sub 10
        ld d,a
        DUP 8,i
        ld a,(ix+2+i)
        ld (de),a
        inc d
        EDUP
        ld (ix+1),0
.view:  ld a,(streaming)
        or a
        jr z,.index
        ld a,(vpair)
        add a,a
        add a,a
        ld b,a
        ld a,(phase)
        srl a
        srl a
        or b
.index: cp (ix+0)
        jp z,.tag
        ld (ix+0),a
.cached EQU $+1
        cp 255
        jr z,.copy
        ld (.cached),a
        ld l,a
        ld h,0
        DUP 5
        add hl,hl
        EDUP
        ld de,SCOPE
        add hl,de
        ld a,6
        call setbank
        ; Each entry in the list points at two pre-rendered 12-byte lines.
        ld de,SCOPE_BUF
        ld a,16
.strip: ld c,(hl)
        inc hl
        ld b,(hl)
        inc hl
        push hl
        ld h,b
        ld l,c
        DUP 24
        ldi
        EDUP
        pop hl
        dec a
        jr nz,.strip
        call seven
.copy:  ld hl,SCOPE_BUF
        ld a,(scr_or)
        or $50
        ld d,a
        ld e,3*32+10
        ld a,4
.row:   ex af,af'
        DUP 8
        ld a,e
        DUP 12
        ldi
        EDUP
        ld e,a
        inc d
        EDUP
        ld a,d
        sub 8
        ld d,a
        ld a,e
        add a,32
        ld e,a
        ex af,af'
        dec a
        jp nz,.row

.tag:   ld a,(streaming)
        or a
        ret z
        ld a,(over)
        or a
        ret nz
        ld a,(tg_old)                   ; exactly the contact selected by target
        or a
        ret z
        ld a,(tg_y)
        ld e,7
        call mul8
        ld a,h
        rrca
        rrca
        rrca
        add a,3*32+10
        push af
        ld a,(tg_x)
        ld e,12
        call mul8
        pop af
        add a,h
        ld e,a
        ld (ix+1),a
        ld a,(scr_or)
        or $5A
        ld d,a
        ld a,(tg_drawn)
        cp TG_STEPS
        ld a,$47
        ld hl,.track
        jr c,.mark
        ld a,$46
        ld hl,.lock
.mark:  ld (de),a
        ld a,d
        sub 10
        ld d,a
        DUP 8,i
        ld a,(de)
        ld (ix+2+i),a
        ld a,(hl)
        ld (de),a
        inc d
        inc hl
        EDUP
        ret
.track: db $E7,$81,$81,$18,$18,$81,$81,$E7
.lock:  db $18,$3C,$66,$DB,$DB,$66,$3C,$18
