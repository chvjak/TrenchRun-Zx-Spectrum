"""Original AY scores for the opening film and the trench run."""
N = {n: i for i, n in enumerate('C C# D D# E F F# G G# A A# B'.split())}


def music(P, D, ORDER):
    # Store only periods used in this score. Zero means let the envelope ring.
    def note(s):
        return int(s[-1]) * 12 + N[s[:-1]] - 11
    pitches = sorted({note(s) for bar in P.values() for s in bar.split() if s != '.'})
    table = {k: i+1 for i,k in enumerate(pitches)}
    periods = [round(1773400 / 16 / (440 * 2 ** ((k-46)/12))) for k in pitches]
    patterns = [[table[note(s)] if s != '.' else 0 for s in v.split()] for v in P.values()]
    patterns += [['.ksh'.index(s) for s in v] for v in D.values()]
    assert all(len(bar) == 16 for bar in patterns)
    names = list(P) + list(D)
    def numbers(row):
        return ','.join(map(str, row))
    out = ['M_PERIODS: dw ' + numbers(periods), 'M_PATTERNS:']
    out += ['        db ' + numbers(bar) for bar in patterns]
    out += ['M_ORDER:'] + ['        db ' + numbers(names.index(k) for k in bar.split()) for bar in ORDER]
    return '\n'.join(out) + '\n        db 255\n'


# One step = five 50 Hz interrupts. The eight bars follow the film's
# three shots. Leave room between the low notes for the engine pass.
DARK_OPENING = ({
    'approach': 'F#1 . . . . . C#2 . F#1 . . . . . . .',
    'shadow':   'D2 . . . . . A1 . D2 . . . C#2 . . .',
    'bank':     'B1 . . B1 . . F#2 . B1 . . . C#2 . . .',
    'deck':     'F#1 . . F#2 . . C#2 . F#1 . E2 . D2 . C#2 .',
    'orbit':    'C#3 . . . . . . . D3 . . . . . . .',
    'mass':     'A2 . . . . . . . F#3 . . . . . . .',
    'rim':      'E3 . . . . . . . D3 . . . C#3 . . .',
    'fall':     'G3 . . . F#3 . . . . . . . E3 . . .',
    'cut':      'C#3 . . . . . . . F#2 . . . . . . .',
}, {'space':'k...............', 'slow':'k.......s.......', 'build':'k..h..k.s.....k.'},
    ['approach orbit space', 'shadow mass space', 'bank rim slow',
     'shadow fall slow', 'approach orbit slow', 'bank rim build',
     'deck fall build', 'deck cut space'])

# Distant, nearly stationary upper line over an uneven double pulse.
# The pedal alternates with its fifth and the harmony moves underneath.
DARK_FLIGHT = ({
    'root': 'F#1 . . F#2 . . C#2 . F#1 . . F#2 . . A1 .',
    'd':    'D2 . . A1 . . D2 . D2 . . A1 . . C#2 .',
    'b':    'B1 . . F#2 . . B1 . B1 . . F#2 . . A1 .',
    'c':    'C#2 . . G#1 . . C#2 . C#2 . G#1 . D2 . C#2 .',
    'thin': 'F#1 . . . . . . . F#1 . . . C#2 . . .',
    'veil': 'C#3 . . . . . . . D3 . . . . . . .',
    'fall': 'C#3 . . . . . . . A2 . . . . . . .',
    'rise': 'B2 . . . . . E3 . . . . . F#3 . . .',
    'edge': 'G3 . . . . . . . F#3 . . . E3 . . .',
    'hold': 'F#3 . . . . . . . C#3 . . . . . . .',
    'low':  'A2 . . . . . . . . . . . . . . .',
    'turn': 'D3 . . . . . . . C#3 . . . G#2 . . .',
}, {'deep':'k.......s.....h.', 'push':'k..h..k.s..h..k.', 'air':'k...............'},
    ['root veil deep', 'root fall deep', 'd low deep', 'b rise push',
     'root hold deep', 'd edge push', 'b rise deep', 'c turn push',
     'thin low air', 'thin veil air', 'd fall deep', 'b rise deep',
     'root edge push', 'd hold deep', 'b rise push', 'c turn push'])

# March, 150 BPM. Four steps per beat, five interrupts per step.
# Each group of four words is one beat. The snare alternates accented
# strokes with quiet taps, leaving the downbeats for the bass drum.
MARCH_DRUMS = {
    'step': 'k.h.s.hhk.h.s.hh',
    'roll': 'k.ssh.hsk.hsshss',
    'half': 'k...h.hs..k.s.h.',
    'push': 'k.hss.h.k.ks.shs',
}

MARCH_BASS = {
    'cm': 'C2 . G2 .  C3 . G2 G2  C2 . G2 .  D#2 . G2 .',
    'ab': 'G#1 . D#2 .  G#2 . D#2 .  G#1 . G#2 .  D#2 . A#1 .',
    'fm': 'F2 . C3 .  F2 . C3 C3  F2 . G#2 .  C3 . G#2 .',
    'g':  'G1 . D2 .  G2 . D2 .  G1 . D2 G2  B2 . D3 .',
}
MARCH_THEME = {
    'call':    'D#4 . . G4  . . D4 .  C4 . . .  G3 . C4 .',
    'answer':  'F4 . . .  D#4 . C4 .  G#3 . . .  A#3 . C4 .',
    'charge':  'G#3 . C4 .  F4 . . .  F4 . D#4 .  C4 . G#3 .',
    'rally':   'B3 . . D4  . . F4 .  D4 . . .  G3 . B3 .',
    'summit':  'G4 . . .  . . D#4 .  C4 . D4 .  D#4 . . .',
    'reply':   'C4 . . .  G#3 . . .  D#4 . . C4  . . A#3 .',
    'lower':   'F3 . . .  C4 . G#3 .  F3 . . .  G3 . G#3 .',
    'lift':    'G3 . . .  B3 . D4 .  G4 . . .  F4 . D4 .',
}

# Eight bars last 12.8 s, through the final title hold. Introduce the
# melody in fragments, then resolve as the ship levels out.
MARCH_OPENING = ({
    **MARCH_BASS, **MARCH_THEME,
    'distant': 'C2 . . .  . . G2 .  C2 . . .  D#2 . G2 .',
    'signal':  'G3 . . .  . . D#4 .  D4 . . .  . . . .',
    'hold':    'C2 . . .  G2 . . .  C2 . . .  . . . .',
    'home':    'C4 . . .  . . G3 .  C4 . . .  . . . .',
}, {**MARCH_DRUMS, 'end': 'k.......s.......'},
    ['distant signal half', 'ab reply step', 'fm charge step', 'g rally roll',
     'cm call step', 'ab answer push', 'g lift roll', 'hold home end'])

MARCH_FLIGHT = ({**MARCH_BASS, **MARCH_THEME}, MARCH_DRUMS,
    ['cm call step', 'ab answer step', 'fm charge push', 'g rally roll',
     'cm summit step', 'ab reply push', 'fm charge step', 'g lift roll',
     'fm lower half', 'ab reply half', 'cm call step', 'g rally push',
     'ab answer step', 'fm lower push', 'ab reply step', 'g lift roll',
     'cm summit push', 'ab answer step', 'fm charge push', 'g rally roll'])

SCORES = {'march': (MARCH_FLIGHT, MARCH_OPENING), 'dark': (DARK_FLIGHT, DARK_OPENING)}
