; TRENCH RUN 128 - memory map, start-up, interrupt, input. How it works: docs/ARCHITECTURE.md
        DEVICE ZXSPECTRUM128
        INCLUDE "../gen/const.inc"
        DEFINE STREAM_PAGES
CACHE5 EQU $5B00
CACHE7 EQU TWINS+4096
STEP_T EQU 2                            ; frames per picture
        ORG $8000
        jp start
        INCLUDE "math.asm"
        INCLUDE "view.asm"
        INCLUDE "light.asm"
        INCLUDE "barrier.asm"
        INCLUDE "sprite.asm"
        INCLUDE "game.asm"
        INCLUDE "target.asm"
        INCLUDE "sky.asm"
        INCLUDE "hud.asm"
        INCLUDE "music.asm"
        INCLUDE "../gen/music.inc"
        INCLUDE "../gen/ptrs.inc"

        INCLUDE "frame.asm"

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
        ld hl,high_code
        ld de,full
        ld bc,wreck_end-full
        ldir
        ld hl,CACHE5
        ld de,CACHE5+1
        ld bc,VCOLS*CROWS-1
        ld (hl),255
        ldir
        ld hl,CACHE5
        ld de,CACHE7
        ld bc,VCOLS*CROWS
        ldir
        ld hl,$4000                     ; both screens start with the same frame
        ld de,$C000
        ld bc,6912
        ldir
        ei
        jp title
high_code:
        INCLUDE "wreck.asm"
        ds 768-($-MAPBUF)
        DISPLAY "tables end ",/H,$
TILES:  INCBIN "../gen/tiles.bin"
BIN2:   IF BIN2_SIZE
        INCBIN "../gen/bin2.bin"
        ENDIF
        DISPLAY "bank 2 end ",/H,$
        ASSERT $ <= $BD00
        ORG $BD00
        ds 32
isr_stack:
        ds $BB-32                       ; main stack
stack_top:
        ORG $BDBD
        jp isr
        ORG $BE00
        ds 257
RECIP:  INCBIN "../gen/recip.bin"        ; 65536/n, n < 100: low bytes, high bytes
txt_keys:   db "OPQA  FIRE SPACE",0
txt_over:   db "HULL LOST",0
txt_won:    db "CORE BREACHED",0
txt_miss:   db "VENT MISSED",0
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
        ORG $C000
        INCLUDE "boom.asm"
        DISPLAY "boom.asm end ",/H,$
        ASSERT $ <= $C000+BOOM_ROOM
        PAGE 6
        ORG $C000
        INCBIN "../gen/view6.bin"
        INCLUDE "instruments.asm"
LOGO:   INCBIN "../gen/logo.bin"
        DISPLAY "bank 6 end ",/H,$
        ASSERT $ > $C000
        PAGE 0
        ORG $C000
        INCBIN "../gen/view0.bin"
        INCLUDE "logic.asm"
        DISPLAY "bank 0 end ",/H,$
        ASSERT $ > $C000
        PAGE 7
        ORG $DB00
        INCBIN "../gen/bin7.bin"
        INCLUDE "../gen/level.inc"
FONT:   INCBIN "../gen/font0.bin"        ; text is drawn with bank 7 paged in
        DISPLAY "bank 7 end ",/H,$
        ASSERT $ > $DB00
        PAGE 0
        SAVESNA "../build/glasscut.sna",start
