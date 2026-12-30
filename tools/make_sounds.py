"""Synthesises every sound in ../audio. Run: python3 make_sounds.py  (needs numpy)"""
import os, wave
import numpy as np

SR = 32000
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "audio")
rng = np.random.default_rng(7)


def t(d): return np.arange(int(d * SR)) / SR
def noise(d): return rng.uniform(-1, 1, int(d * SR))
def fade(x, a=0.004, r=0.03):
    n, m = int(a * SR), int(r * SR)
    x = x.copy(); x[:n] *= np.linspace(0, 1, n); x[-m:] *= np.linspace(1, 0, m); return x
def phase(f): return 2 * np.pi * np.cumsum(f) / SR
def curve(d, pts):
    xs, ys = zip(*pts); return np.interp(np.linspace(0, 1, int(d * SR)), xs, ys)


def band(x, lo, hi):
    """FFT band-pass with soft shoulders."""
    F = np.fft.rfft(x); f = np.fft.rfftfreq(len(x), 1 / SR)
    g = 1 / (1 + (lo / np.maximum(f, 1)) ** 6) * 1 / (1 + (f / hi) ** 6)
    return np.fft.irfft(F * g, len(x))


def reson(x, f, bw):
    """Two-pole resonator; f may be an array, which is how the mouth moves."""
    f = np.broadcast_to(f, x.shape); r = np.exp(-np.pi * bw / SR)
    c = 2 * r * np.cos(2 * np.pi * f / SR); y = np.zeros(len(x)); a = b = 0.0
    for i in range(len(x)):
        v = x[i] * (1 - r) + c[i] * a - r * r * b; b = a; a = v; y[i] = v
    return y


def save(name, x, gain=0.85):
    x = np.asarray(x); x = x / (np.abs(x).max() + 1e-9) * gain
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((x * 32767).astype("<i2").tobytes())


def fart(d, f0, wob, wet=0.4):
    f = curve(d, f0) * (1 + wob * band(noise(d), 1, 14) * 6)
    f = np.clip(f, 25, 400); p = phase(f)
    flap = np.maximum(0, np.sin(p)) ** 6                 # the cheeks clapping shut
    x = flap * (1 + wet * noise(d)) - flap.mean()
    x = band(x, 60, 2200) + 0.5 * reson(x, 320, 160) * 3
    return fade(np.tanh(2.5 * x) * curve(d, [(0, .3), (.08, 1), (.7, .8), (1, 0)]))


def voice(d, f0, forms, breath=0.08, env=None, rough=0.0, vib=0.02):
    """A cartoon voice: buzzy throat pulse through moving vowel shapes."""
    f = curve(d, f0) * (1 + vib * np.sin(2 * np.pi * 5.5 * t(d)))
    f *= 1 + rough * band(noise(d), 20, 60) * 3
    ph = (np.cumsum(f) / SR) % 1.0
    src = np.where(ph < 0.6, np.sin(np.pi * ph / 0.6) ** 2, 0); src = np.diff(src, prepend=0) * 20 + breath * noise(d)
    y = 0
    for k, (pts, bw, g) in enumerate(forms): y = y + g * reson(src, curve(d, pts), bw)
    e = curve(d, env or [(0, 0), (.1, 1), (.75, .8), (1, 0)])
    return fade(np.tanh(1.6 * y / (np.abs(y).max() + 1e-9)) * e)


def forms(a, b, c=2500): return [(a, 90, 1.0), (b, 120, 0.7), ([(0, c), (1, c)], 180, 0.3)]
def pad(*parts):
    n = max(int(o * SR) + len(x) for o, x in parts); y = np.zeros(n)
    for o, x in parts: i = int(o * SR); y[i:i + len(x)] += x
    return y
def tone(f, d, decay=8, shape="sine"):
    p = 2 * np.pi * f * t(d); s = np.sin(p) if shape == "sine" else np.tanh(3 * np.sin(p))
    return fade(s * np.exp(-decay * t(d)))


def main():
    os.makedirs(OUT, exist_ok=True)
    save("fart_1", fart(.42, [(0, 95), (.4, 130), (1, 70)], .25))
    save("fart_2", fart(.3, [(0, 180), (1, 260)], .15, .2))
    save("fart_3", fart(.6, [(0, 70), (.3, 60), (.6, 95), (1, 45)], .4, .7))
    save("fart_4", pad((0, fart(.12, [(0, 140), (1, 120)], .1)), (.16, fart(.12, [(0, 150), (1, 130)], .1)), (.32, fart(.34, [(0, 170), (1, 80)], .3))))
    big = fart(1.3, [(0, 90), (.15, 60), (.6, 75), (1, 32)], .5, .9)
    boom = np.sin(phase(curve(.7, [(0, 130), (.3, 45), (1, 28)]))) * np.exp(-5 * t(.7))
    save("bigfart_1", pad((0, boom * 1.6 + band(noise(.7), 40, 900) * np.exp(-9 * t(.7)) * 1.5), (.05, big)), .95)

    for i in range(3):
        d = .32; w = band(noise(d), 200, 2600 - i * 500) * np.exp(-16 * t(d)) * 3
        b = np.sin(phase(curve(d, [(0, 420 - i * 60), (.3, 110), (1, 70)]))) * np.exp(-14 * t(d))
        drip = np.sin(phase(curve(.07, [(0, 500), (1, 1100 + 150 * i)]))) * np.exp(-30 * t(.07))
        save(f"splat_{i+1}", pad((0, w + b), (.17 + .03 * i, drip * .35), (.26, drip * .2)))
    for i in range(3):
        d = .28; f = curve(d, [(0, 300 + 90 * i), (.4, 900), (.6, 500), (1, 1300)])
        am = np.abs(np.sin(2 * np.pi * (22 + 6 * i) * t(d))) ** 2
        save(f"squelch_{i+1}", fade((reson(noise(d), f, 120) * 6 + .3 * np.sin(phase(f * .5))) * am))
    for i in range(3):
        d = .2; save(f"slap_{i+1}", band(noise(d), 500, 5000) * np.exp(-45 * t(d)) * 2 + np.sin(phase(curve(d, [(0, 260 - 30 * i), (1, 80)]))) * np.exp(-22 * t(d)))
    save("bonk_1", sum(a * tone(f, .9, k) for f, a, k in [(520, 1, 6), (1210, .7, 8), (1985, .5, 10), (3050, .3, 14)]) + pad((0, band(noise(.9), 800, 6000) * np.exp(-90 * t(.9)))))
    save("bonk_2", sum(a * tone(f, .8, k) for f, a, k in [(445, 1, 7), (1080, .8, 8), (1770, .4, 11), (2790, .3, 15)]))
    for i, f in enumerate((640, 760)): save(f"coconut_{i+1}", tone(f, .2, 34) + .6 * tone(f * 1.52, .2, 45) + .5 * tone(170, .2, 25))
    for i in range(3):
        d = .3; up = curve(d, [(0, 700), (.25, 1500 + 200 * i), (.5, 1250), (1, 800)])
        y = np.tanh(3 * np.sin(phase(up)) + .8 * noise(d) * .3); save(f"squeak_{i+1}", fade(reson(y, up * 1.6, 500) * curve(d, [(0, 0), (.1, 1), (.45, .15), (.55, .9), (1, 0)])))

    ow = lambda k: forms([(0, 800), (.5, 750), (1, 380)], [(0, 1250), (.5, 1150), (1, 800)])
    save("ouch_1", voice(.4, [(0, 190), (.2, 270), (1, 130)], ow(0)))
    save("ouch_2", voice(.3, [(0, 240), (.3, 310), (1, 180)], forms([(0, 700), (1, 600)], [(0, 1200), (1, 1050)]), rough=.05))
    save("ouch_3", voice(.5, [(0, 150), (.15, 230), (.5, 170), (1, 95)], forms([(0, 450), (1, 400)], [(0, 900), (1, 750)]), rough=.08))
    save("ouch_4", voice(.35, [(0, 300), (.4, 420), (1, 250)], forms([(0, 400), (1, 330)], [(0, 2000), (1, 2200)])))
    save("grunt_1", voice(.22, [(0, 130), (.4, 165), (1, 105)], forms([(0, 550), (1, 450)], [(0, 1000), (1, 900)]), .2, rough=.1))
    save("grunt_2", voice(.26, [(0, 110), (.4, 180), (1, 120)], forms([(0, 480), (1, 600)], [(0, 900), (1, 1100)]), .2, rough=.1))
    # The megaphone: a long, silly, put-upon groan, like a man getting off a low sofa.
    horn = lambda x: np.tanh(3.5 * band(x, 380, 3200) / (np.abs(x).max() + 1e-9))
    oo, aa = [(0, 330), (.35, 720), (.7, 620), (1, 340)], [(0, 800), (.35, 1150), (.7, 1000), (1, 750)]
    save("moan_1", horn(voice(1.15, [(0, 120), (.3, 205), (.6, 170), (1, 88)], forms(oo, aa), rough=.05, vib=.035)))
    save("moan_2", horn(voice(1.0, [(0, 210), (.2, 150), (.55, 235), (1, 115)], forms([(0, 600), (.5, 420), (1, 700)], [(0, 1000), (.5, 800), (1, 1150)]), rough=.07, vib=.05)))
    save("moan_3", horn(voice(1.3, [(0, 95), (.25, 130), (.5, 120), (.8, 245), (1, 200)], forms([(0, 400), (.7, 760), (1, 500)], [(0, 850), (.7, 1250), (1, 900)]), rough=.09, vib=.03)))

    d = .6; sweep = np.sin(phase(curve(d, [(0, 420), (.25, 150), (1, 50)])))
    save("blast_1", np.tanh(2 * (sweep * np.exp(-6 * t(d)) + band(noise(d), 150, 3500) * np.exp(-8 * t(d)) * 2)), .95)
    save("blow_1", fade(band(noise(.28), 250, 1800) + .25 * np.tanh(4 * np.sin(2 * np.pi * 145 * t(.28))), .04, .08))
    for i in range(2): save(f"pop_{i+1}", fade(np.sin(phase(curve(.11, [(0, 260), (1, 1300 + 300 * i)]))) * np.exp(-18 * t(.11))) + .3 * band(noise(.11), 400, 4000) * np.exp(-80 * t(.11)))
    for i in range(2):
        d = .25; save(f"whoosh_{i+1}", fade(reson(noise(d), curve(d, [(0, 400), (.5, 1500 + 300 * i), (1, 500)]), 350) * curve(d, [(0, 0), (.5, 1), (1, 0)])))
    tweet = lambda f: fade(np.sin(phase(curve(.09, [(0, f), (.5, f * 1.35), (1, f * .95)])))) * .35
    save("ko_1", pad((0, sum(a * tone(f, .7, 7) for f, a in [(330, 1), (815, .7), (1340, .5)])), *[(.28 + .14 * k, tweet(2300 + 250 * (k % 3))) for k in range(8)]))
    d = 1.5; f = curve(d, [(0, 1500), (1, 260)]) * (1 + .02 * np.sin(2 * np.pi * 7 * t(d))); save("fall_1", fade(np.sin(phase(f)) + .2 * np.sin(2 * phase(f)), .02, .1))
    save("fall_2", voice(1.4, [(0, 300), (.15, 430), (1, 170)], forms([(0, 800), (1, 650)], [(0, 1300), (1, 1100)]), rough=.04, vib=.05, env=[(0, 0), (.05, 1), (.6, .8), (1, 0)]))
    d = 1.0; save("slide_down_1", fade(np.sin(phase(curve(d, [(0, 1100), (1, 500)]) * (1 + .03 * np.sin(2 * np.pi * 9 * t(d))))) * curve(d, [(0, 0), (.1, .7), (1, .2)])))
    save("pickup_1", pad(*[(k * .07, tone(f, .25, 14) + .3 * tone(f * 2, .25, 18)) for k, f in enumerate((523, 659, 784, 1047))]))
    for i in range(2): save(f"glass_{i+1}", pad((0, band(noise(.5), 2500, 12000) * np.exp(-14 * t(.5)) * 1.5), *[(rng.uniform(0, .5), tone(rng.uniform(2200, 7000), .3, 18) * rng.uniform(.1, .5)) for _ in range(22)]))
    save("steam_1", fade(band(noise(.8), 1800, 9000) * curve(.8, [(0, .2), (.1, 1), (.7, .7), (1, 0)])))
    for i in range(3): save(f"step_{i+1}", fade(band(noise(.09), 120, 900 + 200 * i) * np.exp(-40 * t(.09)) + tone(110 + 20 * i, .09, 40)))
    save("rustle_1", fade(band(noise(.32), 1500, 7000) * (np.abs(band(noise(.32), 5, 40)) * 5) * curve(.32, [(0, 0), (.3, 1), (1, 0)])))
    save("tick_1", tone(880, .12, 26)); save("click_1", fade(np.sin(phase(curve(.06, [(0, 500), (1, 900)]))) * np.exp(-30 * t(.06)), .002, .01))
    save("go_1", pad((0, tone(1318, .5, 6)), (0, tone(880, .5, 6)), (.02, fart(.4, [(0, 110), (1, 190)], .2) * .8)))
    brass = lambda f, d: fade(band(np.tanh(4 * np.sin(2 * np.pi * f * t(d) + .15 * np.sin(2 * np.pi * 5 * t(d)))), 80, 2400), .02, .06)
    save("win_1", pad(*[(o, brass(f, l) + .5 * brass(f * 1.26, l)) for o, f, l in [(0, 392, .13), (.15, 392, .13), (.3, 392, .13), (.45, 523, .6)]]))
    save("champion_1", pad(*[(o, brass(f, l) + .5 * brass(f * 1.5, l)) for o, f, l in [(0, 392, .15), (.17, 523, .15), (.34, 659, .15), (.51, 784, .35), (.9, 659, .16), (1.08, 784, .9)]], (2.0, fart(.9, [(0, 100), (.3, 150), (1, 50)], .3) * .9)))
    save("out_1", pad((0, brass(311, .22)), (.25, brass(294, .22)), (.5, brass(277, .22)), (.75, brass(261, .7) * curve(.7, [(0, 1), (1, .3)]))))

    # Oompah loop: tuba, off-beat chords, a daft melody.
    beat = 60 / 126; bars = 16; n = int(bars * 4 * beat * SR); m = np.zeros(n)
    def put(o, x, g):
        i = int(o * SR) % n; idx = (i + np.arange(len(x))) % n; np.add.at(m, idx, x * g)
    root = [48, 48, 55, 55, 55, 55, 48, 48, 53, 53, 48, 48, 50, 55, 48, 55]
    hz = lambda k: 440 * 2 ** ((k - 69) / 12)
    tune = [64, 67, 72, 71, 69, 67, 64, 0, 65, 67, 71, 69, 67, 65, 62, 0, 65, 69, 74, 72, 71, 67, 65, 0, 64, 67, 72, 76, 74, 71, 72, 0,
            69, 72, 77, 76, 74, 72, 69, 0, 67, 72, 76, 74, 72, 67, 64, 0, 66, 69, 74, 72, 71, 69, 67, 0, 72, 0, 71, 0, 72, 72, 72, 0]
    for b in range(bars):
        o = b * 4 * beat; r = root[b]
        put(o, brass(hz(r - 12), .26), .55); put(o + 2 * beat, brass(hz(r - 17), .26), .5)
        for off in (1, 3):
            for iv in (0, 4, 7): put(o + off * beat, tone(hz(r + 12 + iv), .2, 16, "sq"), .1)
            put(o + off * beat, band(noise(.08), 3000, 9000) * np.exp(-50 * t(.08)), .35)
        for s in range(4):
            k = tune[(b * 4 + s) % len(tune)]
            if k: put(o + s * beat, tone(hz(k + 12), .34, 7) + .3 * tone(hz(k + 24), .34, 12), .3)
    save("music_1", np.tanh(m), .7)


main()
