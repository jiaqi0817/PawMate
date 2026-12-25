#!/usr/bin/env python3
"""Rebuild the two short cursor cues with Python's standard library."""
from math import cos, exp, log10, pi, sin, sqrt, tau
from pathlib import Path
from random import Random
from struct import pack, unpack
import wave

RATE = 44100
OUT = Path(__file__).resolve().parents[1] / 'Assets'


def curve(t, points):
    """Smooth between successive vocal gestures."""
    x, y = points[0]
    for u, v in points[1:]:
        if t < u:
            k = (t - x) / (u - x)
            return y + (v - y) * k*k * (3 - 2*k)
        x, y = u, v
    return y


class Resonator:
    def __init__(self, width):
        self.r = exp(-pi * width / RATE)
        self.a = self.b = self.x1 = self.x2 = 0.

    def tick(self, source, center):
        r = self.r
        y = ((1 - r) * (source - self.x2)
             + 2 * r * cos(tau * center / RATE) * self.a
             - r * r * self.b)
        self.x2, self.x1 = self.x1, source
        self.b, self.a = self.a, y
        return y


def paw():
    """A padded tap, a little felt brushing, then the pad relaxing."""
    rand = Random(583)
    woof, felt, rest = Resonator(245), Resonator(1020), Resonator(470)
    phase = 0.
    for i in range(round(.070 * RATE)):
        t = i / RATE
        phase += tau * (215 + 280 * exp(-t / .005)) / RATE
        n = rand.uniform(-1, 1)
        fluff = .66 * woof.tick(n, 545) + .20 * felt.tick(n, 1680)
        pulse = (1 - exp(-t / .0016)) ** 2 * exp(-t / .013)
        body = .39 * sin(phase) + .07 * sin(1.64 * phase)
        rebound = .17 * rest.tick(n, 435) * exp(-((t-.020)/.006)**2)
        yield (pulse * (body + fluff) + rebound) * min(1, (.070-t)/.008)


def mew():
    """A soft nasal pickup, an open vowel and a falling rounded tail."""
    rand = Random(729)
    low, middle, high, air = [Resonator(w) for w in (330, 470, 690, 1050)]
    phase, jitter = 0., 0.
    for i in range(round(.420 * RATE)):
        t = i / RATE
        n = rand.uniform(-1, 1)
        jitter += .012 * (n - jitter)
        f = curve(t, [(0,427),(.036,547),(.108,818),(.16,778),
                      (.199,790),(.262,664),(.347,505),(.42,373)])
        f *= 1 + .042*jitter + .011*sin(54*t + 13*t*t) + .003*sin(204*t)
        phase += tau * f / RATE
        gain = curve(t, [(0,0),(.026,.24),(.071,.76),(.115,.89),
                         (.154,.73),(.205,.99),(.274,.82),(.358,.25),(.42,0)])
        gain *= 1 + .021*sin(195*t) + .045*sin(117*t) + .12*jitter
        opened = curve(t, [(0,.04),(.035,.15),(.082,.77),(.192,1),
                           (.254,.88),(.338,.29),(.42,.02)])
        mouth = curve(t, [(0,0),(.060,.2),(.112,.27),(.204,.49),(.300,.93),(.42,1)])
        # A slightly asymmetric glottal pulse train with a breath component.
        breath = .028 + .15*(1 - opened)**2
        pulse = sum(sin(k*phase + .11*k) / k**1.22 for k in range(1, 10))
        source = pulse + n * breath
        f1 = 675 + 480*opened + 118*mouth
        f2 = 2090 + 1000*opened - 1170*mouth
        f3 = 4100 - 760*mouth + 125*sin(27*t)
        voice = (.27*sin(phase) + .095*source + .80*low.tick(source, f1)
                 + (.17 + .68*opened)*middle.tick(source, f2)
                 + .38*opened*high.tick(source, f3))
        yield gain * (voice + breath * air.tick(n, 3850))


def save(name, samples, peak_db):
    samples = list(samples)
    scale = 32767 * 10**(peak_db / 20) / max(map(abs, samples))
    pcm = [round(s*scale) for s in samples]
    path = OUT / name
    with wave.open(str(path), 'wb') as stream:
        stream.setparams((1, 2, RATE, len(pcm), 'NONE', 'not compressed'))
        stream.writeframes(pack('<%dh' % len(pcm), *pcm))
    with wave.open(str(path), 'rb') as stream:
        assert stream.getparams()[:4] == (1, 2, RATE, len(pcm))
        assert unpack('<%dh' % len(pcm), stream.readframes(len(pcm))) == tuple(pcm)
    assert pcm[0] == 0 and abs(pcm[-1]) <= 1 and max(map(abs, pcm)) < 32767
    rms = sqrt(sum(x*x for x in pcm) / len(pcm))
    print('%s %.0f ms, peak %.1f dBFS, RMS %.1f dBFS' %
          (name, len(pcm)*1000/RATE, 20*log10(max(map(abs, pcm))/32768),
           20*log10(rms/32768)))


if __name__ == '__main__':
    OUT.mkdir(exist_ok=True)
    save('paw.wav', paw(), -20)
    save('mew.wav', mew(), -17)
