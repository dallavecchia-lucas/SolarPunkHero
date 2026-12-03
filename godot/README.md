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
| ⬜ | CLIMB / FALL vertical shafts |
| ⬜ | Balcony walking |
| ⬜ | Audio |
| ⬜ | Art pass (the runner is a code-generated placeholder sprite) |

## Layout

```
godot/
  project.godot        320x180 viewport, GL Compatibility renderer, input map
  scenes/main.tscn     one node; everything else is built in code
  scripts/
    tuning.gd          constants ported 1:1 from the HTML build
    main.gd            phase machine: DIVE → APPROACH → HUB → COMMIT → CRASH
    corridor.gd        the hallway — four quads and a scroll uniform
    hub.gd             the intersection cube and its five exits
    player.gd          the runner (sprite generated from a pixel map)
    hud.gd             distance / mode chip / countdown
  shaders/
    corridor.gdshader  floor grid, wall lamps, ceiling strip
    doorway.gdshader   an exit seen from inside the cube
```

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

Output is ~44 MB, dominated by `index.wasm` (~11 MB over the wire with gzip).
That is the real price of the port: the HTML build is 120 KB and runs from a
double-click.
