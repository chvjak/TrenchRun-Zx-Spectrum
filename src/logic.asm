; Game logic that never draws: runs in bank 0, behind the light lists and barriers. Its variables are in bank 2 (game.asm).

update0:
        xor a
        ld (light_n),a
        ld hl,(pos)
        inc hl
        ld (pos),hl
        call advance
        call find_barrier
        call steer
        call camera
        call shoot
        call bolts
        call objects
        call shots
        call pass_barrier
        jp spawn

; signed speed (HL) eases towards A
ease:   sub (hl)
        sra a
        sra a
        jr nz,.s
        ld (hl),b                       ; close enough: exact
        ret
.s:     add a,(hl)
        ld (hl),a
        ret

TOP_V EQU 56                            ; 1/16 units per picture
steer:  ld a,(over)
        or a
        ld c,0
        jr nz,.k
        ld a,(keys)
        ld c,a
.k:     ld b,0
        bit KEY_L,c
        jr z,.r
        ld b,-TOP_V
.r:     bit KEY_R,c
        jr z,.x
        ld b,TOP_V
.x:     ld a,b
        ld hl,vx
        call ease
        ld b,0
        bit KEY_UP,c
        jr z,.d
        ld b,TOP_V
.d:     bit KEY_DN,c
        jr z,.y
        ld b,-TOP_V
.y:     ld a,b
        ld hl,vy
        call ease
        ld a,(vx)
        ld c,1                          ; blades bank into the turn
        cp 128
        jr nc,.neg
        cp 24
        jr c,.roll
        inc c
        jr .roll
.neg:   cp -23
        jr nc,.roll
        dec c
.roll:  ld hl,roll
        ld (hl),c
        ld a,(vx)
        call .v16
        ld de,(shipx)
        add hl,de
        ld bc,(-44&255)*256+44
        call .clamp
        ld a,24                         ; a narrow section here or just ahead squeezes the ship to the middle
        call section_at
        dec a
        jr z,.tight
        ld a,42
        call section_at
        dec a
        jr nz,.free
.tight: ld a,h
        ld bc,(-20&255)*256+20
        call clamp8
        cp h
        jr z,.free
        bit 7,h
        ld bc,-4*256
        jr z,.in
        ld bc,4*256
.in:    add hl,bc
.free:
        ld (shipx),hl
        ld a,(vy)
        call .v16
        ld de,(shipy)
        add hl,de
        ld bc,14*256+82
        call .clamp
        ld (shipy),hl
        ret
.v16:   ld l,a                          ; A/16 as 8.8
        rlca
        sbc a,a
        ld h,a
        DUP 4
        add hl,hl
        EDUP
        ret
.clamp: ld a,h                          ; H signed within B..C
        sub b
        jp m,.lo
        ld a,c
        sub h
        ret p
        ld h,c
        ld l,0
        ret
.lo:    ld h,b
        ld l,0
        ret

camera: ld a,(shipx+1)                  ; the window follows in whole cells, the ship glides over it
        ld h,a
        add a,54
        ld e,a
        push hl
        ld a,21
        call mul8
        ld a,h
        ld (panx),a
        add a,a
        add a,a
        add a,a
        neg
        add a,VPX
        ld (vpx),a
        pop hl
        ld l,0
        sra h
        rr l
        ld d,h
        ld e,l
        sra h
        rr l
        add hl,de
        ld a,h
        add a,128
        ld (ship_sx),a
        ld a,(shipy+1)
        ld b,a
        ld a,90
        sub b
        rrca
        rrca
        rrca
        rrca
        and 7
        ld (pany),a
        add a,a
        add a,a
        add a,a
        neg
        add a,VPY
        ld (vpy),a
        ld a,99
        sub b
        ld (ship_sy),a
        ret

spawn:  ld hl,gap                       ; a pod every 210 z steps or so, a little more often in later sectors
        ld a,(hl)
        sub ZSPEED
        ld (hl),a
        ret nc
        ld a,(sector)
        add a,a
        add a,a
        add a,a
        ld b,a
        call random
        and 63
        add a,190
        sub b
        ld (gap),a
        ld a,(over)
        or a
        ret nz
        ld a,(head)
        inc a
        and NOBJ-1
        ld (head),a
        call obj_at
        ld (ix+3),SPAWN_Z
        ld a,SPAWN_Z
        call section_at
        ld (ix+5),a
        call random
        and 15
        inc a
        ld (ix+4),a
.kind:  call random
        and 3
        jr z,.kind
        ld (ix+0),a
        cp T_FLOOR
        jr z,.floor
        ld b,a
        ld a,(ix+5)
        cp S_NARROW
        ld a,54
        jr nz,.x
        ld a,30
.x:     dec b
        jr nz,.xs
        neg
.xs:    ld (ix+1),a
        call random
        and 31
        add a,30
        ld (ix+2),a
        ret
.floor: call random
        and 31
        sub 16
        ld (ix+1),a
        ld (ix+2),13
        ret

; ---------------------------------------------------------------- pods' shots, 10 bytes: on, x 8.8, y 8.8, dx, dy, z
pod_fire:                               ; IX = pod: aim at where the ship is now
        ld iy,shot_tab
        ld de,10
        ld b,NSHOT
.f:     ld a,(iy+0)
        or a
        jr z,.go
        add iy,de
        djnz .f
        ret
.go:    ld (iy+0),1
        ld a,ZSPEED
        add a,3
        ld c,a
        ld a,(ix+3)
        ld (iy+9),a
        sub SHIP_Z
        ld b,0                          ; pictures until it arrives
.q:     inc b
        sub c
        jr nc,.q
        ld c,b
        ld a,(ix+1)
        ld (iy+2),a
        ld (iy+1),0
        ld b,a
        ld a,(shipx+1)
        sub b
        call .rate
        ld (iy+5),e
        ld (iy+6),d
        ld a,(ix+2)
        ld (iy+4),a
        ld (iy+3),0
        ld b,a
        ld a,(shipy+1)
        sub b
        call .rate
        ld (iy+7),e
        ld (iy+8),d
        ret
.rate:  push bc                         ; DE = A*256/C, signed
        or a
        jp m,.neg
        call div8
        pop bc
        ret
.neg:   neg
        call div8
        call negde
        pop bc
        ret

shots:  ld ix,shot_tab
        ld b,NSHOT
.l:     push bc
        ld a,(ix+0)
        or a
        jp z,.n
        ld l,(ix+1)
        ld h,(ix+2)
        ld e,(ix+5)
        ld d,(ix+6)
        add hl,de
        ld (ix+1),l
        ld (ix+2),h
        ld l,(ix+3)
        ld h,(ix+4)
        ld e,(ix+7)
        ld d,(ix+8)
        add hl,de
        ld (ix+3),l
        ld (ix+4),h
        ld a,ZSPEED
        add a,3
        ld b,a
        ld a,(ix+9)
        sub b
        ld (ix+9),a
        jr c,.end
        cp SHIP_Z
        jr nc,.glow
.end:   ld (ix+0),0
        ld a,(shipx+1)
        sub (ix+2)
        call absa
        cp 13
        jr nc,.n
        ld a,(shipy+1)
        sub (ix+4)
        call absa
        cp 10
        jr nc,.n
        ld a,1
        call damage
        jr .n
.glow:  cp 70
        jr nc,.n
        ld c,a
        ld d,(ix+2)
        ld e,(ix+4)
        ld a,L_AMBER
        call add_light
.n:     ld de,10
        add ix,de
        pop bc
        dec b
        jp nz,.l
        ret

find_barrier:                           ; the one in sight -> bar_b (1.. or 0), bar_k = distance in views (4 z steps each)
        ld hl,phase
        ld a,(way)
        rrca
        rrca
        and 7
        jr z,.next
        ld b,a
        ld a,BAR_HERE
        sub (hl)
        cp BAR_NEAR
        jp p,.set
.next:  ld a,(way+1)
        rrca
        rrca
        and 7
        ld b,a
        ld a,VIEWS+BAR_HERE
        sub (hl)
.set:   ld (bar_k),a
        ld a,b
        ld (bar_b),a
        ret

pass_barrier:                           ; called once per picture: is it beside the ship now?
        ld a,(bar_b)
        or a
        ret z
        ld a,(bar_k)
        cp BAR_NEAR
        ret nz
        ld a,(shipx+1)
        ld d,a
        ld a,(shipy+1)
        ld e,a
        call in_barrier
        ld a,2
        jp c,damage
        ld hl,(score)
        ld de,5
        add hl,de
        ld (score),hl
        ld (dirty),a
        ret

barrier_cells0:
        ld hl,bar_runs
        ld (hl),255
        ld (.run),hl
        ld a,(bar_b)
        or a
        ret z
        dec a                           ; list number = b*22 + k - near
        ld e,a
        ld a,BAR_VIEWS
        call mul8
        ld a,(bar_k)
        sub BAR_NEAR
        ld e,a
        ld d,0
        add hl,de
        add hl,hl
        ld de,PATCHES
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ld a,(pany)
        neg
        add a,(hl)
        inc hl
        ld c,a                          ; C = window row
.seg:   ld a,(hl)
        inc hl
        ld (.kind),a
        rlca
        jr nc,.same
        inc c
.same:  ld b,(hl)                       ; B = cells
        inc hl
        ld a,b
        or a
        jr z,.seg
        inc a
        ret z
   ld e,b                          ; next span
        ld d,0
        push hl
        add hl,de
        ex (sp),hl
        ld a,c
        cp CROWS
        jr nc,.skip
        ld a,(panx)
        ld e,a
.kind EQU $+1
        ld a,0
        and 63
        sub e
        jr nc,.left
        ld e,a                          ; cut on the left: E = -cells
        add a,b
        jr nc,.skip
        jr z,.skip
        ld b,a
        xor a
        sub e
        ld e,a
        ld d,0
        add hl,de
        xor a
.left:  cp 32
        jr nc,.skip
        ld d,a                          ; D = column
        add a,b
        sub 33
        jr c,.fit
        ld a,32
        sub d
        ld b,a
.fit:   ld a,(.kind)
        bit 6,a
        jr z,.plain
        push hl
.run EQU $+1
        ld hl,0
        ld (hl),c
        inc hl
        ld (hl),d
        inc hl
        ld (hl),b
        inc hl
        ld (hl),255
        ld (.run),hl
        pop hl
.plain: push bc
        ld a,c
        rrca
        rrca
        rrca
        ld e,a
        and $E0
        or d
        ld d,a
        ld a,e
        and 1
        add a,high MAPBUF
        ld e,d
        ld d,a
        ld c,b
        ld b,0
        ldir
        pop bc
.skip:  pop hl
        jr .seg

