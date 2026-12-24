; GLASSCUT 128 - memory map, start-up, interrupt, input. How it works: docs/ARCHITECTURE.md
        DEVICE ZXSPECTRUM128
        INCLUDE "../gen/const.inc"
TADR EQU $5B00
STEP_T EQU 3                            ; frames per picture
        ORG $8000
        jp start
        INCLUDE "math.asm"
        INCLUDE "view.asm"
        INCLUDE "light.asm"
        INCLUDE "barrier.asm"
        INCLUDE "sprite.asm"
        INCLUDE "game.asm"
        INCLUDE "hud.asm"
        INCLUDE "radar.asm"
        INCLUDE "music.asm"
        INCLUDE "../gen/music.inc"
        INCLUDE "../gen/ptrs.inc"

flip:                                   ; wait until the last picture was up for STEP_T frames, show the finished one, draw on the other
        ld hl,ticks
.w:     halt
        ld a,(hl)
        cp STEP_T
        jr c,.w
        ld (hl),0
        ld (late),a
        ld a,(scr_or)
        xor $80
        ld (scr_or),a
        ld a,$10                        ; now drawing on bank 7 -> bank 5 is on show
        jr nz,.s
        ld a,$18
.s:     ld (setbank.shown),a
        ld a,7
        call setbank
        ld hl,frames
        inc (hl)
        ret

isr:    ld (.hl),hl                     ; the return address may have landed on a tile, on the word that DE still holds: put it back
        pop hl
        ld (.pc),hl
        push de
        ld (.sp),sp
        ld sp,isr_stack
        push af
        push de
        push bc
        ld hl,ticks
        inc (hl)
        call music_tick
        ld a,(border)
        or a
        jr z,.x
        dec a
        ld (border),a
        and 2                           ; flash red when hit
.x:     out ($FE),a
        pop bc
        pop de
        pop af
.sp EQU $+1
        ld sp,0
        inc sp
        inc sp
.hl EQU $+1
        ld hl,0
        ei
.pc EQU $+1
        jp 0

KEY_L EQU 0
KEY_R EQU 1
KEY_UP EQU 2
KEY_DN EQU 3
KEY_FIRE EQU 4
KEYP    MACRO row,kbit,key
        ld b,row
        in a,(c)
        bit kbit,a
        jr nz,$+4
        set key,e
        ENDM
read_keys:                              ; O P Q A SPACE/M, cursor 5 6 7 8 0, Kempston -> keys
        ld e,0
        ld a,(has_joy)
        or a
        jr z,.kb
        in a,($1F)                      ; 000FUDLR
        ld d,a
        and $10
        ld e,a
        bit 0,d
        jr z,$+4
        set KEY_R,e
        bit 1,d
        jr z,$+4
        set KEY_L,e
        bit 2,d
        jr z,$+4
        set KEY_DN,e
        bit 3,d
        jr z,$+4
        set KEY_UP,e
.kb:    ld c,$FE
        KEYP $DF,1,KEY_L
        KEYP $DF,0,KEY_R
        KEYP $FB,0,KEY_UP
        KEYP $FD,0,KEY_DN
        KEYP $7F,0,KEY_FIRE
        KEYP $7F,2,KEY_FIRE
        KEYP $F7,4,KEY_L
        KEYP $EF,2,KEY_R
        KEYP $EF,3,KEY_UP
        KEYP $EF,4,KEY_DN
        KEYP $EF,0,KEY_FIRE
        ld a,e
        ld (keys),a
        ret

ticks:  db 0
late:   db 0                            ; frames the last picture took
frames: db 0
scr_or: db $80                          ; $80: drawing on bank 7, 0: on bank 5
border: db 0
keys:   db 0
has_joy: db 0
code_end:
        DISPLAY "code end ",/H,$
FONT:   INCBIN "../gen/font.bin"
        ALIGN 256
TABLES: INCBIN "../gen/tables.bin"
MAPBUF:                                 ; cells of the picture being drawn; start-up code before the first one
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
        ld a,$17                        ; bank 7 is the usual one: second screen + sprites
        ld bc,$7FFD
        out (c),a
        xor a
        out ($FE),a
        in a,($1F)                      ; idle Kempston reads 0, an absent one does not
        or a
        ld a,0
        jr nz,.nojoy
        dec a
.nojoy: ld (has_joy),a
        ld hl,TILES                     ; addresses of all tiles, in the old system variables: per library low bytes, high bytes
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
        inc d
        inc d
        ld a,d
        cp high TADR+4
        jr nz,.adr
        ld hl,$4000                     ; both screens start with the same frame
        ld de,$C000
        ld bc,6912
        ldir
        ei
        jp title
        ds 512-($-MAPBUF)
        DISPLAY "tables end ",/H,$
        ds 2                            ; every tile: 8 bytes, then 2 spare ones that guard the next
TILES:  INCBIN "../gen/tiles.bin"
BIN2:   INCBIN "../gen/bin2.bin"
        DISPLAY "bank 2 end ",/H,$
        ASSERT $ <= $BD00
        ORG $BD00
        ds 32
isr_stack:
        ds 32                           ; for calls while tiles are painted
tile_sp:
        ds $BB-64
stack_top:
        ORG $BDBD
        jp isr
        ORG $BE00
        ds 257
RECIP:  INCBIN "../gen/recip.bin"        ; 65536/n, n < 100: low bytes, high bytes
txt_keys:   db "O P Q A  FIRE SPACE",0
txt_over:   db "HULL LOST",0
txt_won:    db "CANYON CLEARED",0
        ASSERT $ <= $C000
        ORG $4000
        INCBIN "../gen/screen.bin"
        ORG $6000
        INCBIN "../gen/bin5.bin"
        SLOT 3
        PAGE 1
        ORG $C000
        INCBIN "../gen/view1.bin"
        PAGE 3
        ORG $C000
        INCBIN "../gen/view3.bin"
        PAGE 4
        ORG $C000
        INCBIN "../gen/view4.bin"
        PAGE 6
        ORG $C000
        INCBIN "../gen/view6.bin"
        PAGE 0
        ORG $C000
        INCBIN "../gen/view0.bin"
        PAGE 7
        ORG $DB00
        INCBIN "../gen/bin7.bin"
        INCLUDE "radar7.asm"
        DISPLAY "bank 7 end ",/H,$
        ASSERT $ > $DB00
        PAGE 0
        SAVESNA "../build/glasscut.sna",start
