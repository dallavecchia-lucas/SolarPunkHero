#!/usr/bin/env python3
"""Fetch the Poly Haven textures the hall is dressed with.

Poly Haven assets are CC0, so they can ship in the repo — this script exists so
the set is reproducible and obviously sourced, not so it runs at build time.

Everything is pulled at 1k and resampled to 512. The game renders at 320x180
and these are tiled over metres of surface, so 512 is already past the point
where anything is visible, and it keeps the web export small.

Usage: fetch_polyhaven.py [outdir] [--size=512]
"""
import io
import json
import os
import sys
import urllib.request

API = "https://api.polyhaven.com"
# the CDN refuses urllib's default agent; a generic client name is enough
HEADERS = {"User-Agent": "solarpunkhero-asset-fetch/1.0"}

# asset id -> (maps to fetch, what it dresses)
WANTED = {
    "brushed_concrete": (["Diffuse"], "hall deck"),
    "factory_wall": (["Diffuse"], "hall wall faces"),
    "rusty_metal": (["Diffuse", "nor_gl", "Rough"], "columns, galleries, trusses"),
    "container_side": (["Diffuse", "nor_gl"], "containers and crates"),
    "corrugated_iron_02": (["Diffuse"], "shaft wall"),
}

SUFFIX = {"Diffuse": "diff", "nor_gl": "nor", "Rough": "rough"}


def _open(url, timeout):
    return urllib.request.urlopen(
        urllib.request.Request(url, headers=HEADERS), timeout=timeout)


def get_json(url):
    with _open(url, 60) as r:
        return json.load(r)


def fetch(url):
    with _open(url, 120) as r:
        return r.read()


def main(outdir="godot/assets/textures", size=512):
    from PIL import Image

    os.makedirs(outdir, exist_ok=True)
    credits = ["# Textures", "",
               "All from [Poly Haven](https://polyhaven.com), CC0.",
               "Fetched and downscaled by `tools/fetch_polyhaven.py`.", ""]

    for asset, (maps, used_for) in WANTED.items():
        files = get_json("%s/files/%s" % (API, asset))
        for map_name in maps:
            entry = files.get(map_name)
            if entry is None:
                print("!! %s has no %s" % (asset, map_name))
                continue
            url = entry["1k"]["jpg"]["url"]
            img = Image.open(io.BytesIO(fetch(url)))
            if max(img.size) > size:
                img = img.resize((size, size), Image.LANCZOS)
            name = "%s_%s.jpg" % (asset, SUFFIX.get(map_name, map_name.lower()))
            path = os.path.join(outdir, name)
            img.convert("RGB").save(path, quality=88, optimize=True)
            print("%-44s %4d KB" % (name, os.path.getsize(path) / 1024))
        credits.append("- **%s** — %s" % (asset, used_for))

    credits.append("")
    with open(os.path.join(outdir, "CREDITS.md"), "w") as f:
        f.write("\n".join(credits))


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    flags = dict(a.lstrip("-").split("=", 1) for a in sys.argv[1:] if a.startswith("--"))
    main(*(args[:1] or ["godot/assets/textures"]), size=int(flags.get("size", 512)))
