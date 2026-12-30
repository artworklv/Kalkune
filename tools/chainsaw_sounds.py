#!/usr/bin/env python3
"""Makes the sounds of the chainsaw, data/sfx/saw_*.ogg (#261): python3 tools/chainsaw_sounds.py

A two-stroke engine is a row of short explosions: each one is a burst of noise that rings in the pipe. A loop is made on a circle, so it has no seam.
There is no recording in it. Needs numpy and ffmpeg."""
import subprocess
from pathlib import Path

import numpy as np

OUT, HZ = Path(__file__).resolve().parent.parent / 'data/sfx', 44100
rng = np.random.default_rng(261)


def band(n, low, high, soft=0.5):
    """Noise between two pitches; it goes round."""
    f = np.fft.rfftfreq(n, 1 / HZ)
    with np.errstate(divide='ignore'):
        x = np.log2(np.maximum(f, 1e-3))
    form = 1 / (1 + np.exp(-(x - np.log2(low)) / soft * 6)) / (1 + np.exp((x - np.log2(high)) / soft * 6))
    out = np.fft.irfft(np.fft.rfft(rng.normal(size=n)) * form, n)
    return out / np.abs(out).std()


def slow(n, hz, deep):
    """A random value round 1 that changes `hz` times a second; it goes round."""
    k = max(4, int(n / HZ * hz))
    at = np.linspace(0, k, n, endpoint=False)
    v = rng.normal(size=k)
    i = at.astype(int)
    t = (1 - np.cos((at - i) * np.pi)) / 2
    return 1 + deep * (v[i % k] * (1 - t) + v[(i + 1) % k] * t)


def pulse(tones, length=0.05, hiss=0.6):
    t = np.arange(int(HZ * length)) / HZ
    out = sum(a * np.exp(-t * d) * np.sin(2 * np.pi * f * t + p) for f, a, d, p in tones)
    return out + hiss * rng.normal(size=len(t)) * np.exp(-t * 420)


FREE = [(95, 1.0, 55, 0.3), (190, 0.9, 70, 1.1), (410, 0.8, 110, 0.2), (760, 0.55, 150, 2.0), (1500, 0.3, 260, 0.4), (2900, 0.16, 420, 0.1)]


def engine(n, firing, uneven, tones=FREE, hiss=0.6, wander=0.0):
    """`firing` explosions a second; `uneven` = how much one differs from the next."""
    count = round(firing * n / HZ)
    out = np.zeros(n)
    turn = slow(count, HZ * 5.0 / max(count, 1), wander) if wander else np.ones(count)
    gaps = turn * (1 + uneven * 0.12 * rng.normal(size=count))
    at = np.cumsum(gaps / gaps.sum()) * n
    kinds = [pulse(tones, hiss=hiss) for _ in range(7)]
    for t in at:
        k = kinds[rng.integers(7)] * (1 + uneven * rng.normal() * 0.5)
        i = np.arange(len(k)) + int(t)
        np.add.at(out, i % n, k)
    return out / np.abs(out).std()


def links(n, pitch):
    """The chain: its links strike the wheel `pitch` times a second, and it hisses."""
    t = np.arange(n) / HZ
    pitch = round(pitch * n / HZ) * HZ / n
    ring = sum(a * np.sin(2 * np.pi * pitch * k * t + rng.uniform(0, 6)) for k, a in ((1, 1.0), (2, 0.5), (3, 0.35)))
    return (0.35 * ring * slow(n, 40, 0.3) + 0.8 * band(n, 2600, 9500) * (0.7 + 0.3 * np.sin(2 * np.pi * round(pitch / 7 * n / HZ) * HZ / n * t)))


def save(title, x, loud=0.7, hard=1.0):
    x = np.tanh(x / np.abs(x).max() * hard * 1.6)
    x = x / np.abs(x).max() * loud
    OUT.mkdir(exist_ok=True)
    to = OUT / f'{title}.ogg'
    subprocess.run(['ffmpeg', '-v', 'error', '-y', '-f', 'f32le', '-ar', str(HZ), '-ac', '1', '-i', '-', '-c:a', 'libvorbis', '-q:a', '3', '-fflags', '+bitexact', '-flags:a', '+bitexact', to], input=x.astype('<f4').tobytes(), check=True)
    print(f'{to.name}: {len(x) / HZ:.2f} s, {to.stat().st_size} bytes, rms {20 * np.log10(x.std()):.1f} dB')


def fade(x, a=0.004, b=0.03):
    x = x.copy()
    i, k = int(a * HZ), int(b * HZ)
    x[:i] *= np.linspace(0, 1, i)
    x[-k:] *= np.linspace(1, 0, k)
    return x


def main():
    n = int(2.4 * HZ)
    # idle: slow, uneven, each explosion alone
    save('saw_idle_loop', engine(n, 46, 0.9, hiss=0.8, wander=0.05) + 0.10 * band(n, 700, 3000) * slow(n, 46, 0.4), 0.62)
    high = [(140, 0.7, 90, 0.3), (300, 1.0, 120, 1.1), (640, 0.9, 170, 0.2), (1250, 0.7, 260, 2.0), (2500, 0.45, 420, 0.4), (4600, 0.2, 700, 0.1)]
    save('saw_revs_loop', engine(n, 205, 0.25, high, 0.5, 0.012) + 0.55 * links(n, 1230), 0.72, 1.2)
    low = [(110, 1.0, 60, 0.3), (230, 1.0, 85, 1.1), (470, 0.8, 130, 0.2), (930, 0.5, 200, 2.0), (1900, 0.25, 380, 0.4)]
    grip = slow(n, 22, 0.28)
    wet = band(n, 160, 900) * np.maximum(0, slow(n, 17, 0.9) - 0.6) + 0.5 * band(n, 900, 2600) * np.maximum(0, slow(n, 31, 1.0) - 1.0)
    save('saw_flesh_loop', engine(n, 142, 0.45, low, 0.5, 0.05) * grip + 0.34 * links(n, 850) * grip + 0.75 * wet, 0.74, 1.3)
    rasp = band(n, 700, 5200) * np.abs(1 + 0.8 * np.sin(2 * np.pi * round(71 * n / HZ) * HZ / n * np.arange(n) / HZ)) * slow(n, 14, 0.25)
    save('saw_wood_loop', engine(n, 158, 0.35, low, 0.5, 0.04) * slow(n, 12, 0.18) + 0.42 * links(n, 950) + 0.85 * rasp, 0.74, 1.3)
    # the cord: the ratchet, the wheel that spins, two puffs of the engine
    m = int(0.62 * HZ)
    t = np.arange(m) / HZ
    x = 0.5 * band(m, 500, 3500) * np.exp(-((t - 0.20) / 0.13) ** 2)
    for k in range(13):
        i = int((0.015 + 0.40 * (k / 13) ** 1.25) * HZ)
        c = pulse([(1900, 0.8, 500, 0), (3400, 0.6, 700, 1)], 0.02, 1.0) * 1.1
        x[i:i + len(c)] += c
    for at, a in ((0.13, 1.6), (0.24, 2.2), (0.35, 1.7), (0.47, 0.8)):
        p = pulse(FREE, 0.12, 0.5) * a
        i = int(at * HZ)
        x[i:i + len(p)] += p[:m - i]
    save('saw_cord', fade(x, 0.004, 0.08), 0.66)
    # it catches: from the first explosions up over the idle and back to it
    m = int(0.75 * HZ)
    x, at = np.zeros(m + HZ), 0.0
    while at < 0.70:
        hz = 24 + 105 * np.clip(at / 0.28, 0, 1) ** 1.4 - 80 * np.clip((at - 0.33) / 0.34, 0, 1)
        p = pulse(FREE, 0.05, 0.7) * (1 + 0.3 * rng.normal())
        i = int(at * HZ)
        x[i:i + len(p)] += p
        at += 1 / hz
    save('saw_catch', fade(x[:m], 0.004, 0.12), 0.70)
    # the brake: the chain stands in 0.2 s
    m = int(0.30 * HZ)
    t = np.arange(m) / HZ
    x = links(m, 900) * np.exp(-t * 16) + 0
    c = pulse([(820, 1.0, 60, 0), (1730, 0.9, 80, 1), (3100, 0.5, 120, 2)], 0.12, 0.8) * 3
    x[int(0.035 * HZ):int(0.035 * HZ) + len(c)] += c
    save('saw_brake', fade(x), 0.60)
    # metal, or bone at the end: the bar jumps
    m = int(0.42 * HZ)
    x = np.zeros(m)
    for at, a in ((0.0, 3.0), (0.045, 1.9), (0.10, 1.2)):
        c = pulse([(640, 0.8, 26, 0), (1410, 1.0, 34, 1), (2330, 0.8, 42, 2), (3890, 0.6, 60, 0.5), (5700, 0.4, 90, 1.5)], 0.30, 0.6) * a
        i = int(at * HZ)
        x[i:i + len(c)] += c[:m - i]
    save('saw_clank', fade(x, 0.001, 0.1), 0.70)


if __name__ == '__main__':
    main()
