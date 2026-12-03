#!/usr/bin/env python3
"""Fuse the two Meshy exports into one glTF binary.

Both exports are the same Mixamo rig (28 joints, identical order), one modelled
with the solar wings deployed and one with them stowed. Rather than ship two
models and swap them, this merges the wings-open mesh into the stowed file so
there is ONE armature, ONE animation set, and two skinned meshes the game
toggles: `body_stowed` for the hallway, `body_wings` for the shafts.

The Meshy exports carry six 2048x2048 PNGs between them. This game renders at
320x180, where the runner is about a hundred pixels tall, so --max-texture
downscales them on the way through: it is the difference between a 25 MB model
and a 2 MB one, and nothing on screen can tell.

Usage: merge_runner.py <stowed.glb> <wings.glb> <out.glb> [--max-texture=512]
"""
import io
import json
import struct
import sys


def read_glb(path):
    data = open(path, "rb").read()
    magic, version, length = struct.unpack("<III", data[:12])
    if magic != 0x46546C67:
        raise SystemExit("%s is not a GLB" % path)
    off, js, bin_ = 12, None, b""
    while off < length:
        clen, ctype = struct.unpack("<II", data[off:off + 8])
        chunk = data[off + 8:off + 8 + clen]
        if ctype == 0x4E4F534A:
            js = json.loads(chunk.decode("utf-8"))
        elif ctype == 0x004E4942:
            bin_ = chunk
        off += 8 + clen
    return js, bin_


def write_glb(path, js, bin_):
    jb = json.dumps(js, separators=(",", ":")).encode("utf-8")
    jb += b" " * (-len(jb) % 4)
    bb = bin_ + b"\x00" * (-len(bin_) % 4)
    total = 12 + 8 + len(jb) + 8 + len(bb)
    with open(path, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, total))
        f.write(struct.pack("<II", len(jb), 0x4E4F534A))
        f.write(jb)
        f.write(struct.pack("<II", len(bb), 0x004E4942))
        f.write(bb)


def joint_names(js):
    return [js["nodes"][i].get("name") for i in js["skins"][0]["joints"]]


def shrink_textures(js, bin_, max_px):
    """Resample every embedded image down to at most max_px on its long edge."""
    from PIL import Image  # only needed when --max-texture is used

    out = bytearray()
    views = {}
    for i, img_def in enumerate(js.get("images", [])):
        bv = js["bufferViews"][img_def["bufferView"]]
        start = bv.get("byteOffset", 0)
        raw = bytes(bin_[start:start + bv["byteLength"]])
        img = Image.open(io.BytesIO(raw))
        if max(img.size) > max_px:
            scale = max_px / float(max(img.size))
            img = img.resize((max(1, int(img.width * scale)),
                              max(1, int(img.height * scale))), Image.LANCZOS)
            buf = io.BytesIO()
            img.save(buf, format="PNG", optimize=True)
            raw = buf.getvalue()
        views[i] = (len(out), len(raw))
        out += raw
        out += b"\x00" * (-len(raw) % 4)
    return out, views


def repack_with_textures(js, bin_, max_px):
    """Rebuild the binary chunk with resampled images, keeping all other views."""
    tex_blob, tex_views = shrink_textures(js, bin_, max_px)
    image_views = {img["bufferView"] for img in js.get("images", [])}

    new_bin = bytearray()
    remap = {}
    for idx, bv in enumerate(js["bufferViews"]):
        if idx in image_views:
            continue
        start = bv.get("byteOffset", 0)
        data = bytes(bin_[start:start + bv["byteLength"]])
        remap[idx] = len(new_bin)
        new_bin += data
        new_bin += b"\x00" * (-len(data) % 4)

    tex_base = len(new_bin)
    new_bin += tex_blob

    for idx, bv in enumerate(js["bufferViews"]):
        if idx in image_views:
            continue
        bv["byteOffset"] = remap[idx]
    for i, img_def in enumerate(js.get("images", [])):
        bv = js["bufferViews"][img_def["bufferView"]]
        off, length = tex_views[i]
        bv["byteOffset"] = tex_base + off
        bv["byteLength"] = length
        bv.pop("byteStride", None)
        img_def["mimeType"] = "image/png"

    js["buffers"][0]["byteLength"] = len(new_bin)
    return bytes(new_bin)


def main(stowed_path, wings_path, out_path, max_texture=0):
    base, base_bin = read_glb(stowed_path)
    add, add_bin = read_glb(wings_path)

    if joint_names(base) != joint_names(add):
        raise SystemExit("skeletons differ — a joint remap would be needed")

    # --- append the donor's binary, keeping 4-byte alignment ----------------
    pad = -len(base_bin) % 4
    bin_offset = len(base_bin) + pad
    merged_bin = base_bin + b"\x00" * pad + add_bin

    bv_off = len(base["bufferViews"])
    acc_off = len(base["accessors"])
    img_off = len(base.get("images", []))
    tex_off = len(base.get("textures", []))
    smp_off = len(base.get("samplers", []))
    mat_off = len(base.get("materials", []))

    for bv in add["bufferViews"]:
        bv = dict(bv)
        bv["byteOffset"] = bv.get("byteOffset", 0) + bin_offset
        base["bufferViews"].append(bv)

    for acc in add["accessors"]:
        acc = dict(acc)
        if "bufferView" in acc:
            acc["bufferView"] += bv_off
        base["accessors"].append(acc)

    for img in add.get("images", []):
        img = dict(img)
        if "bufferView" in img:
            img["bufferView"] += bv_off
        base.setdefault("images", []).append(img)

    for smp in add.get("samplers", []):
        base.setdefault("samplers", []).append(dict(smp))

    for tex in add.get("textures", []):
        tex = dict(tex)
        if "source" in tex:
            tex["source"] += img_off
        if "sampler" in tex:
            tex["sampler"] += smp_off
        base.setdefault("textures", []).append(tex)

    def shift_tex(slot):
        if slot and "index" in slot:
            slot = dict(slot)
            slot["index"] += tex_off
            return slot
        return slot

    for mat in add.get("materials", []):
        mat = json.loads(json.dumps(mat))  # deep copy
        pbr = mat.get("pbrMetallicRoughness", {})
        for key in ("baseColorTexture", "metallicRoughnessTexture"):
            if key in pbr:
                pbr[key] = shift_tex(pbr[key])
        for key in ("normalTexture", "occlusionTexture", "emissiveTexture"):
            if key in mat:
                mat[key] = shift_tex(mat[key])
        base.setdefault("materials", []).append(mat)

    # --- the donor mesh, rebound to the base skeleton -----------------------
    donor_mesh = json.loads(json.dumps(add["meshes"][0]))
    donor_mesh["name"] = "body_wings"
    for prim in donor_mesh["primitives"]:
        prim["attributes"] = {k: v + acc_off for k, v in prim["attributes"].items()}
        if "indices" in prim:
            prim["indices"] += acc_off
        if "material" in prim:
            prim["material"] += mat_off
    base["meshes"].append(donor_mesh)
    donor_mesh_idx = len(base["meshes"]) - 1

    # the existing skinned node tells us which skin and parent to reuse
    skinned = next(i for i, n in enumerate(base["nodes"]) if "skin" in n)
    base["nodes"][skinned]["name"] = "body_stowed"
    base["meshes"][base["nodes"][skinned]["mesh"]]["name"] = "body_stowed"

    base["nodes"].append({
        "name": "body_wings",
        "mesh": donor_mesh_idx,
        "skin": base["nodes"][skinned]["skin"],
    })
    new_node = len(base["nodes"]) - 1
    parent = next(n for n in base["nodes"] if skinned in n.get("children", []))
    parent["children"].append(new_node)

    base.setdefault("extras", {})["fused_from"] = [
        stowed_path.split("/")[-1], wings_path.split("/")[-1]]
    base["buffers"] = [{"byteLength": len(merged_bin)}]

    if max_texture:
        merged_bin = repack_with_textures(base, merged_bin, max_texture)

    write_glb(out_path, base, merged_bin)
    print("meshes:   %s" % [m.get("name") for m in base["meshes"]])
    print("anims:    %s" % [a.get("name") for a in base.get("animations", [])])
    print("joints:   %d" % len(base["skins"][0]["joints"]))
    print("written:  %s (%.1f MB)" % (out_path, len(merged_bin) / 1e6))


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    flags = dict(a.lstrip("-").split("=", 1) for a in sys.argv[1:] if a.startswith("--"))
    main(*args[:3], max_texture=int(flags.get("max-texture", 0)))
