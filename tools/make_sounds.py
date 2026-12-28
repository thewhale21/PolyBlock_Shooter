"""Builds every sound in sounds/ from scratch with numpy and scipy. Not needed to play; run it only to change a sound:
    python tools/make_sounds.py
"""
import os
import wave
import numpy as np
from scipy.signal import butter, sosfilt, fftconvolve

RATE = 32000
OUT = os.path.join(os.path.dirname(__file__), "..", "sounds")
rng = np.random.default_rng(7)


def t(seconds):
    return np.arange(int(seconds * RATE)) / RATE


def noise(seconds):
    return rng.standard_normal(int(seconds * RATE))


def band(x, low=None, high=None, order=2):
    if low and high:
        sos = butter(order, [low, high], "band", fs=RATE, output="sos")
    elif low:
        sos = butter(order, low, "high", fs=RATE, output="sos")
    else:
        sos = butter(order, high, "low", fs=RATE, output="sos")
    return sosfilt(sos, x)


def decay(seconds, rate, attack=0.0005):
    s = t(seconds)
    return np.minimum(1.0, s / attack) * np.exp(-s * rate)


def sweep(seconds, start, end, speed):
    s = t(seconds)
    f = end + (start - end) * np.exp(-s * speed)
    return np.sin(2 * np.pi * np.cumsum(f) / RATE)


def mix(length, *layers):
    out = np.zeros(int(length * RATE))
    for at, level, x in layers:
        i = int(at * RATE)
        n = min(len(x), len(out) - i)
        if n > 0:
            out[i:i + n] += x[:n] * level
    return out


def norm(x):
    return x / (np.max(np.abs(x)) + 1e-9)


def room(x, seconds, level, dark=2500):
    """A smooth outdoor tail: noise that fades and dulls."""
    n = noise(seconds) * np.exp(-t(seconds) * (5.0 / seconds))
    tail = fftconvolve(x, band(n, 120, dark))[:len(x) + len(n)]
    out = np.zeros(len(tail))
    out[:len(x)] = x
    return out + norm(tail) * level


def save(name, x, peak=0.9, fade=0.01):
    x = np.tanh(norm(x) * 1.25)
    x = norm(x) * peak
    if fade > 0:
        n = int(fade * RATE)
        x[-n:] *= np.linspace(1, 0, n)
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes((x * 32000).astype("<i2").tobytes())


def loop(name, x, peak=0.7, seam=0.25):
    """Cross-fades the end into the start so that it repeats without a click."""
    n = int(seam * RATE)
    k = np.linspace(0, 1, n)
    body = x[:-n].copy()
    body[:n] = body[:n] * np.sqrt(k) + x[-n:] * np.sqrt(1 - k)
    save(name, body, peak, 0)


# --- Weapons -----------------------------------------------------------------------

def gun(length, crack, crack_rate, body, body_rate, thump, thump_rate, mech, tail, dark):
    s = length
    x = mix(s,
            (0, 1.0, band(noise(s), crack, None) * decay(s, crack_rate)),
            (0, 0.9, band(noise(s), body, body * 4) * decay(s, body_rate) * 2.0),
            (0, 1.1, sweep(s, thump * 3.2, thump, 38) * decay(s, thump_rate)))
    click = band(noise(0.03), 1800, 6500) * decay(0.03, 170)
    x = np.tanh(x * 1.8)
    x = mix(s, (0, 1.0, x), (0.035, mech, click), (0.062, mech * 0.7, click))
    return room(x, tail, 0.42, dark)


def weapons():
    save("shot_ar", gun(0.30, 2300, 62, 420, 34, 92, 30, 0.22, 0.75, 2600))
    save("shot_smg", gun(0.22, 2900, 85, 620, 50, 130, 44, 0.26, 0.45, 3000))
    save("shot_lmg", gun(0.32, 1900, 55, 360, 28, 80, 26, 0.24, 0.85, 2300))
    save("shot_hmg", gun(0.42, 1500, 40, 260, 20, 62, 18, 0.22, 1.15, 1900))
    save("shot_shotgun", gun(0.45, 1300, 34, 240, 18, 66, 17, 0.0, 1.1, 2000))
    save("shot_sniper", gun(0.50, 1700, 30, 280, 16, 58, 14, 0.0, 1.8, 2200))
    save("shot_pistol", gun(0.20, 2600, 78, 560, 48, 140, 42, 0.18, 0.40, 2900))
    s = 0.9
    whoosh = band(noise(s), 500, 3800) * decay(s, 4.5, 0.03)
    save("shot_launcher", room(mix(s, (0, 1.0, whoosh), (0, 1.0, sweep(s, 190, 50, 24) * decay(s, 14))), 0.9, 0.3))
    save("shot_cannon", gun(0.42, 1100, 32, 210, 17, 55, 15, 0.30, 1.1, 1700))
    s = 0.9
    tank = mix(s, (0, 1.0, np.tanh(3 * sweep(s, 210, 34, 22) * decay(s, 6.5))), (0, 0.9, band(noise(s), 90, 1300) * decay(s, 9) * 2), (0, 0.6, band(noise(s), 2200) * decay(s, 45)))
    save("shot_tank", room(tank, 2.2, 0.45, 1100))
    # What a rifle sounds like from across the valley.
    s = 0.35
    save("shot_far", room(band(noise(s), 160, 900) * decay(s, 26, 0.004), 1.5, 0.75, 800))


def blasts():
    s = 1.6
    boom = mix(s, (0, 1.2, np.tanh(3 * sweep(s, 150, 27, 14) * decay(s, 3.6))), (0, 1.1, band(noise(s), 60, 900) * decay(s, 5.2) * 2), (0, 0.8, band(noise(s), 1800) * decay(s, 26)))
    debris = np.zeros(int(1.4 * RATE))
    for _ in range(38):
        i = int(rng.uniform(0.25, 1.2) * RATE)
        bit = band(noise(0.04), 700, 4200) * decay(0.04, 130) * rng.uniform(0.05, 0.22)
        debris[i:i + len(bit)] += bit[:max(0, len(debris) - i)]
    save("explosion", room(mix(1.9, (0, 1.0, norm(boom)), (0.1, 0.8, debris)), 2.4, 0.5, 900))
    s = 0.8
    small = mix(s, (0, 1.0, np.tanh(3 * sweep(s, 210, 46, 26) * decay(s, 8))), (0, 1.0, band(noise(s), 130, 2000) * decay(s, 12) * 2), (0, 0.6, band(noise(s), 2500) * decay(s, 42)))
    save("explosion_small", room(small, 1.1, 0.4, 1500))
    s = 1.2
    save("explosion_far", room(band(noise(s), 28, 170) * decay(s, 4, 0.03), 2.8, 0.8, 260))
    s = 3.2
    grind = band(noise(s), 40, 420) * np.minimum(1, t(s) * 6) * np.exp(-t(s) * 1.1) * 2
    rubble = np.zeros(int(s * RATE))
    for _ in range(150):
        i = int(min(rng.exponential(0.7), 2.9) * RATE)
        bit = band(noise(0.09), 180, 2400) * decay(0.09, 60) * rng.uniform(0.2, 0.9)
        rubble[i:i + len(bit)] += bit[:max(0, len(rubble) - i)]
    save("collapse", mix(s, (0, 1.0, norm(grind)), (0, 0.8, rubble)), fade=0.4)
    s = 5.0
    roll = band(noise(s), 26, 190) * 2
    swell = sum(a * np.exp(-((t(s) - c) / w) ** 2) for a, c, w in [(1.0, 0.25, 0.2), (0.7, 0.95, 0.35), (0.55, 1.9, 0.5), (0.3, 3.1, 0.7)])
    save("thunder", roll * swell + 0.25 * band(noise(s), 300, 1800) * np.exp(-((t(s) - 0.2) / 0.12) ** 2), fade=0.5)


# --- Near things ------------------------------------------------------------------

def metal(freqs, seconds, rate):
    return sum(np.sin(2 * np.pi * f * t(seconds) + rng.uniform(0, 6)) * decay(seconds, rate * (0.7 + 0.3 * i)) for i, f in enumerate(freqs)) / len(freqs)


def steps():
    """Boots on earth: the weight of the heel, the give of the ground, then the sole rolling over grit. Hardly anything high up."""
    own = np.random.default_rng(41)
    hiss = lambda seconds: own.standard_normal(int(seconds * RATE))
    for i in range(4):
        s = 0.30
        deep = 78 + 7 * own.uniform(-1, 1)
        heel = sweep(0.13, deep * 1.7, deep, 38) * decay(0.13, 30, 0.004)
        give = norm(band(hiss(0.16), 110, 420, 2) * decay(0.16, 30, 0.006))
        # Grit is many small grains, not one long hiss.
        grains = np.repeat(own.uniform(0, 1, 60) ** 3, int(0.004 * RATE))[:int(0.2 * RATE)]
        roll = band(hiss(0.2), 260, 1300, 1)[:len(grains)] * band(grains, None, 300, 1)
        roll = norm(roll * np.exp(-((t(0.2)[:len(grains)] - 0.05) / 0.045) ** 2))
        toe = norm(band(hiss(0.1), 120, 520, 2) * decay(0.1, 42, 0.005))
        gap = 0.07 + 0.012 * own.uniform(-1, 1)
        x = mix(s, (0, 0.9, heel), (0.002, 0.75, give), (0.02, 0.30, roll), (gap, 0.38, toe))
        save("step_%d" % (i + 1), band(x, 45, 2200, 2), 0.72, 0.03)


def details():
    s = 0.22
    save("impact_dirt", mix(s, (0, 1.0, band(noise(s), 110, 900) * decay(s, 34) * 2), (0.01, 0.4, band(noise(s), 1500, 5000) * decay(s, 26, 0.01))), 0.8)
    save("impact_hard", mix(s, (0, 1.0, band(noise(s), 900, 6000) * decay(s, 60)), (0, 0.5, band(noise(s), 200, 700) * decay(s, 48) * 2), (0.03, 0.2, band(noise(s), 2500, 7000) * decay(s, 24, 0.01))), 0.8)
    save("impact_metal", mix(0.35, (0, 0.8, metal([1240, 1873, 2710, 4130], 0.35, 22)), (0, 0.8, band(noise(0.1), 1500, 7000) * decay(0.1, 70))), 0.8)
    save("impact_body", band(noise(s), 90, 700) * decay(s, 32, 0.002), 0.8)
    s = 0.45
    f = 2600 * np.exp(-t(s) * 1.7) * (1 + 0.012 * np.sin(2 * np.pi * 34 * t(s)))
    save("ricochet", np.sin(2 * np.pi * np.cumsum(f) / RATE) * decay(s, 8, 0.004) + 0.4 * band(noise(s), 1800, 6000) * decay(s, 45), 0.7)
    # A round passing close: a sharp snap, then the air closing behind it.
    s = 0.20
    save("whiz", mix(s, (0, 1.0, band(noise(0.02), 2600) * decay(0.02, 260)), (0.004, 0.45, band(noise(s), 1400, 5200) * decay(s, 28, 0.004))), 0.8)
    click = lambda f, r: band(noise(0.07), f, f * 3) * decay(0.07, r) + 0.35 * np.concatenate([metal([f * 1.7, f * 2.3], 0.07, r * 0.6)])
    save("mag_out", mix(0.30, (0, 0.7, click(1500, 95)), (0.05, 0.4, band(noise(0.18), 700, 3200) * decay(0.18, 20, 0.02)), (0.11, 0.6, click(900, 80))), 0.7)
    save("mag_in", mix(0.28, (0, 0.35, band(noise(0.10), 700, 2600) * decay(0.10, 26, 0.03)), (0.09, 1.0, click(850, 70)), (0.10, 0.6, band(noise(0.1), 100, 400) * decay(0.1, 50) * 2)), 0.8)
    save("bolt", mix(0.30, (0, 0.8, click(1900, 90)), (0.03, 0.35, band(noise(0.08), 1500, 5000) * decay(0.08, 30, 0.02)), (0.13, 1.0, click(1300, 75))), 0.8)
    save("dry", click(2300, 130), 0.6)
    save("switch", mix(0.25, (0, 0.6, band(noise(0.2), 400, 2000) * decay(0.2, 18, 0.03)), (0.12, 0.7, click(1100, 90))), 0.6)
    save("pin", mix(0.35, (0, 0.8, metal([3100, 4270, 5230], 0.3, 26)), (0.10, 0.5, band(noise(0.22), 500, 2600) * decay(0.22, 16, 0.05))), 0.6)
    save("swing", band(noise(0.25), 400, 2400) * np.exp(-((t(0.25) - 0.09) / 0.045) ** 2), 0.7)
    save("stab", mix(0.25, (0, 1.0, band(noise(0.2), 120, 800) * decay(0.2, 28, 0.003) * 2), (0, 0.4, band(noise(0.1), 1500, 5000) * decay(0.1, 50))), 0.8)
    save("mend", mix(0.7, (0, 0.6, band(noise(0.35), 1200, 5200) * np.abs(np.sin(2 * np.pi * 9 * t(0.35)))), (0.42, 0.5, band(noise(0.2), 600, 3000) * decay(0.2, 24, 0.02))), 0.5)
    save("tick", (np.sin(2 * np.pi * 1850 * t(0.05)) + 0.5 * band(noise(0.05), 2500)) * decay(0.05, 95), 0.6)
    save("tick_kill", mix(0.16, (0, 0.8, np.sin(2 * np.pi * 980 * t(0.12)) * decay(0.12, 38)), (0.035, 0.7, np.sin(2 * np.pi * 1470 * t(0.12)) * decay(0.12, 34))), 0.6)
    save("click", band(noise(0.03), 1500, 5000) * decay(0.03, 170), 0.5)
    tone = lambda f, s: np.sign(np.sin(2 * np.pi * f * t(s))) * 0.3 + np.sin(2 * np.pi * f * t(s))
    save("radio", band(mix(0.34, (0, 0.6, tone(1150, 0.05)), (0.07, 0.6, tone(1450, 0.05)), (0.13, 0.35, noise(0.2) * decay(0.2, 10))), 500, 3200), 0.5)
    save("capture", mix(1.1, *[(0.13 * i, 0.6, (np.sin(2 * np.pi * f * t(0.7)) + 0.3 * np.sin(4 * np.pi * f * t(0.7))) * decay(0.7, 6, 0.01)) for i, f in enumerate([392, 523, 659])]), 0.55)
    save("lost", mix(1.1, *[(0.16 * i, 0.6, (np.sin(2 * np.pi * f * t(0.7)) + 0.3 * np.sin(4 * np.pi * f * t(0.7))) * decay(0.7, 6, 0.01)) for i, f in enumerate([440, 349, 294])]), 0.55)


# --- Loops -----------------------------------------------------------------------

def engine(seconds, base, partials, rough, low, high):
    s = t(seconds)
    f = np.round(base * seconds) / seconds
    x = np.zeros(len(s))
    for k, a in partials:
        x += a * np.sin(2 * np.pi * f * k * s + rng.uniform(0, 6))
    x = np.tanh(x * 1.6)
    beat = 0.7 + 0.3 * np.sin(2 * np.pi * f * 0.5 * s)
    return x * beat + rough * band(noise(seconds), low, high) * beat


def loops():
    loop("engine_car", engine(2.25, 46, [(1, 1), (2, 0.7), (3, 0.45), (4.5, 0.3), (6, 0.2)], 0.35, 150, 1500))
    loop("engine_tank", engine(2.25, 30, [(1, 1), (2, 0.9), (3, 0.5), (5, 0.35), (7, 0.2)], 0.75, 70, 1100))
    s = 2.25
    blade = np.zeros(int(s * RATE))
    beat = 0.125
    for i in range(int(s / beat) + 1):
        a = int(i * beat * RATE)
        chop = band(noise(0.11), 45, 520) * np.exp(-((t(0.11) - 0.035) / 0.022) ** 2) * 3
        n = min(len(chop), len(blade) - a)
        if n > 0:
            blade[a:a + n] += chop[:n]
    loop("engine_heli", blade + 0.12 * band(noise(s), 900, 4200) + 0.05 * np.sin(2 * np.pi * 1480 * t(s)))
    s = 3.25
    loop("engine_jet", band(noise(s), 110, 900) * 1.4 + 0.5 * band(noise(s), 1500, 5500) + 0.10 * np.sin(2 * np.pi * 2210 * t(s)))
    loop("engine_boat", engine(2.25, 38, [(1, 1), (2, 0.6), (3, 0.5), (4, 0.3)], 0.6, 200, 2200))
    s = 8.5
    gust = 0.55 + 0.25 * np.sin(2 * np.pi * t(s) * 2 / 8.0) + 0.2 * np.sin(2 * np.pi * t(s) * 5 / 8.0 + 1)
    loop("wind", band(noise(s), 130, 620) * gust, 0.5, 0.5)
    loop("rain", band(noise(s), 900, 7000) * 0.6 + band(noise(s), 250, 900) * 0.5, 0.5, 0.5)
    night = np.zeros(int(s * RATE))
    for f, every, at in [(4300, 0.62, 0.0), (3900, 0.84, 0.3), (4700, 1.1, 0.7)]:
        when = at
        while when < s - 0.3:
            c = np.sin(2 * np.pi * f * t(0.2)) * (0.5 + 0.5 * np.sign(np.sin(2 * np.pi * 34 * t(0.2)))) * np.exp(-((t(0.2) - 0.1) / 0.06) ** 2)
            i = int(when * RATE)
            night[i:i + len(c)] += c * 0.25
            when += every * rng.uniform(0.9, 1.2)
    loop("night", night + band(noise(s), 130, 420) * 0.12, 0.35, 0.5)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    weapons()
    blasts()
    steps()
    details()
    loops()
    print(len(os.listdir(OUT)), "files in", os.path.normpath(OUT))
