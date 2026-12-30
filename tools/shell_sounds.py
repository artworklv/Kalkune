#!/usr/bin/env python3
"""The sounds of the artillery (#286) and of the claymore (#282): recordings of Freesound (CC0) in layers with made sounds.
  shell_sounds.py <directory for the files> [<LICENSE.txt and index.json of the other sounds: their directory>]
With the second directory it also writes both lists for all sounds. Then `tools/models.mjs take` puts the files into the archive.

Output: mono Ogg Vorbis, 44.1 kHz, no constant part, no peak above CEILING. `arty_in_*` = a shell that comes: each take ends at its
last sample, the impact, and its length is the number in game/gear/shell_sound.gd. All chance has a fixed seed: the same files come
again. The downloads stay in ~/.cache/k16-sfx, as those of tools/fetch_sounds.py of kalkune-16.
"""
import json
import os
import re
import subprocess
import sys
import urllib.request

import numpy as np

RATE = 44100
CACHE = os.environ.get('K16_SFX_CACHE') or os.path.expanduser('~/.cache/k16-sfx')
CEILING = -3.0      # dBFS; the encoder adds up to 1.5 dB
QUALITY = 5

# Freesound id -> (user, number of the user in the link of the preview, title); all are CC0 1.0
SOURCES = {
    320788: ('Kostrava', 1134415, 'distant explosions'),
    674897: ('craigsmith', 2524442, 'S18-01 Incoming shells; explosions.wav'),
    486027: ('craigsmith', 2524442, 'R12-31-Artillery Guns Firing.wav'),
    241837: ('Zagge28', 4404989, 'Incoming mortar 4'),
    241838: ('Zagge28', 4404989, 'Incoming mortar 3'),
    241840: ('Zagge28', 4404989, 'Incoming mortar 1'),
    627626: ('ValentinPetiteau', 10443988, 'Clothes - fabric - tear - rip - bedsheet - close.wav'),
    165808: ('sidohzen', 2872744, 'Explosion with debris - authentic. 4kg TNT'),
    752630: ('modusmogulus', 15956618, 'Explosion And Schrapnel Fly-by'),
    855247: ('qubodup', 71257, 'Explosion and Shockwave 2'),
    251401: ('felix.blume', 1661766, 'Dynamite explosion in the mountain'),
    674893: ('craigsmith', 2524442, 'S16-24 Hand grenade; 3 explosions.wav'),
    569745: ('Sheyvan', 3248005, 'Gravel Stone Dirt Debris Falling Small 1 12'),
    353907: ('dr19', 5984825, 'Shovel_dirt.wav'),
    82722: ('prozaciswack', 122637, 'Digging.wav'),
    876008: ('loganzsound', 16682330, 'Grenade with Pin Handling'),
    405538: ('nebulasnails', 2723982, 'Pistol Cock.wav'),
    770346: ('quetum', 16217353, 'flashlightClick'),
}
_used = set()
_rng = np.random.default_rng(0)


# ---------------------------------------------------------------- the tools

def recording(key, start=0.0, length=None, rate=1.0, lo=30, hi=20000, back=False):
    """`length` s of a recording from `start` (s of the recording), at another speed, between `lo` and `hi` Hz, with the RMS 1."""
    user = SOURCES[key][1]
    path = os.path.join(CACHE, f'freesound-{key}.ogg')
    if not os.path.exists(path):
        os.makedirs(CACHE, exist_ok=True)
        link = f'https://cdn.freesound.org/previews/{key // 1000}/{key}_{user}-hq.ogg'
        with urllib.request.urlopen(urllib.request.Request(link, headers={'User-Agent': 'Mozilla/5.0'}), timeout=120) as got:
            data = got.read()
        with open(path, 'wb') as out:
            out.write(data)
    _used.add(key)
    cut = ['-ss', str(start)] + (['-t', str(length)] if length else [])
    raw = subprocess.run(['ffmpeg', '-v', 'error', *cut, '-i', path, '-af', 'aformat=sample_fmts=flt:channel_layouts=mono',
                          '-ar', str(RATE), '-f', 'f32le', '-'], check=True, capture_output=True).stdout
    x = np.frombuffer(raw, np.float32).astype(float)
    if back:
        x = x[::-1]
    if rate != 1:
        if rate > 1:
            x = band(x, 1, 20000 / rate)
        x = np.interp(np.arange(int(len(x) / rate)) * rate, np.arange(len(x)), x)
    x = band(x, lo, hi)
    return x / np.sqrt(np.mean(x * x))


def band(x, lo, hi, order=2):
    """A filter without a phase shift: 6 dB x `order` for each octave below `lo` and above `hi` Hz."""
    n = len(x) + RATE // 5
    f = np.fft.rfftfreq(n, 1 / RATE)
    gain = 1 / np.sqrt((1 + (lo / np.maximum(f, 0.5)) ** (2 * order)) * (1 + (f / hi) ** (2 * order)))
    gain[0] = 0
    return np.fft.irfft(np.fft.rfft(x, n) * gain, n)[:len(x)]


def noise(seconds, lo, hi, order=2):
    x = band(_rng.standard_normal(round(seconds * RATE)), lo, hi, order)
    return x / np.sqrt(np.mean(x * x))


def curve(seconds, *points):
    """A line through (s, dB) as a factor."""
    t = np.arange(round(seconds * RATE)) / RATE
    return 10 ** (np.interp(t, [p[0] for p in points], [p[1] for p in points]) / 20)


def shaped(x, *points):
    """`x` with the course of loudness `points` = (s, dB)."""
    return x * 10 ** (np.interp(np.arange(len(x)) / RATE, [p[0] for p in points], [p[1] for p in points]) / 20)


def fit(x, seconds):
    n = round(seconds * RATE)
    return np.pad(x, (0, max(0, n - len(x))))[:n]


def even(x, window=0.12):
    """Takes the slow changes of the loudness out of a recording: a new course goes over it."""
    n = int(window * RATE)
    loud = np.convolve(np.pad(x * x, n, 'reflect'), np.ones(n) / n, 'same')[n:-n]
    return x / np.sqrt(loud + 0.02 * np.mean(x * x))


def flutter(seconds, hz, depth):
    """The air between the shell and the ears is not even: the loudness changes about `hz` times in a second by `depth` dB (RMS)."""
    return 10 ** (depth * noise(seconds, hz / 2.5, hz) / 20)


def whistle(seconds, track, wide, over=0.12):
    """The whistle of a shell: air that sings about a pitch, not a clean tone. `track` = [(s, Hz)], `wide` = Hz of its band."""
    n = round(seconds * RATE)
    t = np.arange(n) / RATE
    pitch = np.exp(np.interp(t, [p[0] for p in track], np.log([p[1] for p in track])))
    pitch = pitch * 2 ** (0.12 / 12 * noise(seconds, 3, 9))
    turn = 2 * np.pi * np.cumsum(pitch) / RATE
    out = np.zeros(n)
    for k, level in ((1, 1.0), (2, over), (3, over * 0.4)):
        a, b = noise(seconds, 0.6, wide * k), noise(seconds, 0.6, wide * k)
        out += level * ((1.2 + 0.7 * a) * np.sin(k * turn) + 0.7 * b * np.cos(k * turn))
    return out / np.sqrt(np.mean(out * out))


def thump(seconds, high, low, tau, attack=0.004):
    """The pressure of a blast: a sine that falls from `high` to `low` Hz and dies with `tau` s."""
    t = np.arange(round(seconds * RATE)) / RATE
    pitch = low + (high - low) * np.exp(-t / (0.35 * tau))
    return np.sin(2 * np.pi * np.cumsum(pitch) / RATE) * np.exp(-t / tau) * np.minimum(1, t / attack) * np.sqrt(2)


def crack(seconds, front):
    """The front of a shock wave: up in some samples, then below the air pressure for `front` s, with a burst of torn air."""
    t = np.arange(round(seconds * RATE)) / RATE
    wave = (1 - t / front) * np.exp(-t / front)
    return 6 * wave + 2.2 * band(_rng.standard_normal(len(t)), 900, 14000) * np.exp(-t / (0.6 * front))


def clods(seconds, count, start, end, lo, hi, tau):
    """Many small hits (earth, stones, steel balls) between `start` and `end` s, each a short burst of noise."""
    out = np.zeros(round(seconds * RATE))
    size = int(6 * tau * RATE)
    for _ in range(count):
        at = int((start + (end - start) * _rng.beta(1.3, 2.2)) * RATE)
        n = min(size, len(out) - at)
        if n > 8:
            mid = np.exp(_rng.uniform(np.log(lo), np.log(hi)))
            t = np.arange(n) / RATE
            out[at:at + n] += _rng.lognormal(0, 0.8) * np.sin(2 * np.pi * mid * t + _rng.uniform(0, 6)) * np.exp(-t / tau) * _rng.standard_normal(n)
    return out / np.sqrt(np.mean(out * out))


def field(x, seconds, tail, hz, level):
    """The echo of open country: a wood and houses far away answer dull and late, and it rolls away over `tail` s."""
    n = round(tail * RATE)
    t = np.arange(n) / RATE
    answer = np.zeros(n)
    for _ in range(26):
        at = int(_rng.uniform(0.12, 0.85) * n)
        width = int(_rng.uniform(0.03, 0.12) * RATE)
        k = min(width, n - at)
        answer[at:at + k] += _rng.uniform(0.3, 1) * _rng.standard_normal(k) * np.hanning(width)[:k]
    answer = band((answer + 0.35 * _rng.standard_normal(n)) * 10 ** (-2.2 * t / tail) * np.minimum(1, t / 0.15), 25, hz)
    size = len(x) + n
    wet = np.fft.irfft(np.fft.rfft(x, size) * np.fft.rfft(answer, size), size)
    wet = fit(wet, seconds)
    return fit(x, seconds) + wet * level * np.abs(x).max() / np.abs(wet).max()


def add(seconds, *layers):
    """`layers` = (s, dB, samples)."""
    out = np.zeros(round(seconds * RATE))
    for at, db, x in layers:
        first = round(at * RATE)
        n = min(len(x), len(out) - first)
        out[first:first + n] += x[:n] * 10 ** (db / 20)
    return out


def ends(x, start=0.002, end=0.05):
    a, b = max(1, int(start * RATE)), max(1, int(end * RATE))
    x = x.copy()
    x[:a] *= np.linspace(0, 1, a)
    x[-b:] *= np.linspace(1, 0, b) ** 2
    return x


# ---------------------------------------------------------------- the loudness

def k_weight(f):
    """The K weighting of ITU-R BS.1770."""
    z = np.exp(-2j * np.pi * f / 48000)
    shelf = (1.53512485958697 - 2.69169618940638 * z + 1.19839281085285 * z * z) / (1 - 1.69065929318241 * z + 0.73248077421585 * z * z)
    return np.abs(shelf * (1 - z) ** 2 / (1 - 1.99004745483398 * z + 0.99007225036621 * z * z))


def momentary(x):
    """The loudest 0.4 s (LUFS)."""
    n = len(x) + RATE // 10
    y = np.fft.irfft(np.fft.rfft(x, n) * k_weight(np.fft.rfftfreq(n, 1 / RATE)), n)[:len(x)]
    size = int(0.4 * RATE)
    y = np.cumsum(np.pad(y * y, (size, size)))
    return -0.691 + 10 * np.log10((y[size:] - y[:-size]).max() / size)


def limited(x, ceiling):
    """No peak above `ceiling`: the gain falls 2 ms before a peak and comes back after it."""
    size = int(0.002 * RATE)
    view = np.lib.stride_tricks.sliding_window_view(np.pad(np.abs(x), 2 * size), 2 * size + 1)
    gain = np.minimum(1, ceiling / np.maximum(view.max(1), 1e-9))
    window = np.hanning(2 * size + 3)[1:-1]
    return x * np.convolve(gain, window / window.sum(), 'valid')


def level(x, loud):
    """`x` with its loudest 0.4 s at `loud` LUFS; the limiter holds the peaks."""
    top = 10 ** (CEILING / 20)
    x = x - np.mean(x)
    y = x
    for _ in range(12):
        miss = loud - momentary(y)
        if abs(miss) < 0.1:
            break
        x = x * 10 ** (miss / 20)
        y = limited(x, top)
    return y


# ---------------------------------------------------------------- the takes

def far_gun(slow, gun, at, tail):
    """A 122 mm howitzer 5 km away. The air has taken all above some 100 Hz; the report comes soft and rolls over the country."""
    s = 4.0
    body = recording(320788, slow, 3.6, _rng.uniform(0.92, 1.06), 38, 125)
    dry = add(s, (0, 0, body), (at, -7, recording(674897, gun, 3.4, 0.9, 45, 170)), (0.02, -2, thump(1.2, 74, 48, 0.28, 0.05)))
    dry *= curve(s, (0, 0), (0.5, 0), (1.0, -7), (2.0, -15), (3.2, -30), (4.0, -46))
    x = band(field(dry, s, tail, 150, 0.55), 36, 150, 3)
    return ends(x * curve(s, (0, 0), (2.6, 0), (3.4, -12), (4.0, -30)), 0.06, 0.4)


def in_far(track, bed, voice, speed):
    """3.0 s, the listener is more than 250 m away: the shell passes high over him and falls behind the houses."""
    s = 3.0
    sing = whistle(s, track, 9) * flutter(s, 7, 2.2)
    rush = even(fit(recording(486027, bed, 3.4, 1.05, 260, 2600), s)) * flutter(s, 5, 2.0)
    real = even(fit(recording(voice, 0.15, None, speed, 300, 2400), s))
    x = add(s, (0, 0, sing), (0, -9, rush), (0, -10, real))
    x *= curve(s, (0, -30), (0.35, -12), (1.0, -1), (1.35, 0), (2.1, -5), (2.7, -12), (3.0, -22))
    return ends(band(x, 160, 5000), 0.03, 0.004)


def in_mid(track, voice, at, speed, tear):
    """1.8 s, 80 to 250 m: the rush is louder than the whistle and grows to the impact."""
    s = 1.8
    sing = whistle(s, track, 22) * flutter(s, 11, 2.0)
    rush = noise(s, 350, 3200, 1) * flutter(s, 14, 2.4)
    real = even(fit(recording(voice, at, None, speed, 220, 6000), s))
    torn = even(fit(recording(627626, tear, 0.36, 0.2, 500, 6000), s), 0.05)
    x = add(s, (0, -2, sing), (0, -2, rush), (0, -3, real), (0, -10, torn * curve(s, (0, -30), (0.9, -12), (1.8, 0))))
    x *= curve(s, (0, -34), (0.3, -22), (0.9, -12), (1.4, -5), (1.8, 0))
    return ends(band(x, 120, 9000), 0.02, 0.0005)


def in_near(tears, pitch):
    """0.7 s, less than 80 m: the shell was faster than its sound until the end. The air tears as a sheet and it is there."""
    s = 0.7
    torn = sum(even(fit(recording(627626, t, 0.3, 0.42, 350, 12000), s), 0.04) for t in tears)
    # the tearing: the rush breaks up many hundred times in a second, faster and faster
    t = np.arange(round(s * RATE)) / RATE
    teeth = np.abs(np.sin(np.pi * np.cumsum(140 + 520 * (t / s) ** 2) / RATE + 1.5 * noise(s, 20, 90))) ** 3
    rush = noise(s, 700, 7500, 1) * (0.35 + 1.9 * teeth)
    low = noise(s, 90, 420) * flutter(s, 25, 2.5)
    sing = whistle(s, [(0, pitch), (0.5, pitch * 0.9), (0.7, pitch * 0.7)], 70, 0.3)
    x = add(s, (0, -5, torn), (0, 0, rush), (0, -4, low * curve(s, (0, -14), (0.7, 3))), (0, -9, sing))
    x *= curve(s, (0, -40), (0.2, -27), (0.45, -15), (0.6, -7), (0.7, 0))
    return ends(x, 0.01, 0.0003)


def blast_near(speed, shock, rain, drop):
    """Crack, pressure, and 3 s of earth that falls."""
    s = 4.6
    tnt = recording(165808, 2.165, 3.2, speed, 28, 7000)
    x = add(s,
            (0, 9, crack(0.12, 0.006)),
            (0, 5, shaped(tnt, (0, 2), (0.3, 0), (0.9, -8), (2.4, -17), (3.6, -30))),
            (0.002, 2, shaped(recording(855247, shock, 1.5, 0.85, 28, 5000), (0, 0), (0.7, -8), (1.7, -40))),
            (0.004, 7, thump(1.4, 78, 33, 0.3)),
            (0.03, -3, shaped(recording(674897, 15.42, 1.7, 0.85, 40, 3500), (0, 0), (0.4, -3), (1.0, -12), (2.0, -36))))
    earth = add(s,
                (drop, -14, shaped(recording(165808, rain, 3.4, 1, 180), (0, -16), (0.5, -2), (1.6, 0), (3.4, -14))),
                (drop + 0.1, -18, recording(569745, 0, 3.3, 0.7, 120)),
                (0, -13, clods(s, 420, drop, 4.4, 160, 2600, 0.014)),
                (0, -13, clods(s, 60, drop + 0.2, 3.9, 70, 260, 0.045)))
    return ends(x + 0.6 * earth, 0.0004, 0.5)


def blast_far(key, start, speed, low, tail):
    """300 m and more: the crack is gone, a dull blow and a rumble that rolls."""
    s = 4.8
    body = recording(key, start, 3.6, speed, 28, 480)
    dry = add(s, (0, 0, body), (0, 4, thump(1.6, 64, low, 0.34, 0.008)), (0.01, -8, recording(674897, 26.3, 2.4, 0.8, 40, 900)))
    dry *= curve(s, (0, 0), (0.5, 0), (1.6, -11), (3.2, -26), (4.8, -46))
    return ends(band(field(dry, s, tail, 260, 0.4), 28, 900), 0.003, 0.6)


def claymore(start, shock, speed):
    """0.7 kg of C4: a short hard crack, no fire and no long roar; 700 steel balls hiss away and hit what is in the way."""
    s = 2.3
    t = np.arange(round(s * RATE)) / RATE
    hiss = noise(s, 2600, 11000) * np.minimum(1, t / 0.004) * (np.exp(-t / 0.09) + 0.3 * np.exp(-t / 0.3)) * flutter(s, 60, 3)
    x = add(s,
            (0, 9, crack(0.09, 0.003)),
            (0, 3, shaped(recording(752630, start, 2.0, speed, 45), (0, 0), (0.25, -2), (0.9, -16), (1.8, -40))),
            (0.002, 0, shaped(recording(674893, shock, 1.3, 1.12, 60, 9000), (0, 0), (0.3, -6), (1.1, -36))),
            (0.002, 3, thump(0.6, 105, 52, 0.11, 0.002)),
            (0.006, -1, hiss),
            (0, -13, clods(s, 700, 0.02, 0.55, 2200, 9000, 0.0035)),
            (0, -17, clods(s, 160, 0.4, 2.1, 250, 3000, 0.01)))
    return ends(x, 0.0004, 0.35)


def claymore_set():
    """The legs go into the earth in two pushes, then the plastic body gets a pat."""
    def knock(seed_hz, seconds=0.09):
        t = np.arange(round(seconds * RATE)) / RATE      # a hollow case of plastic: some short, dull tones
        return sum(a * np.sin(2 * np.pi * seed_hz * k * t) * np.exp(-t / d) for a, k, d in ((1, 1, 0.012), (0.6, 2.3, 0.007), (0.35, 4.1, 0.004))) \
            * np.minimum(1, t / 0.0006) + 0.25 * band(_rng.standard_normal(len(t)), 1500, 8000) * np.exp(-t / 0.003)
    push = [(0, -26), (0.07, -4), (0.16, 0), (0.24, -5), (0.34, -34)]
    s = 1.55
    dig = [shaped(recording(82722, a, 0.391, 1.15, 160, 7000), *push) for a in (1.0, 3.4)]
    grit = [shaped(recording(353907, a, 0.34, 1, 250, 9000), *push) for a in (3.5, 5.4)]
    x = add(s,
            (0.02, -9, recording(876008, 1.05, 0.3, 0.9, 700, 11000)),      # the legs fold out
            (0.03, -3, 2 * knock(520)),
            (0.27, -5, dig[0]), (0.27, -9, grit[0]), (0.30, -8, clods(0.5, 40, 0, 0.25, 400, 4000, 0.006)),
            (0.72, -4, dig[1]), (0.72, -9, grit[1]), (0.75, -8, clods(0.5, 50, 0, 0.25, 400, 4000, 0.006)),
            (0.93, -16, recording(876008, 3.45, 0.25, 0.85, 900, 9000)),
            (1.2, -2, 2 * knock(430)), (1.34, -7, 2 * knock(470)))
    return ends(x, 0.004, 0.08)


def claymore_arm():
    x = add(0.22, (0.004, 0, recording(770346, 0.17, 0.12, 1.1, 500, 14000)), (0.075, -4, shaped(recording(405538, 0.135, 0.09, 1.35, 900, 14000), (0, 0), (0.066, -26))))
    return ends(x, 0.001, 0.03)


# title -> (LUFS of the loudest 0.4 s, takes). The blasts beside `explosion` (-14.5 in the middle) and `nade_blast` (-11.3): a shell of
# 122 mm is the loudest thing of the game, a claymore is a hard short grenade.
SOUNDS = {
    'arty_far': (-17, [lambda: far_gun(6.0, 0.35, 0.05, 2.6), lambda: far_gun(21.18, 4.15, 0.0, 2.9),
                       lambda: far_gun(34.7, 11.15, 0.09, 2.4), lambda: far_gun(42.05, 4.2, 0.14, 3.0)]),
    'arty_in_far': (-20, [lambda: in_far([(0, 900), (1.0, 740), (2.0, 480), (3.0, 350)], 22.4, 241837, 0.5),
                          lambda: in_far([(0, 930), (1.1, 760), (2.1, 500), (3.0, 345)], 22.9, 241838, 0.62),
                          lambda: in_far([(0, 870), (0.9, 730), (1.9, 500), (3.0, 360)], 5.2, 241840, 0.5)]),
    'arty_in_mid': (-16, [lambda: in_mid([(0, 1150), (0.9, 1000), (1.8, 640)], 241837, 0.25, 0.7, 13.35),
                          lambda: in_mid([(0, 1080), (1.0, 960), (1.8, 600)], 241838, 0.35, 0.9, 13.92),
                          lambda: in_mid([(0, 1230), (0.8, 1060), (1.8, 680)], 241840, 0.2, 0.75, 12.62)]),
    'arty_in_near': (-16, [lambda: in_near([12.66, 13.38], 1500), lambda: in_near([13.92, 12.68], 1330), lambda: in_near([13.40, 13.95], 1650)]),
    'arty_blast_near': (-10, [lambda: blast_near(0.82, 1.98, 9.4, 0.75), lambda: blast_near(0.76, 1.985, 12.6, 0.9), lambda: blast_near(0.88, 1.975, 6.9, 0.65)]),
    'arty_blast_far': (-15, [lambda: blast_far(251401, 0.05, 0.8, 34, 2.8), lambda: blast_far(855247, 1.98, 0.75, 31, 3.0), lambda: blast_far(165808, 2.16, 0.7, 36, 2.6)]),
    'claymore_set': (-24, [claymore_set]),
    'claymore_arm': (-30, [claymore_arm]),
    'claymore_blast': (-10.5, [lambda: claymore(0.425, 0.03, 1.12), lambda: claymore(0.425, 1.595, 1.02)]),
}


def main(out, others=None):
    global _rng
    os.makedirs(out, exist_ok=True)
    lines = []
    for title, (loud, takes) in SOUNDS.items():
        for i, make in enumerate(takes):
            name = f'{title}_{i + 1}.ogg' if len(takes) > 1 else f'{title}.ogg'
            _rng = np.random.default_rng([ord(c) for c in name])
            _used.clear()
            x = level(make(), loud)
            subprocess.run(['ffmpeg', '-v', 'error', '-y', '-f', 'f32le', '-ar', str(RATE), '-ac', '1', '-i', '-', '-c:a', 'libvorbis', '-q:a', str(QUALITY),
                            '-map_metadata', '-1', '-fflags', '+bitexact', '-flags:a', '+bitexact', os.path.join(out, name)], check=True, input=x.astype(np.float32).tobytes())
            lines += [f'{name:24s}{"CC0 1.0":14s}{SOURCES[k][0]}, "{SOURCES[k][2]}", https://freesound.org/s/{k}/' for k in SOURCES if k in _used]
    if others:
        with open(os.path.join(others, 'LICENSE.txt'), encoding='utf-8') as file:
            old = [n for n in file.read().rstrip().split('\n') if not re.match(r'(arty|claymore)_|The made parts of arty_', n)]
        with open(os.path.join(out, 'LICENSE.txt'), 'w', encoding='utf-8') as file:
            file.write('\n'.join(old + lines + ['The made parts of arty_*.ogg and claymore_*.ogg are from tools/shell_sounds.py of the new game, CC0 1.0.']) + '\n')
        with open(os.path.join(others, 'index.json'), encoding='utf-8') as file:
            index = json.load(file)
        index.update({title: len(takes) for title, (_, takes) in SOUNDS.items()})
        with open(os.path.join(out, 'index.json'), 'w', encoding='utf-8') as file:
            json.dump(index, file, separators=(',', ':'))
    print(f'{sum(len(takes) for _, takes in SOUNDS.values())} files in {out}')


if __name__ == '__main__':
    main(*sys.argv[1:])
