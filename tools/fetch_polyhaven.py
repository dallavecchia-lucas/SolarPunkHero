#!/usr/bin/env python3
"""Fetch the Poly Haven textures the hall is dressed with, and PS1 them.

Poly Haven assets are CC0, so they can ship in the repo — this script exists so
the set is reproducible and obviously sourced, not so it runs at build time.

The game looks like a PS1 title and that is the point, so good source material
is not the same as high resolution. Each map is pulled at 2k (best detail to
downsample from) and then put through what a 1995 artist's pipeline did to it:

  * resampled to 256 or 128 px, which is PS1 texture-page territory
  * pushed slightly in contrast and saturation, the way hand-painted
    low-res art was, so it still reads once it is a hundred pixels wide
  * quantised to 15-bit colour (5 bits per channel) with an ordered Bayer
    dither, which is exactly what the console's framebuffer did

The result is sharper and more characterful at this size than a filtered 512
ever was, and the whole set is a few hundred KB.

Usage: fetch_polyhaven.py [outdir] [--source=2k]
"""
import io
import json
import os
import sys
import urllib.request

API = "https://api.polyhaven.com"
# the CDN refuses urllib's default agent; a generic client name is enough
HEADERS = {"User-Agent": "solarpunkhero-asset-fetch/1.0"}

# asset id -> (maps, output size, what it dresses)
WANTED = {
    "concrete_floor_painted": (["Diffuse"], 256, "hall deck"),
    "metal_grate_rusty": (["Diffuse", "nor_gl"], 256, "gallery walkways and stairs"),
    "factory_wall": (["Diffuse"], 256, "hall wall faces"),
    "rusty_metal": (["Diffuse", "nor_gl", "Rough"], 256, "columns, trusses, railings"),
    "container_side": (["Diffuse", "nor_gl"], 128, "shipping containers"),
    "blue_metal_plate": (["Diffuse", "nor_gl"], 128, "stacked crates"),
    "corrugated_iron_02": (["Diffuse"], 256, "shaft wall"),
    "metal_plate": (["Diffuse", "nor_gl"], 256, "shaft bridges and landings"),
}

SUFFIX = {"Diffuse": "diff", "nor_gl": "nor", "Rough": "rough"}

# 4x4 ordered Bayer matrix, the dither the console itself used
BAYER = [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]


def ps1ify(img, size, is_colour):
    """Downsample, punch up, then quantise to 15-bit with an ordered dither."""
    from PIL import Image, ImageEnhance

    img = img.convert("RGB").resize((size, size), Image.LANCZOS)
    if is_colour:
        # low-res art needs more contrast than a photo to survive the shrink
        img = ImageEnhance.Contrast(img).enhance(1.18)
        img = ImageEnhance.Color(img).enhance(1.22)
    else:
        return img  # normal maps must not be touched: the vectors are the data

    px = img.load()
    levels = 32          # 5 bits per channel
    step = 256 // levels
    for y in range(size):
        row = BAYER[y % 4]
        for x in range(size):
            threshold = (row[x % 4] / 16.0 - 0.5) * step
            r, g, b = px[x, y]
            px[x, y] = tuple(
                min(255, max(0, int((min(255, max(0, c + threshold)) // step) * step)))
                for c in (r, g, b))
    return img


def _open(url, timeout):
    return urllib.request.urlopen(
        urllib.request.Request(url, headers=HEADERS), timeout=timeout)


def get_json(url):
    with _open(url, 60) as r:
        return json.load(r)


def fetch(url):
    with _open(url, 120) as r:
        return r.read()


def main(outdir="godot/assets/textures", source="2k"):
    from PIL import Image

    os.makedirs(outdir, exist_ok=True)
    credits = ["# Textures", "",
               "All from [Poly Haven](https://polyhaven.com), CC0.",
               "",
               "Fetched at 2k and put through the PS1 pipeline in",
               "`tools/fetch_polyhaven.py`: downsampled to 256 or 128 px,",
               "contrast and saturation pushed, then quantised to 15-bit",
               "colour with a 4x4 ordered Bayer dither. Normal and roughness",
               "maps skip the colour steps — the vectors are data, not looks.",
               ""]

    for asset, (maps, size, used_for) in WANTED.items():
        files = get_json("%s/files/%s" % (API, asset))
        for map_name in maps:
            entry = files.get(map_name)
            if entry is None:
                print("!! %s has no %s" % (asset, map_name))
                continue
            res = source if source in entry else sorted(entry.keys())[0]
            url = entry[res]["jpg"]["url"]
            img = ps1ify(Image.open(io.BytesIO(fetch(url))), size,
                         map_name not in ("nor_gl", "Rough"))
            name = "%s_%s.png" % (asset, SUFFIX.get(map_name, map_name.lower()))
            path = os.path.join(outdir, name)
            img.save(path, optimize=True)
            print("%-46s %3dpx %4d KB" % (name, size, os.path.getsize(path) / 1024))
        credits.append("- **%s** — %s" % (asset, used_for))

    credits.append("")
    with open(os.path.join(outdir, "CREDITS.md"), "w") as f:
        f.write("\n".join(credits))


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    flags = dict(a.lstrip("-").split("=", 1) for a in sys.argv[1:] if a.startswith("--"))
    main(*(args[:1] or ["godot/assets/textures"]), source=flags.get("source", "2k"))
