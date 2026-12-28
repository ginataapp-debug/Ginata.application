import tempfile
import unittest
from pathlib import Path
from fingerprint_host import fingerprint


class HostBundle(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.app = self.root / "app"
        self.app.mkdir()
        self.loader = self.app / "flutter_bootstrap.js"
        self.html = self.app / "index.html"
        self.source = self.app / "main.dart.js"
        self.reset()

    def reset(self):
        self.loader.write_text('const cfg={"mainJsPath":"main.dart.js"}')
        self.html.write_text('<base href="/app/"><meta name="referrer" content="no-referrer">')
        self.source.write_bytes(b"first")
        (self.root / "_headers").write_text("/admin/*\n  Cache-Control: no-store\n")

    def test_bootstrap_matches_preload_and_bytes(self):
        name = fingerprint(self.root)
        self.assertIn(f'href="{name}"', self.html.read_text())
        self.assertIn(f'"mainJsPath":"{name}"', self.loader.read_text())
        self.assertEqual((self.app / name).read_bytes(), self.source.read_bytes())
        rules = (self.root / "_headers").read_text()
        self.assertIn(f"/app/{name}\n  Cache-Control: public, max-age=31536000, immutable", rules)
        self.assertIn("/admin/*\n  Cache-Control: no-store", rules)
        self.assertEqual(rules.count("immutable"), 1)

    def test_only_changed_bytes_rotate_url(self):
        first = fingerprint(self.root)
        self.reset()
        self.assertEqual(first, fingerprint(self.root))
        self.reset()
        self.source.write_bytes(b"second")
        self.assertNotEqual(first, fingerprint(self.root))

    def test_unknown_bootstrap_fails_closed(self):
        self.loader.write_text("unsupported")
        with self.assertRaises(ValueError):
            fingerprint(self.root)
        self.assertNotIn("immutable", (self.root / "_headers").read_text())

    def test_retry_preserves_single_preload_and_cache_rule(self):
        name = fingerprint(self.root)
        self.assertEqual(fingerprint(self.root), name)
        self.assertEqual(self.html.read_text().count(name), 1)
        self.assertEqual((self.root / "_headers").read_text().count(name), 1)

    def test_stale_retry_does_not_publish_mismatched_bundle(self):
        name = fingerprint(self.root)
        self.source.write_bytes(b"replaced without rebuilding the loader")
        with self.assertRaises(ValueError):
            fingerprint(self.root)
        self.assertEqual((self.app / name).read_bytes(), b"first")

    def test_conflicting_rule_is_preserved_and_rejected(self):
        name = fingerprint(self.root)
        self.reset()
        headers = self.root / "_headers"
        original = f"/app/{name}\n  Cache-Control: no-store\n"
        headers.write_text(original)
        with self.assertRaises(ValueError):
            fingerprint(self.root)
        self.assertEqual(headers.read_text(), original)
        self.assertNotIn(name, self.html.read_text())
