; The end of the ship: pre-rendered pictures as large as the view (tools/boom.py). boom.asm, in the bank of the data, turns each row into
; attributes and pixels in MAPBUF, as the screen may lie in the same place. This code lives at $5F00 above the first background cache.
        DISP $5F00
full:   db 0                            ; not 0: the next picture hides the canyon, which need not be drawn
wreck:  ld a,BOOM_BANK
        call setbank
        call boom_pick
        jr nc,.end
.top EQU $+1
        ld a,0
.rows EQU $+1
        ld b,0
.row:   push bc
        push af
        ld iyh,a
        ld a,BOOM_BANK
        call setbank
        call boom_row
        ld a,7
        call setbank
        call .cells
        pop af
        inc a
        pop bc
        djnz .row
.end:   ld a,7
        call setbank
        ld a,(over)                     ; no text over the fire
        cp FULL_A+FULL_N
        ret c
        jp draw_text
.cells: ld a,iyh
        call attr_addr
.col EQU $+1
        ld bc,0
        add hl,bc
        push hl
        pop ix
        ld a,iyh
        call row_addr
        add hl,bc
.w EQU $+2
        ld iyl,0
        ld (.sp),sp
        ld sp,MAPBUF+2                  ; words are read into DE: an interrupt puts that one back, see isr
.cell:  pop de                          ; E = attribute, +128 if the canyon shows through; D = first pixels
        ld a,e
        or a
        jr z,.none
        jp m,.thin
        ld (ix+0),a
        ld (hl),d
        inc h
        DUP 3
        pop de
        ld (hl),e
        inc h
        ld (hl),d
        inc h
        EDUP
        pop de
        dec sp
        ld (hl),e
        ld a,h
        sub 7
        ld h,a
.next:  inc l
        inc ix
        dec iyl
        jp nz,.cell
.sp EQU $+1
        ld sp,0
        ret
.thin:  dec sp
        and 127                         ; 0: a spark, the rock keeps its colour
        jr z,.keep
        ld (ix+0),a
.keep:  DUP 8
        pop de
        ld a,(hl)
        and e
        or d
        ld (hl),a
        inc h
        EDUP
        ld a,h
        sub 8
        ld h,a
        jr .next
.none:  dec sp
        jr .next
txt_fire:   db "PRESS FIRE",0
txt_sector: db "SECTOR "
.n:         db "1",0
txt_attack: db "DIVE AND HIT VENT",0
        DISPLAY "wreck end ",/H,$
        ASSERT $ <= $6000
wreck_end:
        ENT
