"""Use bundled DM Sans for Flutter Web's default Roboto text styles.

CanvasKit otherwise downloads its default face separately, even when the
renderer is local. Keep the alias in the Pages output only.
"""
import json
from pathlib import Path
import sys


def bundle(assets: Path) -> None:
    path = assets / "FontManifest.json"
    entries = json.loads(path.read_text(encoding="utf-8"))
    fonts = {entry["family"]: entry["fonts"] for entry in entries}
    if "Roboto" not in fonts:
        entries.append({"family": "Roboto", "fonts": fonts["Ginata Sans"]})
    default = next(entry for entry in entries if entry["family"] == "Roboto")
    if not default["fonts"]:
        raise ValueError("No default web font")
    for face in default["fonts"]:
        file = assets / face["asset"]
        if not file.is_file() or file.stat().st_size == 0:
            raise ValueError(f"Missing font asset {file.name}")
    path.write_text(json.dumps(entries, separators=(",", ":")), encoding="utf-8")


if __name__ == "__main__":
    bundle(Path(sys.argv[1]))
