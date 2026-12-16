"""Score notation. Capital C is middle C, c one octave up, C, one below.
A duration is in eighths. A dot is a rest. Empty bars in the solo part are intentional.
"""

from math import pi, sin
import re

PITCH = dict(C=0, D=2, E=4, F=5, G=7, A=9, B=11)


def pitch(name):
    x = name[0]
    return (
        60
        + PITCH[x.upper()]
        + x.islower() * 12
        - 12 * name.count(",")
        + 12 * name.count("'")
        + name.count("#")
        - name.count("b")
    )


# Each line is voiced separately. The highest colour can fall outside the basic triad.
VOICINGS = {
    "C": "C,, G, C E G d",
    "C9": "C,, G, B, D E G",
    "C6": "C,, E, A, C E G",
    "C/E": "E,, G, C D E G",
    "C/G": "G,, G, C E G c",
    "C7": "C,, G, Bb, C E G",
    "Cm": "C,, G, C Eb G c",
    "Cm9": "C,, G, Bb, D Eb G",
    "Cm/Eb": "Eb,, G, C D Eb G",
    "Dm": "D,, A, D F A c",
    "D9": "D,, A, C E F A",
    "Dm/F": "F,, A, C D F A",
    "D": "D,, A, C# E F# A",
    "D7": "D,, F#, C D F# A",
    "D/F#": "F#,, A, D E F# A",
    "Ds": "D,, A, C D G A",
    "Ds2": "D,, A, D E A d",
    "D/F": "F,, A, C E F A",
    "Em": "E,, G, B, D E G",
    "E9": "E,, B, D F# G B",
    "E7": "E,, G#, D E G# B",
    "Es": "E,, B, D E A B",
    "E/G#": "G#,, B, D E G# B",
    "Em/B": "B,, G, B, D E G",
    "Eb": "Eb,, Bb, D Eb G Bb",
    "Eb/G": "G,, Bb, D Eb G Bb",
    "F": "F,, A, C E F A",
    "F6": "F,, A, D F G c",
    "F9": "F,, C E G A c",
    "F/A": "A,, F, C E G A",
    "Fm": "F,, C Eb F Ab c",
    "Fm6": "F,, Ab, C D F Ab",
    "F#o": "F#,, A, C Eb F# A",
    "F#m": "F#,, A, C# E F# A",
    "F#7": "F#,, C# E F# A# c#",
    "G": "G,, B, D G A B",
    "G9": "G,, D F# G A B",
    "G/B": "B,, G, D G A B",
    "Gs": "G,, G, C D F A",
    "G7": "G,, B, D F G B",
    "G/D": "D,, G, B, D G A",
    "Gm": "G,, Bb, D F G Bb",
    "Gm/Bb": "Bb,, G, D F G Bb",
    "Ab": "Ab,, Eb G Ab Bb c",
    "Ab/C": "C,, Eb Ab Bb c eb",
    "Am": "A,, A, C E G c",
    "Am9": "A,, C E G B c",
    "Am/G": "G,, A, C E G A",
    "A7": "A,, G, C# E G A",
    "A": "A,, A, C# E A B",
    "As": "A,, A, D E G A",
    "A/C#": "C#,, A, E G A c#",
    "Am/E": "E,, A, C E A c",
    "Bb": "Bb,, F, Bb, D F A",
    "Bb9": "Bb,, F, C D F A",
    "Bb/D": "D,, F, Bb, C D F",
    "B7": "B,, F#, B, D# F# A",
    "Bm": "B,, F#, B, D F# A",
    "Bs": "B,, F#, B, E F# A",
    "Bm/A": "A,, B, D F# A B",
    "Bm/D": "D,, F#, B, D F# A",
    "Bo": "B,, F, A, D F A",
}
CHORD = {k: list(map(pitch, v.split())) for k, v in VOICINGS.items()}


class Piece:
    def __init__(self, name, bpm, beats=8, space=0.24, room=2.4, lufs=-19.0, overlay="", delta=5, once=False):
        self.id, self.bpm, self.beats = name, bpm, beats
        self.space, self.room, self.lufs = space, room, lufs
        self.overlay, self.delta, self.once = overlay, delta, once
        self.events, self.bars, self.ends = [], [], [0.0]
        self.lines = []
        self.loop = 0.0

    @property
    def seconds(self):
        return self.ends[-1]

    def movement(self, harmony, beats=0, rubato=0.0, stretch=1.0):
        start = len(self.bars)
        for j, symbol in enumerate(harmony.split()):
            n = beats[j % len(beats)] if isinstance(beats, tuple) else beats or self.beats
            self.bars.append((None if symbol == "-" else CHORD[symbol], n))
            k = sin(j * 1.3) * 0.28 + (1.0 if j % 8 == 7 else 0.32 if j % 4 == 3 else -0.23)
            self.ends.append(self.seconds + n * 30 / self.bpm * (1 + rubato * k) * stretch)
        if not self.once:
            self.loop = 0.0 if self.id == "eclipse" else 7.5
        return start

    def note(self, i, beat, inst, p, length, v, layer=0, delay=0.0):
        bar = self.bars[i][1]
        unit = (self.ends[i + 1] - self.ends[i]) / bar
        assert 0 <= beat < bar and 0 < v <= 1.5, (self.id, i, beat, bar, v)
        assert not layer or self.overlay
        p = pitch(p) if isinstance(p, str) else p
        self.events.append((self.ends[i] + beat * unit + delay, length * unit, inst, p, v, layer))

    def line(self, i, voice, text, level=0.85, octave=0, layer=0, lag=0.0):
        """A vertical stroke always resets the local clock. Short bars end in a breath."""
        start = len(self.events)
        for j, measure in enumerate(text.split("|")):
            bar = i + j
            total = self.bars[bar][1]
            t = 0.0
            for token in measure.split():
                m = re.fullmatch(r"([A-Ga-g][#b]?[',]*|\.)(\d+(?:\.\d+)?)?([!~]?)", token)
                assert m, (token, self.id)
                p, dur, dyn = m.groups()
                dur = float(dur or 1)
                if p != ".":
                    swell = (0.91 + 0.10 * sin((j % 4 + t / total) * pi / 4)) * (1.09 if dur >= 2 else 0.94)
                    vel = level * swell * {"!": 1.14, "~": 0.65, "": 1}[dyn]
                    leg = 0.94 if voice in ("vln", "vc", "flute", "horn", "whistle", "oboe", "reed") else 1.15
                    self.note(bar, t, voice, pitch(p) + 12 * octave, dur * leg, vel, layer, lag)
                t += dur
            assert t <= total, (self.id, bar, measure, t, total)
        self.lines.append(range(start, len(self.events)))

    def figure(self, i, n, voice, shapes, v, hold=1.8, layer=0, up=0):
        """Broken chords. Each pattern consumes one bar and may group e.g. 3+2+2."""
        pats = shapes.split()
        for j in range(n):
            chord, ticks = self.bars[i + j]
            if not chord:
                continue
            pat = pats[j % len(pats)]
            for k, x in enumerate(pat):
                if x == ".":
                    continue
                p = chord[int(x)] + up
                vel = v * (1 if k == 0 else 0.90 if k == len(pat) // 2 else 0.73) * (1 - 0.07 * (j % 4 == 3))
                self.note(
                    i + j, ticks * k / len(pat), voice, p, min(hold, ticks - ticks * k / len(pat) + 0.22), vel, layer
                )

    def bow(self, i, n, v, layer=0, upper=True):
        for j in range(n):
            h, length = self.bars[i + j]
            if not h:
                continue
            self.note(i + j, 0, "vc", h[0], length * 0.96, v, layer)
            if upper:
                self.note(i + j, 0, "vln", h[2], length * 0.97, v * 0.75, layer, 0.054)
                self.note(i + j, 0.16, "vln", h[4], length * 0.94, v * 0.57, layer, 0.042)

    def roll(self, i, n, voice, v, layer=0, pattern=(0, 1, 2, 4), after=0):
        for j in range(n):
            h, length = self.bars[i + j]
            if h:
                for k, m in enumerate(pattern):
                    self.note(
                        i + j, after, voice, h[m], length - after - 0.2, v * (1 if k == 0 else 0.7), layer, k * 0.031
                    )

    def rhythm(self, i, n, drum, pattern, v, layer=0):
        pats = pattern.split()
        for j in range(n):
            pat = pats[j % len(pats)]
            for k, ch in enumerate(pat):
                if ch != ".":
                    self.note(
                        i + j,
                        self.bars[i + j][1] * k / len(pat),
                        drum,
                        60,
                        0.47 if drum == "leaf" else 2.3,
                        v * int(ch) / 9,
                        layer,
                    )

    def lift(self, i, v=0.35, layer=0):
        self.note(i, 0, "wash", 60, 6, v, layer)
        # Spread the arrival across two octaves, with space for the answering instrument.
        chord, ticks = self.bars[i]
        for j, note in enumerate((chord[1], chord[4], chord[2] + 12, chord[4] + 12)):
            self.note(i, 0, "harp", note, min(3.4, ticks), v * (1.13 - j * 0.14), layer, j * 0.054)
