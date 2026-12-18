"""Check public search metadata and social cards without network access."""
import json
import struct
from html.parser import HTMLParser
from pathlib import Path
from xml.etree import ElementTree

SITE = Path(__file__).resolve().parents[1] / "ginata property website"
ORIGIN = "https://ginata.co.ke/"


class Head(HTMLParser):
    def __init__(self):
        super().__init__()
        self.meta = {}
        self.canonical = []
        self.in_schema = False
        self.schema = ""

    def handle_starttag(self, tag, attrs):
        values = dict(attrs)
        if tag == "meta":
            key = values.get("property") or values.get("name")
            if key:
                assert key not in self.meta, key
                self.meta[key] = values.get("content")
        if tag == "link" and values.get("rel") == "canonical":
            self.canonical.append(values["href"])
        if tag == "script":
            self.in_schema = values.get("type") == "application/ld+json"

    def handle_data(self, text):
        if self.in_schema:
            self.schema += text

    def handle_endtag(self, tag):
        if tag == "script":
            self.in_schema = False


def test_public_metadata():
    urls = {node.text for node in ElementTree.parse(SITE / "sitemap.xml").findall(".//{*}loc")}
    assert urls == {ORIGIN + path for path in ("", "download", "privacy", "account-deletion")}
    assert ORIGIN + "sitemap.xml" in (SITE / "robots.txt").read_text()
    for url in urls:
        name = url[len(ORIGIN):] or "index"
        head = Head()
        head.feed((SITE / (name + ".html")).read_text(encoding="utf8"))
        assert head.canonical == [url]
        assert head.meta["og:url"] == url
        assert "noindex" not in head.meta.get("robots", "")
        if name in ("index", "download"):
            assert head.meta["twitter:card"] == "summary_large_image"
            assert head.meta["og:image"] == head.meta["twitter:image"]
            png = SITE / head.meta["og:image"].removeprefix(ORIGIN)
            assert struct.unpack(">II", png.read_bytes()[16:24]) == (1200, 630)
        if name == "index":
            graph = json.loads(head.schema)["@graph"]
            app = next(item for item in graph if item["@type"] == "SoftwareApplication")
            assert app["downloadUrl"] in urls
            assert [x["price"] for x in app["offers"]] == ["0", "999", "2499"]
            assert all(x["priceCurrency"] == "KES" for x in app["offers"])


if __name__ == "__main__":
    test_public_metadata()
    print("Sitemap, public canonicals, previews and offer metadata passed")
