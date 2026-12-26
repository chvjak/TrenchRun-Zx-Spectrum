; Page flip and the 50 Hz interrupt; shared by the game and the opening (which set STEP_T, frames per picture).

        IFDEF STREAM_PAGES
; While the previous page finishes scanning, start the next update and map
; copy. The interrupt will latch the completed page on the next retrace.
streaming: db 0
pending:   db 0
submit:
        ld hl,ticks
.wait:  ld a,(hl)
        cp STEP_T-1
        jr nc,.go
        halt
        jr .wait
.go:    ld a,(scr_or)
        xor $80
        ld (scr_or),a
        ld de,pending
        di
        ld a,(hl)
        ld (de),a
        ei
        inc a
        ld (late),a
        ld hl,frames
        inc (hl)
        ret
        ENDIF

flip:
        IFDEF STREAM_PAGES
        ld a,(streaming)
        or a
        jp nz,submit
        ENDIF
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

isr:    ld (.hl),hl                     ; the return address may have landed on sprite data, on the word that DE still holds: put it back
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
        IFDEF STREAM_PAGES
        ld a,(pending)
        or a
        jr z,.stay
        xor a
        ld (pending),a
        ld (hl),a
        ld a,(setbank.shown)
        xor 8
        ld (setbank.shown),a
        ld a,(setbank.bank)
        ld hl,setbank.shown
        or (hl)
        ld bc,$7FFD
        out (c),a
.stay:
        ENDIF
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
