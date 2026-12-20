import json
import tempfile
import unittest
from pathlib import Path

from bundle_web_fonts import bundle


class WebFontTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.manifest = self.root / "FontManifest.json"
        self.font = self.root / "demo.ttf"
        self.font.write_bytes(b"sample")
        self.entries = [{"family": "Ginata Sans", "fonts": [{"asset": self.font.name}]}]
        self.manifest.write_text(json.dumps(self.entries))

    def test_default_is_bundled_once(self):
        bundle(self.root)
        bundle(self.root)
        entries = json.loads(self.manifest.read_text())
        self.assertEqual(entries, self.entries + [dict(self.entries[0], family="Roboto")])

    def test_preserve_explicit_default(self):
        self.entries.append({"family": "Roboto", "fonts": [{"weight": 400, "asset": self.font.name}]})
        self.manifest.write_text(json.dumps(self.entries))
        bundle(self.root)
        self.assertEqual(json.loads(self.manifest.read_text()), self.entries)

    def test_missing_and_empty_files_stop_build(self):
        self.font.write_bytes(b"")
        with self.assertRaises(ValueError):
            bundle(self.root)
        self.font.unlink()
        with self.assertRaises(ValueError):
            bundle(self.root)


if __name__ == "__main__":
    unittest.main()
