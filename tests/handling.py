#!/usr/bin/env python3
"""Exercise the controls, shot trajectory, turret edges and damage in the Z80 game."""
from viewport import start
from shots import sg


def flight():
    m = start()
    s = m.sym
    for tab, count in (('obj_tab','NOBJ'), ('far_tab','NFAR')):
        for k in range(s[count]):
            m.poke(s[tab] + 8*k, 0)
    for k in range(s['WAY_N']):
        m.poke(s['way'] + k, s['S_WIDE'])
    m.poke('gap', 255)
    return m


def steering():
    for key, other, sign in [('P', 'O', 1), ('O', 'P', -1)]:
        m = flight()
        s = m.sym
        limit = s['TURN_MAX']
        for k in range(1, limit+2):
            fire = k == limit+1
            m.press(key, *(['SPACE'] if fire else []))
            m.until('draw_sight')
            lead = sg(m.pk('turn'))
            assert lead == sign * min(k, limit)
            x = sg(m.pk(s['shipx']+1)) + lead*4
            pixels = abs(x)*m.pk(s['SCALE']+s['AIM_Z']) // 512
            assert m.pk16('sx') == m.pk('vpx') + sign*pixels
        # The bolt must preserve the angle after we let go of the controls.
        m.press()
        for k in range(1, 7):
            m.until('draw_sight')
            assert sg(m.pk('turn')) == sign * max(0, limit-k*2)
            assert sg(m.pk(s['bolt_tab']+1)) == x - lead * max(0,4-k)
        m.press(key)
        for _ in range(6):
            m.until('draw_sight')
        m.press(other)
        m.until('draw_sight')
        assert sg(m.pk('turn')) == -sign
    m = flight()
    y = []
    for _ in range(33):
        m.until('draw_sight')
        y.append(m.pk('ship_sy'))
        assert m.pk16('shipy') == 48*256
    assert y[0] == y[-1] and max(y)-min(y) == 4
    print('Sight projection, bolt travel, return, reversal and idle float match')


def combat():
    m = flight()
    s = m.sym
    for dx, dy in [(49,39), (-49,-39), (50,0), (-50,0), (0,40), (0,-40)]:
        m.until('bolts')
        for i,v in enumerate([2, dx, 40+dy, 56, 0]):
            m.poke(s['bolt_tab']+i, v)
        for i,v in enumerate([1, 0, 40, 70, 40]):
            m.poke(s['obj_tab']+i, v)
        m.until('objects')
        assert (m.pk('obj_tab') == s['T_BOOM']) == (abs(dx)<50 and abs(dy)<40)
        m.poke('obj_tab', 0)
        m.poke('bolt_tab', 0)
    assert m.pk16('kills') == 2
    for hit in range(1,17):
        m.until('shots')
        for i,v in enumerate([1, 0, 0, 0, 48, 0, 0, 0, 0, s['SHIP_Z']]):
            m.poke(s['shot_tab']+i, v)
        m.until('pass_barrier')
        assert m.pk('hull') == 16-hit
        assert m.pk('lost') == (hit == 16)
    print('Turret edge hits and near misses, 16 consecutive half-segment hits')


if __name__ == '__main__':
    steering()
    combat()
    print('PASS')
