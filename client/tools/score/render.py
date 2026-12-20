"""Offline rendering desk for the island score. Run from the game root."""

from functools import lru_cache
from pathlib import Path
import hashlib
import subprocess
import sys

import numpy as np
import pyloudnorm as pyln
from scipy import signal
from scipy.ndimage import maximum_filter1d, gaussian_filter1d
import soundfile as sf

from samples import sources
from airs import book, chimes

SR = 48000
OUT = Path("assets/score")
METER = pyln.Meter(SR)
PITCH = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}
LONG = {"vc", "vln", "flute", "reed", "whistle", "oboe", "horn"}
DRUMS = {"drum", "snare", "skin", "leaf", "tamb", "wash", "swell"}
# Seat, gain in dB, release in seconds. Strings left, celli right, winds in between.
SEAT = dict(
    piano=(-0.12, 0, 0.46),
    key=(-0.12, -0.7, 0.38),
    harp=(0.38, -1, 0.48),
    flute=(-0.28, -2.8, 0.14),
    reed=(0.21, -1.7, 0.13),
    whistle=(-0.13, -4.7, 0.11),
    oboe=(0.05, -4.3, 0.13),
    vln=(-0.45, -3.1, 0.35),
    vc=(0.39, -0.8, 0.36),
    bow=(-0.36, -0.3, 0.16),
    low=(0.28, 0.9, 0.18),
    bass=(0.14, 1, 0.29),
    pizz=(-0.42, -0.2, 0.21),
    horn=(0.04, -1.9, 0.26),
    vibe=(0.2, -1.7, 0.48),
    bell=(-0.32, -5, 0.56),
    drum=(0, 2.2, 0.32),
    snare=(-0.22, -2.7, 0.2),
    skin=(0.15, -0.5, 0.17),
    leaf=(0.47, -5.1, 0.08),
    tamb=(-0.48, -5.2, 0.18),
    wash=(0.37, -3.7, 0.75),
    swell=(-0.3, -3.5, 0.12),
)
samples = {k: {} for k in SEAT}
for path, _, _ in sources():
    name, note, digest = path.stem.split("-")
    midi = 24 + PITCH[note[0]] + 12 * int(note[-1]) + ("#" in note)
    if name in ("harp", "piano", "key"):
        midi -= 12
    samples[name].setdefault(midi, []).append(path)


def tune(a, rate, key):
    """Estimate small recording errors from the first five harmonics. Leave the natural vibrato."""
    sig = a[: rate * 2].mean(axis=1)
    freq = 440 * 2 ** ((key - 69) / 12)
    length = 2**18
    spec = abs(np.fft.rfft(sig * np.hanning(len(sig)) ** 0.35, length))
    grid = np.linspace(-0.48, 0.48, 97)
    power = 0
    for i in range(1, 6):
        power += np.interp(freq * i * 2 ** (grid / 12) * length / rate, np.arange(len(spec)), spec) / i
    return grid[power.argmax()] if len(sig) > rate * 0.28 else 0.0


@lru_cache(maxsize=240)
def source(name, key, rr):
    choices = samples[name][key]
    x, rate = sf.read(choices[rr % len(choices)], dtype="float32", always_2d=True)
    x = np.repeat(x, 2, axis=1) if x.shape[1] == 1 else x[:, :2]
    x = x[: rate * 7]
    # Align different bow / breath attacks. Keep the soft lead-in and take the DC out of old recordings.
    x = signal.sosfilt(signal.butter(2, 32, "highpass", fs=rate, output="sos"), x, axis=0).astype("f")
    highest = np.max(abs(x), axis=1)
    long = name in LONG
    q = 0.22 if long else 0.033
    attack = int(np.argmax(highest > q * highest.max()))
    x = x[max(0, attack - int(rate * (0.052 if long else 0.006))) :]
    if name in DRUMS:
        correction = 0
    else:
        correction = tune(x, rate, key)
    # Use upper envelope power, so a long release can't turn a soft note into a spike.
    block = max(1, rate // 15)
    energy = np.mean(x[: len(x) // block * block].reshape(-1, 2 * block) ** 2, axis=1)
    ref = np.sqrt(np.mean(np.sort(energy)[-(5 if long else 2) :]))
    x *= 0.075 / max(ref, 0.0001)
    return x, rate, correction


@lru_cache(maxsize=390)
def pitched(name, pitch, rr, alternate=None):
    if alternate is not None:
        key = alternate
    elif name in DRUMS:
        key = 60
    else:
        key = min(samples[name], key=lambda p: abs(p - pitch))
    x, sr, off = source(name, key, rr)
    if alternate is not None:
        off += 0.037 if pitch % 2 else -0.035
    speed = sr / SR * 2 ** ((pitch - key - off) / 12)
    # Fourier resampling with padded edges avoids imaging when a bell is shifted up a third.
    pad = 2400
    n = len(x) + pad * 2
    out = signal.resample(np.pad(x, ((pad, pad), (0, 0))), int(round(n / speed)), axis=0)
    out = out[round(pad / speed) : round((n - pad) / speed)]
    seat, db, _ = SEAT[name]
    if name in ("piano", "key", "harp"):
        seat += np.clip((pitch - 60) / 100, -0.23, 0.23)
    if name in ("piano", "harp", "vibe") or name in LONG:
        cutoff = {"piano": 6500, "vibe": 5100, "harp": 8700}.get(name, 9000)
        out = signal.sosfilt(signal.butter(2, cutoff, fs=SR, output="sos"), out, axis=0).astype("f")
    mid = np.mean(out, axis=1, keepdims=True)
    out = (0.61 * mid + 0.39 * out) * 10 ** (db / 20)
    return (out * np.sqrt([1 - seat, 1 + seat])).astype("f")


def phrases(cue):
    """Mark consecutive notes played under one bow or breath in a written solo."""
    marks = {}
    winds = {"flute", "whistle", "oboe", "reed", "horn"}
    for part in cue.lines:
        if not part:
            continue
        last = None
        breath = 0.0
        for index in part:
            at, seconds, voice, key, gain, layer = cue.events[index]
            if voice not in LONG:
                continue
            if last is not None:
                start, dur, _, old, *_ = cue.events[last]
                # Score.line leaves six per cent of the time for articulation.
                gap = at - start - dur / 0.94
                tied = abs(gap) < 0.04 and old != key and abs(old - key) <= 7
                breathe = voice in winds and at - breath > 4.65 and (dur > 0.48 or abs(old - key) >= 4)
                if tied and not breathe:
                    marks[last][1] = True
                    marks[index] = [True, False, 0.0]
                    last = index
                    continue
                if breathe and abs(gap) < 0.04:
                    marks[last][2] = 0.072
            marks[index] = [False, False, 0.0]
            breath, last = at, index
    return marks


@lru_cache(maxsize=108)
def soft_keys(pitch, level):
    """Voicing for each dynamic. A soft hammer keeps the body of the piano."""
    out = pitched("key" if level > 4 else "piano", pitch, 0)
    cutoff = [1950, 2380, 2930, 3850, 4920, 6030, 7780][level]
    return signal.sosfilt(signal.butter(2, cutoff, fs=SR, output="sos"), out, axis=0).astype("f")


@lru_cache(maxsize=120)
def section(name, pitch, rr):
    """Another recorded player on a nearby string, behind the direct pair."""
    x = pitched(name, pitch, rr)
    _, other = sorted(samples[name], key=lambda k: abs(k - pitch))[:2]
    if abs(other - pitch) > 5:
        return x
    # Draw the desk behind the first one from another recorded attack.
    y = pitched(name, pitch, 1 - rr, other)
    delay = int(SR * (0.014 if name in ("low", "bow") else 0.028))
    n = min(len(x) - delay, len(y))
    out = x * 0.925
    if n > 0:
        out[delay : delay + n] += y[:n, ::-1] * 0.33
    return out


def strike(track, start, secs, inst, pitch, velocity, cycle, shaped=False, mark=None):
    """Apply envelopes before summing. Use separate short bows for the ostinati."""
    rr = cycle % 2 if inst in ("low", "bow", "snare", "leaf", "skin", "tamb", "drum") else 0
    if shaped and inst == "piano":
        x = soft_keys(pitch, min(6, max(0, round((velocity - 0.35) * 8))))
    elif shaped and inst in ("vln", "vc", "bow", "low"):
        x = section(inst, pitch, rr)
    else:
        if inst == "piano" and velocity > 0.72:
            inst = "key"
        x = pitched(inst, pitch, rr)
    long = inst in LONG
    att = min(secs * 0.26, 0.115 if inst in ("vln", "vc", "horn") else 0.05) if long else 0.0017
    rel = SEAT[inst][2]
    if long:
        rel = min(rel, secs * 0.35)
        start -= att * 0.72
    if shaped and inst == "piano":
        att = 0.0015 + 0.012 * max(0, 1 - velocity)
        rel = 0.58 + 0.13 * max(0, (62 - pitch) / 20)
        velocity *= 0.93
    if mark:
        following, leads, breath = mark
        if following:
            start -= 0.018
        else:
            velocity *= 0.95
        if leads:
            secs = secs / 0.94 + 0.02
            rel = min(rel, 0.133)
        else:
            secs = max(0.06, secs - breath)
            rel = min(rel, 0.085 if breath else 0.237)
    if inst in ("low", "bow"):
        start -= 0.023
    i = max(0, round(start * SR))
    n = min(len(x), len(track) - i, round((secs + rel) * SR))
    if n < 2:
        return
    env = np.full(n, velocity, "f")
    if mark:
        env *= np.interp(np.arange(n) / n, [0, 0.28, 0.59, 0.92, 1],
                         [0.91 if following else 0.73, 1, 0.965, 0.89 if leads else 0.66, 0.74 if leads else 0.5])
    elif long:
        env *= np.interp(np.arange(n) / n, [0, 0.22, 0.62, 1], [0.81, 0.96, 1, 0.72])
    a = min(n, round(att * SR))
    env[:a] *= np.linspace(0, 1, a, dtype="f") ** 1.3
    r = min(n // 2, round(rel * SR))
    env[-r:] *= np.linspace(1, 0, r, dtype="f") ** 1.75
    track[i : i + n] += x[:n] * env[:, None]


@lru_cache(maxsize=8)
def chapel(length, channel):
    """A different set of early reflections at each ear and a diffuse, darker tail."""
    rng = np.random.default_rng(1763 + channel)
    t = np.arange(int(SR * length)) / SR
    ir = rng.normal(size=len(t)) * np.exp(-7.3 * t / length) * np.minimum(t * 21, 1)
    ir = signal.sosfilt(signal.butter(2, [180, 5400], fs=SR, btype="band", output="sos"), ir)
    ir /= np.linalg.norm(ir)
    for ms, gain in [(9, 0.36), (19, -0.31), (28, 0.22), (47, -0.19), (69, 0.16)]:
        ir[int(SR * (ms + rng.uniform(-4, 4)) * 0.001)] += gain
    return np.pad(ir.astype("f"), (int(0.021 * SR), 0))


def render(cue, layer):
    rand = np.random.default_rng(int(hashlib.sha1((cue.id + str(layer)).encode()).hexdigest()[:8], 16))
    end = round(cue.seconds * SR)
    buf = np.zeros((end + SR * 8, 2), "f")
    cycle = {}
    # Keep the existing recordings reproducible outside this set of arrangements.
    shaped = cue.id in ("tide", "flight", "battle", "home", "duel")
    marks = phrases(cue) if shaped else {}
    for idx, (at, dur, inst, note, strength, stem) in sorted(enumerate(cue.events), key=lambda row: row[1]):
        if stem != layer:
            continue
        key = (inst, note)
        cycle[key] = cycle.get(key, 0) + 1
        jitter = 0.006 if cue.bpm > 108 or inst in DRUMS else 0.011
        if idx in marks:
            jitter = 0.004
        strike(buf, at + rand.normal(0, jitter), dur, inst, note, strength * rand.uniform(0.945, 1.055), cycle[key],
               shaped, marks.get(idx))
    mono = buf.mean(axis=1)
    for c in range(2):
        buf[:, c] += cue.space * signal.oaconvolve(mono, chapel(cue.room, c))[: len(buf)]
    if cue.once or cue.id == "eclipse":
        out = buf[:end]
        r = int(SR * min(0.7, cue.seconds * 0.28))
        out[-r:] *= np.linspace(1, 0, r)[:, None] ** 2
    else:
        # Carry the final decay into the repeat. The first bars run out a second time before
        # jumping ahead to the matching phase, so the very first entry has no orphaned tail.
        off = round(cue.loop * SR)
        out = buf[: end + off]
        out[end:] += out[:off]
    return out


def master(raw, target):
    raw *= 10 ** ((target - METER.integrated_loudness(raw)) / 20)
    # Linked lookahead peak reduction. No pumping across quiet phrases.
    peaks = np.maximum.reduceat(abs(raw).max(axis=1), np.arange(0, len(raw), 48))
    control = np.minimum(1.0, 0.698 / np.maximum(1e-5, maximum_filter1d(peaks, size=41)))
    release = signal.lfilter([0.015], [1, -0.985], 1 - control)
    control = gaussian_filter1d(np.minimum(1 - release, control), 3)
    for i in range(0, len(raw), SR * 5):
        sl = raw[i : i + SR * 5]
        sl *= np.interp((np.arange(len(sl)) + i) / 48, np.arange(len(control)), control)[:, None]
    return raw


def export(cue):
    for layer in range(1 + int(bool(cue.overlay))):
        track = cue.overlay if layer else cue.id
        stem = ("sfx_" if cue.once else "bgm_") + track
        out = OUT / (stem + ".mp3")
        wave = master(render(cue, layer), cue.lufs - (cue.delta if layer else 0))
        # Standard gapless LAME header, read directly by AudioStreamMP3.
        subprocess.run(
            [
                "ffmpeg",
                "-v",
                "error",
                "-y",
                "-f",
                "f32le",
                "-ar",
                str(SR),
                "-ac",
                "2",
                "-i",
                "-",
                "-c:a",
                "libmp3lame",
                "-q:a",
                "2",
                "-write_xing",
                "1",
                str(out),
            ],
            input=wave.tobytes(),
            check=True,
        )
        print(
            stem,
            "%.3f s  %.1f LUFS  %.1f dBFS"
            % (len(wave) / SR, METER.integrated_loudness(wave), 20 * np.log10(abs(wave).max())),
            flush=True,
        )


if __name__ == "__main__":
    OUT.mkdir(exist_ok=True, parents=True)
    cues = book() + chimes()
    args = sys.argv[1:]
    if args == ["--list"]:
        for cue in cues:
            print(cue.id, cue.overlay, round(cue.seconds, 3), len(cue.events))
    else:
        for cue in cues:
            if not args or cue.id in args:
                export(cue)
