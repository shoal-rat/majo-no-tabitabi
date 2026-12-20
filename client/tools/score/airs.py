"""Letters from the island. Melody, voicing, counterpoint and orchestration."""

from ink import Piece

# An unsealed letter. Open fifth, step up, two steps back, falling third.
LETTER = "G2 d e2 d c A|G3 E D2 . G|A2 c B G2 E D|E4 .2 E G"
ANSWER = "A2 G E D E2 G|B2 A B d2 c B|A3 G E2 D|C5"
REFRAIN = "c3 B A2 G A|B3 G d2 c B|A2 G E G2 A c|d4 .2 G A"
RETURN = "c3 d e2 d c|B2 d2 G3 E|F2 E D E2 G D|C6 .2"


def title():
    s = Piece("title", 98, space=0.23)
    s.movement("C9 F9 C/E Gs", rubato=0.09, stretch=1.14)
    s.line(0, "piano", ".3 G2 d e2|d c A4 . E|G2 D E2 G c2|B3 A G2 . D", 0.89)
    s.roll(0, 4, "piano", 0.43, pattern=(0, 1, 2))
    s.line(2, "vibe", ".5 E2|D4", 0.31, 1)
    s.movement("C9 Em Am9 C/E F9 G Am Gs", rubato=0.04)
    s.line(4, "flute", LETTER, 0.8)
    s.line(8, "piano", ANSWER, 0.84)
    s.figure(4, 8, "piano", "0.12432. 01342.1. 0.1.324. 01.2..3.", 0.49, 3.1)
    s.line(7, "vc", "C4 B,2 G,2|A,4 C3 D|D4 . D E G|E4 C2 A,2|G,5", 0.42)
    s.movement("Dm Em F9 C/E D9 Fm6 Gs G", rubato=0.03)
    s.line(12, "reed", "F2 E F A3 G|E4 .2 G B|c2 B A G3 D|E4 . D E G|A4 d3 c|Ab2 G F D4|C2 D F G2 F D|G4 . G A B", 0.83)
    s.figure(12, 8, "harp", "0.12.43. 0.1234.5", 0.56, 2.65)
    s.bow(12, 4, 0.29, upper=False)
    s.bow(16, 4, 0.39)
    s.line(18, "piano", "G B d f . E D C|B,2 D G . d e g", 0.59)
    s.movement("F9 G Em Am9 D9 G C9 C7 F9 G/B C9 Am9 D9 Gs F9 Gs", rubato=0.028)
    s.lift(20)
    s.line(20, "flute", REFRAIN + "|" + RETURN, 0.87)
    s.line(20, "piano", REFRAIN + "|" + RETURN, 0.48, -1)
    s.line(28, "vln", LETTER + "|" + ANSWER, 0.9)
    s.line(28, "flute", ".3 E2 G2 A|B2 A G A4|.3 G A G E D|E5|.4 F A c d|f2 e d c2 B G|A3 G E2 D|D4", 0.59)
    s.bow(20, 8, 0.43)
    s.bow(28, 8, 0.46, upper=False)
    s.figure(20, 16, "piano", "0.123423 01243.21 0.12342. 0.125.34", 0.53, 2.2)
    s.rhythm(20, 15, "leaf", "6.24.352 5.326.2.", 0.31)
    s.rhythm(20, 15, "drum", "8...5... 8..3...4", 0.28)
    s.movement("Am9 F6 C/E Dm Fm6 C/G Gs -", rubato=0.12, stretch=1.14)
    s.roll(36, 7, "piano", 0.42, pattern=(0, 1, 3))
    s.line(36, "piano", "E3 G c3 B|A2 G2 .2 E D|G4 E3|.3 D F A c2|Ab3 F D2 C|E6|. G2 d e2 d c|A2~", 0.74)
    s.line(36, "harp", "A,2 E G .2 B|A4 . G D C|.2 E, G, C2 G2|F4|.3 Ab F2 D2|C5", 0.39)
    return s


def home():
    # The last bar of each verse is for the other side of the kitchen table.
    s = Piece("home", 84, 6, space=0.204, room=1.86, lufs=-19.8, overlay="home_lane", delta=4.8)
    s.movement("C C/E F6 G Am C/E D9 Gs", rubato=0.065)
    s.line(0, "piano", ". G2 d e d|c2 G E2 D|C2 A, C E G|D3 . D E|A3 B c G|E2 G E2 C|D2 E F A c|B3 G2", 0.73)
    s.figure(0, 8, "harp", "0.12.. 01.32. 0..123 0.1.2.", 0.49, 2.4)
    s.movement("C9 G/B Am9 Em F6 C/E Dm G7 F C/E D9 Am Fm6 C/G Gs C", rubato=0.05)
    s.line(8, "reed", "G2 D E G c|B2 G D2 E|C3 A,2 C|B,4 . G,|A, C D E2 G|E2 D C3|D2 E F E D|G3 B,3", 0.77)
    s.line(16, "whistle", "A2 G A c2|G3 E2 G|F E D A2 B|c2 B A3|Ab2 F D3|E G c d2 c|B3 D2 G|E3", 0.7)
    s.figure(8, 16, "bass", "0..1.. 0..... 0..1.2 0.....", 0.59, 1.5)
    s.figure(8, 16, "piano", "..32.4 .23.4. ..42.3 .12.3.", 0.48, 1.55)
    s.line(15, "piano", ".2 D G B d|c2 A F2 C|E3 .2 G|A2 G F E D|C3 E2|F4|.2 G E2 C|C2 B, D2|C4", 0.35)
    s.rhythm(12, 11, "leaf", "5.263. 6..4.2", 0.22)
    s.movement("Am9 Dm/F G C9 F6 Fm6 C/G Gs C9 F9 Gs -", rubato=0.11, stretch=1.08)
    s.line(
        24, "piano", "c2 B A2 E|F2 E D3|D G A B2 G|E4|. G2 d e d|c2 Ab G2 F|E2 D E G c|d3 . G A|G3 E2|.2 F D2|C4", 0.79
    )
    s.roll(24, 11, "harp", 0.46, pattern=(0, 1, 3))
    s.bow(24, 6, 0.29, upper=False)
    s.line(30, "vibe", ".2 C . G|D2 .2 D|E2", 0.32, 1)

    # A quiet extra verse indoors. The answer can come from the street
    # at any point in the same bar if she opens the door and heads out.
    s.movement("F9 C/E D9 G Am9 Fm6 C/G Gs C6", rubato=0.077, stretch=1.06)
    # Leave a single seven-note bar for the bell. Keep the end of the
    # recording off the first 47 samples of a LAME frame (extra padding).
    s.movement("-", beats=7, stretch=1.065)
    s.line(36, "vc", ". C A2 G A|G3 . E2|F3 A2 G|B,3 D2|C2 E B2 A|Ab2 G F D2|E5|D3 . C2|C4", 0.615, -1)
    s.line(36, "piano", ".3 G A c|B2 . G E2|.2 D E F2|G3|.3 E2 G|F4|E2 . C D2|. G,2 D2|C3~", 0.475)
    s.roll(36, 9, "harp", 0.31, pattern=(0, 1, 2))

    # From the market, a little jig underneath the parlour theme.
    s.figure(0, 8, "bass", "0..1.. 0..... 0..1.2 0...1.", 0.43, 1.48, 1)
    s.figure(0, 24, "pizz", "..2.3. .3..4. .2..34 ..3..4", 0.39, 1.23, 1)
    s.line(0, "flute", ".3 E2 C|.2 D E G2|A2 . G2 E|G3 . G2|A c2 B c2|G2 . C2|F3 . D2|D3", 0.519, layer=1)
    s.line(8, "vln", "E4 D2|B,3 D2|E3 . G2|D5|C3 . A2|G3 E2|F2 A G F2|D4", 0.42, layer=1)
    s.line(16, "vibe", ".3 A2|. G2 E2||A2 C3|.3 D2||G2 . D2|C2", 0.31, 1, 1)
    s.rhythm(8, 16, "leaf", "4..3.2 4.12.. ..2... 3.14..", 0.2, 1)
    s.line(24, "reed", "E3 A2|D3 . C2|B, D2 G2|C3 G,2|A,3 C3|D4|. E3|G4", 0.57, layer=1)
    s.figure(24, 11, "pizz", ".3.4.. ..3.4. .3...4 .2.3..", 0.371, 1.5, 1)
    s.line(32, "flute", ". G2 E G2|c2 G2 A2|G4~", 0.58, layer=1)
    s.figure(36, 9, "pizz", "..2.3. ..42.. .2.34. ....4.", 0.44, 1.36, 1)
    s.line(36, "whistle", "A3 . B c|G3 c B G|A2 . F D2|D4|G2 A c B2|Ab3 . F2|G2 c2 G2|F3 D2|E4~", 0.49, layer=1)
    s.line(39, "bell", ".2 G2~|||.3 E2|D2~|C3~", 0.237, 1, 1)
    return s


def town():
    # A three-beat promenade in the arcades. At night the market ensemble packs up.
    s = Piece("town", 115, 6, space=0.22, room=2.05, overlay="town_square", delta=3.8)
    waltz = "G9 D/F# Em G/D C9 G/B Am D7"
    bridge = "Bm Em Am D7 G B7 Em E7 Am C9 Bm Em F9 C/E Ds D7"
    s.movement(waltz + " " + bridge + " " + waltz + " " + "C9 B7 Em A7 Am D7 G Ds", rubato=0.035)
    s.line(0, "vibe", ". D G A2 B|c#2 d A3|B2 G E2 F#|D3 . G A|c3 B G E|D2 B, D2 G|E F# G A2 G|F#2 D3", 0.77)
    s.roll(0, 8, "piano", 0.46, pattern=(0, 2, 4))
    s.line(8, "reed", "D2 F# B2 A|G3 F# E D|C2 D E G B|A3 D2 F#|G3 A B d|d# B A F#2 B,|E3 G2 B|G#3 . B d", 0.82)
    s.line(16, "piano", "e3 d c A|G2 E G A c|d2 c B2 A|G3 E F# G|A3 c2 A|G E D C D E|G3 A2 G|F#3 D2", 0.8)
    s.figure(8, 16, "harp", "0.23.4 0.3.2. 0.21.3 0.2.1.", 0.5, 2.2)
    s.line(24, "flute", "D2 G A2 B|c#2 d A3|B2 G E2 F#|D3 . G A|c3 B G E|D2 B, D2 G|E F# G A2 G|F#2 D3", 0.84)
    s.line(32, "reed", "G3 E G c|B2 F# D#3|E G B e3|c#2 B A3|C2 E A c B|A2 G F# E D|G4 . D|A3", 0.7)
    s.figure(24, 16, "piano", "0.12.4 0.13.2 0.1.2. 0.4321", 0.45, 1.68)
    s.line(25, "vln", "D3 F#3|G4 E2|B,5|C3 D3|D5|E4 C2|D3", 0.36)
    s.line(38, "bell", ".2 G2|.2 D", 0.24, 1)
    s.figure(0, 40, "bass", "0..1.. 0...1. 0..... 0..1.2", 0.54, 1.24, 1)
    s.figure(0, 40, "pizz", "..3.4. ..4.3. ..2.4. ..34.3", 0.52, 1.24, 1)
    s.line(1, "whistle", ".2 d2 e d|B3 . B A|G F# E D3|. G A c2 B|G3 .2 D|C2 D E F# G|A4", 0.47, layer=1)
    s.line(16, "vln", "A3 G E C|E3 G3|F#4 A2|B4|A3 G3|E3 C3|D5|D3", 0.57, layer=1)
    s.rhythm(8, 30, "tamb", "...3.. ..4..3", 0.23, 1)
    s.line(24, "oboe", ".3 D E F#|D3 F#3|E3 B,2 D|.2 B, D2 E|E2 D C2 D|B,4|. C D E2 C|D3", 0.45, layer=1)
    return s


def crown():
    s = Piece("crown", 91, 6, space=0.29, room=2.8, lufs=-19.8)
    s.movement("Dm Gm/Bb F/A A7 Dm C Bb As Gm Dm/F C9 F Bb9 Gm A7 -", rubato=0.05)
    s.line(0, "horn", "D2 A, F3|G,4|. A, C F E D|C#3|A,2 D A2 G|E3 D E G|F3 . D C|A,3", 0.64)
    s.line(8, "reed", "D3 G Bb A|F2 E D2 A,|C D E G2 E|C3 F2|D F A c3|Bb2 A G2 E|E3 C#2", 0.8)
    s.figure(0, 16, "harp", "0.1..3 0..2.. 0.12.3 0..21.", 0.5, 2.72)
    s.line(0, "bell", "A2||D2|||G3|F2", 0.29, 1)
    s.movement("Bb F/A Gm A7 Dm Dm/F Gm As Dm Gm/Bb C Dm/F Bb9 Gm As A7", rubato=0.06)
    s.bow(16, 8, 0.4)
    s.line(16, "oboe", "F2 D F G A|c3 A G F|G3 F E D|C#2 E A3|d A G F2 E|D4 A2|Bb2 A G E D|E3", 0.67)
    s.figure(16, 8, "bass", "0..1.. 0.1.2.", 0.58, 1.5)
    s.line(24, "piano", "D2 A d3|e2 d Bb3|. c G E D C|F4|A2 F D3|D2 C Bb,3|A,3 E2|C#3", 0.77)
    s.roll(24, 8, "vibe", 0.37, pattern=(2, 4))
    s.roll(24, 8, "harp", 0.43, pattern=(0, 1, 3))
    return s


def sun():
    # The walker brings the other half of the melody. Leave enough bars for the insects.
    s = Piece("sun", 75, space=0.29, room=2.75, lufs=-21.0, overlay="sun_steps", delta=4)
    s.movement("C9 - F9 - Am9 - Gs - C/E F6 - C/G D9 - G -", rubato=0.15)
    s.line(
        0,
        "piano",
        ".3 G2 d e2|. d~ c3|A5||.2 E G B3 G|E2~|D4 . D G||.4 C E G B|A4 . G D|.3 C2|E4|. D F A2 G E|D3|.3 B, D G2",
        0.72,
    )
    s.roll(0, 8, "harp", 0.32, pattern=(1, 3))
    s.line(8, "piano", "E,5|F,2 C3||G,3 D3|D,4||G,3", 0.39)
    s.line(0, "reed", "C2 . E G2|.5 D2 E|F3 E D A,2|.3 A,2 C|E5||.2 B, D C3|G,4", 0.63, layer=1)
    s.figure(8, 8, "bass", "0..1..2. 0..1.2..", 0.41, 1.6, 1)
    s.movement("F9 G Am9 - Dm/F C/E Gs - F6 - C/G - Am9 F9 C/E Gs - -", rubato=0.12)
    s.line(16, "flute", ".2 A2 G E2|D3 .2 D G B|c5 B G||.2 F3 E D|E2 C2 . G2|D5||.4 A D E G|.2 A3|G5", 0.66)
    s.figure(16, 8, "piano", "0..2.3.. 1.2...3. 0.12.4.. .2..3...", 0.42, 3.4)
    s.line(16, "harp", "F G A c . A2|.2 B D G3|E3 . G A B||F2 . A2 F E|.2 G C E3|.3 D G c2", 0.61, layer=1)
    s.line(24, "piano", "D3 E3||G,3 E3||.4 E G B c|A3 .2 E D|C3 .2 B,|D4 . C2~", 0.58)
    s.line(28, "vibe", ".3 G2 d e2|c2 A4|G2 E3|D4", 0.45, layer=1)
    return s


def dawn():
    s = Piece("dawn", 74, 6, 0.33, 3.2, -20.6)
    s.movement("C9 G/D F6 - C/E D9 Am9 - F9 C/E D7 G C9 Em F6 -", rubato=0.14)
    s.line(0, "harp", ". E G . d e|d3 . G2|A4||.2 G B c2|A3 G F D|E5", 0.67)
    s.line(8, "flute", "C3 E G A|G4 . E|F#2 A d3|B3 G2|E3 . D2|B,2 D E G2|A3", 0.74)
    s.roll(0, 16, "piano", 0.39, pattern=(1, 2, 4))
    s.movement("Dm Em F9 G Am C/E F9 - D9 Gs C6 - -", rubato=0.11, stretch=1.13)
    s.bow(16, 6, 0.36, upper=False)
    s.line(16, "piano", "D A G F E D|E3 B2 G|A2 G A c d|B2 G D2 E|G2 E C2 A,|.2 C E G2|A5||. E F A2 G|D2 C3|E4", 0.69)
    s.line(19, "bell", "G3|E2||C2", 0.26, 1)
    return s


def dusk():
    s = Piece("dusk", 78, 6, 0.27, 2.62, -20)
    s.movement("Am9 Em F9 C/E D9 Am/E B7 Es Am G/B C9 F6 D9 Fm6 C/G -", rubato=0.085)
    s.line(0, "vc", ".2 E D C2|B,4 G,2|A,2 C E3|D2 C2 . E|F2 E D C A,|E4|D#2 F# A3|G#4", 0.72)
    s.figure(0, 8, "harp", "1..3.4 1.2... 0.123. 1..3..", 0.49, 2.2)
    s.line(8, "piano", "A2 G E2 C|D4 . E|G2 d e d c|A4|F D A G F D|Ab3 . F D|E4", 0.76)
    s.roll(8, 8, "piano", 0.42, pattern=(0, 1, 2))
    s.movement("F9 G7 Em Am/G D9 Fm Gs E7 Am9 - F9 Em D9 Es Am -", rubato=0.1)
    s.line(16, "oboe", "A2 G A c B|B2 D G3|B3 G E D|C4|D2 C D F A|Ab3 F2 D|C2 D G2 A|G#4", 0.69)
    s.bow(16, 8, 0.31)
    s.figure(16, 8, "piano", "0.23.4 0.1.32", 0.38, 2.3)
    s.line(24, "piano", "E G B c3|. A E2|. F2 A G E|D3 . B,2|A,2 C D3|B,5|A,3", 0.65)
    s.roll(24, 8, "harp", 0.4, pattern=(0, 1, 2))
    return s


def night():
    s = Piece("night", 60, space=0.41, room=3.65, lufs=-21.7)
    s.movement("G9 - Em - Am - D - G/B C9 G/D - Bm - C9 -", rubato=0.13)
    s.line(
        0, "piano", ".4 D G B2|A2 .2 D3|. B, E G2||.3 C2 E G|A4|F#3||. D . G B A2|E5|D3 B, G,3||.3 B, D . F#|A3~|G4", 0.69
    )
    s.line(0, "vibe", "B3||G2||E2|||. D2||G3|||.2 F#2||E3", 0.37, 1)
    s.movement("Am - G/B - C9 - B7 - Em G/D C9 Cm9 G/D - Ds - -", rubato=0.15)
    s.line(16, "reed", "E2 A . G E||. D3 B,2||C3 . D E2|. G2|F#2 D#3", 0.62)
    s.roll(16, 8, "harp", 0.37, pattern=(1, 3))
    s.line(24, "piano", "B,2 E G . B2|A4 . G2|E3 . C2|Eb2 D . C3|. D2 . B, D G2||A4 . G2", 0.66)
    s.bow(24, 5, 0.25, upper=False)
    return s


def rain():
    s = Piece("rain", 81, 6, 0.36, 3, -20.8)
    s.movement("Em Bm C9 G/D - C9 B7 - Am G/B C9 - Am9 Bm Em -", rubato=0.073)
    s.line(
        0,
        "piano",
        ". B2 G . E|. F#2 D . B,|E4|D2 .2 B,||. G2 E . C|D#3 F#2||A3 G E D|. B,2 D G|E3 . D C||A,2 E B2|. F# . D2|E4",
        0.74,
    )
    s.figure(0, 16, "vibe", ".4..3. ...5.. .3..45 ..4...", 0.43, 1.32, up=12)
    s.figure(0, 16, "harp", "1..2.. 1....3 1.2... ...1..", 0.38, 2.21)
    s.movement("C9 D Bm Em Am Em/B Bs - Em C9 D7 G/B Am - B7 - Em - -", rubato=0.1)
    s.line(16, "reed", "E2 D E G2|F#4 A2|B3 F#3|G4 . E|A2 G C3|B,2 D E2 D|B,4", 0.71)
    s.bow(16, 7, 0.32, upper=False)
    s.figure(16, 8, "piano", "0.2.3. 1..32. 0..124 .1.2..", 0.42, 2.31)
    s.line(24, "piano", ". E B d2 B|c2 B G2|. F# A c2 F#|G4|A3 C2||D#3 B,2||E2 B,3", 0.65)
    s.line(24, "vibe", "B3|. E2|. A2|D2|. G2|||. F#2|. E2", 0.3, 1)
    return s


def forest():
    # A schoolroom echo. Recorder outside the cabin, clarinet answers in the clearing.
    s = Piece("forest", 88, 6, 0.29, 2.35, -20.0, "forest_birds", 5.1)
    s.movement("Em G/D C9 Bm Am Em/B Bs - Em G/D C9 G/B Am C9 B7 -", rubato=0.09)
    s.line(0, "reed", ". B, E G2 F#|D3 . B,2|C2 G, D E G|F#4|E3 D C2|B,2 G, B, D E|F#4", 0.75)
    s.figure(0, 16, "harp", "1.3.2. .2..4. 1..23. 0.1...", 0.46, 1.91)
    s.line(8, "vibe", "B2 A G E2|D3 G2|E4 . D|B,3|. A, C E G A|G3 . E D|D#3", 0.67)
    s.line(1, "whistle", ".3 B d B|G2~|||.2 A c2 B|A2 F#2|||. B e d B2|.2 G E2||.2 B d e G|A2 G2||. F# B2", 0.67, layer=1)
    s.movement("C9 D7 G Em Am D7 G/B - C9 Am Bs B7 Em - -", rubato=0.12)
    s.line(
        16,
        "piano",
        "E2 G B c2|A3 F#2 D|B,2 D G2 D|E3 . D B,|C2 D E B A|F#2 A2 G D|D4||G2 E D C2|A,3 C E G|F#3 . B,2|D#4|E5",
        0.78,
    )
    s.bow(16, 7, 0.32, upper=False)
    s.figure(16, 12, "pizz", "..4..3 ..2.3. .3...2 .3.42.", 0.51, 1.4, 1)
    s.line(24, "whistle", "c3 . E G|A4|. F# G A B2|F#3|E3", 0.49, layer=1)
    s.roll(24, 5, "harp", 0.33, pattern=(0, 2, 3))
    return s


def wood():
    s = Piece("wood", 66, 7, 0.4, 3.65, -21)
    s.movement("Em - F Em/B - Am/E - Bs Em - D9 - C9 - B7 -", beats=(7, 7, 5, 7), rubato=0.12)
    s.line(0, "reed", ".2 E2 F E B,|.2 G,2|C2 B, C2|B,3||. E2 B,2 A,2||F#3 . E2", 0.65)
    s.line(8, "vibe", ".3 B2 G E||F3 . D||. D C G,3||D#4", 0.51)
    s.figure(0, 16, "vc", "0.. . . .1.", 0.38, 3.85)
    s.figure(0, 16, "pizz", ".3..4.. ..1..2. 2..3. ...21..", 0.45, 1.2)
    s.movement("Em/B F9 Em - Am9 G/D F9 - Em - Bs - -", beats=(5, 7, 7, 7), rubato=0.09)
    s.bow(16, 4, 0.28)
    s.line(16, "piano", "B,2 E G A|C3 A, F3|E3 D B,2||. C2 E G|. A3 B G2|F2 E C3||B,3 G,2||. C2 B,3", 0.62)
    s.line(16, "harp", ". E, B, . D|. F,2 A, C2|. E,2 B,2", 0.45)
    return s


PETAL = "E2 A c B A|G3 D2 E|F2 E D A, C|E4 . C|A, C E G2 E|D2 F Ab3|G2 E D C2|D4"


def flowers():
    s = Piece("flowers", 89, 6, 0.28, 2.64, -19.5)
    s.movement("Am9 Em D9 C/E F9 Fm6 C/G Gs F9 G Em Am9 D9 Fm6 C/G G7", rubato=0.095)
    s.line(0, "flute", PETAL, 0.81)
    s.figure(0, 8, "harp", "0.1.34 1.23.4 0..134 1.234.", 0.55, 2.1)
    s.line(8, "harp", "c2 G A c e|d3 G B d|e d B G2 E|A4|F E D A c2|Ab2 F D2 F|E G c d2 c|B3", 0.78)
    s.line(8, "reed", ". C2 D E G|D2 B, D2 G|G4|.2 E G A E|D3 F3|F2 D C2|C3 G,2|B,3", 0.47)
    s.movement("F9 C/E G Am9 F6 G C9 C7 F9 Em D9 C/E F9 Fm6 C/G Es", rubato=0.06)
    s.bow(16, 8, 0.4)
    s.line(16, "flute", "A G A c2 d|e3 d c G|B3 . D G|A5|c2 A G D E|G2 B d2 c|e2 d c G E|Bb3 . G2", 0.83)
    s.figure(16, 16, "piano", "0.21.4 1.23.2 0.1243 0.1..3", 0.44, 1.94)
    s.line(24, "piano", PETAL, 0.72)
    s.line(24, "vibe", "E3||F2||. C2||G3", 0.38, 1)
    s.line(28, "vc", "F,2 A, C3|D2 C Ab,2 F,|G,3 . C D|E4", 0.44)
    return s


def ash():
    # Same line, in the cello's register. Drop the answer and come back through a minor subdominant.
    s = Piece("ash", 57, 6, 0.36, 3.3, -21.4)
    s.movement("Am9 Em D9 - F9 Fm6 C/G - - Am9 Em D9 C/E F9 Fm6 C/G Es -", rubato=0.09)
    s.line(0, "piano", "E2 A c B A|G3 D2 E|F2 E D A, C||A, C E G2 E|D2 F Ab3|G2 E D C2", 0.67, -1)
    s.line(0, "vibe", ".3 B2||. A2|||. Ab2||C3", 0.24)
    s.line(9, "vc", PETAL, 0.61, -1)
    s.roll(9, 8, "piano", 0.33, pattern=(1, 3))
    s.movement("Dm - Am/E - Fm6 - Am9 - -", rubato=0.16)
    s.line(18, "piano", ". A, D F2 E||. B, E C3||D2 Ab,3||A,4", 0.55)
    s.line(18, "harp", "D,3||E,3||F,2||. E2", 0.28)
    return s


def lake():
    s = Piece("lake", 70, 6, 0.4, 3.8, -20.7)
    s.movement("F9 C/E G/D Am9 - F9 Em - D9 G9 C9 - F6 - Gs -", rubato=0.12)
    s.line(0, "piano", ".2 C G A2|E3 . D E|G2 D A,2|C4||. C G B c2|B3 . G E||D2 F A3|B2 A D3|E4||A2 G2 D2||C2 D3", 0.72)
    s.figure(0, 16, "harp", "1...34 ..2..4 1..2.. ...3.5", 0.46, 2.42)
    s.line(0, "vibe", ".4 G2||D3|||.2 C3|||.2 A2||G3|||D2", 0.34, 1)
    s.movement("Am9 Em F9 C/E D9 Fm6 Gs - C9 - G/D - F6 - -", rubato=0.09)
    s.line(16, "flute", "E2 G B c2|B3 . G E|A2 C G A G|E4|D3 E F A|Ab3 . F D|C4||G2 d e d c||A3 G2||D2 C3", 0.74)
    s.roll(16, 8, "piano", 0.43, pattern=(0, 1, 3))
    s.line(24, "vibe", "E2||D2||C3", 0.31, 1)
    s.bow(24, 6, 0.28, upper=False)
    return s


def tide():
    # A hand on the shore bell. The little break at the end of a phrase
    # is the missing reply. Both shores count the same uneven bars.
    s = Piece("tide", 81, 6, 0.329, 3.32, -20.7, "tide_reply", 2.8)
    s.movement("Dm C/E F9 C/G Bb9 F/A Gs A7 Dm C/E F9 Am Bb9 C9 Ds2 -", (6, 6, 6, 5), rubato=0.052)
    s.line(0, "piano", ". D3 A, C|E2 D C2~|. A3 G E|G3~|. F2 A c2|A3 F2 D|C2 . D3|C#2~", 0.63)
    s.line(0, "vibe", ".3 A2~|.3 G2~|||.3 D3|||.2 E2", 0.35, 1)
    s.figure(0, 15, "harp", "0..31. 1..4.2 0.21.. 1...3 0.1.3. 1..2.. 0.1..2 0..3.", 0.415, 2.65)
    s.line(7, "reed", ".3 E~ A|F3 E D2|C2 . G2 E|A3 G2 c|B2 A3|F2 . C D2|E G3 C2|D4", 0.735)
    s.line(8, "piano", "D2 .2 A,2||F2 . C2|E2~|. F A c3|G4 E2|A,5", 0.49)
    s.line(4, "vc", "Bb,5|A,3 . C2|D5|E2~", 0.34, -1)

    # In the middle the two motifs share a bar. A horn answers the
    # clarinet across the channel while the bow falls behind the beat.
    s.movement("Bb9 F/A Gm C7 F9 C/E Dm C9 Bb9 Am Gm Dm/F Bb9 C9 As A7", rubato=0.041)
    s.line(16, "vc", "D2 F c2~ A|A4 . F|G2 A Bb3|G3 . G E|F2 A e2 d|c3 G3|D2 F A . c|G3", 0.66, -1)
    s.line(16, "piano", ".3 F2 A|C3~|.3 D2 Bb,|E3 . G2|A3 . C2|E3~|.3 A2 F|E4 . G", 0.51)
    s.figure(16, 16, "harp", "0.124. 1.32.4 0..12. 0.31..", 0.438, 2.15)
    s.line(24, "reed", "F2 D F . A|E3 C2 A,|Bb, D G2 A G|F3 . A,2|D3 F2 C|G2 E G2 B|A2 D E2 A|C#3", 0.76)
    s.line(24, "piano", ". D2 F3|C2 . E3|. D3||.3 Bb,2 D|C3 .2 G,|A,4 D2|E3~", 0.46)
    s.line(29, "vibe", ".3 G2|.3 A2|.3 C#2~", 0.28, 1)
    s.movement("Dm C/E F9 C/G Bb9 F/A Ds2 -", (6, 6, 6, 5), rubato=0.095, stretch=1.07)
    s.line(32, "piano", ". D3 A, C|E2 D C2|. A3 G E|G2 . C2|D2 F Bb2 A|F2 C A,2|D4", 0.602)
    s.roll(32, 7, "harp", 0.365, pattern=(0, 1, 3))
    s.line(32, "vibe", ".3 A3|||.2 G2~||. D2~", 0.335, 1)

    # After the ascent the answer crosses the missing fifth. A high
    # flute line, a quieter lower string, two glints on the lantern glass.
    s.line(0, "flute", "A2 d3 e|c2 G2 . E|F2 A c3~|B2 G2|d3 c A2|c2 A G F2|G2 d e2 d|c#3", 0.77, layer=1)
    s.line(7, "flute", ".3 E~ G~|A3 d3|c3 . G2|A2 e d2 c|A4", 0.68, layer=1)
    s.line(12, "vln", "d2 c A2 F|G3 c2 B|A2 E D2~", 0.62, layer=1)
    s.figure(0, 15, "pizz", "...4.. ..3..4 ...5.. ..4..", 0.413, 1.52, 1)
    s.line(4, "bell", "D2~||||A,2~|||.3 C2~", 0.277, 1, 1)
    s.bow(8, 7, 0.268, 1, upper=False)
    s.line(16, "horn", "Bb,5|C4 A,2|G,3 D3|E3 C2|A,3 C3|B,3 G,2|A,3 D3|E4", 0.49, layer=1)
    s.line(16, "flute", ".3 A c d|c3 A3|Bb2 d3 c|G5|. c2 e2 d|c2 B G3|A3 . F2|G4", 0.72, layer=1)
    s.line(24, "vln", "d3 . c A|c3 B2 A|G2 Bb d3|c2 A F2 A|d3 e d c|e3 G2 A|d3 . A2|c#2", 0.71, layer=1)
    s.bow(24, 8, 0.284, 1, upper=False)
    s.line(32, "flute", "A2 d3 e|c2 G3 E|F A c3 A|G3|. F A d3|c3 A2 F|E2 D3~", 0.68, layer=1)
    s.line(32, "vibe", ".3 D2||. A2~|||.2 C2|D3", 0.394, 1, 1)
    return s


def ridge():
    s = Piece("ridge", 67, 8, 0.46, 4.0, -21.0)
    s.movement("Ds2 - G/D - D9 - Bb9 - F/A C9 G/D - Ds2 - -", rubato=0.132)
    s.line(0, "horn", ". D,2 A,3 E2|D4|.3 B,2 D3||. A,2 D F E2||D4", 0.71)
    s.line(8, "flute", "C3 . G A c2|G3 . D3|B,2 D A3||.2 D3", 0.65)
    s.roll(0, 14, "vibe", 0.35, pattern=(2, 4))
    s.movement("G/D D/F# G9 - D9 - C9 - Bb9 Gm Ds2 - -", rubato=0.1)
    s.line(15, "piano", ". A d e2 d A G|F#2 E D3|G4 .2 D2||. F A c . E D2||E3 . G3||D2 F D C3|Bb,2 G,2 D3|A,4 D2", 0.75)
    s.bow(15, 8, 0.34, upper=False)
    s.line(23, "horn", "D3 C2 A,2|G,3 . A,3|D5", 0.47)
    return s


def eclipse():
    # One bar every two seconds. At second fourteen the lake loses its reflection.
    s = Piece("eclipse", 90, 6, 0.42, 3.35, -19.7)
    s.movement("F9 C/E D9 Am9 Ab Gs Fm6 - - Cm9 Bb9 Ab Fm Gs C F6 C/G -")
    s.line(0, "piano", ".2 C G A2|E3 . D E|F2 E D A, C|E4 . E|Ab3 G Eb D|C D F A c d|Ab2 G F D2", 0.72)
    s.bow(0, 4, 0.29, upper=False)
    s.bow(4, 3, 0.43)
    s.line(4, "bell", "Eb2|F2|D2", 0.38, 1)
    s.line(7, "vibe", "C4||.2 G3|D3|Eb4", 0.6, 1)
    s.note(7, 0, "drum", 60, 4, 0.33)
    s.line(9, "vc", "C3 Eb D C|Bb,3 D2 C|Ab,2 C Eb3|F3 Ab2 G|F3 D2 G,|C5", 0.74)
    s.figure(9, 8, "harp", "0..23. 0.123. 012345 0.1234", 0.56, 2.28)
    s.bow(12, 5, 0.35)
    s.lift(14, 0.41)
    s.line(12, "flute", "C2 F G Ab2|G2 A d2 c|e2 d c G2|A3 . E D|C5", 0.71)
    assert s.ends[7] == 14 and s.seconds == 36
    return s


def pages():
    s = Piece("pages", 73, 7, 0.39, 3.08, -20.6)
    s.movement("Dm Em/B Bb9 As Dm Em/B Bb9 - Gm F/A Bb9 A7 Dm - As -", rubato=0.049)
    s.line(0, "vibe", "A D E . F2 A|. E2 B,2 G,|A,2 D E . F2|E3 .2 D|A D E . F2 A|. B G E D3|C2 F D3", 0.71)
    s.figure(0, 8, "pizz", "..2..4. 1....2. .3..42. ...2...", 0.48, 1.32)
    s.bow(8, 6, 0.33, upper=False)
    s.line(8, "reed", ". D . G A Bb2|A3 . C2 F|D3 F E D C|C#3 E2 G2|A4 D2||E3 . D2", 0.71)
    s.figure(8, 8, "harp", "0..2.13 ..1..43", 0.46, 2.86)
    s.movement("D9 - G/D - Dm/F Em/B Bb A7 Dm - -", rubato=0.1)
    s.line(16, "piano", "D E F A3 c||B G E D3||F3 . A c d|B2 G D E3|F2 D C A,2 D|C#3 E3|D4", 0.77)
    s.line(16, "bell", ".4 A2||.4 G2|||.3 E2|F3||D2", 0.34, 1)
    s.roll(20, 5, "harp", 0.43, pattern=(0, 1, 3))
    return s


def flight():
    s = Piece("flight", 144, 12, 0.252, 2.55, -19.4, "flight_sail", 3.8)
    s.movement("C9 F9 Am9 Gs C9 G/B Am9 Em F9 C/E D9 Gs", rubato=0.03)
    s.line(0, "piano", ".3 G2 d e3 d c A|G4 E2 D3 . G A|c3 B A G E2 G2 E D|D6 .3 D E G", 0.85)
    s.line(
        4,
        "flute",
        "G3 d e2 d c2 G A c|B4 G2 D3 . E G|A2 B c3 B G E4|G6 .3 E G B|c3 G A c e3 d c A|G3 D E G c4 G2|F3 D A c d3 c A F|G6 .2 D E G A",
        0.86,
    )
    s.figure(0, 12, "harp", "0.123.4.2432 0.124321.34. 0124.3.1245. 0..12.3.2.1.", 0.49, 2.7)
    s.bow(4, 8, 0.31, upper=False)
    s.movement("F9 G Em Am9 D9 C/E F6 G C G/B Am9 F9 D9 Fm6 Gs G7", rubato=0.021)
    s.lift(12)
    s.line(
        12,
        "vln",
        "c4 B2 A3 G A c|d4 G2 d3 c B A|B2 G E3 G4 A B|c6 .3 G A B|A3 G E D A4 G F|E3 G A B c4 G2|A2 d c3 A2 G D2 E|D6 .3 G A B",
        0.87,
    )
    s.line(
        20,
        "flute",
        "e3 d c G e3 d e g|d3 B2 G D3 E G B|c4 B2 A3 E G A|c6 .3 G A c|d3 c A F D3 E F A|Ab2 G F3 C4 D F|G3 A c d G4 A2|B6",
        0.84,
    )
    s.figure(12, 16, "piano", "0.12342.3213 0.124.1.23.4 0123.4.123.4 0.134.1.2.3.", 0.48, 2.3)
    s.bow(12, 16, 0.37, upper=False)
    s.line(12, "flute", ".6 E3 G A B|B3 .2 D G2 A2 B d|e4 .2 E2 G2 E D|E4||G3 E D C E3|F4 A4|G6", 0.48)
    s.movement("Em F9 C/E D7 G9 Em Am D7 G D/F# Em C9 Am D7 Gs G", rubato=0.03)
    s.line(
        28,
        "reed",
        "G3 E B, D E4|A2 G E C2 D3 E2 G|E4 .2 G3 A B c|A3 F#2 D A3 B2 c|B4 .2 A2 G F# D2|E6 D2 E G2 B|A4 E2 C3 D2 E|F#6",
        0.76,
    )
    s.figure(28, 8, "harp", "0.1.24..3.2. 1.23.4.32.1.", 0.54, 3.1)
    s.line(
        36,
        "flute",
        "D3 A B2 A G2 D E G|F#4 D2 A,3 . B, D|E3 F# G A B3 d e d|c6 .3 G A B|c3 A2 G E3 D2 E|F#2 D G A2 d4 c2|B3 A G D C3 D E F|D5 .4 G2~",
        0.85,
    )
    s.bow(36, 8, 0.4)
    s.figure(36, 8, "piano", "0124.3.124.3 0.123.4.32.1", 0.52, 2.52)
    # Four surges. The sail is a second orchestration of the same
    # melody, with an open middle for the rider to hear the wind.
    s.line(0, "vc", "C4~ .2 E3 D3|C6 .2 C3|E4 .2 A,3 C3|D4", 0.339, -1)
    s.line(3, "vibe", ".6 D2 G3|G4~||.6 E3~|D3", 0.271, 1)
    s.line(8, "vln", "A6 E4|E3 G3 C4|D4 F4|D8", 0.372)
    s.line(20, "reed", "G4 A2 G4|D6 .2 E2 D2|E2 G2 C4|F6 E3|D2 A,2 D4|D6 . C3|D4 . G4|D6", 0.455)
    for i, n in [(0, 12), (12, 14), (32, 11)]:
        s.figure(i, n, "low", "0..1..0.10.. 0..1.20..1.0 0..10.1..2.. 0..1..2.....", 0.66, 0.91, 1)
        s.rhythm(i, n, "drum", "8.....6..3.. 8..3..6....3 7..2..6..4.. 8.....5.....", 0.64, 1)
        s.rhythm(i, n, "leaf", "825542735542 725432635652 8..4..734..2 73543.62....", 0.395, 1)
        s.rhythm(i, n, "tamb", "......2..4.. ...4.2...5.. ...4.....3.. ......5.....", 0.28, 1)
    s.figure(0, 4, "pizz", ".2.3.4..3.2. ...4..3..2..", 0.57, 1.24, 1)
    s.line(0, "vln", "E3 G3 c4 B2|A6 G3 A3|E4 G2 A3 E3|F3 D3 . G3", 0.49, layer=1)
    s.figure(4, 8, "bow", "2..3.432.423 .32.34...4.3 2..3.42.343. 2..3..4.....", 0.48, 0.83, 1)
    s.figure(12, 14, "bow", "2.3.4..3.423 .3.434...2.3 2..4.35.4..3 2..3..4.....", 0.51, 0.85, 1)
    s.line(26, "vln", "A3 c2 A D4|D6~|||E4 . G4|D3 . G4", 0.366, layer=1)
    s.figure(32, 11, "bow", ".234.2.3.54. 2..3.423..4. 2..3..4..3.2 .34..2.3.234", 0.48, 0.86, 1)
    s.line(42, "horn", "D6 G4|G9", 0.54, layer=1)
    s.line(3, "horn", "D6 G6|E6 G4|D6 B,6|C6 E6|B,9|C6 D2 E4|C9|A,3 C3 D6|G6", 0.58, layer=1)
    s.line(18, "horn", "F4 G4 A4|B6 G4|E6 C6|D6 G4|A6 E4|F6 C4|D6 F4|D6 C6|D9", 0.53, layer=1)
    s.line(36, "vln", "B6 G4|A6 F#4|G4 A2 B6|E8|E3 G3 A6|A6 F#4|G8|D6", 0.68, layer=1)
    for i in [4, 12, 20, 36]:
        s.lift(i, 0.44, 1)
    return s


def battle():
    # A lopsided 3+3+2 run, turning into longer notes in the middle eight.
    s = Piece("battle", 135, 8, 0.18, 1.65, -18.55, "battle_hot", 4.4)
    verse = "Am Am/G F9 E7 Dm Am/E F9 E7"
    s.movement(verse + " C9 G/B Am Em F9 G Es E7 Dm G7 C9 F9 B7 Em F9 Es " + verse + " Dm C/E F9 G E7 Am9 F9 E7")
    for i, n in [(0, 16), (24, 16)]:
        s.figure(i, n, "low", "01.01.21 01.21.01 0.101.21 0..1.210", 0.69, 0.91)
        s.rhythm(i, n, "skin", "9..6..7. 7.25..64", 0.48)
        s.rhythm(i, n, "drum", "9.....7. 8..5.... 9.....6. 8..5..34", 0.64)
    s.line(
        0,
        "piano",
        "A, E A . B c B A|G2 E . G2 D E|F2 C . E G A c|B G# E . D E F G#|A2 G F . E D C|E2 A B c2 A E|F E C . A,2 C D|B, E G# B E2",
        0.88,
    )
    s.line(
        8, "flute", "G3 E G A B c|d3 B G2 D G|A2 B c e2 d c|B4 . E G B|c3 A G2 E D|D G A B d3 B|A2 G F E D B,2|E3", 0.8
    )
    s.figure(8, 16, "piano", "0.24.321 0.12324. 0..1.24. 0.124.23", 0.51, 1.65)
    s.bow(16, 8, 0.36, upper=False)
    s.line(
        16,
        "reed",
        "F2 D A3 G F|D2 G B d2 B G|E2 D C G, C E G|A4 . E G A|B3 A F# D# B,2|E4 . G B d|c2 A2 F E D C|B,2 E3",
        0.83,
    )
    s.line(24, "vln", "A3 B c2 B A|G3 E D2 E G|A2 c2 e3 c|B2 G#2 E4|D2 E F A2 c A|B4 c2 A2|G2 E2 D2 C2|B,3 E3", 0.85)
    s.line(
        32,
        "piano",
        "D A c d . c A F|E C G . c2 B G|A G E C D F G A|B4 . D G B|G#3 A B2 F D|C2 E A c2 B A|G F E C A, C D F|E2 G# B d3",
        0.85,
    )
    # A three-note answer to the quick charm. Reserve the high, short
    # attacks for the phrases between her responses and the long bows.
    s.line(0, "vc", "A,3 E3 . A,|G,3 . G,2 B,2|A,2 . C3 F2|E4 .2 B,2", 0.49, -1)
    s.line(4, "vln", ".3 D E F2 A|E3 . C3|C2 A, . E2 F2|E5", 0.553)
    s.line(8, "vc", "C2 E G3 E2|D4 .3 G,|A,3 C4|B,3 E3|C4 A,3|G,3 . D4|A,3 B,2 E3|E4", 0.5, -1)
    s.line(24, "flute", ".4 A B c2|B3 . E2 G2|A3 . c3|B2 . E4", 0.46)
    for i in (0, 24):
        s.figure(i, 8, "bow", "23.43..3 2.343.42 4.2.3..4 2..34...", 0.54, 0.8, 1)
        s.rhythm(i, 8, "snare", "..3.8..3 ..4.8.26 ..3.9..2 ....6...", 0.432, 1)
        s.rhythm(i, 8, "leaf", "73549456 63437464 7..53.64 ..43.6..", 0.35, 1)
    s.figure(8, 8, "bow", "2..43.23 2..343.2 32.4.3.4 2..32...", 0.582, 0.85, 1)
    s.line(8, "oboe", ".3 C2 D E2|D4 . G2|E2 C3 . A,2|B,3 . E3|A3 . C3|D2 E G3 B,2|A,3 . B,2 D2|E5", 0.55, layer=1)
    s.figure(16, 8, "pizz", ".23..3.2 2..3..2. .23..4.3 ...3..4.", 0.64, 1.15, 1)
    s.rhythm(20, 4, "skin", "7..5..6. 8..3.4.2 82.4..6. 82.4.678", 0.65, 1)
    s.figure(32, 8, "bow", "234.32.3 2.343.42 432.32.4 2..34323", 0.56, 0.8, 1)
    s.rhythm(32, 8, "snare", "3...8..3 .4.37.26 ..5.8..3 3..68436", 0.47, 1)
    s.rhythm(32, 8, "leaf", "72547456 53427464", 0.32, 1)
    s.line(0, "horn", "E3 A,3 C2|D4 . G,3|A,3 C3 F2|E5|D3 F3|E4 C4|F3 G2 A3|G#4", 0.62, layer=1)
    s.bow(8, 8, 0.36, 1)
    s.line(16, "vln", "A4 F4|G4 B4|c5 B3|A6|F#3 A3 B2|G5|A3 G3 F2|E6", 0.75, layer=1)
    s.line(28, "horn", "F4 D4|E6|A4 F4|G#5|A4 F4|G4 E4|F4 A4|G6|E3 B,2 E3|A4 E4|F4 A4|E5", 0.57, layer=1)
    for i in [0, 8, 16, 24, 32, 39]:
        s.lift(i, 0.39, 1)
    return s


def duel():
    # A lesson remembered at speed. The first sixteen pitches are the
    # porch song, contracted into four bars of six. Let the student
    # finish her own phrase before the teacher starts another.
    s = Piece("duel", 132, 6, 0.235, 2.24, -18.7, "duel_hot", 4.7)
    lesson = "Em D/F# Em/B C6 Am G/B C9 B7"
    answer = "G9 D/F# Em G/D C9 G/B Am D7"
    s.movement(lesson)
    s.movement(answer)
    s.movement("G D/F# Em C9 Am Em/B Bs B7", beats=(6, 6, 5, 7))
    s.movement("C9 G/B Am Em/B F9 C/E Bs B7")
    s.movement(lesson)
    s.movement(answer)
    s.movement("C9 D7 G9 Em Am B7 Em Bs")

    porch = "B, E G2 F# E|D2 B, F#,2 .|G, B, E2 D .|C2 B, A, G,2"
    leap = "G2 d e2 d|c A F# D2 E|G2 B d e B|A2 G D3"
    # Light feet on the first beat and a turning figure on the fourth.
    # On a low-volume phone the melody still carries the metre alone.
    for i in [0, 32]:
        s.figure(i, 8, "bass", "0..1.. 0...1. 0..1.2 0.....", 0.57, 1.56)
        s.figure(i, 8, "pizz", "..2.3. .34.2. ..4.32 .43...", 0.45, 0.89)
        s.rhythm(i, 6, "leaf", "5..2.. ...4.. 5..24. ......", 0.225)
        s.roll(i + 6, 1, "harp", 0.48, pattern=(1, 3, 4, 5))
    s.line(0, "reed", porch, 0.99)
    s.line(1, "piano", ".3 A D F#|B2~|||.3 G B d|e2 d B2 G|E2 D C2 B,|D#2 F# A2 B", 0.85)
    s.line(4, "flute", "A2 c B2 A|G3 .2 B,|C E G A G E|F#3", 0.91)
    s.line(7, "vc", ".3 B, D# F#", 0.66)

    # Across the clearing. An opening fifth, two turns and a short answer
    # from the other side. The two appearances trade solo and descant.
    for i in [8, 40]:
        s.figure(i, 8, "bass", "0..1.2 0..1.. 0..1.. 0...1.", 0.61, 1.63)
        s.figure(i, 8, "harp", "1.234. ..2.43 1..234 ..3..4", 0.52, 1.96)
        s.line(i, "flute" if i == 8 else "vln", leap, 1.01)
        s.line(i + 4, "reed" if i == 8 else "flute",
               "E G c2 B A|G2 D B, G, B,|C2 E A2 G|F#3 . D E", 0.97)
        s.line(i + 3, "vibe", ".3 B~ d~ G~|E3~", 0.46, 1)
        s.line(i + 6, "bow", ".2 E C A,2|D2 . F#~ A~ .", 0.43)
    s.line(9, "vc", "D3 . D F#|G2 B E3|D4|.3 C E G|D2 B, G,3|A,4|D3", 0.54, -1)

    # One short step, one long: 5+7 eighths in place of two sixes.
    # The woodwind leaves off just before the piano can catch it.
    s.figure(16, 8, "pizz", "0..2.3 1..4.. 0..13 0.3.4..", 0.54, 1.14)
    s.line(16, "whistle", "G3 B d B|A2 F# D3|E G B2 A|G3 .4|.3 E G A|B2 G E3|F#2 E B,2", 0.85)
    s.line(17, "piano", ".3 D E F#|G2 .2 B|c2 G E2 D C|E3 A2 G|.3 B, D E|F#2 A E2|D#3 . B, D# F#", 0.96)
    s.line(18, "vc", "E,3 G,2|C,4 . G,2|A,3 C E2|B,4|B,,3 F#,2|B,,4", 0.71)
    s.roll(22, 1, "harp", 0.53, pattern=(1, 4, 5))

    # A breath where the little knocks used to fall. A low solo over a
    # suspended dominant, high keys answering across the stereo field.
    s.bow(24, 4, 0.39, upper=False)
    s.line(24, "vln", "G3 e2 d|B2 d G3|A3 c B G|B4|A2 G F E2|G3 E2 D|B,2 E F#2 E|D#3 .2 B,", 0.97)
    s.line(25, "key", ".4 B, D|E2 G A2 .|.3 G B e|c4 . A|G2~|.3 E A B|F#3 D#2 B,", 0.74, 1)
    s.figure(24, 8, "harp", "0..13. 0..234 0..1.. 0..2.3", 0.53, 2.75)
    s.line(28, "vc", "F,2 C F2 E|E3 G,2 C|B,5|B,,3", 0.64)

    s.line(32, "piano", porch, 0.98, 1)
    s.line(32, "reed", ".3 B, E G|F#3 D2 B,|E3 G2 E|.3 C2 D|E2 A c2 B|G2 D B,3|C E G B2 A|F#3 . D# F#", 0.79)
    s.line(36, "vln", "A2 G E3|D3 .2 D|E3 G2 E|D#2 F# B3", 0.89)
    s.line(40, "reed", "B,3 D2 G|F#2 D A,2 D|E3 B,2 G,|B,4|C3 E2 G|D3 B,3|A,3 C2 E|D3", 0.64)
    s.line(48, "flute", "c3 B A G|F#2 A d2 c|B2 G d3|e3 . B G|A2 c B A G|F#3 D# F# A|G3", 0.97)
    s.line(49, "piano", ".4 D F#|G2 B d B G|.3 E G B|c3 A2 G|F#2 D# B,2 D#|E G B e2 d|B3", 0.81)
    s.line(54, "reed", ".3 B, E G|F#2 E B,2 .", 0.83)
    s.figure(48, 7, "bass", "0..1.. 0..12. 0.1.2. 0..1..", 0.56, 1.5)
    s.figure(48, 8, "pizz", ".4.3.2 .4.3.2 .43.2. .4....", 0.47, 1.08)
    s.roll(55, 1, "harp", 0.4, pattern=(0, 2, 4), after=0.16)

    # Broom and wolf. The second player enters at any beat of the first,
    # so the lines stay independent, with no doubled tutti attacks.
    for i in [0, 32]:
        s.figure(i, 8, "bow", "..3.4. .2.4.3 ..324. 2.4.32", 0.48, 0.825, 1)
        s.rhythm(i, 8, "drum", "7..4.. 8..... 7..5.. .3.6.4", 0.59, 1)
        s.line(i, "vc", "E,3 B, G, E,|F#,2 A, D3|B,2 E G2 E|C2 A, E,3|A,2 C E3|D2 B, G,3|C2 E G3|F#2 . B,3", 0.66, layer=1)
        s.line(i + 4, "vln", "C3 E2 A|D3 G3|E2 G2 A2|B3", 0.62, layer=1)
    for i in [8, 40]:
        s.lift(i, 0.36 if i == 8 else 0.49, 1)
        s.figure(i, 8, "low", "01..2. 0..1.2 0..1.2 0..2..", 0.65, 0.92, 1)
        s.rhythm(i, 8, "drum", "9..6.. 8.3..4 9..7.. 8..4.5", 0.61, 1)
        s.rhythm(i, 7, "tamb", "...6.. ..3... ...5.2 ......", 0.34, 1)
        s.line(i, "horn", "D3 B,3|D3 A,3|B,4|D3|C3 E3|G3 D3|C2 E F#2 G|A3", 0.59, layer=1)
        s.line(i + 2, "bow", ". E G B G E|. D G B G D|. E G c G E|. D G B G D|C2 E G2 E|F#2 A d2", 0.52, layer=1)
    s.rhythm(16, 8, "skin", "9..42. 7..6.3 7..4. 8..5.23", 0.74, 1)
    s.figure(16, 8, "bow", "2..34. ..2.32 .234. .23.432", 0.53, 0.96, 1)
    s.line(16, "horn", "D3 G2 D|A,2 D F#3|E3 B,2|C4|A,3 C2 A,|B,3 G,2 .|B,3 E2|F#3 D#2 .", 0.59, layer=1)
    s.line(24, "oboe", ".3 G E G|D4|.2 E C2 E|D4|C3 A,2 C|E3 G,3|F#5|B,2", 0.53, layer=1)
    s.bow(24, 8, 0.44, 1)
    s.rhythm(30, 2, "skin", "...453 9.3457", 0.63, 1)
    s.lift(32, 0.34, 1)
    s.bow(40, 15, 0.45, 1)
    s.lift(48, 0.46, 1)
    s.rhythm(48, 7, "drum", "9.6.7. 7.6.5. 8..6.. 9....3", 0.69, 1)
    s.figure(48, 6, "bow", ".23.4. .24.32 .324.3 2..43.", 0.62, 0.84, 1)
    s.line(48, "horn", "E3 G2 A|A3 F#2 D|G4|B3|E3 C2 E|F#2 B,3|E4 . .", 0.68, layer=1)
    return s


def boss():
    # Five beats against four, the seven-note seal from a page lodged in the horn call.
    s = Piece("boss", 110, 10, 0.26, 2.45, -18.6, "boss_hot", 4.35)
    s.movement("Dm Eb/G Bb9 A7 Dm Cm9 Gm As Bb9 C9 Dm Dm/F Gm Eb A7 As", beats=(10, 10, 8, 8))
    s.movement("Dm Am/E F9 C/E Gm Bb As A7 Dm Cm9 Bb9 A7 Gm Eb Dm A7", beats=(8, 8, 10, 10))
    for i in [0, 8, 16, 24]:
        s.rhythm(i, 8, "drum", "9...4.83.. 8..25...94 9..45.72 9..78..4", 0.76)
        s.figure(i, 8, "low", "01.10.21.0 0..2101.20 01.01.21 012.1021", 0.71, 1.23)
        s.rhythm(i, 8, "snare", "..345..46. 4.356..427 ..4.8..3 .4..7534", 0.56, 1)
        s.figure(i, 8, "bow", "234.324.32 232.434.32 2.3423.2 24.23234", 0.61, 0.98, 1)
    s.line(0, "horn", "D3 A, D E F3 A|G4 Eb3 C3|D2 Bb,2 F4|E4 C#2 A,2|D3 A,3 F2 E D|Eb4 C3 G,2|G,3 D3 F2|E5", 0.93)
    s.line(8, "vln", "F3 E F A c3 A|G3 C G A c3 G|A3 D F2 E D|A4 D4|Bb3 A G D Bb,2 D2|G4 Eb4 D2|C#3 E G2 A2|E5", 0.91)
    s.bow(8, 8, 0.42, upper=False)
    s.line(
        16,
        "piano",
        "D A d e f2 e d|c2 G E C E G c|A G F C A,2 F E D C|E3 G c3 G E D|G D Bb, F D2 G A|Bb2 F D C2 D F|A4 G E D A,2 E|C#2 E G A4",
        0.94,
    )
    s.figure(16, 8, "harp", "0..2.3.1 0.121.4.", 0.61, 2.15)
    s.line(
        24,
        "horn",
        "A3 D F2 D2|Eb3 G C4|Bb,2 D2 F3 D C Bb,|A,3 E3 C#4|D3 G, D2 F G|G3 Eb D4|A,3 D3 A4|G2 E D C#2 A,3",
        0.93,
    )
    s.bow(0, 8, 0.39, 1)
    s.bow(24, 8, 0.47, 1)
    s.line(8, "horn", "D5 F4|E5 G3|F3 A,2 D3|A,3 D4|G,3 Bb,3 D4|Eb5 C4|E3 G3|A4", 0.65, layer=1)
    s.line(16, "vln", "F4 A4|G4 E4|F3 A3 c4|G6 E3|Bb4 F4|D3 F4|E3 G3 A3|G3 E5", 0.77, layer=1)
    for i in [0, 4, 8, 12, 16, 24, 28]:
        s.lift(i, 0.46, 1)
    return s


def final():
    # The two sparring lines agree for the first time when the title theme arrives.
    s = Piece("final", 147, space=0.246, room=2.53, lufs=-18.65, overlay="final_hot", delta=4.1)
    s.movement("Em D/F# G B7 C9 Am Bs B7 Em G/D C9 G/B Am Em/B F9 B7")
    s.movement("C9 G/B Am Em F9 G Am Gs F9 G Em Am9 D9 G C9 C7")
    s.movement("F9 G/B C9 Am9 D9 Gs F9 G Am D7 G Em C9 F#7 Bm B7")
    s.line(
        0,
        "piano",
        "B, E G B e2 d B|A2 F# . D F# A d|B3 D G2 A B|A F# D# B, F#3 B,|C E G c e2 d B|c2 G E A3 E|F#3 E D# E F# A|B4",
        0.91,
    )
    s.line(
        8,
        "flute",
        "e3 d B2 A G|d3 B A G2 D|E2 G c d2 c G|B3 D G2 A B|c2 A c e2 d c|B2 G E G2 A B|c3 A F E D C|D# E F# A B3",
        0.86,
    )
    s.line(16, "vln", LETTER + "|" + ANSWER, 0.94)
    s.line(24, "flute", REFRAIN + "|" + RETURN, 0.88)
    s.line(
        32, "vln", "A2 G A c2 d e|d3 G d2 c B|G2 d e2 d c A|E4 . E G A|d2 A c d2 e f|e3 d c2 G B|A2 G E G2 A c|d4", 0.96
    )
    s.line(
        40,
        "piano",
        "A c e A c2 B A|F#2 A d A2 F# D|G B d G B d e g|B3 G E2 B, D|C2 E G c2 B G|A#2 C# F# A#2 F# E|D3 C# B,2 D F#|D#3 B,",
        0.92,
    )
    s.figure(0, 16, "low", "0.120.12 0.1.21.0 012.0.12 0.1.02.1", 0.62, 0.88)
    s.figure(16, 24, "piano", "0.124321 0.132.43 0124.321 0.124.21", 0.53, 1.93)
    s.figure(40, 8, "low", "0.1.02.1 0.120.12", 0.62, 0.9)
    s.bow(16, 24, 0.42, upper=False)
    s.bow(8, 8, 0.34)
    for i, n in [(0, 16), (24, 24)]:
        s.rhythm(i, n, "drum", "9..3..6. 8...7..4", 0.64)
        s.rhythm(i, n, "leaf", "62436534 53426453", 0.39)
        s.rhythm(i, n, "snare", "..3.8..4 ..4.9364", 0.56, 1)
    for i in [8, 16, 24, 32, 40]:
        s.lift(i, 0.39)
    s.figure(0, 48, "bow", "23243.23 232.4323 432.32.4 2432.343", 0.56, 0.87, 1)
    s.line(0, "horn", "E3 B,2 E3|F#4 D4|G3 D2 B,3|D#6|E4 G4|A3 E3|F#4 B,4|B,5", 0.76, layer=1)
    s.line(8, "vln", "G4 E4|D4 B,4|E3 G3 A2|G5|A3 G2 E3|E6|F4 A3|B6", 0.68, layer=1)
    s.line(16, "flute", ".2 E G A3 G|B2 D G . G A B|c3 B E2 G A|B4|c3 A G E D E|D3 G A3 B|c4 B3|G4", 0.57, layer=1)
    s.line(24, "horn", "F4 C4|G4 D4|E3 D3 B,2|A,4 E4|D4 A,4|B,3 D3 G2|E6|G3 E4", 0.71, layer=1)
    s.bow(32, 16, 0.42, 1)
    s.figure(32, 16, "harp", "1.342.45 12345432", 0.57, 1.6, 1)
    return s


def ending():
    # A closing song without vocals. The short bars just before the chorus are a drawn breath.
    s = Piece("ending", 101, space=0.26, room=2.9, lufs=-19.15)
    s.movement("Am9 G/B C9 F9 D9 C/E Fm6 Gs", rubato=0.09, stretch=1.09)
    s.line(
        0,
        "piano",
        ".2 E A c2 B A|G4 . D G A|B2 G E G2 E D|C4 .2 C D|E F A c d2 c A|G2 E D C2 . C|D3 F Ab2 G D|C3 B,3",
        0.8,
    )
    s.roll(0, 8, "harp", 0.43, pattern=(0, 1, 3))
    verse = "C9 Em Am9 G/B F9 C/E D9 Gs"
    s.movement(verse + " " + verse, rubato=0.038)
    s.line(
        8,
        "reed",
        "G, C E G B2 G E|D3 E G2 . E|C E G B c2 B A|G4 . D E G|A2 G A c3 B|G2 E D C2 D E|F3 E D2 C A,|B,4",
        0.86,
    )
    s.line(
        16,
        "flute",
        "G E G c B2 G E|D2 E G B2 G E|A3 B c2 B c|d4 . E G B|c3 B A G E D|E2 G c d2 c G|A2 d c A2 G E|D4 .2 C D",
        0.83,
    )
    s.figure(8, 16, "piano", "0.124.32 0.1234.1 0.134.24 0..24.31", 0.49, 2.61)
    s.bow(16, 8, 0.32, upper=False)
    s.movement("Am9 Em F9 C/E D9 Fm6 Gs G", beats=(8, 8, 8, 8, 7, 7, 6, 6), rubato=0.045)
    s.line(24, "oboe", "E2 A c B2 G E|D3 E G3 B|c2 G A G2 E D|E4 . C D E|F3 E2 D C|D2 F Ab3 G|G A c d2 c|B3 . G A", 0.77)
    s.bow(24, 8, 0.37)
    s.figure(24, 8, "harp", "0...12.4 0.1.234.", 0.46, 2.76)
    s.movement("F9 G Em Am9 D9 G C9 C7 F9 G/B C9 Am9 D9 Gs C9 C7", rubato=0.024)
    s.lift(32, 0.48)
    s.line(32, "flute", REFRAIN + "|" + RETURN, 0.9)
    s.line(32, "piano", REFRAIN + "|" + RETURN, 0.46, -1)
    s.line(40, "vln", "c3 d e2 d c|d3 B G2 A B|c2 d e g2 e d|e4 . c B A|A3 G F2 E D|D2 E F G2 A B|c5 . G A|Bb4", 0.98)
    s.line(40, "flute", "A4 G2 E D|G4 D2 . E|G2 A G E2 D C|E4|F2 E D F2 G A|G4 D3|E4 . G2|G4", 0.58)
    s.figure(32, 16, "piano", "0.123432 0.123.41 0.124321 01234.23", 0.48, 2.4)
    s.bow(32, 8, 0.4)
    s.bow(40, 8, 0.44, upper=False)
    s.rhythm(32, 16, "drum", "8...6..4 8..46.4.", 0.5)
    s.rhythm(32, 16, "leaf", "63457346 72366345", 0.4)
    s.rhythm(32, 16, "snare", "..5...6. ..6...54", 0.34)
    s.movement("F9 Fm6 C/E Am Dm G7 C6 - C9 F9 C/E Gs C6 - -", rubato=0.13, stretch=1.17)
    s.line(48, "vc", "C3 D E2 D C|Ab,3 C D2 C Ab,|G,2 D E2 D C A,|E4 . G, C E|F3 E D2 C A,|B,4 D3|C5", 0.72)
    s.roll(48, 8, "piano", 0.47)
    s.line(56, "piano", ".3 G2 d e2|d c A4 . G|E2 D C3|. D G B .2 G D|C6", 0.73)
    s.roll(56, 5, "harp", 0.38, pattern=(0, 1, 3))
    s.line(60, "vibe", ".3 E2 G2|C3~", 0.28, 1)
    # Finish the fermata on a half second. A 27-sample MP3 remainder leaves extra LAME padding.
    s.ends[-1] = 155.5
    return s


def book():
    return [
        title(),
        home(),
        town(),
        crown(),
        sun(),
        dawn(),
        dusk(),
        night(),
        rain(),
        forest(),
        wood(),
        flowers(),
        ash(),
        lake(),
        tide(),
        ridge(),
        eclipse(),
        pages(),
        flight(),
        battle(),
        duel(),
        boss(),
        final(),
        ending(),
    ]


def chimes():
    # Same event slots and buses as the client. Level-up is a two-part chord.
    out = []
    for name, tempo, inst, melody, base in [
        ("koto_stinger_1", 204, "harp", "G d e2 c A2", "C9"),
        ("koto_stinger_2", 198, "vibe", "E A c B A3", "Am9"),
        ("learn_fanfare", 164, "harp", "A D E . F A d2 e2 d3", "Dm"),
        ("jingle_festival", 156, "flute", "G2 d e2 d c A G2 c4", "C6"),
        ("levelup_chime", 195, "bell", "C E G d e2", "C9"),
        ("levelup", 195, "harp", "C, G, C E G2", "C9"),
    ]:
        size = 20 if tempo < 180 else 12
        s = Piece(name, tempo, size, 0.27, 1.75, -19.8 if not name.startswith("levelup") else -22.0, once=True)
        s.movement(base)
        s.line(0, inst, melody, 0.84)
        if name == "jingle_festival":
            s.line(0, "horn", "E3 G3 F2 E2 C4", 0.48)
            s.line(0, "piano", "C, G, C E G A E D C, G, E3", 0.69)
            s.lift(0)
        elif name == "learn_fanfare":
            s.line(0, "vibe", ".3 A . d e3 . d2", 0.51)
        elif name.startswith("koto"):
            s.note(0, 0, "piano", 48 if name.endswith("1") else 45, 4, 0.39)
        out.append(s)
    return out
