; +3 drive A, polled non-DMA reads. Adapted from Flashback ZX.
FDC_MSR         EQU $2FFD
FDC_DATA        EQU $3FFD
PORT_1FFD       EQU $1FFD
P1FFD_MOTOR     EQU $0C             ; normal paging, ROM 3 (with $7FFD bit 4 set), motor on
P1FFD_STOP      EQU $04             ; the same, motor off
DISK_TRIES      EQU 6               ; per track; the head is recalibrated after the third failure
DISK_WAIT       EQU 20000           ; SENSE DRIVE STATUS asked this often for the drive to be ready: ~2 s
DISK_STEP_MS    EQU 12
DISK_SETTLE_MS  EQU 30              ; default head settle time in the +3 ROM
DISK_RECAL_STEPS EQU 77             ; maximum steps in one RECALIBRATE

; A -> the controller, once it asks for a byte (a result it still has for
; an earlier command is read and dropped first).  BC DE HL kept.
fdc_out:
        push bc
        push af
        ld bc,FDC_MSR
.wait:  in a,(c)
        add a,a                     ; RQM -> carry, DIO -> sign
        jr nc,.wait
        jp p,.put
        ld b,high FDC_DATA          ; it has a byte for us: take it and forget it
        in a,(c)
        ld b,high FDC_MSR
        jr .wait
.put:   pop af
        ld b,high FDC_DATA
        out (c),a
        pop bc
        ret

; A <- the controller's next result byte ($FF if it has none: it wants a
; command again).  BC DE HL kept.
fdc_in:
        push bc
        ld bc,FDC_MSR
.wait:  in a,(c)
        add a,a
        jr nc,.wait
        ld a,$FF
        jp p,.none
        ld b,high FDC_DATA
        in a,(c)
.none:  pop bc
        ret

; A = step budget. As in +3DOS, delay before SENSE INTERRUPT STATUS:
; the drive-busy bit can stay set until that command acknowledges the seek.
; A = ST0 on return ($20 = seek ended normally), dk_pcn = reported cylinder.
; BC DE HL kept.
fdc_seek_end:
        push bc
        ld b,a
        inc b                       ; one extra step period for controller completion
.step:  ld a,DISK_STEP_MS
        call .delay_ms
        djnz .step
        ld a,DISK_SETTLE_MS
        call .delay_ms
        pop bc
        ld a,$08
        call fdc_out
        call fdc_in                 ; ST0 ($80 if nothing was pending: then no PCN follows)
        push af
        call fdc_in
        ld (dk_pcn),a
        pop af
        and $F8                     ; the unit and head bits off
        ret

.delay_ms:
        ld c,$DC                    ; approximately 1 ms at the +3 CPU clock
.tick:  dec c
        jr nz,.tick
        dec a
        jr nz,.delay_ms
        ret

; SPECIFY, the motor, RECALIBRATE, SEEK and one READ DATA (see fdc.asm)

; SPECIFY: step rate 12 ms, head unload 480 ms, head load 4 ms, no DMA
; (doubled from the 8 MHz figures); the head's cylinder is not known yet
disk_init:
        ld a,$03
        call fdc_out
        ld a,((16 - DISK_STEP_MS / 2) << 4) | $0F
        call fdc_out
        ld a,$03
        call fdc_out
        ld a,$FF
        ld (dk_cyl),a
        ret

; the motor on, and wait for the drive to say it is ready (it is two
; revolutions after the motor starts).  Carry set if it is not in about
; two seconds (no disk).  AF BC HL changed.
disk_on:
        ld bc,PORT_1FFD
        ld a,P1FFD_MOTOR
        out (c),a
        ld hl,DISK_WAIT
.ask:   ld a,$04                    ; SENSE DRIVE STATUS, unit 0
        call fdc_out
        xor a
        call fdc_out
        call fdc_in                 ; ST3
        and $20                     ; ready
        ret nz
        dec hl
        ld a,h
        or l
        jr nz,.ask
        scf
        ret

; the head to track 0 (the controller gives up after 77 steps: an 80-track
; drive may need two).  AF changed.
disk_recal:
        ld a,$07
        call fdc_out
        xor a
        call fdc_out
        ld a,DISK_RECAL_STEPS
        call fdc_seek_end
        cp $20
        ld a,0
        jr z,.at
        dec a                       ; $FF: not known
.at:    ld (dk_cyl),a
        ret

; the head to cylinder D, unless it is there.  Carry set if it would not
; go.  AF changed.
disk_seek:
        ld a,(dk_cyl)
        cp d
        ret z
        ld a,$0F
        call fdc_out
        xor a
        call fdc_out
        ld a,d
        call fdc_out
        ld a,(dk_cyl)
        cp $FF
        jr nz,.known
        ld a,DISK_RECAL_STEPS       ; the previous cylinder is unknown
        jr .wait
.known: sub d
        jr nc,.wait
        neg
.wait:  call fdc_seek_end
        cp $20
        jr nz,.fail
        ld a,(dk_pcn)
        cp d
        jr nz,.fail
        ld (dk_cyl),a
        ret                         ; carry clear
.fail:  ld a,$FF
        ld (dk_cyl),a
        scf
        ret

; READ DATA: cylinder D, side E, sectors C .. (dk_eot) -> HL on (HL
; advanced past them).  Carry set if the result flags anything but End of
; Cylinder.  AF B changed.
read_run:
        ld a,$46                    ; READ DATA, MFM, one side, deleted sectors not skipped
        call fdc_out
        ld a,e
        add a,a
        add a,a                     ; the head select bit, unit 0
        call fdc_out
        ld a,d
        call fdc_out                ; C
        ld a,e
        call fdc_out                ; H
        ld a,c
        call fdc_out                ; R
        ld a,2
        call fdc_out                ; N: 512-byte sectors
        ld a,(dk_eot)
        call fdc_out                ; EOT
        ld a,$2A
        call fdc_out                ; GPL
        ld a,$FF
        call fdc_out                ; DTL
        push bc
        call disk_xfer
        pop bc
        push hl
        ld hl,dk_result             ; ST0 ST1 ST2 C H R N
        ld b,7
.res:   call fdc_in
        ld (hl),a
        inc hl
        djnz .res
        pop hl
        ld a,(dk_result)
        and $98                     ; ST0: invalid / ready changed, equipment check, not ready
        jr nz,.bad
        ld a,(dk_result+1)
        and $7F                     ; ST1: all but End of Cylinder
        jr nz,.bad
        ld a,(dk_result+2)
        and $7F                     ; ST2
        ret z
.bad:   scf
        ret

SECTORS_PER_TRACK EQU 9

; B sectors from cylinder D, side E, sector C on -> HL, across tracks (one side,
; 40 cylinders).  Carry set if a track would not read
; after DISK_TRIES goes.  AF BC DE HL changed.
disk_read:
.track: ld a,c
        add a,b
        dec a                       ; the last sector wanted ...
        cp SECTORS_PER_TRACK+1
        jr c,.eot
        ld a,SECTORS_PER_TRACK      ; ... on this track
.eot:   ld (dk_eot),a
        ld a,DISK_TRIES
        ld (dk_tries),a
.try:   push bc
        push hl
        call disk_seek
        call nc,read_run
        pop bc                      ; where this track's data started
        jr nc,.read
        ld h,b                      ; again, from there
        ld l,c
        pop bc
        ld a,(dk_tries)
        dec a
        scf
        ret z
        ld (dk_tries),a
        cp DISK_TRIES-3
        call z,disk_recal
        jr .try
.read:  pop bc
        ld a,(dk_eot)
        sub c
        inc a                       ; sectors read
        ld c,a
        ld a,b
        sub c
        ret z                       ; all of them (carry clear)
        ld b,a
        ld c,1
        inc d
        jr .track

; the execution phase of a READ DATA: every byte the controller offers ->
; (HL++), until it drops EXM (the result phase).  78 T-states a byte of the
; 113 the disk allows: uncontended memory and the interrupts off only.
; BC changed.
disk_xfer EQU $BE00
transfer:
        ld bc,FDC_MSR
.wait:  in a,(c)
        jp p,disk_xfer+.wait-transfer  ; absolute target after relocation
        and $20
        ret z                       ; EXM gone: the data is over
        ld b,high FDC_DATA
        ini
        ld b,high FDC_MSR
        jr .wait
transfer_end:

dk_cyl:    db $FF
dk_pcn:    db 0
dk_eot:    db 0
dk_tries:  db 0
dk_result: ds 7
