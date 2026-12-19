#!/usr/bin/env python3
"""Synthesizes every sound effect and ambience loop of the game (standard
library only), so all audio is original and reproducible. Fixed seeds: the
same files come out every time. Run: python3 tools/audio/make_sounds.py"""
import math, os, random, struct, wave

RATE = 22050
OUT = os.path.join(os.path.dirname(__file__), "..", "..", "game", "assets", "audio")


def save(name, samples, peak=0.9):
    top = max(1e-9, max(abs(s) for s in samples))
    scale = peak / top
    data = b"".join(struct.pack("<h", int(max(-1.0, min(1.0, s * scale)) * 32767)) for s in samples)
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(RATE); w.writeframes(data)


def n(seconds):
    return int(seconds * RATE)


class Noise:
    """White noise through a one-pole low-pass and high-pass: cheap coloured noise."""
    def __init__(self, seed, low=0.2, high=0.0):
        self.r = random.Random(seed); self.low = low; self.high = high; self.a = 0.0; self.b = 0.0
    def __call__(self):
        x = self.r.uniform(-1, 1)
        self.a += self.low * (x - self.a)
        self.b += self.high * (self.a - self.b)
        return self.a - self.b


def env(t, attack, decay):
    return min(1.0, t / attack) * math.exp(-t / decay) if t >= 0 else 0.0


def tone(freq, t, shape=0.0):
    s = math.sin(TAU * freq * t)
    return s + shape * math.sin(TAU * freq * 2 * t) * 0.5 + shape * math.sin(TAU * freq * 3 * t) * 0.25


TAU = math.tau


def make(seconds, fn):
    return [fn(i / RATE) for i in range(n(seconds))]


def loopable(samples, fade=0.5):
    """Crossfades the tail into the head so the loop has no click."""
    f = n(fade); body = samples[:-f]; tail = samples[-f:]
    for i in range(f):
        k = i / f
        body[i] = body[i] * k + tail[i] * (1.0 - k)
    return body


def step(seed):
    nz = Noise(seed, 0.25, 0.02)
    return make(0.14, lambda t: nz() * env(t, 0.004, 0.03) * 0.8 + tone(90, t) * env(t, 0.002, 0.02) * 0.5)


def jump():
    nz = Noise(3, 0.12)
    return make(0.22, lambda t: nz() * env(t, 0.02, 0.07) * 0.6 + tone(180 + 500 * t, t) * env(t, 0.01, 0.05) * 0.25)


def land():
    nz = Noise(4, 0.2, 0.01)
    return make(0.3, lambda t: nz() * env(t, 0.003, 0.06) + tone(60 - 40 * t, t) * env(t, 0.002, 0.07) * 0.9)


def whoosh():
    nz = Noise(5, 0.5, 0.2)
    def f(t):
        nz.low = 0.15 + 0.6 * math.sin(math.pi * min(1.0, t / 0.2))
        return nz() * math.sin(math.pi * min(1.0, t / 0.22)) ** 2
    return make(0.22, f)


def clink():
    nz = Noise(6, 0.9, 0.5)
    return make(0.35, lambda t: nz() * env(t, 0.001, 0.012) * 0.9
        + (tone(2140, t) + 0.6 * tone(3170, t) + 0.4 * tone(4410, t)) * env(t, 0.001, 0.07) * 0.35)


def thunk():
    nz = Noise(7, 0.3, 0.02)
    return make(0.3, lambda t: nz() * env(t, 0.002, 0.04) + tone(140, t) * env(t, 0.002, 0.05) * 0.7)


def rubble_break():
    nz = Noise(8, 0.35, 0.02); r = random.Random(8)
    hits = [(r.uniform(0.0, 0.55), r.uniform(80, 220), r.uniform(0.3, 1.0)) for _ in range(14)]
    def f(t):
        s = nz() * env(t, 0.004, 0.22) * 1.2
        for at, fr, amp in hits:
            s += tone(fr, t - at) * env(t - at, 0.002, 0.035) * amp * 0.6
        return s
    return make(0.9, f)


def chime(base):
    return make(0.9, lambda t: (tone(base, t) + 0.5 * tone(base * 2.01, t) + 0.3 * tone(base * 3.02, t)
        + 0.2 * tone(base * 4.2, t)) * env(t, 0.003, 0.25) * 0.5)


def crumble():
    nz = Noise(9, 0.18, 0.01); r = random.Random(9)
    hits = [(r.uniform(0.0, 0.8), r.uniform(60, 160)) for _ in range(18)]
    def f(t):
        s = nz() * min(1.0, t / 0.1) * math.exp(-t / 0.4)
        for at, fr in hits:
            s += tone(fr, t - at) * env(t - at, 0.002, 0.03) * 0.5
        return s
    return make(1.2, f)


def beacon():
    notes = [220.0, 277.2, 329.6, 440.0, 554.4]
    def f(t):
        s = 0.0
        for i, fr in enumerate(notes):
            s += tone(fr, t - i * 0.14, 0.3) * env(t - i * 0.14, 0.02, 0.9) * 0.25
        return s + tone(55, t) * env(t, 0.05, 0.8) * 0.4
    return make(2.6, f)


def recall():
    nz = Noise(10, 0.3, 0.1)
    def f(t):
        up = min(1.0, t / 0.9)
        return (tone(160 + 900 * up * up, t, 0.4) * 0.3 + nz() * 0.5) * math.sin(math.pi * min(1.0, t / 1.1)) \
            + tone(880, t - 0.9) * env(t - 0.9, 0.005, 0.25) * 0.4
    return make(1.5, f)


def click(freq, length):
    return make(length, lambda t: tone(freq, t, 0.2) * env(t, 0.002, length / 4))


def pickup():
    return make(0.6, lambda t: tone(392, t, 0.3) * env(t, 0.004, 0.12) * 0.4 + tone(587.3, t - 0.1, 0.3) * env(t - 0.1, 0.004, 0.2) * 0.4)


def mumble():
    """One syllable of a voice: a buzzy tone through two moving formants. Pitched per speaker in the game."""
    def f(t):
        pitch = 150 * (1.0 + 0.08 * math.sin(TAU * 9 * t))
        buzz = sum(math.sin(TAU * pitch * k * t) / k for k in range(1, 9))
        form = 0.6 + 0.4 * math.sin(TAU * (650 - 900 * t) * t)
        return buzz * form * math.sin(math.pi * min(1.0, t / 0.085)) ** 1.5
    return make(0.085, f)


def radio():
    nz = Noise(11, 0.9, 0.4)
    return make(0.16, lambda t: nz() * env(t, 0.002, 0.04) + tone(1200, t) * env(t, 0.001, 0.015) * 0.5)


def creak():
    def f(t):
        fr = 190 + 60 * math.sin(TAU * 1.3 * t) + 25 * math.sin(TAU * 31 * t)
        saw = 2.0 * ((fr * t) % 1.0) - 1.0
        return saw * math.sin(math.pi * min(1.0, t / 1.1)) ** 2 * (0.6 + 0.4 * math.sin(TAU * 17 * t))
    return make(1.1, f)


def snap():
    nz = Noise(12, 0.8, 0.1)
    return make(0.8, lambda t: nz() * env(t, 0.001, 0.03) * 1.2 + tone(900 - 700 * min(1, t * 3), t, 0.5) * env(t, 0.001, 0.18) * 0.6
        + tone(70, t) * env(t, 0.002, 0.2) * 0.8)


def thud():
    nz = Noise(13, 0.12, 0.005)
    return make(1.6, lambda t: nz() * env(t, 0.004, 0.25) * 1.3 + tone(48 - 14 * min(1, t), t) * env(t, 0.003, 0.4) * 1.2)


def wind(seed, low, gust, length=8.0):
    nz = Noise(seed, low, 0.01); slow = Noise(seed + 50, 0.0006)
    def f(t):
        g = 0.55 + gust * slow() * 9.0
        nz.low = low * (0.7 + 0.6 * max(0.0, min(1.0, g)))
        return nz() * max(0.15, min(1.0, g))
    return loopable(make(length + 0.5, f))


def cave():
    nz = Noise(20, 0.02, 0.002); r = random.Random(20)
    drips = [(r.uniform(0.3, 11.5), r.uniform(900, 1700)) for _ in range(7)]
    def f(t):
        s = nz() * 2.2 + tone(46, t) * 0.10 * (0.6 + 0.4 * math.sin(TAU * t / 6.0)) + tone(69.3, t) * 0.05 * (0.5 + 0.5 * math.sin(TAU * t / 4.0))
        for at, fr in drips:
            d = t - at
            if 0 <= d < 0.4:
                s += tone(fr + 600 * d, d) * env(d, 0.002, 0.05) * 0.12
        return s
    return loopable(make(12.5, f))


def lava():
    nz = Noise(21, 0.05, 0.004); r = random.Random(21)
    pops = [(r.uniform(0.2, 7.6), r.uniform(70, 150)) for _ in range(16)]
    def f(t):
        s = nz() * 1.6 * (0.7 + 0.3 * math.sin(TAU * t / 4.0))
        for at, fr in pops:
            d = t - at
            if 0 <= d < 0.3:
                s += tone(fr + 80 * d, d) * env(d, 0.01, 0.06) * 0.35
        return s
    return loopable(make(8.5, f))


def engine():
    nz = Noise(22, 0.1, 0.01)
    def f(t):
        saw = 2.0 * ((44 * t) % 1.0) - 1.0
        return saw * 0.35 * (0.8 + 0.2 * math.sin(TAU * 11 * t)) + tone(88, t) * 0.2 + nz() * 0.5
    return loopable(make(4.5, f))


def winch():
    nz = Noise(23, 0.3, 0.05)
    def f(t):
        tick = env((t * 9.0) % 1.0 / 9.0, 0.001, 0.008)
        return tone(110, t, 0.6) * 0.2 * (0.8 + 0.2 * math.sin(TAU * 6 * t)) + nz() * 0.25 + tone(1500, t) * tick * 0.15
    return loopable(make(4.5, f))


def heartbeat():
    def f(t):
        d = t % 1.0
        return tone(52, d) * env(d, 0.004, 0.07) + tone(46, d - 0.28) * env(d - 0.28, 0.004, 0.09) * 0.8
    return make(4.0, f)


def beat():
    return make(0.5, lambda t: tone(52, t) * env(t, 0.004, 0.07) + tone(46, t - 0.2) * env(t - 0.2, 0.004, 0.09) * 0.8)


def splash():
    nz = Noise(40, 0.35, 0.03); hiss = Noise(41, 0.9, 0.5)
    return make(1.3, lambda t: nz() * env(t, 0.005, 0.16) * 1.4 + hiss() * env(t - 0.03, 0.02, 0.35) * 0.5
        + tone(70 - 30 * min(1.0, t * 2), t) * env(t, 0.003, 0.12) * 0.9)


def stroke():
    """One swimming stroke: water pushed aside, soft and short."""
    nz = Noise(44, 0.2, 0.02); hiss = Noise(45, 0.7, 0.3)
    return make(0.55, lambda t: nz() * env(t, 0.05, 0.15) * 1.2 + hiss() * env(t - 0.06, 0.04, 0.12) * 0.22
        + tone(95 - 25 * min(1.0, t * 3), t) * env(t, 0.03, 0.1) * 0.25)


def cine_boom():
    """The black bars close at a pylon: a deep, soft boom with air behind it."""
    nz = Noise(60, 0.05, 0.004)
    return make(3.4, lambda t: tone(46 - 10 * min(1.0, t * 1.5), t) * env(t, 0.02, 0.9) * 0.9
        + tone(92, t) * env(t, 0.03, 0.5) * 0.18 + nz() * env(t - 0.05, 0.3, 1.1) * 1.6)


def cine_air():
    """The camera in flight over a level: moving air and a held low note (loops)."""
    nz = Noise(61, 0.1, 0.01); hiss = Noise(62, 0.45, 0.15)
    def f(t):
        swell = 0.8 + 0.2 * math.sin(TAU * t / 3.25)
        return (nz() * 1.6 * swell + hiss() * 0.3 * (0.7 + 0.3 * math.sin(TAU * t / 2.17 + 1.0))
            + tone(55, t) * 0.22 + tone(82.4, t) * 0.12 * swell)
    return loopable(make(6.5, f))


def vent():
    """Warm air rising out of a crack: a breathy roar, a low rumble, embers ticking."""
    nz = Noise(50, 0.12, 0.01); hiss = Noise(51, 0.6, 0.2); r = random.Random(50)
    ticks = [r.uniform(0.1, 5.9) for _ in range(30)]
    def f(t):
        swell = 0.75 + 0.25 * math.sin(TAU * t / 3.0) * math.sin(TAU * t / 1.3 + 0.4)
        s = nz() * 1.5 * swell + hiss() * 0.25 * swell + tone(41, t) * 0.25 * swell
        for at in ticks:
            d = t - at
            if 0 <= d < 0.03:
                s += tone(2600 + 900 * math.sin(at * 7), d) * env(d, 0.001, 0.006) * 0.25
        return s
    return loopable(make(6.5, f))


def breath():
    """A vent breathing out: a deep whoomph that opens into a roar."""
    nz = Noise(52, 0.08, 0.006); hiss = Noise(53, 0.5, 0.1)
    return make(1.6, lambda t: nz() * env(t, 0.12, 0.5) * 1.8 + hiss() * env(t - 0.1, 0.2, 0.45) * 0.35
        + tone(38 + 20 * min(1.0, t * 3), t) * env(t, 0.05, 0.35) * 0.8)


def glass():
    """Boots on black glass: a short bright tick with a little ring."""
    return make(0.35, lambda t: (tone(3150, t) * 0.5 + tone(4720, t) * 0.3 + tone(1890, t) * 0.4) * env(t, 0.001, 0.05))


def grind():
    """A column of stone rising in its socket: a deep slow rumble with grit in it."""
    nz = Noise(60, 0.05, 0.004); grit = Noise(61, 0.5, 0.15); r = random.Random(60)
    pops = [r.uniform(0.1, 4.9) for _ in range(40)]
    def f(t):
        s = nz() * 1.6 + grit() * 0.22 * (0.6 + 0.4 * math.sin(TAU * t * 0.7)) + tone(33, t) * 0.35
        for at in pops:
            d = t - at
            if 0 <= d < 0.02:
                s += tone(900 + 400 * math.sin(at * 11), d) * env(d, 0.001, 0.005) * 0.3
        return s
    return loopable(make(5.5, f))


def ring_catch():
    """The pick biting a steel ring: a hard clank, the ring humming, the chain shaking."""
    r = random.Random(70)
    links = [0.02 + i * 0.045 + r.uniform(-0.01, 0.01) for i in range(7)]
    def f(t):
        s = (tone(1240, t) * 0.5 + tone(1863, t) * 0.35 + tone(2790, t) * 0.2) * env(t, 0.001, 0.25)
        s += tone(310, t) * env(t, 0.001, 0.06) * 0.8
        for i, at in enumerate(links):
            d = t - at
            if 0 <= d < 0.05:
                s += tone(2100 + 300 * i, d) * env(d, 0.001, 0.012) * (0.35 - i * 0.04)
        return s
    return make(0.9, f)


def chain():
    """A chain swinging round at the end of a sway: a few soft links."""
    r = random.Random(71)
    links = [i * 0.05 + r.uniform(0.0, 0.015) for i in range(4)]
    def f(t):
        s = 0.0
        for i, at in enumerate(links):
            d = t - at
            if 0 <= d < 0.05:
                s += tone(1700 + 250 * i, d) * env(d, 0.001, 0.01) * (0.3 - i * 0.05)
        return s
    return make(0.3, f)


def title_drone():
    def f(t):
        s = 0.0
        for fr, rate, amp in [(55, 0.07, 0.5), (82.4, 0.11, 0.3), (110, 0.05, 0.22), (164.8, 0.13, 0.12), (220.6, 0.09, 0.08)]:
            s += tone(fr, t, 0.15) * amp * (0.6 + 0.4 * math.sin(TAU * rate * t))
        return s
    return loopable(make(21.0, f), 1.0)


def kick():
    """A boot pushing off a moss wall: a soft, cushioned thump and a leafy rustle."""
    nz = Noise(80, 0.12, 0.01); leaf = Noise(81, 0.6, 0.3)
    return make(0.32, lambda t: nz() * env(t, 0.004, 0.05) * 0.9 + tone(110 - 60 * t, t) * env(t, 0.003, 0.05) * 0.7
                 + leaf() * env(t - 0.02, 0.01, 0.09) * 0.35)


def rustle():
    """The pick dragging through moss: a short, damp tearing hiss."""
    nz = Noise(82, 0.45, 0.12); r = random.Random(82)
    tears = [r.uniform(0.0, 0.16) for _ in range(6)]
    def f(t):
        s = nz() * env(t, 0.01, 0.08) * 0.6
        for at in tears:
            d = t - at
            if 0 <= d < 0.03:
                s += nz() * env(d, 0.001, 0.008)
        return s
    return make(0.22, f)


def drip():
    """A warm drop falling into a pool far off: a small round plink."""
    return make(0.5, lambda t: tone(1180 + 900 * math.exp(-t * 40), t) * env(t, 0.001, 0.07) * 0.6
                + tone(590, t) * env(t, 0.002, 0.12) * 0.2)


def rush():
    """Water rushing up the glass tube: a deep churning roar with bubbles (loops)."""
    nz = Noise(90, 0.09, 0.008); hiss = Noise(91, 0.55, 0.2); r = random.Random(90)
    pops = [(r.uniform(0.0, 5.9), r.uniform(300, 900)) for _ in range(40)]
    def f(t):
        swell = 0.8 + 0.2 * math.sin(TAU * t / 2.0) * math.sin(TAU * t / 0.7 + 0.5)
        s = nz() * 1.7 * swell + hiss() * 0.35 * swell + tone(48, t) * 0.2
        for at, fr in pops:
            d = t - at
            if 0 <= d < 0.05:
                s += tone(fr * (1.0 + 4.0 * d), d) * env(d, 0.002, 0.015) * 0.35
        return s
    return loopable(make(6.0, f))


def gush():
    """The tube throws the miner out of its head: a burst of water and a falling spill."""
    nz = Noise(92, 0.3, 0.02); hiss = Noise(93, 0.8, 0.4)
    return make(1.6, lambda t: nz() * env(t, 0.01, 0.3) * 1.6 + hiss() * env(t - 0.05, 0.05, 0.6) * 0.6
        + tone(60 - 20 * min(1.0, t * 2), t) * env(t, 0.005, 0.2) * 0.7)


# ------------------------------------------------------------------ the ending

def storm():
    """The blizzard at the mouth of the Sigh: a hard roar with a howl that rises and falls (loops)."""
    nz = Noise(100, 0.18, 0.01); hiss = Noise(101, 0.7, 0.3); slow = Noise(102, 0.0008)
    def f(t):
        g = max(0.25, min(1.0, 0.65 + slow() * 12.0))
        howl = math.sin(TAU * (310 + 90 * math.sin(TAU * t / 4.7)) * t) * 0.09 * g * g
        whistle = math.sin(TAU * (760 + 140 * math.sin(TAU * t / 3.1 + 1.0)) * t) * 0.03 * g
        return nz() * 1.4 * g + hiss() * 0.4 * g + howl + whistle
    return loopable(make(9.5, f))


def static():
    """The radio between words: hiss with a slow wash and small crackles (loops)."""
    nz = Noise(110, 0.85, 0.35); r = random.Random(110)
    pops = [r.uniform(0.05, 4.4) for _ in range(26)]
    def f(t):
        s = nz() * (0.7 + 0.3 * math.sin(TAU * t / 1.7)) * 0.6
        for at in pops:
            d = t - at
            if 0 <= d < 0.012:
                s += r.uniform(-1, 1) * (1.0 - d / 0.012) * 0.9
        return s
    return loopable(make(5.0, f))


def snow_step(seed):
    """A boot in deep cold snow: a dry crunch, a little squeak, a soft thump under it."""
    nz = Noise(seed, 0.55, 0.12); r = random.Random(seed)
    grains = [r.uniform(0.0, 0.11) for _ in range(14)]
    def f(t):
        s = nz() * env(t, 0.01, 0.06) * 0.5 + tone(75, t) * env(t, 0.004, 0.03) * 0.35
        for at in grains:
            d = t - at
            if 0 <= d < 0.008:
                s += nz() * (1.0 - d / 0.008) * 1.4
        s += tone(1400 + 300 * r.random(), t) * env(t - 0.03, 0.005, 0.02) * 0.04
        return s
    return make(0.22, f)


def son_theme():
    """The son's theme, answered (MUSIC.md section 3): A, F sharp, B and, only here, D.
    Soft struck notes, far off, each ringing into the next."""
    notes = [(0.0, 440.0, 1.0), (0.9, 369.99, 0.9), (1.8, 493.88, 0.95), (2.9, 587.33, 1.1)]
    def f(t):
        s = 0.0
        for at, fr, amp in notes:
            d = t - at
            if d < 0:
                continue
            ring = math.exp(-d / 1.6)
            s += amp * ring * min(1.0, d / 0.006) * (math.sin(TAU * fr * d) + 0.35 * math.sin(TAU * fr * 2.0 * d) * math.exp(-d / 0.5)
                + 0.12 * math.sin(TAU * fr * 3.01 * d) * math.exp(-d / 0.3))
            s += amp * 0.25 * math.sin(TAU * fr * 0.5 * d) * math.exp(-d / 2.4) * min(1.0, d / 0.05)
        return s
    return make(7.5, f)


def main():
    os.makedirs(OUT, exist_ok=True)
    save("step_a", step(1), 0.5); save("step_b", step(2), 0.5)
    save("jump", jump(), 0.5); save("land", land(), 0.7); save("whoosh", whoosh(), 0.5)
    save("clink", clink(), 0.6); save("thunk", thunk(), 0.7); save("rubble_break", rubble_break(), 0.8)
    save("chime_a", chime(660), 0.5); save("chime_b", chime(880), 0.5); save("chime_c", chime(1320), 0.6)
    save("crumble", crumble(), 0.7); save("beacon", beacon(), 0.7); save("recall", recall(), 0.6)
    save("ui_move", click(700, 0.05), 0.25); save("ui_click", click(480, 0.09), 0.4)
    save("pickup", pickup(), 0.5); save("mumble", mumble(), 0.45); save("radio", radio(), 0.35)
    save("creak", creak(), 0.6); save("snap", snap(), 0.95); save("thud", thud(), 0.95)
    save("heartbeat", heartbeat(), 0.8); save("beat", beat(), 0.85); save("splash", splash(), 0.8); save("stroke", stroke(), 0.45)
    save("cine_boom", cine_boom(), 0.7); save("loop_cine", cine_air(), 0.5)
    save("loop_wind", wind(30, 0.08, 0.5), 0.5); save("loop_fall", wind(31, 0.25, 0.25, 5.0), 0.7)
    save("loop_cave", cave(), 0.4); save("loop_lava", lava(), 0.45)
    save("loop_engine", engine(), 0.4); save("loop_winch", winch(), 0.35); save("loop_title", title_drone(), 0.5)
    save("loop_vent", vent(), 0.45); save("breath", breath(), 0.7); save("glass", glass(), 0.35)
    save("loop_grind", grind(), 0.45); save("ring_catch", ring_catch(), 0.6); save("chain", chain(), 0.3)
    save("kick", kick(), 0.6); save("rustle", rustle(), 0.4); save("drip", drip(), 0.35)
    save("loop_rush", rush(), 0.45); save("gush", gush(), 0.75)
    save("loop_storm", storm(), 0.55); save("loop_static", static(), 0.3)
    save("snow_a", snow_step(120), 0.45); save("snow_b", snow_step(121), 0.45); save("son_theme", son_theme(), 0.45)
    print("sounds written to", os.path.normpath(OUT))


if __name__ == "__main__":
    main()
