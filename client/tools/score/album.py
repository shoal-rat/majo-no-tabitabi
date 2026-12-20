"""Optional listening edition. Render once from the written parts, without the runtime loop overlap."""

import subprocess
import zipfile
import numpy as np
from render import SR, master, render
from samples import TEMP
from airs import book, chimes

ALBUM = "寄往明天的信"
TITLES = {
    "title": "未封缄的信",
    "home": "清晨的餐桌",
    "forest": "小屋外的第二声",
    "duel": "请再试一次",
    "lake": "水面写着天空",
    "eclipse": "日轮的背面",
    "dawn": "太阳升起以前",
    "sun": "鞋尖的草籽",
    "flight": "风借给我的翅膀",
    "ridge": "群山之间的长音",
    "town": "钟楼下的星期三",
    "pages": "第七拍的封印",
    "battle": "逆风三步",
    "boss": "守印者的第五拍",
    "dusk": "炊烟的方向",
    "night": "把星光放轻",
    "wood": "看不见天空的树",
    "flowers": "花束的颜色",
    "crown": "阶梯与远钟",
    "ash": "同一束花",
    "rain": "屋檐外的旅人",
    "final": "两个人的答案",
    "ending": "寄往明天",
    "tide": "雾灯的回信",
}
# Elapsed seconds, gain. The album follows one possible performance of each interactive part.
DYNAMICS = {
    "home": [(0, 0), (12, 0), (15, 0.9), (33, 1), (52, 0.6), (64, 0), (85, 0.19), (94, 0.8), (100, 0)],
    "tide": [(0, 0), (28, 0), (31, 0.98), (44, 1), (54, 0.88), (60, 1), (86, 0.72)],
    "town": [(0, 0.45), (7, 0.95), (37, 0.95), (54, 0.1)],
    "forest": [(0, 0.48), (4, 1), (35, 0.6), (51, 0.24)],
    "sun": [(0, 0), (7, 0), (10, 1), (62, 0.88), (77, 0), (85, 0.7), (98, 0.12)],
    "flight": [
        (0, 0),
        (6, 0.12),
        (10, 0.85),
        (28, 0.93),
        (40, 0.42),
        (51, 1),
        (68, 0.92),
        (72, 0.12),
        (87, 0.14),
        (91, 1),
        (106, 0.81),
    ],
}
# Track, offset, duration.
CUTS = [
    ("title", 0, 17),
    ("forest", 2.1, 11),
    ("lake", 0, 10),
    ("eclipse", 8, 14),
    ("sun", 5.7, 10),
    ("flight", 28, 23),
    ("town", 10.1, 13),
    ("battle", 13, 12),
    ("final", 24.9, 15),
    ("flowers", 0, 10),
    ("ash", 0, 13),
    ("ending", 76.7, 23),
]


def envelope(points, n):
    x, y = zip(*points)
    return np.interp(np.arange(n) / SR, x, y).astype("f")[:, None]


def encode(sound, title, index=0):
    args = [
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
        "1",
        "-metadata",
        "title=" + title,
        "-metadata",
        "album=" + ALBUM,
        "-metadata",
        "genre=Soundtrack",
        "-metadata",
        f"track={index}",
        "-id3v2_version",
        "3",
    ]
    path = TEMP / "excerpt.mp3" if not index else TEMP / "track.mp3"
    subprocess.run(args + [str(path)], input=sound.astype("f").tobytes(), check=True)
    return path


def mix(s):
    length = round(s.seconds * SR)
    out = master(render(s, 0), s.lufs)[:length]
    if s.overlay:
        curve = DYNAMICS.get(s.id, [(0, 0.19), (7, 0.19), (13, 0.98), (28, 1), (36, 0.25), (44, 1)])
        out += master(render(s, 1), s.lufs - s.delta)[:length] * envelope(curve, length)
    out *= envelope([(0, 0), (0.015, 1), (s.seconds - 2.6, 1), (s.seconds, 0)], length)
    return out


def album():
    scores = {s.id: s for s in book()}
    assert set(scores) == set(TITLES)
    parts, playlist = [], ["#EXTM3U"]
    with zipfile.ZipFile(TEMP / "letters.zip", "w") as z:
        for i, (name, title) in enumerate(TITLES.items(), 1):
            print(i, name, flush=True)
            pcm = mix(scores[name])
            for key, t, d in CUTS:
                if key == name:
                    parts.append(pcm[round(t * SR) : round((t + d) * SR)].copy())
            path = encode(pcm, title, i)
            label = f"{i:02d} {title}.mp3"
            z.write(path, label)
            playlist += [f"#EXTINF:{round(len(pcm) / SR)},{title}", label]
        events = [master(render(s, 0), s.lufs) for s in chimes()]
        rise = events.pop()
        events[-1] += rise
        pad = np.zeros((int(0.48 * SR), 2), "f")
        post = np.concatenate([np.concatenate((event, pad)) for event in events])
        label = "24 附录 · 旅途中的五次落笔.mp3"
        z.write(encode(post, "旅途中的五次落笔", 24), label)
        playlist += [f"#EXTINF:{round(len(post) / SR)},旅途中的五次落笔", label]
        z.writestr(ALBUM + ".m3u8", ("\n".join(playlist) + "\n").encode("utf-8"))
    overlap = round(1.6 * SR)
    ramp = np.linspace(0, np.pi / 2, overlap)[:, None]
    assert len(parts) == len(CUTS)
    out = parts[0]
    for part in parts[1:]:
        out[-overlap:] *= np.cos(ramp)
        out[-overlap:] += part[:overlap] * np.sin(ramp)
        out = np.concatenate((out, part[overlap:]))
    out[-SR * 3 :] *= np.linspace(1, 0, SR * 3)[:, None]
    encode(master(out, -18.5), ALBUM + " · 选段")
    print("Sampler seconds", len(out) / SR)


if __name__ == "__main__":
    album()
