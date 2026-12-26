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
        call far_pods
        ld hl,breach
        ld a,(lost)                     ; the burning ship or the reactor lights the trench
        or (hl)
        ret z
        ld a,(over)
        cp 8                            ; and goes up a second time
        ld a,2
        jp z,play_sfx
        ld a,(over)
        cp FULL_A                       ; then there is only fire to be seen
        ret nc
        ld a,(shipx+1)
        ld d,a
        ld a,(shipy+1)
        ld e,a
        ld c,SHIP_Z
        ld a,L_AMBER
        jp add_light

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
        ; Build lead during a held turn. Tap corrections hardly move the
        ; sight. Release bleeds off lead twice as quickly as it accumulated.
        ld hl,turn
        ld a,b
        or a
        jr z,.centre
        xor (hl)                        ; countersteering cancels the previous lead
        jp p,.held
        ld (hl),0
.held:  ld a,b
        or a
        ld a,(hl)
        jp m,.left
        cp TURN_MAX
        jr z,.pitch
        inc (hl)
        jr .pitch
.left:  cp -TURN_MAX
        jr z,.pitch
        dec (hl)
        jr .pitch
.centre:
        ld b,2
.relax: ld a,(hl)
        or a
        jr z,.pitch
        jp m,.negative
        dec (hl)
        jr .more
.negative:
        inc (hl)
.more:  djnz .relax
.pitch: ld b,0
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
        ld a,11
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
        ld a,h                          ; 17/16 px a unit
        sra a
        sra a
        sra a
        sra a
        add a,h
        add a,VCOLS*4
        ld (ship_sx),a
        ld a,(shipy+1)                  ; 14..82 -> 4..0
        neg
        add a,82
        ld e,a
        push de
        ld a,17
        call mul8
        pop de
        ld a,215
        push hl
        call mul8
        ld a,(pos)                      ; two-pixel heave, independent of aim and collisions
        and 31
        cp 16
        jr c,.rise
        xor 31
.rise:  add a,2
        srl a
        srl a
        add a,h
        add a,54
        ld (ship_sy),a
        pop hl
        ld a,h
        ld (pany),a
        add a,a
        add a,a
        add a,a
        neg
        add a,VPY
        ld (vpy),a
        ret

; Distant turrets use the same 8 bytes, with distance in pictures (4 z steps each)
far_pods:
        ld ix,far_tab
        ld b,NFAR
.l:     ld a,(ix+0)
        or a
        jr z,.n
        dec (ix+3)
        ld a,(ix+3)
        cp SPAWN_Z/4
        jr nz,.n
        push bc                         ; near enough: becomes an object
        push ix
        ld a,(head)
        inc a
        and NOBJ-1
        ld (head),a
        call obj_at
        ld (ix+7),0
        push ix
        pop de
        pop hl
        push hl
        ld bc,8
        ldir
        ld (ix+3),SPAWN_Z
        pop ix
        ld (ix+0),0
        pop bc
.n:     ld de,8
        add ix,de
        djnz .l

spawn:  ld hl,gap                       ; a turret every 175 z steps or so, a little more often in later sectors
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
        add a,163
        sub b
        ld (gap),a
        ld a,(over)
        or a
        ret nz
        ld a,(sector)                   ; leave the last approach clear for the vent
        cp SECTORS
        jr nz,.normal
        ld a,(passed)
        cp SECTOR_LEN-8
        ret nc
.normal:
        ld ix,far_tab
        ld de,8
        ld b,NFAR
.free:  ld a,(ix+0)
        or a
        jr z,.use
        add ix,de
        djnz .free
        ret
.use:   ld (ix+3),FAR_D
        ld a,(phase)
        add a,FAR_D
        rrca
        rrca
        rrca
        rrca
        and 15
        ld e,a
        ld hl,way
        add hl,de
        ld a,(hl)
        and 3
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
        ld a,L_GREEN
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
        ld (spans.run),hl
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
        jp spans

advance:
        ld hl,phase
        inc (hl)
        ld a,(hl)
        cp VIEWS
        ret c
        ld (hl),0
        ld hl,way+1
        ld de,way
        ld bc,WAY_N-1
        ldir
        ld a,(sector)                   ; build a straight, unobstructed final approach
        cp SECTORS
        jr nz,.roll
        ld a,(passed)
        cp SECTOR_LEN-WAY_N-4
        ld c,S_WIDE
        jr nc,.none
.roll:  dec de                          ; DE = the last but one: what may follow it?
        ld a,(de)
        ld (.last),a
        and 3
        ld b,a
        call random
        and 7
        dec b
        jr z,.narrow
        dec b
        jr z,.gallery
        cp 3                            ; wide -> wide, narrow, gallery
        ld c,S_WIDE
        jr c,.set
        cp 6
        ld c,S_NARROW
        jr c,.set
        ld c,S_GALLERY
        jr .set
.narrow:
        ld c,S_NARROW
        jr .may
.gallery:
        ld c,S_WIDE
.may:   cp 3                            ; else back to wide
        jr c,.set
        ld c,S_WIDE
.last EQU $+1
.set:   ld a,0                          ; a barrier only where the section before is of the same kind and has none
        cp c
        jr nz,.none
        cp S_GALLERY
        jr z,.none
        ld a,(sector)
        add a,4
        ld b,a
        call random
        and 15
        cp b
        jr nc,.none
        ld hl,bar_last                  ; never the same kind twice running
        bit 0,c
        jr z,.four
        inc hl                          ; narrow: 5, 6 in turn; wide: 1..4
        ld a,(hl)
        xor 1
        ld (hl),a
        add a,4
        jr .wide
.four:  call random
        and 1
        inc a
        ld hl,bar_last
        add a,(hl)
        ld (hl),a
        and 3
.wide:  inc a
        add a,a
        add a,a
        or c
        ld c,a
.none:  ld a,c
        ld (way+WAY_N-1),a
        call next_sector
        ld hl,(way)
        ld a,l
        and 3
        ld l,a
        ld a,h
        and 3
        ld h,a                     ; number of the pair of sections to show
        ld a,l
        add a,a
        add a,l
        add a,h
        ld e,a
        ld d,0
        ld hl,.pairs
        add hl,de
        ld a,(hl)
        ld (vpair),a
        ret
.pairs: db 0,1,2, 4,3,0, 5              ; WW WN WG, NW NN -, GW

; ---------------------------------------------------------------- player's lasers: 5 bytes: on, x, y, z, signed turn
shoot:  ld hl,cool
        ld a,(hl)
        or a
        jr z,.r
        dec (hl)
        ret
.r:     ld a,(over)
        or a
        ret nz
        ld a,(keys)
        bit KEY_FIRE,a
        ret z
        ld hl,bolt_tab
        ld de,5
        ld b,NBOLT
.f:     ld a,(hl)
        or a
        jr z,.go
        add hl,de
        djnz .f
        ret
.go:    ld (hl),1
        inc hl
        ld a,(shipx+1)
        ld (hl),a
        inc hl
        ld a,(shipy+1)
        ld (hl),a
        inc hl
        ld (hl),SHIP_Z
        inc hl
        ld a,(turn)                     ; keep the firing angle for this bolt
        ld (hl),a
        ld a,FIRE_GAP
        ld (cool),a
        ld a,1
        jp play_sfx

bolts:  ld ix,bolt_tab
        ld b,NBOLT
.l:     push bc
        ld a,(ix+0)
        or a
        jr z,.n
        dec a
        jr nz,.fly                      ; the first picture shows it at the muzzle
        ld (ix+0),2
        jr .lit
.fly:   ld a,(ix+3)
        cp AIM_Z
        jr nc,.straight
        ld a,(ix+1)
        add a,(ix+4)
        ld (ix+1),a
        ld a,(ix+3)
.straight:
        add a,BOLT_V
        ld (ix+3),a
        cp VIEW_Z
        jr c,.hit
.off:   ld (ix+0),0
        jr .n
.hit:   ld a,(bar_b)                    ; a barrier stops it
        or a
        jr z,.free
        ld a,(bar_k)
        add a,a
        add a,a
        ld c,a
        ld a,(ix+3)
        sub c
        cp BOLT_V+ZSPEED
        jr nc,.free
        ld d,(ix+1)
        ld e,(ix+2)
        call in_barrier
        jr c,.off
.free:  call bolt_hits
        jr c,.off
.lit:   ld a,(ix+3)
        cp 82
        jr nc,.n
        ld c,a
        ld d,(ix+1)
        ld e,(ix+2)
        ld a,L_RED
        call add_light
.n:     ld de,5
        add ix,de
        pop bc
        djnz .l
        ret

bolt_hits:                              ; IX = bolt -> carry if it hit a pod
        ld iy,obj_tab
        ld b,NOBJ
.l:     ld a,(iy+0)
        dec a
        cp VENT_ID
        jr nc,.n
        ld a,(ix+3)                     ; within -4..+22 behind the pod: more than one picture's approach
        sub (iy+3)
        add a,4
        cp 27
        jr nc,.n
        ld a,(ix+1)
        sub (iy+1)
        call absa
        cp 50                           ; twice the turret tolerance on each axis
        jr nc,.n
        ld a,(ix+2)
        sub (iy+2)
        call absa
        cp 40
        jr nc,.n
        ld a,(iy+0)
        cp VENT_ID
        jr nz,.hit
        ld a,(over)
        or a
        jr nz,.n
        ld a,(iy+3)                     ; the collar shields it until the last part of the dive
        cp 80
        jr nc,.n
        ld a,(ix+1)                     ; thread the central opening, low over the deck
        call absa
        cp 12
        jr nc,.n
        ld a,(ix+2)
        cp 26
        jr nc,.n
        ld a,1
        ld (breach),a
        ld a,SECTOR_LEN
        ld (passed),a
        ld hl,txt_won
        call finish
.hit:   ld (iy+0),T_BOOM
        ld (iy+4),0
        ld hl,(score)
        ld de,25
        add hl,de
        ld (score),hl
        ld hl,(kills)
        inc hl
        ld (kills),hl
        ld a,2
        ld (dirty),a
        call play_sfx
        scf
        ret
.n:     ld de,8
        add iy,de
        dec b
        jp nz,.l
        or a
        ret

objects:
        ld ix,obj_tab
        ld b,NOBJ
.l:     push bc
        ld a,(ix+0)
        or a
        jp z,.n
        ld c,a
        ld a,ZSPEED
        ld b,a
        ld a,(ix+3)
        sub b
        jr c,.gone
        ld (ix+3),a
        cp SHIP_Z-2
        jr nc,.live
.gone:  ld (ix+0),0
        jr .n
.live:  ld a,c
        cp T_BOOM
        jr z,.boom
        ld a,(ix+3)
        cp VIEW_Z
        jr nc,.n
        dec (ix+4)
        jr nz,.n
        ld a,(reload)
        ld (ix+4),a
        ld a,(ix+3)
        cp 56
        call nc,pod_fire
        jr .n
.boom:  inc (ix+4)
        ld a,(ix+4)
        cp 9
        jr nc,.gone
        cp 7
        jr nc,.n
        ld d,(ix+1)
        ld e,(ix+2)
        ld c,(ix+3)
        ld a,L_AMBER
        call add_light
.n:     ld de,8
        add ix,de
        pop bc
        dec b
        jp nz,.l
        ret

run_in:                                 ; a new canyon: fly B pictures without the ship; 96 fill the queue
.l:     push bc
        call advance
        call far_pods
        pop bc
        djnz .l
        xor a                           ; only count sections after the dive
        ld (passed),a
        ret

; ---------------------------------------------------------------- sectors, damage, a new game
next_sector:                            ; another section done
        ld a,(over)
        or a
        ret nz
        ld hl,passed
        inc (hl)
        ld a,(hl)
        ld b,a
        ld a,(sector)
        cp SECTORS
        ld a,b
        jr nz,.check
        cp SECTOR_LEN-6
        jr z,deploy_vent
        cp SECTOR_LEN-3
        jr nz,.check
        ld a,4                          ; warning beep before the targeting run
        call play_sfx
        ld hl,txt_attack
        jp show_msg
.check: cp SECTOR_LEN
        ret c
        ld a,(sector)
        cp SECTORS
        jr z,missed
        ld (hl),0
        ld hl,sector
        inc (hl)
        ld a,2
        ld (dirty),a
        ld hl,speed
        ld a,(hl)
        add a,30
        ld (hl),a
        ld hl,hull                      ; a little repair
        ld a,(hl)
        cp HULL
        jr nc,say_sector
        inc (hl)
        ld a,(hl)
        cp HULL
        jr nc,say_sector
        inc (hl)                         ; repair a whole segment
say_sector:
        ld a,(sector)
        add a,'0'
        ld (txt_sector.n),a
        ld a,(sector)                   ; pods reload faster
        add a,a
        add a,a
        neg
        add a,48
        ld (reload),a
        ld hl,txt_sector
        jp show_msg
; Enters 90 pictures ahead, reaches the ship just before the sector ends.
; The long reload prevents the vent from firing during its one pass.
deploy_vent:
        ld ix,far_tab
        ld de,8
        ld b,NFAR
.free:  ld a,(ix+0)
        or a
        jr z,.put
        add ix,de
        djnz .free
        ret
.put:   ld (ix+0),VENT_ID
        ld (ix+1),0
        ld (ix+2),14
        ld (ix+3),FAR_D
        ld (ix+4),255
        ld (ix+5),S_WIDE
        ret
missed:
        ld hl,txt_miss
        jp finish


play_sfx:                               ; keeps HL, B. Autofire must not cut off a hit.
        ld c,a
        ld a,(sfx)
        cp c
        jr c,.start
        ret nz
.start: push hl                         ; publish clip and offset in one instruction
        ld l,c
        ld h,0
        ld (sfx),hl
        pop hl
        ret

damage: ld b,a
        ld a,(over)
        or a
        ret nz
        ld a,8
        ld (border),a
        ld a,2
        ld (dirty),a
        ld a,3
        call play_sfx
        ld hl,hull
        ld a,(hl)
        sub b
        jr z,.dead
        jr c,.dead
        ld (hl),a
        ret
.dead:  ld (hl),0
        ld a,1
        ld (lost),a
        ld hl,txt_over
finish: ld a,1                          ; HL = text
        ld (over),a
        call show_msg
        ld a,255
        ld (msg_t),a
        ret

new_game:
        ld hl,game_vars
        ld de,game_vars+1
        ld bc,game_vars_end-game_vars-1
        ld (hl),0
        ldir
        ld a,HULL
        ld (hull),a
        ld a,48
        ld (shipy+1),a
        ld a,1
        ld (sector),a
        ld a,120
        ld (speed),a
        ld a,6
        ld (eng_vol),a
        ld a,30
        ld (gap),a
        ld hl,way
        ld b,WAY_N
.l:     ld (hl),S_WIDE
        inc hl
        djnz .l
        xor a
        ld (phase),a
        ld (vpair),a
        ret

div8:                                   ; DE = A*256/C, C < 100, through 1/C
        ld hl,RECIP
        ld b,0
        add hl,bc
        ld e,(hl)
        ld c,100
        add hl,bc
        push af
        push hl
        call mul8
        pop de
        pop af
        push hl
        ld h,d
        ld l,e
        ld e,(hl)
        call mul8
        pop de
        ld e,d
        ld d,0
        add hl,de
        ex de,hl
        ret

negde:  xor a
        sub e
        ld e,a
        sbc a,a
        sub d
        ld d,a
        ret
