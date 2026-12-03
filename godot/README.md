# Solar Punk Hero — Godot port

Real-3D rebuild of the canvas game in [`../SolarPunkHero.html`](../SolarPunkHero.html),
exported to the browser as a Godot **Web (WASM)** build.

The HTML file stays in the repo permanently as the **design reference**: it is the
playable spec for feel, pacing and palette. Where a number here disagrees with a
number there, the HTML one is right.

## Status: vertical slice

| | |
|---|---|
| ✅ | Pixel look — 320×180 viewport, nearest-neighbour upscale |
| ✅ | Empty hallway (no obstacles, no collectibles — matching the cleaned-up HTML build) |
| ✅ | Analog steering, boost, glide, run/lean/bob animation |
| ✅ | All four tunnel variants (SERVICE / FURNACE / CRYO / OVERGROWN) |
| ✅ | Intersection: 5 exits, free-look aiming, lock, grapple-commit, 15 s timer, crash |
| ✅ | HUD (distance, mode chip, countdown) — no score, by design |
| ✅ | CLIMB / FALL vertical shafts, with conduits and balcony levels |
| ✅ | Character model, wings stowed in the hallway and deployed in the shafts |
| ✅ | Skydive and grapple-ascent poses, authored as bone deltas |
| ⬜ | Balcony walking (latching onto a plate mid-fall) |
| ⬜ | Audio |
| ⬜ | Grapple line / VFX |

## Layout

```
godot/
  project.godot        320x180 viewport, GL Compatibility renderer, input map
  scenes/main.tscn     one node; everything else is built in code
  assets/runner.glb    the fused character model (see below)
  scripts/
    tuning.gd          constants ported 1:1 from the HTML build
    main.gd            phase machine + locomotion modes
    corridor.gd        the hallway — four quads and a scroll uniform
    shaft.gd           the CLIMB / FALL tube, conduits and balconies
    hub.gd             the intersection cube and its five exits
    runner.gd          the character: mesh swap, animation, shaft poses
    hud.gd             distance / mode chip / countdown
  shaders/
    corridor.gdshader  floor grid, wall lamps, ceiling strip
    shaft.gdshader     conduits down the tube wall, structural rings
    doorway.gdshader   an exit seen from inside the cube
  tools/               dev-only capture harnesses, excluded from exports
```

## The character model

`assets/runner.glb` is one model built from two Meshy exports — the same Mixamo
rig modelled twice, once with the solar wings stowed and once deployed. Rather
than ship both and swap scenes, `../tools/merge_runner.py` fuses them:

```sh
python3 tools/merge_runner.py stowed.glb wings.glb godot/assets/runner.glb --max-texture=512
```

It checks the two skeletons match joint-for-joint, then rebinds the wings mesh
onto the stowed file's armature. The result is ONE skeleton driving two skinned
meshes (`body_stowed`, `body_wings`), so switching between hallway and shaft is
a visibility flip and the animations never need keeping in sync.

`--max-texture` matters: the exports carry six 2048x2048 PNGs between them,
which is 25 MB for a game that renders at 320x180. Downscaled to 512 the model
is 6 MB and nothing on screen can tell.

### Poses

The model ships with locomotion clips (Running, Walking, ...) but nothing for
the shafts, so `runner.gd` authors those as bone deltas over the rest pose:
`POSE_SKYDIVE` (belly-to-earth, arched, wings out) and `POSE_ASCEND` (hauled up
by the grapple with the back to the floor). Both get a slow flutter so the
diver is never perfectly still, and both tilt off the travel axis — without
that, a diver in a tube seen end-on just looks like someone standing up.

Note the wings are skinned to the arms, so elbow angle opens and closes them:
a literal 90-degree skydive tuck folds the wings shut, which is why the dive
keeps a looser bend.

Two things worth knowing before editing:

- **The corridor does not stream.** It is a single static mesh; only the shader's
  `scroll` uniform advances. There is no chunk pool and no object recycling,
  because an empty hallway needs neither.
- **Aiming is a dot product.** The hand-rolled spherical-coords projection that
  made up most of the HTML hub is gone; `Hub.aim()` is the whole thing.

## Running it

```sh
godot --path godot                       # editor
godot --path godot --headless --quit-after 60   # smoke test, no window
```

## Exporting for the web

```sh
mkdir -p build/web
godot --path godot --headless --export-release "Web"
# then serve it — it will NOT run from file://
python3 -m http.server --directory build/web 8000
```

The preset has **Thread Support off**, so the build needs no `SharedArrayBuffer`
and no COOP/COEP headers — it runs on any plain static host. Verified in Chromium
with `crossOriginIsolated === false` and a clean console. The cost of that choice
is single-threaded audio mixing, which matters once audio is actually ported; if
glitches show up, turn threads back on and set the headers (or use itch.io's
SharedArrayBuffer toggle).

Output is ~50 MB, dominated by `index.wasm` (~11 MB over the wire with gzip).
That is the real price of the port: the HTML build is 120 KB and runs from a
double-click.
