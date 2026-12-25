; Game rules. World: x -64..64 across, y 0 floor .. 96 rim, z in steps of 5 units. The ship flies at z = SHIP_Z.

NOBJ EQU 8                              ; ring of 8-byte objects in order of depth: type, x, y, z, timer, section
NFAR EQU 5
FAR_D EQU 123                           ; lines of the map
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
title:  ld a,1
        ld (demo),a
        call hud_all
        xor a
.l:     ld (.n),a                       ; high above the surface, a loop of CRUISE pictures
        call flip
        call read_keys
        and 1<<KEY_FIRE
        jr z,.w
        xor a                           ; off the name goes, the dive starts at the end of the loop
        ld (demo),a
.w:     call random
.n EQU $+1
        ld a,0
        call fly
        call no_radar
        call hud_step
        ld a,(.n)
        inc a
        and CRUISE-1
        jr nz,.l
        ld a,(demo)
        or a
        ld a,0
        jr nz,.l
        call new_game
        ld a,CRUISE                     ; roll over and down into the canyon; the next picture would be view 1
.d:     ld (.m),a
        call flip
.m EQU $+1
        ld a,0
        call fly
        ld a,(.m)
        cp CRUISE+16
        jr nc,.map
        xor a                           ; meanwhile the way ahead is made, 6 pictures at a time
        call setbank
        ld b,96/16
        call run_in
        ld a,7
        call setbank
.map:   ld a,(.m)
        cp WAY_IN-2
        call nc,radar                   ; the radar comes on, on both screens
        call hud_step
        ld a,(.m)
        inc a
        cp WAY_IN
        jr c,.d
        xor a
        ld (passed),a

play:   call say_sector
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
        ld hl,way
        ld b,WAY_N
.l:     ld (hl),S_WIDE
        inc hl
        djnz .l
        xor a
        ld (phase),a
        ld (vpair),a
        ld a,2
        ld (map_new),a
        ret

fly:                                    ; picture A of the way in: tools/canyon.py, way_in
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        ld de,WAYTAB+3
        add hl,de
        ld a,(hl)                       ; roll + height*4
        ld b,a
        and 3
        ld (roll),a
        ld a,b
        srl a
        srl a
        add a,FLY_Y
        ld (ship_sy),a
        ld a,VCOLS*4
        ld (ship_sx),a
        ld de,2*256+4                   ; its 20 x 19 cells are the middle of the canvas
        ld (panx),de
        dec hl
        dec hl
        dec hl
        call window.page
        xor a
        call window.copy
        call paint
        call attrs
        call ship_pos
        call draw_ship
        jp draw_text

step:   call update
        ld a,(full)
        or a
        jr nz,.blast
        call window
        call barrier_cells
        call paint
        call attrs
        call barrier_colour
        call lights
        call draw_all
.map:   call radar
        jp hud_step
.blast: call wreck
        jr .map

; ---------------------------------------------------------------- one picture of game time
update: xor a                           ; most of it lies in bank 0, src/logic.asm
        call setbank
        call update0
        ld a,7
        jp setbank

; ---------------------------------------------------------------- the way ahead: a queue of sections
WAY_N EQU 11                            ; the map shows 10 of them
bar_last: db 0,0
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

absa:    or a
        ret p
        neg
        ret

; ---------------------------------------------------------------- pods, blasts: + kind of section it stands in
SPAWN_Z EQU 156                         ; pods are on the radar before they are
VIEW_Z EQU 124                          ; in sight
next_sector:                            ; another section done
        ld a,(over)
        or a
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

damage: ld b,a
        ld a,(over)
        or a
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
        jp nz,wreck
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
.seen:  ld a,(ix+3)
        cp VIEW_Z
        ret nc
        ld a,(bar_b)                    ; nor behind a barrier that stands on the floor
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
.boom:  ld a,(ix+4)                     ; age 1..8 -> flash, fire, fire, embers, smoke; C = size*8
        srl a
        ld b,a
        rrca                            ; 32 bytes per picture; the three largest sizes share one
        rrca
        rrca
        ld e,a
        ld a,c
        sub 16
        jr nc,.big
        xor a
.big:   add a,e
        ld e,a
        ld d,0
        ld hl,T_BURST
        add hl,de
        ld a,b
        add a,low .hue
        ld e,a
        adc a,high .hue
        sub e
        ld d,a
        ld a,(de)
        jp draw_spr
.hue:   db $47,$46,$46,$42,$07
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

map_new: db 0                           ; pictures still to draw the map in full
seed:   dw $A55A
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
hull:   db HULL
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
far_tab:  ds NFAR*8
game_vars_end:
