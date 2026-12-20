"""Exercise browser-only promotion with a tiny real pack and cache."""
from hashlib import sha256
from io import BytesIO
import json
from pathlib import Path
import runpy
import tempfile
import unittest
from unittest.mock import patch
import zipfile

REV = runpy.run_path(str(Path(__file__).with_name("web-revision.py")))
STAGE = REV["stage"]
SIGNATURE = sha256(b"preview").hexdigest()
RELEASE = {"files": {"web": {"sha256": SIGNATURE}}, "serial": 8}


def write(root, data):
    key = sha256(data).hexdigest()
    (root / "pieces").mkdir(exist_ok=True)
    (root / "pieces" / (key + ".bin")).write_bytes(data)
    html = {"runtime": "engine-" + "0"*20, "version": "2.8.0", "wasm": {},
            "pck": {"bytes": len(data), "sha256": key, "parts": [[key, len(data), len(data)]]}}
    (root / "index.html").write_text('<script id="build" type="application/json">' + json.dumps(html) + '</script>')
    return key


class Promotion(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.play = self.root / "play"
        new = self.root / "export"
        for path in [self.play, new]:
            path.mkdir()
        (new / ("engine-" + "0"*20)).mkdir()
        (new / "licenses").mkdir()
        old = b"".join(sha256(str(i).encode()).digest() for i in range(600))
        self.base = write(self.play, old)
        RELEASE["files"]["windows"] = {"game": {"majo-client.pck": self.base}}
        self.asset = self.play / "pieces" / (self.base + ".bin")
        self.target = write(new, old[:11000] + b"new" + old[11000:])
        self.artifact = self.root / REV["NAME"]
        self.pin = self.root / "web.json"
        self.original = (self.play / "index.html").read_bytes()
        signed = patch.dict(STAGE.__globals__, signed=lambda: RELEASE)
        signed.start()
        self.addCleanup(signed.stop)
        with patch("subprocess.check_output", return_value="b"*40):
            REV["build"](self.play, new, self.root, .38, 1)
        self.meta = json.loads(self.pin.read_text())

    def test_only_web(self):
        guard = self.root / "client-update-v2.json"
        guard.write_text("unchanged")
        STAGE(self.root, self.pin, self.artifact)
        self.assertEqual(sha256(self.asset.read_bytes()).hexdigest(), self.base)
        self.assertEqual(guard.read_text(), "unchanged")
        pack = REV["manifest"]((self.play / "index.html").read_text())["pck"]
        self.assertEqual(len(pack["parts"]), 2)
        self.assertEqual(pack["parts"][0][0], self.base)
        self.assertEqual(pack["sha256"], self.target)
        self.assertEqual(pack["parts"][1][1], 3)

    def test_stale_and_wrong_bases(self):
        with patch.dict(RELEASE, serial=9):
            STAGE(self.root, self.pin, None)
        with patch.dict(RELEASE, serial=7), self.assertRaises(ValueError):
            STAGE(self.root, self.pin, None)
        self.assertEqual((self.play / "index.html").read_bytes(), self.original)
        write(self.play, b"wrong preview")
        with self.assertRaises(ValueError):
            STAGE(self.root, self.pin, self.artifact)

    def test_corruption_and_escape(self):
        bundle = self.artifact.read_bytes()
        self.artifact.write_bytes(bundle[:-1])
        with self.assertRaises(ValueError):
            STAGE(self.root, self.pin, self.artifact)
        # Even a correctly pinned archive must never address the parent or
        # masquerade as an immutable asset of the original release.
        for bad in ["../client-update-v2.json", "/site.json", "pieces/" + self.base + ".bin"]:
            data = BytesIO(bundle)
            with zipfile.ZipFile(data, "a") as z:
                z.writestr(bad, b"bad")
            self.meta.update(bytes=len(data.getvalue()), sha256=sha256(data.getvalue()).hexdigest())
            self.pin.write_text(json.dumps(self.meta))
            self.artifact.write_bytes(data.getvalue())
            with self.assertRaises(ValueError):
                STAGE(self.root, self.pin, self.artifact)
        self.assertEqual((self.play / "index.html").read_bytes(), self.original)
        self.assertEqual(sha256(self.asset.read_bytes()).hexdigest(), self.base)
        self.assertFalse((self.root / "client-update-v2.json").exists())


if __name__ == "__main__":
    unittest.main()
