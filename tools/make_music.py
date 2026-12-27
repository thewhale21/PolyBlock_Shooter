"""Writes the music in sounds/. Every note is worked out here; nothing is sampled or borrowed.
Run with: python tools/make_music.py (needs numpy and scipy)."""
import os

import numpy as np

import make_sounds as base

RATE = base.RATE
rng = np.random.default_rng(11)
NOTES = {n: i for i, n in enumerate(["C", "Db", "D", "Eb", "E", "F", "Gb", "G", "Ab", "A", "Bb", "B"])}


def hz(name):
    return 440.0 * 2 ** ((NOTES[name[:-1]] + 12 * (int(name[-1]) + 1) - 69) / 12)


class Track:
    """A loop: anything that rings past the end carries on at the start."""

    def __init__(self, seconds):
        self.x = np.zeros(int(seconds * RATE))

    def add(self, at, sound, level):
        where = (int(at * RATE) + np.arange(len(sound))) % len(self.x)
        np.add.at(self.x, where, sound * level)


def pad(freq, seconds, bright=900):
    s = base.t(seconds + 1.6)
    x = sum(np.sin(2 * np.pi * freq * d * s * k + p) / k ** 1.5 for d, p in [(1, 0), (1.004, 1), (0.996, 2)] for k in range(1, 6))
    shape = np.clip(s / 1.1, 0, 1) * np.clip((seconds + 1.6 - s) / 1.6, 0, 1)
    return base.band(x, None, bright) * shape ** 1.5


def pluck(freq, seconds=2.6):
    """Something like a soft piano."""
    s = base.t(seconds)
    x = sum(np.sin(2 * np.pi * freq * k * np.sqrt(1 + 0.0004 * k * k) * s) * np.exp(-s * (1.2 + 0.9 * k)) / k ** 1.3 for k in range(1, 8))
    return x * np.clip(s / 0.004, 0, 1) * np.clip((seconds - s) / 0.3, 0, 1)


def bow(freq, seconds):
    """A short, rough low string."""
    s = base.t(seconds)
    x = sum(np.sin(2 * np.pi * freq * k * s) / k for k in range(1, 12)) + 0.15 * base.noise(seconds)
    return base.band(x, 60, 1400) * np.clip(s / 0.02, 0, 1) * np.exp(-s * 5.5)


def drum(freq, seconds=0.6, hard=0.3):
    s = base.t(seconds)
    f = freq * (1 + 1.4 * np.exp(-s * 40))
    return np.sin(2 * np.pi * np.cumsum(f) / RATE) * np.exp(-s * 8) + hard * base.band(base.noise(seconds), 200, 2500) * np.exp(-s * 45)


def hall(x, level=0.35):
    """A long, dark echo that wraps round the end of the loop."""
    s = base.t(2.4)
    tail = base.band(rng.standard_normal(len(s)), 150, 2600) * np.exp(-s * 2.4)
    tail = np.concatenate([tail, np.zeros(max(0, len(x) - len(tail)))])[: len(x)]
    wet = np.fft.irfft(np.fft.rfft(x) * np.fft.rfft(tail), len(x))
    return x + base.norm(wet) * level * np.max(np.abs(x))


def menu():
    bar = 4.0
    chords = [("D2", "A3", "D4", "F4"), ("Bb1", "Bb3", "D4", "F4"), ("F2", "A3", "C4", "F4"), ("C2", "G3", "C4", "E4"),
              ("D2", "A3", "D4", "F4"), ("G2", "Bb3", "D4", "G4"), ("Bb1", "Bb3", "D4", "F4"), ("A1", "A3", "Db4", "E4")]
    tune = [(0, "A4"), (1.5, "D5"), (2, "C5"), (3, "A4"), (4, "Bb4"), (6, "F4"), (8, "A4"), (9.5, "C5"), (10, "F5"), (11, "E5"), (12, "C5"), (14, "G4"),
            (16, "A4"), (17.5, "D5"), (18, "F5"), (19, "E5"), (20, "D5"), (22, "Bb4"), (24, "D5"), (25.5, "C5"), (26, "Bb4"), (28, "A4"), (30, "Db5")]
    k = Track(bar * len(chords))
    for i, c in enumerate(chords):
        for j, n in enumerate(c):
            k.add(i * bar, pad(hz(n), bar, 420 if j == 0 else 1000), 0.32 if j == 0 else 0.13)
        k.add(i * bar, drum(46, 1.4, 0.02), 0.25)
    for at, n in tune:
        k.add(at, pluck(hz(n)), 0.42)
    return hall(k.x, 0.5)


def sneak():
    k = Track(32.0)
    for i in range(4):
        k.add(i * 8.0, pad(hz(["D2", "D2", "Eb2", "D2"][i]), 8.0, 300), 0.42)
        k.add(i * 8.0 + 2.0, pad(hz(["A3", "Bb3", "Bb3", "Ab3"][i]), 5.0, 700), 0.07)
    for i in range(16):
        k.add(i * 2.0, drum(48, 0.5, 0.02), 0.34)
        k.add(i * 2.0 + 0.32, drum(44, 0.5, 0.02), 0.22)
    for at, n in [(3, "D5"), (4.5, "Eb5"), (11, "A4"), (13.5, "Bb4"), (19, "D5"), (20.5, "Db5"), (27, "A4"), (29, "Ab4")]:
        k.add(at, pluck(hz(n), 3.5), 0.16)
    return hall(k.x, 0.6)


def alarm():
    beat = 60.0 / 126.0
    k = Track(beat * 32)
    line = ["D2", "D2", "F2", "D2", "G2", "D2", "Ab2", "G2"]
    for i in range(64):
        root = line[i % 8] if i < 32 else line[(i + 3) % 8]
        k.add(i * beat / 2, bow(hz(root), 0.34), 0.30 if i % 4 else 0.42)
    for i in range(32):
        if i % 4 == 0 or i % 8 == 6:
            k.add(i * beat, drum(54, 0.6, 0.3), 0.75)
        if i % 4 == 2:
            k.add(i * beat, drum(96, 0.4, 0.9), 0.45)
        k.add((i + 0.5) * beat, drum(210, 0.12, 0.8), 0.10)
    for i, n in enumerate(["D4", "F4", "Eb4", "Db4"]):
        k.add(i * beat * 8, pad(hz(n), beat * 8, 1500), 0.10)
        k.add(i * beat * 8, pad(hz(n[:-1] + "3"), beat * 8, 1100), 0.10)
    return hall(k.x, 0.25)


def ending(notes, low, step):
    x = Track(9.0)
    for i, n in enumerate(notes):
        x.add(i * step, pluck(hz(n), 3.5), 0.5)
        x.add(i * step, pad(hz(n), 1.6, 1200), 0.10)
    x.add(len(notes) * step - step, pad(hz(low), 4.0, 600), 0.4)
    x.add(0, drum(50, 1.0, 0.1), 0.6)
    return hall(x.x, 0.4)


if __name__ == "__main__":
    base.save("music_menu", menu(), 0.62, 0)
    base.save("music_sneak", sneak(), 0.6, 0)
    base.save("music_alarm", alarm(), 0.72, 0)
    base.save("music_win", ending(["D4", "F4", "A4", "D5"], "D2", 0.55), 0.7, 0.5)
    base.save("music_lose", ending(["A4", "F4", "Db4", "D4"], "D2", 0.75), 0.6, 0.5)
