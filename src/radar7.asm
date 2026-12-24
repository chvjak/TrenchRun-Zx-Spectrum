; helpers of radar.asm, in bank 7, which is always paged in while drawing
bright:                                 ; A = radar line -> carry if the beam is near. Keeps BC DE
        ld hl,beam
        sub (hl)
        add a,14
        cp 22
        ret

rad_attr:                               ; colour A for E cells from column D at line C, bright near the beam. Keeps BC D
        ld l,a
        ld a,c
        push hl
        call bright
        pop hl
        ld a,l
        jr nc,.d
        or $40
.d:     push af
        ld a,c
        call rad_line
        ld a,l
        add a,d
        ld l,a
        ld a,h
        and $80
        or $5A
        ld h,a
        pop af
        push de
.c:     ld (hl),a
        inc l
        dec e
        jr nz,.c
        pop de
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
radar.fade: db $FF,$FF,$77,$DD,$AA,$55,$88,$22,$88,$00,$20,$00
blip.bits: dw 0
sweep:  db 0
beam:   db 0
