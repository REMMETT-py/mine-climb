#!/usr/bin/env python3
"""The score, composed in code (MUSIC.md option A, D-086). Every level's loop
is written here as notes and rendered by a small synthesizer (standard library
only, fixed seeds: the same files every time), then encoded to Ogg Vorbis with
ffmpeg into game/assets/music/<biome key>.ogg.

Every loop shares the son's motif (MUSIC.md section 3): sol, mi, la, sol,
degrees 5-3-6-5, in the level's own key and instruments; it never resolves
here (that is the ending's). Every loop is seamless: notes that ring past the
end wrap round to the start, continuous tones have a whole number of cycles
per loop, and the reverb is run round the loop so its tail is already sounding
at the start.

Run:  python3 tools/audio/make_music.py            (every loop, then the analysis)
      python3 tools/audio/make_music.py hearth     (one loop)
      python3 tools/audio/make_music.py --check    (only analyse the files there)
"""
import cmath, math, os, random, struct, subprocess, sys, tempfile, wave
from array import array
from itertools import accumulate, repeat
from operator import add, mul

RATE = 32000
QUALITY = "4"          # Vorbis -q:a (about 100-120 kbit/s stereo at 32 kHz)
OUT = os.path.normpath(os.path.join(os.path.dirname(__file__), "..", "..", "game", "assets", "music"))
TAU = math.tau
TAB_N = 8192
MASK = TAB_N - 1
SIN = [math.sin(TAU * i / TAB_N) for i in range(TAB_N)]


def hz(midi):
    return 440.0 * 2.0 ** ((midi - 69) / 12.0)


def n_of(seconds):
    return max(1, int(seconds * RATE))


# ------------------------------------------------------------------ building blocks

def scale(sig, k):
    return list(map(mul, sig, repeat(k, len(sig))))


def add_into(dst, src, at=0):
    """Adds src into dst from index at (no wrap)."""
    end = min(len(dst), at + len(src))
    if end > at:
        dst[at:end] = map(add, dst[at:end], src[:end - at])


def lowpass(sig, cutoff):
    a = 1.0 - math.exp(-TAU * cutoff / RATE)
    return list(accumulate(sig, lambda y, x: y + a * (x - y)))


def highpass(sig, cutoff):
    return list(map(lambda x, y: x - y, sig, lowpass(sig, cutoff)))


def damped(freq, tau, n, amp=1.0, phase=0.0):
    """A sine that dies away with time constant tau (seconds): one complex
    multiply per sample, done by accumulate in C."""
    if freq >= RATE * 0.45:
        return [0.0] * n
    c = cmath.exp(complex(-1.0 / (tau * RATE), TAU * freq / RATE))
    seq = accumulate(repeat(c, n - 1), mul, initial=amp * cmath.exp(1j * phase))
    return [z.imag for z in seq]


def ramp_in(sig, seconds):
    k = min(len(sig), n_of(seconds))
    if k > 1:
        sig[:k] = map(mul, sig[:k], [(i / k) for i in range(k)])
    return sig


def fade_out(sig, start, seconds):
    """Fades from sample start to zero over seconds, and cuts there."""
    k = n_of(seconds)
    start = min(start, len(sig))
    end = min(len(sig), start + k)
    sig[start:end] = map(mul, sig[start:end], [0.5 + 0.5 * math.cos(math.pi * i / k) for i in range(end - start)])
    del sig[end:]
    return sig


_tables = {}


def table(harmonics):
    """A single-cycle wavetable from (harmonic, amplitude) pairs, peak 1."""
    key = tuple(harmonics)
    if key not in _tables:
        t = [0.0] * TAB_N
        for k, a in harmonics:
            if a:
                t = list(map(add, t, [a * SIN[(i * k) & MASK] for i in range(TAB_N)]))
        top = max(abs(v) for v in t) or 1.0
        _tables[key] = [v / top for v in t]
    return _tables[key]


def wave_voice(tab, freq, n, phase=0.0, vib=0.0, vib_hz=5.0, vib_phase=0.0):
    """Plays a wavetable at freq for n samples, with optional vibrato
    (vib = fraction of the pitch)."""
    inc = freq * TAB_N / RATE
    p0 = phase * TAB_N
    if vib <= 0.0:
        return [tab[int(p0 + i * inc) & MASK] for i in range(n)]
    beta = vib * freq / vib_hz * TAB_N / TAU   # phase deviation in table steps
    vinc = vib_hz * TAB_N / RATE
    v0 = vib_phase * TAB_N
    return [tab[int(p0 + i * inc + beta * SIN[int(v0 + i * vinc) & MASK]) & MASK] for i in range(n)]


def harmonics_for(freq, amps):
    """Keeps only the harmonics under Nyquist (no aliasing)."""
    top = RATE * 0.45
    return tuple((k, a) for k, a in amps if k * freq < top)


# ------------------------------------------------------------------ instruments
# Every instrument returns a mono list. Struck ones ring out by themselves;
# held ones have attack and release.

_cache = {}


def cached(fn):
    def inner(*args):
        key = (fn.__name__,) + tuple(round(a, 4) if isinstance(a, float) else a for a in args)
        if key not in _cache:
            _cache[key] = fn(*args)
        return _cache[key]
    return inner


def struck(freq, partials, length, attack=0.003, hold=None, release=0.4):
    """partials: (ratio, amplitude, tau seconds). hold: seconds before a damper falls."""
    longest = max(t for _, _, t in partials)
    n = n_of(min(length, longest * 5.0))
    out = [0.0] * n
    for ratio, amp, tau in partials:
        k = min(n, n_of(tau * 6.0))
        add_into(out, damped(freq * ratio, tau, k, amp))
    ramp_in(out, attack)
    if hold is not None and n_of(hold) < len(out):
        fade_out(out, n_of(hold), release)
    return out


@cached
def piano(midi, vel, hold, detune_cents=0.6, far=0.0):
    """A soft piano note: slightly stretched partials, two strings on the low
    partials for a slow beat. detune_cents larger: an old upright."""
    f = hz(midi)
    t1 = max(0.9, min(6.0, 3.2 * (261.6 / f) ** 0.55))
    B = 0.00035
    parts = []
    for k in range(1, 8):
        r = k * math.sqrt(1 + B * k * k)
        a = (1.0 / k ** 1.15) * (vel ** (0.4 * (k - 1)))
        parts.append((r, a, t1 / (1.0 + 0.7 * (k - 1))))
    d = 2 ** (detune_cents / 1200.0)
    parts.append((d, 0.55, t1 * 0.9))
    parts.append((2 * d * math.sqrt(1 + 4 * B), 0.22, t1 * 0.5))
    sig = struck(f, parts, hold + 1.2, 0.0025, hold, 0.5)
    if far > 0:
        sig = lowpass(sig, 4200.0 - 3000.0 * far)
    return scale(sig, vel)


@cached
def marimba(midi, vel):
    f = hz(midi)
    t = 0.55 * (262.0 / f) ** 0.35
    sig = struck(f, [(1.0, 1.0, t), (3.93, 0.22 * vel, t * 0.18), (9.2, 0.05 * vel, t * 0.07), (2.0, 0.04, t * 0.5)], 3.0, 0.004)
    return scale(sig, vel)


@cached
def kalimba(midi, vel):
    f = hz(midi)
    sig = struck(f, [(1.0, 1.0, 1.1), (5.95, 0.16 * vel, 0.07), (2.0, 0.06, 0.35), (8.8, 0.04 * vel, 0.03)], 3.5, 0.0015)
    return scale(sig, vel)


@cached
def bell(midi, vel, tau=2.5):
    """Glassy bell: inharmonic partials."""
    f = hz(midi)
    sig = struck(f, [(1.0, 1.0, tau), (2.76, 0.35, tau * 0.45), (5.40, 0.16, tau * 0.22), (8.93, 0.07, tau * 0.1),
                     (1.003, 0.4, tau * 1.1)], tau * 5, 0.002)
    return scale(sig, vel)


@cached
def metal(midi, vel):
    """A distant metallic resonance: something old ringing far off."""
    f = hz(midi)
    sig = struck(f, [(1.0, 1.0, 4.5), (1.47, 0.55, 3.4), (2.09, 0.42, 2.6), (2.56, 0.3, 2.0), (3.91, 0.12, 1.1),
                     (1.004, 0.6, 4.0)], 20.0, 0.03)
    return scale(lowpass(sig, 2600.0), vel)


@cached
def pluck(midi, vel, muted=True):
    f = hz(midi)
    t = 0.2 if muted else 0.9
    parts = [(k, 1.0 / k ** (1.4 if muted else 1.0), t / k ** 0.6) for k in range(1, 7)]
    sig = struck(f, parts, 3.0, 0.0025)
    return scale(lowpass(sig, 2600.0 if muted else 4200.0), vel)


@cached
def pizz(midi, vel):
    f = hz(midi)
    parts = [(k, 1.0 / k ** 1.2, 0.42 / k ** 0.5) for k in range(1, 7)]
    sig = struck(f, parts, 2.5, 0.004)
    return scale(lowpass(sig, 2400.0), vel)


@cached
def harp(midi, vel):
    f = hz(midi)
    t1 = max(1.0, min(5.0, 3.2 * (220.0 / f) ** 0.4))
    amps = [1.0, 0.5, 0.28, 0.16, 0.09, 0.05, 0.03]
    parts = [(k + 1, a * vel ** (0.3 * k), t1 / (k + 1) ** 0.75) for k, a in enumerate(amps)]
    sig = struck(f, parts, t1 * 5, 0.005)
    return scale(sig, vel)


@cached
def flageolet(midi, vel):
    """A harp harmonic: nearly a pure tone, bell-like."""
    f = hz(midi)
    return scale(struck(f, [(1.0, 1.0, 2.6), (2.0, 0.08, 1.0), (1.002, 0.3, 2.8)], 14.0, 0.006), vel)


@cached
def ping(midi, vel):
    f = hz(midi)
    return scale(struck(f, [(1.0, 1.0, 0.9), (2.0, 0.1, 0.3)], 5.0, 0.004), vel)


SOFT = ((1, 1.0), (2, 0.28), (3, 0.08), (4, 0.03))
WARM = ((1, 1.0), (2, 0.45), (3, 0.22), (4, 0.12), (5, 0.06), (6, 0.03))
GLASS = ((1, 1.0), (2, 0.08), (3, 0.04), (5, 0.015))
CLARINET = ((1, 1.0), (3, 0.42), (5, 0.22), (7, 0.11), (9, 0.05), (2, 0.04))
STRING = tuple((k, (1.0 / k) * (1.0 if k < 7 else 7.0 / k)) for k in range(1, 15))


def held(freq, dur, harm, attack, release, voices=((0.0, 1.0),), vib=0.0, vib_hz=5.0, trem=0.0, trem_hz=4.5, seed=0):
    """A held note: detuned voices (cents, gain) of one wavetable, attack and
    release (raised cosine), optional vibrato and tremolo."""
    n = n_of(dur + release)
    rnd = random.Random(seed)
    out = [0.0] * n
    for cents, g in voices:
        f = freq * 2 ** (cents / 1200.0)
        tab = table(harmonics_for(f, harm))
        v = wave_voice(tab, f, n, rnd.random(), vib, vib_hz * (1 + 0.05 * rnd.uniform(-1, 1)), rnd.random())
        out = list(map(add, out, scale(v, g)))
    a = n_of(attack)
    r0 = n_of(dur)
    env = [0.5 - 0.5 * math.cos(math.pi * i / a) for i in range(min(a, n))] + [1.0] * max(0, r0 - a)
    env = env[:r0]
    rl = n - len(env)
    env += [0.5 + 0.5 * math.cos(math.pi * i / max(1, rl)) for i in range(rl)]
    if trem > 0:
        ti = trem_hz * TAB_N / RATE
        env = [e * (1.0 - trem * 0.5 * (1.0 + SIN[int(i * ti) & MASK])) for i, e in enumerate(env)]
    return list(map(mul, out, env))


@cached
def pad(midi, dur, harm, attack, release, cutoff, spread=7.0, seed=0):
    f = hz(midi)
    # Detuned voices beat; a slow beat under a low note pumps, so a low note
    # gets one quiet companion and the sides stay well under the middle.
    voices = ((0.0, 1.0), (spread, 0.22)) if midi < 55 else ((-spread, 0.4), (0.0, 1.0), (spread, 0.4))
    sig = held(f, dur, harm, attack, release, voices, seed=seed)
    return lowpass(sig, cutoff) if cutoff else sig


@cached
def strings(midi, dur, attack, release, cutoff, vib=0.0035, seed=0):
    f = hz(midi)
    sig = held(f, dur, STRING, attack, release, ((-6.0, 0.45), (0.0, 1.0), (5.0, 0.45)), vib, 5.2, seed=seed)
    return lowpass(lowpass(sig, cutoff), cutoff * 1.5)


@cached
def cello(midi, dur, vel):
    f = hz(midi)
    sig = held(f, dur, STRING, 0.35, 0.9, ((0.0, 1.0), (4.0, 0.35)), 0.0045, 5.0, seed=midi)
    return scale(lowpass(lowpass(sig, 1500.0), 2600.0), vel)


@cached
def clarinet(midi, dur, vel):
    f = hz(midi)
    sig = held(f, dur, CLARINET, 0.09, 0.35, ((0.0, 1.0),), 0.003, 4.8, seed=midi)
    return scale(lowpass(sig, 3000.0), vel)


def choir_harm(f, vowel):
    """Harmonic weights shaped by two formants: an 'oo' (vowel 0) or an 'ah' (1)."""
    f1, f2 = (330.0, 800.0) if vowel == 0 else (700.0, 1150.0)
    out = []
    for k in range(1, 30):
        x = k * f
        if x > RATE * 0.45:
            break
        a = math.exp(-((x - f1) / 220.0) ** 2) + 0.5 * math.exp(-((x - f2) / 300.0) ** 2) + 0.15 / k
        out.append((k, round(a, 4)))
    return tuple(out)


@cached
def choir(midi, dur, attack, release, cutoff, vowel=0, solo=False):
    f = hz(midi)
    harm = choir_harm(f, vowel)
    voices = ((0.0, 1.0),) if solo else ((-9.0, 0.4), (-2.0, 0.8), (4.0, 0.6), (10.0, 0.35))
    sig = held(f, dur, harm, attack, release, voices, 0.004 if solo else 0.0025, 4.6, seed=midi)
    return lowpass(sig, cutoff)


@cached
def glass_harmonica(midi, dur, vel):
    f = hz(midi)
    sig = held(f, dur, GLASS, 0.5, 1.2, ((0.0, 1.0), (2.0, 0.3)), 0.0, trem=0.12, trem_hz=4.2, seed=midi)
    return scale(sig, vel)


def noise(n, seed):
    r = random.Random(seed)
    return [r.uniform(-1.0, 1.0) for _ in range(n)]


@cached
def ash_tick(seed, vel):
    """Dry soft percussion like falling ash: a tiny band of noise."""
    sig = noise(n_of(0.05), seed)
    sig = highpass(lowpass(sig, 5200.0), 900.0)
    sig = [s * math.exp(-i / (RATE * 0.009)) for i, s in enumerate(sig)]
    return scale(sig, vel)


@cached
def sub_pulse(vel):
    """A slow low pulse, felt more than heard."""
    n = n_of(0.9)
    out = []
    ph = 0.0
    for i in range(n):
        t = i / RATE
        f = 46.0 + 22.0 * math.exp(-t / 0.08)
        ph += TAU * f / RATE
        out.append(math.sin(ph) * min(1.0, t / 0.02) * math.exp(-t / 0.22))
    return scale(lowpass(out, 400.0), vel)


@cached
def knock(midi, vel):
    """A struck pipe far off in the old workings: a thump and a short ring."""
    f = hz(midi)
    ring = struck(f, [(1.0, 0.6, 0.5), (2.32, 0.4, 0.3), (4.1, 0.2, 0.15)], 3.0, 0.002)
    thump = sub_pulse(0.7)
    add_into(ring, thump)
    return scale(lowpass(ring, 1800.0), vel)


# ------------------------------------------------------------------ a piece

class Piece:
    def __init__(self, key, seconds, seed, rt60=4.0, wet=0.35, damp=3500.0):
        self.key = key
        self.n = n_of(seconds)
        self.seconds = self.n / RATE
        self.rnd = random.Random(seed)
        self.rt60 = rt60
        self.wet = wet
        self.damp = damp
        self.L = [0.0] * self.n
        self.R = [0.0] * self.n
        self.S = [0.0] * self.n         # reverb send (mono)

    def add(self, sig, t, pan=0.0, gain=1.0, send=0.35):
        """Mixes a sound in at t seconds, wrapping round the loop."""
        if gain <= 0 or not sig:
            return
        pan = max(-1.0, min(1.0, pan))
        gl = gain * math.cos((pan + 1.0) * math.pi / 4.0)
        gr = gain * math.sin((pan + 1.0) * math.pi / 4.0)
        gs = gain * send
        start = int(round(t * RATE)) % self.n
        pos = 0
        while pos < len(sig):
            s = (start + pos) % self.n
            take = min(len(sig) - pos, self.n - s)
            chunk = sig[pos:pos + take]
            e = s + take
            self.L[s:e] = map(add, self.L[s:e], map(mul, chunk, repeat(gl, take)))
            self.R[s:e] = map(add, self.R[s:e], map(mul, chunk, repeat(gr, take)))
            if gs > 0:
                self.S[s:e] = map(add, self.S[s:e], map(mul, chunk, repeat(gs, take)))
            pos += take

    def loop_hz(self, freq):
        """The nearest frequency with a whole number of cycles in the loop."""
        return max(1, round(freq * self.seconds)) / self.seconds

    def drone(self, midi, harm, gain, pan=0.0, send=0.4, swell_cycles=0, swell=0.0, cutoff=0.0, detune_cycles=0, phase=0.0):
        """A tone held through the whole loop, seamless: whole cycles only.
        swell: a slow rise and fall (swell_cycles per loop). detune_cycles: a
        second voice that many cycles apart, for a slow beat."""
        n = self.n
        f = self.loop_hz(hz(midi))
        tab = table(harmonics_for(f, harm))
        inc = f * self.seconds / n * TAB_N     # exact: whole cycles over n samples
        sig = [tab[int(phase * TAB_N + i * inc) & MASK] for i in range(n)]
        if detune_cycles:
            inc2 = (f * self.seconds + detune_cycles) / n * TAB_N
            sig = list(map(add, scale(sig, 0.8), [0.25 * tab[int(i * inc2) & MASK] for i in range(n)]))
        if swell_cycles and swell:
            si = swell_cycles / n * TAB_N
            sig = [v * (1.0 - swell * 0.5 * (1.0 + SIN[(int(i * si) + TAB_N // 4) & MASK])) for i, v in enumerate(sig)]
        if cutoff:
            sig = circular(lowpass, sig, cutoff)
        self.add(sig, 0.0, pan, gain, send)

    def hiss(self, gain, low=300.0, high=4200.0, seed=9):
        sig = circular(lambda s, c: highpass(lowpass(s, high), low), noise(self.n, seed), 0)
        self.add(sig, 0.0, 0.0, gain * 0.7, 0.0)
        sig = circular(lambda s, c: highpass(lowpass(s, high), low), noise(self.n, seed + 1), 0)
        self.add(sig, 0.0, 0.9, gain * 0.5, 0.0)
        self.add(sig[::-1], 0.0, -0.9, gain * 0.5, 0.0)

    def render(self):
        wl, wr = reverb(self.S, self.rt60, self.damp)
        L = list(map(add, self.L, map(mul, wl, repeat(self.wet, self.n))))
        R = list(map(add, self.R, map(mul, wr, repeat(self.wet, self.n))))
        L = circular(highpass, L, 28.0)
        R = circular(highpass, R, 28.0)
        return L, R


def circular(fn, sig, arg):
    """Runs a filter round the loop: it first hears the loop's last two
    seconds, so its state at the start is the state at the end."""
    k = min(len(sig), n_of(2.0))
    out = fn(sig[-k:] + sig, arg)
    return out[k:]


def comb(x, d, g):
    y = x[:]
    n = len(x)
    for s in range(d, n, d):
        e = min(s + d, n)
        y[s:e] = map(add, x[s:e], map(mul, y[s - d:e - d], repeat(g, e - s)))
    return y


def allpass(x, d, g):
    n = len(x)
    y = [0.0] * n
    y[:min(d, n)] = [-g * v for v in x[:d]]
    for s in range(d, n, d):
        e = min(s + d, n)
        y[s:e] = map(add, map(add, map(mul, x[s:e], repeat(-g, e - s)), x[s - d:e - d]), map(mul, y[s - d:e - d], repeat(g, e - s)))
    return y


COMBS = (1116, 1188, 1277, 1356, 1422, 1491, 1557, 1617)
ALLPASSES = (556, 441, 341, 225)


def reverb(send, rt60, damp):
    """A Schroeder-Moorer reverb (eight combs, four allpasses per side) run
    round the loop: the input is preceded by the loop's own last seconds."""
    pre = min(len(send), n_of(min(rt60 * 1.4, 14.0)))
    x = lowpass(send[-pre:] + send, damp)
    size = 1.0 + 0.25 * max(0.0, min(2.0, (rt60 - 3.0) / 3.0))
    outs = []
    for spread in (0, 23):
        acc = [0.0] * len(x)
        for d0 in COMBS:
            d = int((d0 + spread) * size * RATE / 44100)
            g = 10 ** (-3.0 * d / (rt60 * RATE))
            acc = list(map(add, acc, comb(x, d, g)))
        for d0 in ALLPASSES:
            acc = allpass(acc, int((d0 + spread) * RATE / 44100), 0.5)
        outs.append(scale(acc[pre:], 0.12))
    return outs[0], outs[1]


# ------------------------------------------------------------------ the pieces
# Keys: names to MIDI. Each piece documents its key, tempo and instruments
# (MUSIC.md section 4, mapped onto the twelve levels of D-070).

def motif(tonic):
    """sol, mi, la, sol over a major tonic: degrees 5, 3, 6, 5."""
    return [tonic + 7, tonic + 4, tonic + 9, tonic + 7]


def hearth():
    """Rock Bottom. D, free (about 50): a low D-A drone that swells, slow
    sub-pulses, distant metallic resonance, and a fragile far-away piano that
    plays the motif (A, F#, B, A) twice."""
    bar = 4.8
    p = Piece("hearth", bar * 36, 101, rt60=7.5, wet=0.55, damp=3000.0)
    p.drone(38, WARM, 0.20, 0.0, 0.3, 3, 0.45, 900.0, detune_cycles=2)
    p.drone(45, SOFT, 0.10, -0.2, 0.4, 4, 0.55, 1200.0, detune_cycles=3, phase=0.3)
    p.drone(50, SOFT, 0.035, 0.25, 0.6, 5, 0.7, 1500.0, phase=0.6)
    chords = [(62, 69), (58, 65), (60, 67), (57, 64)]
    for c in range(9):
        t = c * 4 * bar
        notes = (62, 69) if c in (2, 6) else chords[c % 4]
        for j, m in enumerate(notes):
            p.add(pad(m, bar * 4 - 1.0, SOFT, 3.5, 4.0, 1400.0, 6.0, m), t + 0.4 * j, -0.3 + 0.6 * j, 0.05, 0.7)
    for b in range(0, 36, 2):
        t = b * bar
        p.add(sub_pulse(1.0), t, 0.0, 0.30, 0.08)
        p.add(sub_pulse(0.6), t + 0.42, 0.0, 0.30, 0.08)
    t = 3.0
    while t < p.seconds - 1.0:
        m = p.rnd.choice([62, 69, 74, 57, 81, 66])
        p.add(metal(m, 1.0), t, p.rnd.uniform(-0.75, 0.75), p.rnd.uniform(0.025, 0.05), 0.9)
        t += p.rnd.uniform(6.5, 12.0)
    for at, octave, g in ((10 * bar, 0, 0.30), (26 * bar + 2.4, 12, 0.20)):
        for k, (m, dt) in enumerate(zip(motif(62), (0.0, 1.35, 2.7, 4.6))):
            p.add(piano(m + octave, 0.55, 3.2, 0.6, 0.7), at + dt, 0.15 - 0.1 * k, g, 0.8)
    for b, m in ((3, 74), (6, 69), (15, 76), (19, 62), (22, 69), (31, 74), (34, 81)):
        p.add(piano(m, 0.4, 2.5, 0.6, 0.8), b * bar + 1.7, p.rnd.uniform(-0.5, 0.5), 0.16, 0.85)
    return p


def cinder():
    """Ashfall. D dorian, 60: glass pads, dry soft ticks like falling ash,
    sparse muted plucks; the motif in plucks (G, E, A, G over C, the dorian's
    own major)."""
    bar = 4.0
    p = Piece("cinder", bar * 48, 202, rt60=4.5, wet=0.4, damp=4200.0)
    chords = [([62, 65, 69, 76], 38), ([62, 67, 71, 76], 43), ([60, 64, 67, 69], 45), ([60, 62, 67, 76], 36)]
    motif_bars = (8, 24, 40)
    for c in range(12):
        tones, root = chords[c % 4]
        t = c * 4 * bar
        for j, m in enumerate(tones):
            p.add(pad(m, bar * 4 - 0.5, GLASS, 2.5, 3.0, 0, 5.0, m), t + 0.15 * j, -0.6 + 0.4 * j, 0.045, 0.55)
            p.add(pad(m + 12, bar * 4 - 0.5, GLASS, 3.5, 3.0, 0, 4.0, m + 12), t + 1.0 + 0.2 * j, 0.6 - 0.4 * j, 0.012, 0.8)
        p.add(pad(root, bar * 4 - 0.5, SOFT, 1.5, 2.5, 600.0, 3.0, root), t, 0.0, 0.16, 0.2)
        p.add(pad(root + 12, bar * 4 - 0.5, SOFT, 2.0, 2.5, 900.0, 3.0, root + 12), t, 0.0, 0.05, 0.3)
    for b in range(48):
        tones, _ = chords[(b // 4) % 4]
        if b in motif_bars or b - 1 in motif_bars:
            continue
        for e in range(8):
            if p.rnd.random() < (0.12 if b % 4 == 0 else 0.22):
                m = p.rnd.choice(tones) + p.rnd.choice((0, 0, 12))
                p.add(pluck(m, round(p.rnd.uniform(0.5, 0.9), 1)), b * bar + e * 0.5, p.rnd.uniform(-0.5, 0.5), 0.15, 0.35)
    t = 0.0
    while t < p.seconds:
        p.add(ash_tick(p.rnd.randrange(24), round(p.rnd.uniform(0.4, 1.0), 1)), t, p.rnd.uniform(-0.85, 0.85),
              p.rnd.uniform(0.04, 0.09), 0.25)
        t += p.rnd.expovariate(2.4)
    for b in motif_bars:
        for k, m in enumerate(motif(60)):
            p.add(pluck(m + 12, 0.8, False), b * bar + k * 1.0, 0.1, 0.22, 0.5)
            p.add(pluck(m, 0.6, False), b * bar + k * 1.0 + 0.012, -0.1, 0.10, 0.5)
    return p


def basalt():
    """Gold Pillars. A minor, 96: a geometric marimba ostinato over walking
    pizzicato, steady and ordered; the motif on marimba (G, E, A, G)."""
    beat = 60.0 / 96.0
    bar = beat * 4
    p = Piece("basalt", bar * 72, 303, rt60=2.8, wet=0.28, damp=5000.0)
    prog = [([57, 60, 64], 45), ([53, 57, 60], 41), ([48, 52, 55], 48), ([55, 59, 62], 43)]
    patterns = ([0, 2, 4, 2, 5, 2, 4, 2], [0, 3, 1, 4, 2, 5, 3, 6], [5, 4, 3, 2, 4, 3, 2, 1], [0, 2, 4, 6, 4, 2, 0, 2])
    accents = [1.0, 0.5, 0.7, 0.5, 0.85, 0.5, 0.7, 0.55]
    motif_bars = {24: 0, 44: 12, 60: 12}
    for b in range(72):
        cyc = b // 8
        tones, root = prog[(b // 2) % 4]
        line = sorted(set([m for m in tones] + [m + 12 for m in tones] + [m + 24 for m in tones if m + 24 < 86]))
        t0 = b * bar
        thin = cyc in (0, 4, 8)
        if b in motif_bars:
            for k, m in enumerate(motif(60)):
                g = 0.34 if k < 3 else 0.3
                p.add(marimba(m + 12 + motif_bars[b], 0.9), t0 + k * beat, 0.0, g, 0.3)
                p.add(bell(m + 24 + motif_bars[b], 0.6, 1.6), t0 + k * beat, 0.3, 0.035, 0.5)
        else:
            pat = patterns[cyc % 4]
            for e in range(8):
                if thin and e % 2 == 1:
                    continue
                m = line[pat[e] % len(line)]
                v = round(accents[e] * (0.75 if thin else 0.9), 2)
                p.add(marimba(m, v), t0 + e * beat / 2, -0.35 + 0.1 * (pat[e] % 7), 0.2, 0.25)
        walk = [root, root, root + 7, root + 12 if b % 2 else root + 5]
        for q in range(4):
            if thin and q % 2:
                continue
            p.add(pizz(walk[q] - 12 if walk[q] > 52 else walk[q], 0.85 if q == 0 else 0.65), t0 + q * beat, 0.1, 0.3, 0.2)
        if b % 2 == 0 and cyc not in (0, 8):
            for j, m in enumerate(tones):
                p.add(strings(m, bar * 2 - 0.2, 1.0, 1.2, 1800.0, 0.003, m), t0, -0.5 + 0.5 * j, 0.035 if cyc != 4 else 0.05, 0.5)
    return p


def mossbed():
    """Green Hollow. F major, 66: warm cello, a soft clarinet, pads that
    breathe in and out; the motif on clarinet over cello (C, A, D, C)."""
    bar = 4 * 60.0 / 66.0
    p = Piece("mossbed", bar * 48, 404, rt60=3.6, wet=0.38, damp=3800.0)
    prog = [([57, 60, 64, 65], 41), ([57, 60, 62, 65], 38), ([57, 58, 62, 65], 46), ([55, 60, 65], 36)]
    for c in range(24):
        tones, root = prog[c % 4]
        t = c * 2 * bar
        last = (c % 4 == 3)
        for j, m in enumerate(tones):
            p.add(pad(m, bar * 2 - 0.3, WARM, 1.6, 2.0, 1600.0, 6.0, m), t + 0.1 * j, -0.6 + 0.4 * j, 0.03, 0.5)
        if last:   # sus4 to 3
            p.add(pad(64, bar - 0.2, WARM, 0.8, 1.5, 1600.0, 6.0, 64), t + bar, 0.2, 0.035, 0.5)
        p.add(cello(root + 12 if root < 38 else root, bar * 1.0, 0.8), t, -0.2, 0.15, 0.3)
        p.add(cello(root + 7 + (12 if root < 38 else 0), bar * 0.9, 0.65), t + bar, -0.2, 0.12, 0.3)
    # Breath: a soft swell under it all, two bars in, two bars out.
    p.drone(53, SOFT, 0.05, 0.0, 0.5, 12, 0.8, 1000.0)
    p.drone(60, SOFT, 0.025, 0.3, 0.6, 12, 0.85, 1400.0, phase=0.25)
    phrases = {
        1: [(0, 72, 1.0), (1, 69, 1.0), (2, 74, 1.0), (3, 72, 3.5)],           # the motif
        3: [(0, 69, 1.0), (1, 67, 0.5), (1.5, 65, 0.5), (2, 67, 2.0), (4, 69, 1.0), (5, 70, 1.0), (6, 69, 2.0)],
        4: [(0, 65, 2.0), (2, 67, 1.0), (3, 69, 3.0), (6, 72, 1.0), (7, 70, 2.0)],
        5: [(0, 60, 1.0), (1, 57, 1.0), (2, 62, 1.0), (3, 60, 3.5)],           # the motif, an octave down
        7: [(0, 72, 1.5), (1.5, 74, 0.5), (2, 72, 1.0), (3, 69, 1.0), (4, 67, 2.0), (6, 65, 2.0)],
    }
    beat = bar / 4
    for cyc, notes in phrases.items():
        t0 = cyc * 8 * bar
        for at, m, d in notes:
            p.add(clarinet(m, d * beat * 0.95, 0.85), t0 + at * beat, 0.15, 0.16, 0.45)
    return p


def fungal():
    """Glow Forest. F lydian, 84: kalimba patterns, glassy bells, whole-tone
    turns; the motif on kalimba (C, A, D, C)."""
    beat = 60.0 / 84.0
    bar = beat * 4
    p = Piece("fungal", bar * 64, 505, rt60=3.4, wet=0.35, damp=5500.0)
    prog = [([53, 57, 60, 64], 41), ([53, 55, 59, 62], 43), ([52, 55, 59, 62], 40), ([53, 57, 59, 64], 41)]
    whole = [65, 67, 69, 71, 73, 75, 77, 79]
    motif_bars = (16, 48)
    for b in range(64):
        tones, root = prog[(b // 2) % 4]
        t0 = b * bar
        cyc = b // 8
        if b % 2 == 0:
            for j, m in enumerate(tones):
                p.add(pad(m + 12, bar * 2 - 0.2, SOFT, 1.2, 1.6, 2400.0, 6.0, m), t0 + 0.05 * j, -0.5 + 0.33 * j, 0.025, 0.5)
            p.add(pad(root, bar * 2 - 0.2, SOFT, 0.6, 1.2, 700.0, 3.0, root), t0, 0.0, 0.12, 0.2)
        if b in motif_bars:
            for k, m in enumerate(motif(65)):
                p.add(kalimba(m + 12, 0.95), t0 + k * beat, 0.0, 0.3, 0.4)
                p.add(bell(m + 24, 0.5, 2.0), t0 + k * beat + 0.01, 0.35, 0.04, 0.6)
            continue
        if b % 8 == 7 and cyc % 2 == 1:
            for k, m in enumerate(whole):
                p.add(kalimba(m + (0 if cyc % 4 == 1 else -12), 0.7), t0 + k * beat / 2, -0.6 + 0.17 * k, 0.15, 0.4)
            continue
        line = [m + 12 for m in tones] + [m + 24 for m in tones[:2]]
        for e in range(8):
            keep = e in (0, 3, 6) or p.rnd.random() < (0.35 if cyc in (0, 7) else 0.55)
            if keep:
                m = line[(e * 3 + b) % len(line)]
                p.add(kalimba(m, round(p.rnd.uniform(0.55, 0.85), 1)), t0 + e * beat / 2, p.rnd.uniform(-0.6, 0.6), 0.15, 0.35)
            if p.rnd.random() < 0.08:
                p.add(bell(p.rnd.choice(tones) + 36, 0.5, 1.8), t0 + e * beat / 2 + beat / 4, p.rnd.uniform(-0.9, 0.9), 0.03, 0.8)
    return p


def crystal():
    """Singing Crystals. E lydian, 72: glass harmonica chords that tremble,
    crystalline harmonics, a singing-bowl drone; the motif on glass harmonica
    (B, G#, C#, B)."""
    bar = 4 * 60.0 / 72.0
    p = Piece("crystal", bar * 54, 606, rt60=6.0, wet=0.5, damp=6000.0)
    prog = [[64, 68, 71, 75], [64, 66, 70, 73], [61, 64, 68, 71], [59, 63, 66, 71], [64, 68, 71, 75, 78], [68, 71, 75, 78]]
    p.drone(40, SOFT, 0.10, 0.0, 0.35, 3, 0.5, 700.0, detune_cycles=36)
    p.drone(52, GLASS, 0.035, -0.3, 0.6, 5, 0.6, 0, detune_cycles=54, phase=0.4)
    for c in range(18):
        tones = prog[c % 6]
        t = c * 3 * bar
        for j, m in enumerate(tones):
            p.add(glass_harmonica(m, bar * 3 - 0.8, 1.0), t + 0.35 * j, -0.6 + 0.3 * j, 0.05, 0.6)
    t = 1.0
    while t < p.seconds:
        tones = prog[int(t / (3 * bar)) % 6]
        m = p.rnd.choice(tones) + p.rnd.choice((12, 24, 24))
        p.add(ping(m, 1.0), t, p.rnd.uniform(-0.9, 0.9), p.rnd.uniform(0.02, 0.045), 0.8)
        t += p.rnd.uniform(0.9, 2.4)
    for b in (18, 45):
        for k, m in enumerate(motif(64)):
            p.add(glass_harmonica(m + 12, 1.6 if k < 3 else 3.2, 1.0), b * bar + k * 1.25, 0.1, 0.13, 0.7)
    return p


def flooded():
    """Deep Water. A minor, 48: a muffled choir, slow harp arpeggios, single
    piano drops, a very long reverb; the motif in harp harmonics (G, E, A, G)."""
    bar = 5.0
    p = Piece("flooded", bar * 40, 707, rt60=9.0, wet=0.62, damp=2600.0)
    prog = [([57, 60, 64], 45), ([53, 57, 60, 64], 41), ([50, 53, 57, 64], 38), ([52, 55, 59, 62], 40)]
    for c in range(20):
        tones, root = prog[c % 4]
        t = c * 2 * bar
        for j, m in enumerate(tones):
            p.add(choir(m, bar * 2 - 0.5, 2.6, 3.0, 1100.0, 0), t + 0.3 * j, -0.5 + 0.33 * j, 0.06, 0.6)
        p.add(pad(root, bar * 2 - 0.3, SOFT, 2.0, 2.5, 500.0, 3.0, root), t, 0.0, 0.14, 0.3)
        if c % 5 not in (2,):
            up = c % 2 == 0
            arp = [m + 12 * o for o in (0, 1) for m in sorted(tones)]
            arp = arp if up else arp[::-1]
            step = bar / len(arp) * (1.0 if len(arp) > 6 else 0.9)
            for k, m in enumerate(arp):
                p.add(harp(m, 0.7), t + bar * (0 if up else 1) + k * step, -0.5 + k / len(arp), 0.12, 0.6)
    t = 2.0
    while t < p.seconds:
        m = p.rnd.choice([81, 76, 84, 79, 72])
        p.add(piano(m, 0.35, 2.0, 0.6, 0.5), t, p.rnd.uniform(-0.7, 0.7), 0.10, 0.95)
        t += p.rnd.uniform(4.0, 9.0)
    for b in (9, 29):
        for k, m in enumerate(motif(72)):
            p.add(flageolet(m, 1.0), b * bar + k * 1.6, 0.2, 0.17, 0.8)
    return p


def workings():
    """Ghost Mine. E minor, 60: weary strings, a detuned upright piano, tape
    hiss, a pipe knocked far off by a machine that never stopped; the motif on
    the upright (D, B, E, D)."""
    bar = 4.0
    p = Piece("workings", bar * 48, 808, rt60=4.2, wet=0.42, damp=3200.0)
    prog = [([52, 55, 59], 40), ([48, 52, 55, 59], 36), ([45, 48, 52, 55], 45), ([47, 52, 54], 47)]
    for c in range(24):
        tones, root = prog[c % 4]
        t = c * 2 * bar
        for j, m in enumerate(tones):
            p.add(strings(m + 12 if m < 50 else m, bar * 2 - 0.4, 1.8, 2.4, 1500.0, 0.004, m), t + 0.2 * j, -0.6 + 0.4 * j, 0.06, 0.45)
        p.add(cello(root if root > 38 else root + 12, bar * 2 - 0.6, 0.75), t, -0.1, 0.12, 0.3)
        if c % 4 == 3:   # sus4 to 3
            p.add(strings(63, bar - 0.4, 0.8, 2.0, 1500.0, 0.004, 63), t + bar, 0.2, 0.06, 0.45)
    p.hiss(0.006)
    for b, octave in ((8, 0), (24, 0), (40, -12)):
        for k, (m, dt) in enumerate(zip(motif(55), (0.0, 1.0, 2.0, 3.4))):
            p.add(piano(m + 12 + octave, 0.6, 2.8, 7.0, 0.3), b * bar + dt, 0.2, 0.28, 0.45)
    for b in range(48):
        if b in (8, 24, 40) or p.rnd.random() > 0.3:
            continue
        tones, _ = prog[(b // 2) % 4]
        p.add(piano(p.rnd.choice(tones) + 12, 0.45, 2.0, 7.0, 0.3), b * bar + p.rnd.choice((0.0, 1.0, 2.0, 2.5)), p.rnd.uniform(-0.4, 0.4), 0.16, 0.45)
    for b in range(14, 34):
        fade = min(1.0, (b - 13) / 4.0, (34 - b) / 4.0)
        for q in (0, 2):
            p.add(knock(47 if q == 0 else 54, 1.0), b * bar + q * 1.0, -0.65, 0.05 * fade, 0.8)
    return p


def quiet():
    """Pitch Black. B, no mode: one held tone, near silence, pings that echo
    away, and once, a voice-like pad sings the motif (F#, D#, G#, F#)."""
    p = Piece("quiet", 192.0, 909, rt60=8.0, wet=0.55, damp=2600.0)
    p.drone(35, WARM, 0.22, 0.0, 0.25, 2, 0.5, 300.0, detune_cycles=4)
    p.drone(47, SOFT, 0.05, 0.0, 0.5, 3, 0.75, 600.0, phase=0.5)
    for i, (t, m) in enumerate(((8.0, 95), (31.0, 90), (52.0, 83), (77.0, 95), (122.0, 90), (146.0, 83), (170.0, 90))):
        for e in range(5):
            p.add(ping(m, 1.0), t + e * 0.56, (0.7 if (e + i) % 2 else -0.7) * (1 - e * 0.1), 0.06 * 0.5 ** e, 0.6)
    for k, (m, dt) in enumerate(zip(motif(59), (0.0, 3.0, 6.0, 9.2))):
        p.add(choir(m, 3.6 if k < 3 else 6.0, 1.2, 3.5, 2200.0, 1, True), 92.0 + dt, 0.0, 0.16, 0.7)
    return p


PIECES = {"hearth": hearth, "cinder": cinder, "basalt": basalt, "mossbed": mossbed, "fungal": fungal,
          "crystal": crystal, "flooded": flooded, "workings": workings, "quiet": quiet}
# How loud each loop sits (RMS, dBFS): quiet throughout, Pitch Black quietest.
TARGET_DB = {"quiet": -27.0, "hearth": -24.0, "flooded": -23.5}
PEAK = 0.7   # never above -3 dBFS


# ------------------------------------------------------------------ mastering, files, analysis

def master(key, L, R):
    target = TARGET_DB.get(key, -22.0)
    rms = math.sqrt((sum(map(mul, L, L)) + sum(map(mul, R, R))) / (2 * len(L)))
    g = 10 ** (target / 20.0) / max(rms, 1e-9)
    L = scale(L, g)
    R = scale(R, g)
    top = max(max(map(abs, L)), max(map(abs, R)))
    if top > PEAK:
        # A soft knee above 0.5: only the rare peaks are touched.
        knee = PEAK - 0.5
        def soft(v):
            a = abs(v)
            if a <= 0.5:
                return v
            k = 0.5 + knee * math.tanh((a - 0.5) / knee)
            return k if v > 0 else -k
        L = [soft(v) for v in L]
        R = [soft(v) for v in R]
    return L, R


def write_ogg(key, L, R):
    os.makedirs(OUT, exist_ok=True)
    inter = [0.0] * (2 * len(L))
    inter[0::2] = L
    inter[1::2] = R
    pcm = array("h", [int(max(-1.0, min(1.0, v)) * 32767) for v in inter])
    if sys.byteorder != "little":
        pcm.byteswap()
    with tempfile.TemporaryDirectory() as tmp:
        wav = os.path.join(tmp, key + ".wav")
        with wave.open(wav, "wb") as w:
            w.setnchannels(2); w.setsampwidth(2); w.setframerate(RATE); w.writeframes(pcm.tobytes())
        dst = os.path.join(OUT, key + ".ogg")
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wav, "-c:a", "libvorbis", "-q:a", QUALITY,
                        "-map_metadata", "-1", "-fflags", "+bitexact", "-flags:a", "+bitexact", dst], check=True)


def decode(path):
    raw = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", path, "-f", "s16le", "-ac", "2", "-ar", str(RATE), "-"],
                         check=True, capture_output=True).stdout
    a = array("h")
    a.frombytes(raw)
    if sys.byteorder != "little":
        a.byteswap()
    return [v / 32768.0 for v in a[0::2]], [v / 32768.0 for v in a[1::2]]


def analyse(key, expect_n=None):
    """Listens with numbers: length, level, peak, clipping and the loop seam.
    The seam must be no bigger a step than the music itself makes, and the
    level just before the end must match the level just after the start."""
    path = os.path.join(OUT, key + ".ogg")
    L, R = decode(path)
    n = len(L)
    problems = []
    secs = n / RATE
    if not 120.0 <= secs <= 240.0:
        problems.append(f"length {secs:.1f} s is outside 2 to 4 minutes")
    if expect_n is not None and abs(n - expect_n) > 0:
        problems.append(f"decoded {n} samples, rendered {expect_n}")
    rms = math.sqrt((sum(map(mul, L, L)) + sum(map(mul, R, R))) / (2 * n))
    rms_db = 20 * math.log10(max(rms, 1e-9))
    peak = max(max(map(abs, L)), max(map(abs, R)))
    peak_db = 20 * math.log10(max(peak, 1e-9))
    clipped = sum(1 for v in L if abs(v) > 0.999) + sum(1 for v in R if abs(v) > 0.999)
    if peak_db > -1.0 or clipped:
        problems.append(f"peak {peak_db:.1f} dBFS, {clipped} clipped samples")
    if not -32.0 <= rms_db <= -18.0:
        problems.append(f"level {rms_db:.1f} dBFS is not quiet and steady")
    seam = []
    for ch in (L, R):
        steps = sorted(abs(ch[i] - ch[i - 1]) for i in range(1, n, 7))
        p999 = steps[int(len(steps) * 0.999)]
        jump = abs(ch[0] - ch[-1])
        seam.append((jump, p999))
        if jump > max(p999, 0.002):
            problems.append(f"loop seam step {jump:.4f} is larger than the music's own (99.9th pct {p999:.4f})")
    # The level across the seam may change no more than the music changes
    # anywhere else: 2 s before against 2 s after, at every second.
    w = n_of(2.0)
    win = n_of(1.0)
    mono = list(map(add, L, R))
    sq = [sum(map(mul, mono[i:i + win], mono[i:i + win])) for i in range(0, n - win + 1, win)]
    def db(e):
        return 10 * math.log10(max(e, 1e-12))
    m = len(sq)
    changes = sorted(abs(db(sq[i - 2] + sq[i - 1]) - db(sq[i] + sq[i + 1])) for i in range(2, m - 1))
    allowed = changes[int(len(changes) * 0.95)] + 0.5
    end_db = db(sq[-2] + sq[-1]) - db(2 * win * 4) / 1.0
    start_db = db(sq[0] + sq[1]) - db(2 * win * 4) / 1.0
    if abs(end_db - start_db) > allowed:
        problems.append(f"level jumps {end_db - start_db:+.1f} dB across the seam (the music's own changes: up to {allowed:.1f} dB)")
    levels = sorted(db(e / (win * 4)) for e in sq)
    spread = f"1 s windows {levels[0]:.0f}/{levels[len(levels) // 2]:.0f}/{levels[-1]:.0f} dB"
    size = os.path.getsize(path)
    print(f"  {key:9s} {secs:6.1f} s  {size / 1e6:5.2f} MB  rms {rms_db:6.1f} dBFS  peak {peak_db:5.1f} dBFS  "
          f"seam {max(s[0] for s in seam):.4f} (music {min(s[1] for s in seam):.4f})  across {end_db - start_db:+.1f} dB (allowed {allowed:.1f})  {spread}"
          + ("" if not problems else "  PROBLEM: " + "; ".join(problems)))
    return problems, size


def main(argv):
    check_only = "--check" in argv
    keys = [a for a in argv if not a.startswith("--")] or list(PIECES)
    rendered = {}
    if not check_only:
        for key in keys:
            print("rendering", key, "...", flush=True)
            piece = PIECES[key]()
            L, R = piece.render()
            L, R = master(key, L, R)
            write_ogg(key, L, R)
            rendered[key] = len(L)
            _cache.clear()
    print("analysis:")
    total = 0
    bad = []
    for key in keys:
        problems, size = analyse(key, rendered.get(key))
        total += size
        if problems:
            bad.append(key)
    print(f"  total {total / 1e6:.2f} MB in {len(keys)} loops")
    if bad:
        print("PROBLEMS in:", ", ".join(bad))
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
