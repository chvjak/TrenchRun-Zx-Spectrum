; The opening film: pictures of 32 x 18 cells from tools/opening.py, then on to the game's loader, or back to the start.
; Banks 0, 1, 3, 4, 6 hold runs of pictures, each: 256 attributes, 256 tiles, packed pictures (FILMTAB: db bank, dw address, db pictures). Shares the tile reader's trick with view.asm: see isr there.
        DEVICE ZXSPECTRUM128
STEP_T EQU 3
TOP_ROW EQU 3
        ORG $8000
        jp start
chain:  dw 0                            ; the tape or disk loader supplies the return address

        INCLUDE "frame.asm"
        INCLUDE "music.asm"
        INCLUDE "../gen/film.mus"
        INCLUDE "../gen/film.inc"

setbank:                                ; as in view.asm
.shown EQU $+1
        or $10
        ld bc,$7FFD
        out (c),a
        ret

film:   xor a
        ld (pic),a
        ld hl,captions
        ld (next_cap),hl
        ld hl,M_ORDER                   ; music from the top
        ld (m_seq),hl
        ld hl,m_row
        ld (hl),15
        ld a,1
        ld (m_tempo),a
        ld hl,FILMTAB
.bank:  ld a,(hl)
        ld (bank),a
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld b,(hl)
        inc hl
        push hl
        push bc
        call library
        pop bc
.pic:   push bc
        ld a,(bank)
        call setbank
        call unpack
        ld a,7
        call setbank
        call paint
        call attrs
        call flip
        call caption
        call engine
        ld hl,pic
        inc (hl)
        pop bc
        call fire
        jr nz,.out
        djnz .pic
        pop hl
        ld a,(pic)
        cp PICTURES
        jr c,.bank
        push hl
        ld b,100                        ; look at it for two seconds
.hold:  halt
        push bc
        call fire
        pop bc
        jr nz,.out
        djnz .hold
.out:   pop hl
        ld de,(chain)
        ld a,d
        or e
        jr nz,leave
        ld hl,txt_fire                  ; a snapshot: once more, on fire
        call say
.w:     halt
        call fire
        jr nz,.w
.w2:    halt
        call fire
        jr z,.w2
.w3:    halt
        call fire
        jr nz,.w3
        jp film

leave:  push de
        ld hl,txt_load
        call say
.w:     halt                            ; SPACE would break off loading
        call fire
        jr nz,.w
        di
        ld bc,$FFFD                     ; silence
        ld a,7
        out (c),a
        ld b,$BF
        ld a,63
        out (c),a
        pop hl
        ld a,(setbank.shown)            ; what is on show also has to be there when screen 5 is
        and 8
        jr z,.five
        ld a,7
        call setbank
        push hl
        ld hl,$C000
        ld de,$4000
        ld bc,6912
        ldir
        pop hl
.five:  ld a,$10
        ld bc,$7FFD
        out (c),a
        ld sp,$5FF0
        ld iy,$5C3A                     ; as the ROM wants it
        im 1
        jp (hl)

fire:                                   ; -> NZ if SPACE, ENTER, 0 or the stick's button is down
        ld a,(has_joy)
        or a
        jr z,.kb
        in a,($1F)
        and $10
        ret nz
.kb:    ld a,$2F                        ; half rows with 0, ENTER, SPACE
        in a,($FE)
        cpl
        and 1
        ret

engine: ld a,(pic)                      ; the ship passes by, then only a hum
        srl a
        srl a
        ld b,a
        ld a,11
        sub b
        jr c,.low
        cp 4
        jr nc,.v
.low:   ld a,4
.v:     ld (eng_vol),a
        ret

; ---------------------------------------------------------------- picture
library:                                ; bank A, address DE: attributes and tiles -> TATTR, TILES. Leaves (ptr) at the first picture behind them
        call setbank
        ex de,hl
        ld de,TATTR
        ld bc,256
        ldir
        ld de,TILES
        ld a,c
.t:     DUP 8
        ldi
        EDUP
        inc de                          ; two spare bytes in front of each
        inc de
        dec a
        jr nz,.t
        ld (ptr),hl
        ld a,7
        jp setbank

unpack: ld hl,(ptr)                     ; next picture -> MAPBUF, over the one before
        ld de,MAPBUF
        ld b,0
.l:     ld a,(hl)
        inc hl
        or a
        jp m,.run
        jr z,.end
        ld c,a
        ldir
        jr .l
.run:   ld c,a
        and 63
        bit 6,c
        ld c,a
        jr nz,.dark
        ex de,hl                        ; as it was
        add hl,bc
        ex de,hl
        jr .l
.dark:  ld b,c
        xor a
.z:     ld (de),a
        inc de
        djnz .z
        jr .l
.end:   ld (ptr),hl
        ret

paint:  ld (.sp),sp
        ld sp,tile_sp
        exx
        ld bc,MAPBUF
        ld d,high TADR
        ld h,d
        exx
        ld a,TOP_ROW
.r:     ld (.row),a
        ld c,a
        rrca
        rrca
        rrca
        and $E0
        ld l,a
        ld a,c
        and $18
        ld c,a
        ld a,(scr_or)
        or c
        or $40
        ld h,a
        ld b,h
        ld ixl,32/4
.c:     DUP 4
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
        or a
        jr nz,.pg
        inc b
.pg:    exx
.row EQU $+1
        ld a,0
        inc a
        cp TOP_ROW+FILM_ROWS
        jp c,.r
.sp EQU $+1
        ld sp,0
        ret

attrs:  ld a,(scr_or)
        or $58
        ld d,a
        ld e,TOP_ROW*32
        ld bc,MAPBUF
        ld h,high TATTR
        ld ixl,FILM_ROWS*2
.r:     DUP 16
        ld a,(bc)
        inc c
        ld l,a
        ld a,(hl)
        ld (de),a
        inc e
        EDUP
        ld a,c
        or a
        jr nz,.p
        inc b
.p:     ld a,e
        or a
        jr nz,.q
        inc d
.q:     dec ixl
        jp nz,.r
        ret

; ---------------------------------------------------------------- words below the picture: db picture, text, 0; two rows high, on both screens
caption:
        ld hl,(next_cap)
        ld a,(pic)
        cp (hl)
        ret nz
        inc hl
        ld a,(hl)
        dec a
        jr z,.logo
        call say
        ld (next_cap),hl
        ret
.logo:  inc hl
        ld (next_cap),hl
        ld a,7
        call setbank
        ld hl,LOGO
        ld de,$50A0
        call draw_logo
        ld hl,LOGO
        ld de,$D0A0
        jp draw_logo
        INCLUDE "title.asm"
caption_colours:
        ld b,32
.loop:  ld (hl),$47
        set 7,h
        ld (hl),$47
        res 7,h
        inc l
        djnz .loop
        ld b,32
.lower: ld (hl),$45
        set 7,h
        ld (hl),$45
        res 7,h
        inc l
        djnz .lower
        ret
say:    ld a,7                          ; HL = 32 letters less the spaces at the end, 0
        call setbank
        push hl
        ld hl,$5AA0
        call caption_colours
        pop hl
        ld de,$50A0                     ; rows 21, 22
.c:     ld a,(hl)
        inc hl
        or a
        jr z,.fill
        call letter
        jr .c
.fill:  ld a,e
        cp $C0
        ret z
        ld a,' '
        call letter
        jr .fill
letter: push hl
        push de
        sub ' '
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ld bc,FONT
        add hl,bc
        ld b,8
.l:     ld a,b                          ; every line twice: 16 lines, 8 in each row
        cp 4
        jr nz,.up
        ld a,d
        sub 8
        ld d,a
        ld a,e
        add a,32
        ld e,a
.up:    ld a,(hl)
        inc hl
        call .put
        call .put
        djnz .l
        pop de
        inc e
        pop hl
        ret
.put:   ld (de),a
        set 7,d
        ld (de),a
        res 7,d
        inc d
        ret

captions:
        db 6,"            ONE SHIP",0
        db 50,0
        db SHOT2+8,"           ONE WAY IN",0
        db SHOT3-8,0
        db SHOT3+10,1                   ; title artwork
        db 255
txt_fire: db "           PRESS FIRE",0
txt_load: db "         LOADING  GAME",0

ticks:  db 0
late:   db 0
frames: db 0
scr_or: db $80
border: db 0
has_joy: db 0
speed:  db 120
pic:    db 0
bank:   db 0
ptr:    dw 0
next_cap: dw 0
LOGO:   INCBIN "../gen/logo.bin"
FONT:   INCBIN "../gen/font.bin"
        DISPLAY "opening code end ",/H,$
        ALIGN 256
TADR:   ds 512                          ; addresses of the tiles: low bytes, high bytes
TATTR:  ds 256
MAPBUF: ds FILM_ROWS*32
        ds 2
TILES:  ds 2560
start:  di
        ld sp,stack_top
        ld hl,$BE00                     ; IM 2 table
        ld de,$BE01
        ld bc,256
        ld (hl),$BD
        ldir
        ld a,$BE
        ld i,a
        im 2
        xor a
        out ($FE),a
        in a,($1F)                      ; idle Kempston reads 0, an absent one does not
        or a
        ld a,0
        jr nz,.nojoy
        dec a
.nojoy: ld (has_joy),a
        ld hl,TILES
        ld de,TADR
.adr:   ld a,l
        ld (de),a
        inc d
        ld a,h
        ld (de),a
        dec d
        ld bc,10
        add hl,bc
        inc e
        jr nz,.adr
        ld hl,$4000                     ; both screens start black, white letters below
        ld de,$4001
        ld bc,6143
        ld (hl),l
        ldir
        ld hl,$5800
        ld de,$5801
        ld bc,767
        ld (hl),$47
        ldir
        ld hl,$5800+22*32               ; two tones
        ld de,$5800+22*32+1
        ld bc,31
        ld (hl),$45
        ldir
        ld a,7
        call setbank
        ld hl,$4000
        ld de,$C000
        ld bc,6912
        ldir
        ei
        jp film
        DISPLAY "opening end ",/H,$
        ASSERT $ <= $BD00
        ORG $BD00
        ds 32
isr_stack:
        ds 32
tile_sp:
        ds $BB-64
stack_top:
        ORG $BDBD
        jp isr
        ORG $BE00
        ds 257
        ORG $4000
        INCBIN "../gen/film.scr"
        SLOT 3
        PAGE 0
        ORG $C000
        INCBIN "../gen/film0.bin"
        PAGE 1
        ORG $C000
        INCBIN "../gen/film1.bin"
        PAGE 3
        ORG $C000
        INCBIN "../gen/film3.bin"
        PAGE 4
        ORG $C000
        INCBIN "../gen/film4.bin"
        PAGE 6
        ORG $C000
        INCBIN "../gen/film6.bin"
        PAGE 0
        SAVESNA "../build/opening.sna",start
