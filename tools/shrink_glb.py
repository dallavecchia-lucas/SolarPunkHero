#!/usr/bin/env python3
"""Downscale the textures embedded in a GLB.

The Meshy exports all ship 2048x2048 maps. This game renders at 320x180, where
even the nearest character is about a hundred pixels tall, so the maps are pure
download weight. 512 is already generous.

Usage: shrink_glb.py <in.glb> <out.glb> [--max-texture=512]
"""
import sys

from merge_runner import read_glb, repack_with_textures, write_glb


def main(in_path, out_path, max_texture=512):
    js, bin_ = read_glb(in_path)
    before = len(bin_)
    bin_ = repack_with_textures(js, bin_, max_texture)
    print("%s: %.1f MB -> %.1f MB" % (out_path, before / 1e6, len(bin_) / 1e6))
    write_glb(out_path, js, bin_)


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    flags = dict(a.lstrip("-").split("=", 1) for a in sys.argv[1:] if a.startswith("--"))
    main(*args[:2], max_texture=int(flags.get("max-texture", 512)))
