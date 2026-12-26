#!/usr/bin/env python3
"""Record a short host-side AY preview from the opening and game snapshots.

This deliberately consumes only the emulator's live AY register image.  It is
not a music renderer: the register image is held for each 50 Hz frame and
expanded to audio with the AY's three square waves and noise generator.
"""
import argparse
import os
import sys
import subprocess
import wave
from array import array
import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
os.chdir(ROOT)
sys.path.insert(0, os.path.join(ROOT, "tools"))
sys.path.insert(0, os.path.join(ROOT, "tests"))

import zx
from shots import pilot


AY_CLOCK = 1_773_400.0
FRAME_RATE = 50
AMPLITUDE = (0.0, 0.0046, 0.0065, 0.0092, 0.0130, 0.0184, 0.0260,
             0.0368, 0.0520, 0.0735, 0.1040, 0.1470, 0.2075, 0.2930,
             0.4140, 0.5850)


class AYRecorder:
    def __init__(self, rate=44100):
        self.rate = rate
        self.samples_per_frame = rate // FRAME_RATE
        if self.samples_per_frame * FRAME_RATE != rate:
            raise ValueError("sample rate must be divisible by 50")
        self.tone_phase = [0.0, 0.0, 0.0]
        self.noise_phase = 0.0
        self.noise_lfsr = 0x1FFFF
        self.audio = array('f')
        self.dc = 0.0

    def frame(self, machine):
        r = bytes(machine.ay)
        periods = [r[0] | ((r[1] & 15) << 8), r[2] | ((r[3] & 15) << 8),
                   r[4] | ((r[5] & 15) << 8)]
        periods = [max(1, p) for p in periods]
        noise_period = max(1, r[6] & 31)
        mixer = r[7]
        volumes = [AMPLITUDE[r[8] & 15], AMPLITUDE[r[9] & 15],
                   AMPLITUDE[r[10] & 15]]
        tone_step = [AY_CLOCK / (16.0 * p * self.rate) for p in periods]
        noise_step = AY_CLOCK / (16.0 * noise_period * self.rate)
        for _ in range(self.samples_per_frame):
            self.noise_phase += noise_step
            while self.noise_phase >= 1.0:
                self.noise_phase -= 1.0
                bit = (self.noise_lfsr ^ (self.noise_lfsr >> 3)) & 1
                self.noise_lfsr = (self.noise_lfsr >> 1) | (bit << 16)
            mixed = 0.0
            for ch in range(3):
                self.tone_phase[ch] = (self.tone_phase[ch] + tone_step[ch]) % 1.0
                tone = mixer & (1 << ch) or self.tone_phase[ch] < 0.5
                noise = mixer & (1 << (ch + 3)) or self.noise_lfsr & 1
                if tone and noise:
                    mixed += volumes[ch]
            # AC coupling removes DC without adding steps at volume changes.
            self.dc += (mixed - self.dc) * (110 / self.rate)
            self.audio.append(mixed - self.dc)


def music_only():
    """One full title-screen music loop, with no combat or engine noise."""
    game = zx.ZX("build/glasscut.sna")
    rec = AYRecorder()
    game.until("music_tick")
    start = game.pk16("m_seq")
    game.until("music_tick")
    for _ in range(50 * 90):
        rec.frame(game)
        game.until("music_tick")
        if (game.pk16("m_seq") == start+3 and game.pk("m_row") == 0
                and game.pk("m_tempo") == game.sym["ROW_TICKS"]):
            save(rec, "dist/flight-theme.wav")
            return
    raise RuntimeError("Music loop did not return to the first row")


def record(args):
    rec = AYRecorder(args.rate)
    opening = zx.ZX("build/opening.sna")
    opening.run(args.opening_frames, each=rec.frame)

    game = zx.ZX("build/glasscut.sna")
    game.press("SPACE")
    game.until("play")
    game.press()
    def game_frame(machine):
        rec.frame(machine)
        pilot(machine)
    for _ in range(args.game_frames):
        game.run(1, each=game_frame)

    save(rec, args.output)


def save(rec, path):
    os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(rec.rate)
        pcm = np.asarray(rec.audio)
        pcm = pcm * (30000 / max(0.01, np.max(np.abs(pcm))))
        w.writeframes(pcm.astype('<i2').tobytes())
    print("wrote", path, "%.2f seconds" % (len(rec.audio) / rec.rate))


def movie():
    """Capture scanned video and AY registers on the very same 50 Hz ticks."""
    import capture
    rec = AYRecorder()
    enc = ['ffmpeg', '-v', 'error', '-y', '-f', 'rawvideo', '-pix_fmt', 'rgb24',
           '-s', '256x192', '-r', '50', '-i', '-', '-vf', 'scale=768:576:flags=neighbor',
           '-c:v', 'libx264', '-pix_fmt', 'yuv420p', '-crf', '15', 'build/flight.mp4']
    with subprocess.Popen(enc, stdin=subprocess.PIPE) as encoder:
        def tick(m):
            encoder.stdin.write(m.pic().tobytes())
            rec.frame(m)
        capture.run(tick)
    if encoder.returncode:
        raise subprocess.CalledProcessError(encoder.returncode, enc)
    save(rec, 'build/flight.wav')
    subprocess.run(['ffmpeg', '-v', 'error', '-y', '-i', 'build/flight.mp4', '-i',
                    'build/flight.wav', '-c:v', 'copy', '-c:a', 'aac', '-b:a', '128k',
                    '-movflags', '+faststart', 'dist/trench-run.mp4'], check=True)
    subprocess.run(['ffmpeg', '-v', 'error', '-y', '-i', 'dist/trench-run.mp4',
                    '-t', '28', '-c', 'copy', '-movflags', '+faststart',
                    'dist/approach.mp4'], check=True)


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--output", default="dist/audio-preview.wav")
    p.add_argument("--rate", type=int, default=44100)
    p.add_argument("--opening-frames", type=int, default=550)
    p.add_argument("--game-frames", type=int, default=700)
    p.add_argument("--video", action="store_true", help="record the full run and GIFs (requires ffmpeg)")
    p.add_argument("--music-only", action="store_true", help="record one flight theme loop from the title")
    args = p.parse_args()
    if args.video:
        movie()
    elif args.music_only:
        music_only()
    else:
        record(args)


if __name__ == "__main__":
    main()
