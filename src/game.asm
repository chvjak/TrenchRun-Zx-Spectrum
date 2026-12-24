; Game rules. World: x -64..64 across, y 0 floor .. 96 rim, z in steps of 5 units. The ship flies at z = SHIP_Z.

NOBJ EQU 8                              ; ring of 8-byte objects in order of depth: type, x, y, z, timer, section
NSHOT EQU 4
NBOLT EQU 3
T_LEFT EQU 1                            ; pods 1..3
T_FLOOR EQU 3
T_BOOM EQU 4
SHIP_Z EQU 14
CAM_Y EQU 54                            ; the camera never moves: the window into the picture does
ZSPEED EQU 4                            ; a picture; VIEWS of them make a section
S_WIDE EQU 0
S_NARROW EQU 1
S_GALLERY EQU 2
HULL EQU 8
SECTORS EQU 4
SECTOR_LEN EQU 22                       ; sections per sector
FIRE_GAP EQU 5

; ---------------------------------------------------------------- flow
title:  call new_game
        ld a,1
        ld (demo),a
        call hud_all
.l:     call flip
        call read_keys
        ld (.k),a
        call random
        ld hl,frames                    ; the ship shows what it can do
        ld a,(hl)
        and 64
        ld a,1<<KEY_L
        jr z,.a
        ld a,1<<KEY_R
.a:     bit 5,(hl)
        jr z,.b
        or 1<<KEY_UP
        jr .c
.b:     or 1<<KEY_DN
.c:     bit 4,(hl)
        jr z,.d
        or 1<<KEY_FIRE
.d:     ld (keys),a
        call step
.k EQU $+1
        ld a,0
        bit KEY_FIRE,a
        jr z,.l

play:   call new_game
        call say_sector
        call hud_all
.l:     call flip
        call read_keys
        call step
        ld a,(over)
        or a
        jr z,.l
        inc a
        ld (over),a
        cp 78
        jr nz,.l
        jp title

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
        jp new_canyon

step:   call update
        call window
        call barrier_cells
        call paint
        call attrs
        call barrier_colour
        call lights
        call draw_all
        call radar
        jp hud_step

; ---------------------------------------------------------------- one picture of game time
update: xor a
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

; ---------------------------------------------------------------- the way ahead: a queue of sections
new_canyon:
        ld hl,way
        ld b,WAY_N
        ld a,S_WIDE
.l:     ld (hl),a
        inc hl
        djnz .l
        xor a
        ld (phase),a
        ld (vpair),a
        ret
WAY_N EQU 5
bar_last: db 0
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
        dec de                          ; DE = the last but one: what may follow it?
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
        call random                     ; never the same kind twice running
        and 1
        ld hl,bar_last
        inc a
        add a,(hl)
        ld (hl),a
        and 3
        bit 0,c
        jr z,.wide
        and 1                           ; narrow: 5, 6; wide: 1..4
        add a,4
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

section_at:                             ; A = z (up to 191) -> A = kind of section there. Keeps the rest
        push hl
        push de
        ld e,a
        ld a,(phase)
        add a,a
        add a,a
        add a,e
        ld e,0
        rl e                            ; bit 8 of the sum
        rlca
        rlca
        and 3
        bit 0,e
        jr z,.s
        add a,4
.s:     cp WAY_N
        jr c,.w
        ld a,WAY_N-1
.w:     ld e,a
        ld d,0
        ld hl,way
        add hl,de
        ld a,(hl)
        and 3
        pop de
        pop hl
        ret
way:    ds WAY_N

; ---------------------------------------------------------------- player's lasers: 5 bytes: on, x, y, z, light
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
        ld (hl),L_CYAN
        ld a,FIRE_GAP
        ld (cool),a
        ld a,1
        jp play_sfx

BOLT_V EQU 14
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
        add a,BOLT_V
        ld (ix+3),a
        cp SPAWN_Z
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
        ld a,(ix+4)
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
        cp T_FLOOR
        jr nc,.n
        ld a,(ix+3)                     ; within -4..+22 behind the pod: more than one picture's approach
        sub (iy+3)
        add a,4
        cp 27
        jr nc,.n
        ld a,(ix+1)
        sub (iy+1)
        call absa
        cp 25
        jr nc,.n
        ld a,(ix+2)
        sub (iy+2)
        call absa
        cp 20
        jr nc,.n
        ld (iy+0),T_BOOM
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
absa:    or a
        ret p
        neg
        ret

; ---------------------------------------------------------------- pods, blasts: + kind of section it stands in
SPAWN_Z EQU 124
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

next_sector:                            ; another section done
        ld a,(demo)
        ld hl,over
        or (hl)
        ret nz
        ld hl,passed
        inc (hl)
        ld a,(hl)
        cp SECTOR_LEN
        ret c
        ld (hl),0
        ld hl,sector
        ld a,(hl)
        cp SECTORS
        jr z,won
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
won:
        ld hl,txt_won
        jp finish

obj_at: add a,a                         ; A = number -> IX
        add a,a
        add a,a
        ld e,a
        ld d,0
        ld ix,obj_tab
        add ix,de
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

damage: ld b,a
        ld a,(demo)
        ld c,a
        ld a,(over)
        or c
        ret nz
        ld a,8
        ld (border),a
        ld a,2
        ld (dirty),a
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
        ld hl,(score)
        ld de,(best)
        or a
        sbc hl,de
        ret c
        ld hl,(score)
        ld (best),hl
        ret

random: ld hl,(seed)                    ; 16-bit xorshift -> A
        ld a,h
        rra
        ld a,l
        rra
        xor h
        ld h,a
        ld a,l
        rra
        ld a,h
        rra
        xor l
        ld l,a
        xor h
        ld h,a
        ld (seed),hl
        ret

; ---------------------------------------------------------------- draw, far to near
draw_all:
        ld a,(head)
        ld b,NOBJ
.o:     push bc
        push af
        call obj_at
        ld a,(ix+0)
        or a
        call nz,draw_obj
        pop af
        dec a
        and NOBJ-1
        pop bc
        djnz .o
        ld ix,shot_tab
        ld b,NSHOT
.s:     push bc
        ld a,(ix+0)
        or a
        jr z,.sn
        ld d,(ix+2)
        ld c,(ix+4)
        ld e,(ix+9)
        push de
        call place
        pop de
        ld l,e
        ld h,high SIZES                 ; pod size*8 + shot size
        ld a,(hl)
        and 7
        add a,a
        add a,a
        add a,a
        ld e,a
        ld d,0
        ld hl,T_ORB
        add hl,de
        ld a,$46
        call draw_spr
.sn:    ld de,10
        add ix,de
        pop bc
        djnz .s
        ld ix,bolt_tab
        ld b,NBOLT
.b:     push bc
        ld a,(ix+0)
        or a
        call nz,draw_bolt
        ld de,5
        add ix,de
        pop bc
        djnz .b
        ld a,(lost)
        or a
        jr nz,.wreck
        ld a,(over)
        or a
        jr nz,.nosight
        ld a,(shipx+1)                  ; sight: where the lasers go
        ld d,a
        ld a,(shipy+1)
        ld c,a
        ld e,70
        call place
        ld hl,T_SIGHT
        xor a
        call draw_spr
.nosight:
        call ship_pos
        call draw_ship
        jp draw_text
.wreck: ld a,(over)
        cp 14
        jp nc,draw_text
        srl a
        srl a
        cp 3
        jr c,.w
        ld a,2
.w:     call ship_pos
        ld c,8                          ; the largest of its size table
        call blast
        jp draw_text
ship_pos:
        ld hl,(ship_sx)
        ld h,0
        ld (sx),hl
        ld hl,(ship_sy)
        ld h,0
        ld (sy),hl
        ret

draw_obj:                               ; IX. Hidden while a narrow section lies in front of the wide one it stands in
        ld a,(ix+5)
        cp S_NARROW
        jr z,.seen
        ld a,(ix+3)
        ld c,a
.hid:   ld a,c                          ; look at every section on the way there
        sub 64
        jr c,.seen
        ld c,a
        call section_at
        cp S_NARROW
        ret z
        jr .hid
.seen:  ld a,(bar_b)                    ; nor behind a barrier that stands on the floor
        or a
        jr z,.clear
        ld a,(bar_k)
        add a,a
        add a,a
        cp (ix+3)
        jr nc,.clear
        ld d,(ix+1)
        ld e,(ix+2)
        call in_barrier
        ld a,e
        jr nc,.clear
        cp 52
        ret c
.clear: ld a,(ix+0)
        ld d,(ix+1)
        ld c,(ix+2)
        ld e,(ix+3)
        push af
        push de
        call place
        pop de
        pop af
        ld l,e
        ld h,high SIZES
        ld b,a
        ld a,(hl)
        and $38
        ld c,a
        ld a,b
        cp T_BOOM
        jr z,.boom
        dec a
        ld hl,T_POD
        call pick
        ld a,$47
        jp draw_spr
.boom:  ld a,(ix+4)
        dec a
        jr nz,.b
        inc a
.b:     dec a
        srl a
        cp 3
        jr c,blast
        ld a,2
blast:  ld hl,T_BURST                   ; A = stage 0..2, C = size*8
        call pick
        ld a,$46
        jp draw_spr
pick:   add a,a                         ; 64 bytes per kind, 8 per size
        add a,a
        add a,a
        add a,a
        add a,a
        add a,a
        add a,c
        ld e,a
        ld d,0
        add hl,de
        ret

play_sfx:                               ; keeps HL, B
        ld (sfx),a
        xor a
        ld (sfx_t),a
        ret

seed:   dw $A55A
best:   dw 250
speed:  db 120                          ; pitch of the engine
reload: db 40
game_vars:
shipx:  dw 0
shipy:  dw 0
vx:     db 0
vy:     db 0
roll:   db 0
ship_sx: dw 0
ship_sy: dw 0
pos:    dw 0
cool:   db 0
gap:    db 0
head:   db 0
passed: db 0
sector: db 0
hull:   db 0
over:   db 0
lost:   db 0
demo:   db 0
score:  dw 0
kills:  dw 0
dirty:  db 0
msg_t:  db 0
msg_ptr: dw 0
obj_tab:  ds NOBJ*8
shot_tab: ds NSHOT*10
bolt_tab: ds NBOLT*5
game_vars_end:
