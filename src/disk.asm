; Trench Run +3. Adapted from the Flashback ZX boot and uPD765 routines.
; The ROM enters at FE10 in all-RAM mode with page 3 at C000.
; Keep the loader in the gap between the screen and the game tiles.
        DEVICE ZXSPECTRUM128
LOADER_ADDR     EQU $5B00
LOADER_SECTOR   EQU 2
LOADER_SECTORS  EQU 2
PORT_7FFD       EQU $7FFD
PAGE_BASE_BITS  EQU $10
; ---------------------------------------------------------------- stage 1
        ORG $FE10
boot:   di
        ld bc,PORT_7FFD
        ld a,PAGE_BASE_BITS | 3         ; page 3 at $C000: this code
        out (c),a
        ld b,high PORT_1FFD
        ld a,P1FFD_MOTOR                ; normal paging: ROM, 5, 2, 3; the motor on
        out (c),a
.ready: ld hl,.sense                    ; SENSE DRIVE STATUS until it says ready
        ld e,2
        call .cmd_out
        call .byte_in
        and $20
        jr z,.ready
.again: ld hl,.cmd
        ld e,9
        call .cmd_out
        ld hl,LOADER_ADDR
        ld bc,FDC_MSR
.w2:    in a,(c)                        ; the bytes
        jp p,.w2
        and $20
        jr z,.res
        ld b,high FDC_DATA
        ini
        ld b,high FDC_MSR
        jr .w2
.res:   ld hl,$FF80                     ; the result, somewhere in page 3
        ld e,7
.in:    call .byte_in
        ld (hl),a
        inc hl
        dec e
        jr nz,.in
        ld a,($FF80)                    ; ST0: invalid, equipment check, not ready
        and $98
        jr nz,.again
        ld a,($FF81)                    ; ST1: nothing but End of Cylinder
        and $7F
        jr nz,.again
        jp LOADER_ADDR
; E bytes from HL on -> the controller
.cmd_out:
        ld bc,FDC_MSR
.w1:    in a,(c)
        add a,a                         ; RQM, and DIO clear
        jr nc,.w1
        ld a,(hl)
        inc hl
        ld b,high FDC_DATA
        out (c),a
        dec e
        jr nz,.cmd_out
        ret
; A <- the controller's next result byte
.byte_in:
        ld bc,FDC_MSR
.w3:    in a,(c)
        add a,a
        jr nc,.w3
        ld b,high FDC_DATA
        in a,(c)
        ret
.sense: db $04, 0
.cmd:   db $46, 0, 0, 0, LOADER_SECTOR, 2, LOADER_SECTOR + LOADER_SECTORS - 1, $2A, $FF
stage1_end:
        ASSERT stage1_end <= $10000

        SAVEBIN "../build/boot.bin",boot,stage1_end-boot
        ORG LOADER_ADDR
loader: di
        ld sp,$6000
        xor a
        out ($FE),a
        ld hl,$5800
        ld de,$5801
        ld bc,767
        ld (hl),a
        ldir
        ld ix,film_list
        call load
        ld hl,game
        ld ($8003),hl                   ; opening.chain, outside both screen pages
        jp launch

game:   di
        ld sp,$6000
        ld ix,game_list
        call load
launch: ld bc,PORT_1FFD
        ld a,P1FFD_STOP
        out (c),a
        ld b,high PORT_7FFD
        ld a,$10
        out (c),a
        jp $8000

load:   ld bc,PORT_1FFD
        ld a,P1FFD_MOTOR
        out (c),a
        call disk_init
.spin:  call disk_on
        jr c,.spin
        call disk_recal
.next:  ld a,(ix+0)
        or a
        ret z
        ld bc,PORT_7FFD
        out (c),a
        ; The FDC byte loop runs from uncontended page 2. Both programs
        ; initialise the IM2 table themselves, so it can be reused here.
        ld hl,transfer
        ld de,$BE00
        ld bc,transfer_end-transfer
        ldir
        ld d,(ix+1)
        ld e,0
        ld c,(ix+2)
        ld b,(ix+3)
        ld l,(ix+4)
        ld h,(ix+5)
        push hl
        call disk_read
        pop hl
        jr c,.error
        ld e,(ix+6)
        ld d,(ix+7)
        call unpack
        ld a,(ix+8)                     ; progress across the bottom row
        or a
        jr z,.advance
        ld e,a
        ld hl,$50E0
        ld b,32
.bar:   ld (hl),0
        ld a,e
        or a
        jr z,.dark
        ld (hl),$FF
        dec e
.dark:  inc hl
        djnz .bar
        ld hl,$5AE0
        ld de,$5AE1
        ld bc,31
        ld (hl),$45
        ldir
.advance:
        ld de,9
        add ix,de
        jr .next
.error: ld a,2
        out ($FE),a
        in a,($FE)
        and 1
        jr nz,.error
        xor a
        out ($FE),a
        jp .next

; LZ groups, most significant flag first. A sentinel follows the flags.
unpack: ld a,$80
.next:  add a,a
        jr nz,.token
        ld a,(hl)
        inc hl
        rla
.token: jr c,.match
        ldi
        jr .next
.match: ex af,af'
        ld c,(hl)
        inc hl
        ld a,(hl)
        inc hl
        and 15
        ld b,a
        or c
        ret z
        dec hl
        ld a,(hl)
        inc hl
        rrca
        rrca
        rrca
        rrca
        and 15
        add a,3
        cp 18
        jr c,.short
        add a,(hl)
        inc hl
        jr .copy
.short: or a
.copy:  push hl
        push af
        ld h,d
        ld l,e
        or a
        sbc hl,bc
        pop af
        ld c,a
        ld a,0
        adc a,0
        ld b,a
        ldir
        pop hl
        ex af,af'
        jr .next

        INCLUDE "fdc.asm"
        INCLUDE "../gen/disk.inc"
loader_end:
        DISPLAY "disk loader end ",/H,$
        ASSERT loader_end <= $5F00
        SAVEBIN "../build/loader.bin",loader,loader_end-loader
