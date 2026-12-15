# Solar Punk Hero — Godot port

Real-3D rebuild of the canvas game in [`../SolarPunkHero.html`](../SolarPunkHero.html),
exported to the browser as a Godot **Web (WASM)** build.

The HTML file stays in the repo permanently as the **design reference**: it is the
playable spec for feel, pacing and palette. Where a number here disagrees with a
number there, the HTML one is right.

## Two builds, one project

`scenes/boot.tscn` picks which one runs:

| | |
|---|---|
| **Infiltration** (default) | Phase 1 of the stealth/CQC spec — portrait, one thumb. Everything under `scripts/stealth/`. |
| **Runner** | The original landscape hall/shaft/crossing slice described in the rest of this file. Add `?runner` to the page URL, or pass `-- --runner` on the command line. |

The project's viewport is now **180×320 portrait** (`aspect = keep_width`, handheld
orientation portrait, touch emulated from the mouse). `main.gd` switches the root
back to 320×180 landscape when the runner starts, so it is unchanged.

## Infiltration — Phase 1: to the Factory Core

A continuous-momentum stealth runner, built from the *Stealth Infiltration & CQC
Systems v1.0* spec. You are always moving; the only question is how loudly and
where.

### One thumb, no buttons

| Gesture | Effect |
|---|---|
| **Drag left/right** | Lane-free steering. The thumb's horizontal travel is turned into a lateral slide plus a heading change, never a lane snap. |
| **Drag down** | Analog **creep**: down to 35 % speed, lower stance (hitbox and head height drop), the noise ring collapses into the collider. Push back up to jog. The creep is measured from an anchor that follows the thumb upward, so "push forward" always restores the jog wherever your thumb has wandered. |
| **Release** | Contextual **vault / hop** over waist-high cover, pipes and ankle lasers, after a 120 ms buffer (put the thumb back down inside it and nothing happens). |
| **Quick tap** | Throw a **lure**: a micro-EMP bolt that flies along your facing, bounces off walls (each bounce clanks — guards in range turn Amber and walk over to look) and blinds any camera it passes within 3.2 m of for 2 s. Three charges; one regenerates every 14 s, and a Silent Takedown or a Close Shave refunds one. |
| **In CQC** | Trace the cyan vector drawn on the bodies, or tap the ringed weak point. |

At the end of the halls is **the intersection**, the runner's own (`Hub`),
crossed the runner's way:

- **The run-in.** The last 12 m before its doorway the jog opens into a sprint
  (the view widens with it). Creeping cancels the sprint.
- **The somersault.** At the doorway she throws the runner's somersault: the
  same pose tables (launch, tuck, open, ascend) and the same full turn about
  the hips, driven by distance like the runner's vault. The speed and the world
  wind down together over the last 9 m, into bullet time. She opens out
  hanging over the middle of the well, and the camera swoops in behind her.
- **The hover.** She hangs weightless with a slow drift, her body trailing the
  turn. **Drag to look**, all the way round: along the halls through the
  three other doorways, up the well, down it. Drag right to look right and
  down to look down. Let go mid-swing and the look carries on and slows, the
  way a body turning in the air does. Drags only look, so it can take as many
  strokes as you like. Whatever way the look settles on **locks**: its label
  comes up, and the next intersection is stood beyond it. The doorway she came
  in by never locks.
- **Tap to go.** A tap, or a still press let go, takes the locked way. A thumb
  that was already down when she arrived takes nothing.
  - **A hall:** the runner's dive back out through the doorway. She folds,
    spears out, swings her legs under and lands running.
  - **UP:** the hook flies from the air to the first anchor up the well.
  - **DOWN:** she drops folded through the well, and the wings snap open once
    she is clear of the chamber.

The view opens out while she hangs (`HUB_FOV`). She sits further ahead and
lower than in the runner, because the runner frames its hover for a landscape
screen. On a phone held upright, the runner's numbers put her wings across
every doorway. Nobody sees the crossing: from the somersault to the landing,
she is out of every guard's and camera's reach.

In the well the same thumb flies and climbs. Up/down is read as a signed
offset from wherever the thumb was when the mode began, so a thumb that was
pulled down to creep is not read as a flare the instant the wings open. From
the hover on, the two ways are separate places:

| | Wings (DOWN, the descent) | Snap-hook (UP, the ascent) |
|---|---|---|
| **Enter** | Take DOWN in the hover, or walk off any open edge on the way down: the wings open on their own. The catwalk's hatch is the exception: through it you drop folded, onto the guard below | Take UP in the hover: the hook flies to the first anchor. After that, step onto a striped hook pad (a gold light stands on each). The hook locks onto the pad's one anchor |
| **Drag left/right** | Bank. The pipe wall eases you onto the tangent rather than into it | — |
| **Drag down** | Flare: slow, near-hover sink | Zipping: brake |
| **Push up** | Tuck and dive, fast, between the grid's beams | Hanging: climb over the rail |
| **Hold** | — | Hanging: stay tucked under the lip, out of sight. Hold and pull down with a guard over the lip: pull her over the rail |
| **Release** | Fold the wings and drop. Landing auto-crouches; over a deck it is how you set down; over a guard it is an **Aerial Takedown** | On a pad: fire and zip. Hanging: climb over the rail, behind whoever is leaning on it |
| **Quick tap** | A decoy fluttered down onto the deck below — or, inside a thermal, an **updraft** burst | On a pad: fire. Hanging: climb. Zipping: a **magnet lure** stuck to the far railing of the deck overhead, so whoever is up there walks away from your edge |

Every way ends at **the next intersection**: down the well onto its roof, up
the well through its floor, or along a hall to its doorway. You come into it
the same way, somersault and all, and hanging over its well ends the run.

A diamond marks where to go next, with its distance: the next hook pad, the
console, the fan breaker, the goal. It is pinned to the edge
of the screen when it is out of view.

### The level

The facility is the runner's **hall**, four times over — the same architecture
the runner crosses at speed, now played on foot: 28 m wall to wall, 19 m to the
roof trusses, three galleries up each side, columns on a 9 m bay, pipe runs,
the glazed ridge and the light falling through it, in the runner's own shell
shader and its four palettes (`HallKit` builds it; `Level` lays the halls down
and joins them with blast doors). Each hall keeps its variant's fog and air, and
walking through a door crossfades to the next.

`Level` is a list of axis-aligned boxes, and the same boxes are the collision,
the vault targets, the cover, and the line-of-sight occluders (on the CPU and,
mirrored per pixel, in the cone shader). Raised walkways are *layers*: you stand
on one only if you were already within a step of it, so the deck under a gallery
stays the deck and a ramp is climbed from its foot. Each hall is a checkpoint:

1. **INTAKE** (*service*) — a loading dock on rubber matting, a tripwire wall to
   wall (hop it), rail wagons on the painted rails with a narrow sneak lane
   behind them under the gallery, crates in the aisle and a **sweeper** looking
   back down the hall, a **pacer** walking its width under the gantry crane, a
   pipe bundle, then a grated trench — loud unless you take the rubber plank or
   the quiet lane under the gallery that a **camera** watches. Container yard, a
   leak, the door.
2. **MACHINE FLOOR** (*cryo*) — a sentry just inside with their back to you (the
   first takedown), then a 54 m machine down the middle **forks** the hall.
   *High:* a ramp up onto the first gallery, a waist laser (creep under it) and a
   camera looking back down the walkway — no guards, no cover: EMP it and run the
   two seconds it is blind. Containers fill the floor under and beside it, so
   the gallery is a choice, not a shortcut. *Low:* the conveyor bay — a pacer, a
   waist-high conveyor with a sneak strip behind it, presses to duck behind,
   gravel and a leak to keep off, a pipe to hop. A sentry where the two meet
   watches both exits.
3. **FOUNDRY** (*furnace*) — the deck is grating over the pits, glowing and
   loud; steam risers stand in it like pillars. A tripwire, a pacer walking the
   width under the crucible crane, a furnace, a slag wagon, a camera on the
   quiet rubber lane and a quench tank on the other side that is anything but.
4. **ATRIUM** (*overgrown*) — planters and trees round a feed column, vines
   down the columns, a guard on a loop and one on the way out. Its whole end
   is open, straight into the intersection's south doorway.
5. **THE INTERSECTION** — the runner's chamber: 60 m square, 46 m to the roof,
   a 17 m well through its floor and its roof. The well is the pipe below and
   above it (next section). The three other doorways open onto three more
   halls, each 54 m long and ending at the next intersection:
   - **FURNACE HALL** (west) — furnaces, steam vents, a slag wagon on loud
     grating, a pacer and a camera.
   - **SERVICE HALL** (north) — ankle tripwires among the containers, a camera
     and a sentry sweeping the far end.
   - **CRYO HALL** (east) — a ramp up onto a gallery walkway over a floor that
     two pacers walk, a waist laser, a leak.

A **blast door** between halls stays open until a lockdown. The chase camera sits
low enough that the frame reaches up past the galleries to the trusses, stays
out from under the galleries, and slides in rather than end up inside a
container. A thumb held at the edge of the screen keeps steering that way — a
hall is wider than a swipe.

### The well (spec §6–7)

`WellShaft` builds the runner's shaft through the intersection: a 52 m pipe
below the chamber's floor and above its roof. Bridges cross it and storage
balconies ring it. Its bottom, 50 m down, is the next intersection's roof.
Its top, 100 m up, is the next intersection's floor. You are never on foot at
its mouth: the well is taken from the hover, and the chamber's floor stops at
the rim.

The two ways never cross. Only the descent's decks have edges you can step
off, and only once you have taken DOWN. The climb's decks are railed all
round, with rails too high to vault. A hang only goes up: letting go climbs,
and a failed pull-down climbs into the guard's face rather than dropping you.

- **Down, on the wings.** The drop opens the wings 4 m under the floor. Every
  deck on the way down walks you to an open edge, so there is always a way on.
  - A **Sky-Watcher** stands on her balcony, her cone looking *up* 50° across
    the pipe. She is blind behind and under her own deck. Ride the thermal off
    the east wall round the rim. Or set down on the catwalk behind and above
    her: it walks you to a hatch over her shoulders, and through it you drop,
    folded, into an **aerial takedown**.
  - Below her is a **laser grid**: eight beams from a spindle to the wall,
    turning. Dive between them.
  - Then comes a **Bridge Sweeper**'s bridge. The **vent fan** under it blows
    anything over the open pipe back up to just above bridge level. Over the
    bridge and its balcony the decks take the blast, so fold there to set
    down. The balcony walks you to the **breaker**; once it is cut, it walks
    you off its north end, and the way is clear down to the next
    intersection's roof.
- **Up, on the snap-hook.** A chain of pads, each with one anchor over it. The
  flow walks you from wherever the line lands you to the next pad, and a tap
  fires.
  - The hook from the hover lands you on a quiet balcony up the west wall. Its
    pad's anchor is under the **Overlook Sentry**'s balcony. Her cone looks
    *down* 52°, and she is blind to the underside of her own lip. You arrive
    tucked in. Hold to stay tucked; let go too long and you swing out into
    view. Hold and pull down, and a single swipe pulls her **over the rail**.
    Or lift to climb up behind her.
  - From her pad, hook the platform in the middle of the pipe. Cross a second
    sweeper's bridge to the **anchor-lock console**; it unlocks the hoop at the
    top of the pipe.
  - The platform's pad fires at the hoop, and the line runs you up through the
    next intersection's floor.
- **Supplies.** Lure crates stand on three of the decks.
- **Noise.** A landing faster than 13 m/s is heard, but a flared one isn't.
- **Lockdown in the well.** No one comes down the pipe after you. The decks
  are on alert until none is still on the radio, and for at least 10 s. The
  anchors keep working, so a lockdown never leaves you stranded on a pad.

Every deck works like a gallery: a flat layer with a slab under it. The slab is
what blocks sight from above and below, so a balcony's blind spot is just its
own slab. The deck guards have pitched 3D cones (`VisionCone.aim3`), tested
in 3D on the CPU. Floor-cone guards on decks are clipped to their deck.

### Vision and sound

- **Cones on the floor, clipped by geometry.** Each guard and camera projects a
  flat fan; `stealth_cone.gdshader` tests every fragment against the ≤24 nearest
  boxes and draws three zones: **lit** (sees you standing or crouched),
  **hatched** (sees you only standing — waist-high cover, *posture masking*), and
  **dark wedge** (a full shadow). `VisionCone.sees()` runs the identical test on
  the CPU, so what is drawn is what is checked.
- **Detection** fills several times faster close to the source and on the beam's
  centre line than at its far edge. Unaware (blue/white) → at 0.34 **Suspicious**
  (amber, narrower and longer beam, turns to look, 2–3 s) → at 1.0 **Spotted**
  (red, a 1.2 s radio wind-up, then **Red Lockdown**).
- **The noise ring** is drawn at your feet and is what guards hear: 4 m at a jog
  on concrete, ×0.55 on rubber, ×1.5–1.85 on gravel, grating and water — unless
  you creep, which makes every floor silent. A wall between you and a guard
  muffles it to 60 %. A guard who hears a step freezes for half a second before
  turning, which is the window a jog takedown lives in.
- **Close Shave**: pass inside a cone where only your posture (or a few degrees)
  hid you, and leave without it ever turning amber — +1 lure.

### CQC in bullet time

Contact drops the world to **15 % time** over 120 ms, swings to an
**over-the-shoulder** camera (whichever shoulder has room; side-on or overhead if
you are backed into a wall) and draws the prompts **on the bodies**, from the
guard's bones each frame:

- **Silent Takedown** — from behind (outside a guard's 80° front arc), with a
  reticle as you close. Creeping: **CHOKEHOLD** (an arc round the neck) then
  **DRAG DOWN**. From a jog: one **LEG SWEEP**, and the runner slides through it
  and keeps going. Fail a stroke and the guard **breaks free** into a brawl, and
  guards nearby hear it.
- **Panic Brawl** — walking into a guard's face, reaching one mid-radio, or being
  caught by a pursuer: **PARRY** (the baton's swing is drawn in red; trace the
  counter), **STRIKE** a ringed knee or torso, **SILENCE RADIO** (a slash across
  the handset). Win and it is loud — everyone within 11 m comes to look. Lose and
  you are knocked back, lose an armour bar, and the lockdown starts.
- Every landed stroke gets a ~40 ms **hit-stop**, a low synthesized thud and a
  camera punch.

### Red Lockdown

The current section's blast door slams, the lights go red, an alarm loops, the
section's guards converge on where you were, and **two pursuit units** come in
behind you along the route. Fight both down and the lockdown lifts. Three lost
brawls is **CAPTURED**: back to the last checkpoint.

### Files

```
scenes/boot.tscn, scripts/boot.gd    picks infiltration or runner
scenes/infiltration.tscn             one node; everything else is built in code
scripts/stealth/
  stealth_tuning.gd   every number in the slice, in one place
  infiltration.gd     the scene: screens, the frame order, the crossing, noise, lockdown, camera
  thumb.gd            the one-thumb recogniser (steer, creep, tap, release, swipes)
  hall_kit.gd         the runner's hall as a kit: shell, bays, galleries, doorways
  level.gd            the halls, the intersections, everything on their floors, the queries
  well_shaft.gd       the well: decks, anchors, pads, fan, grid, thermals
  (../hub.gd)         the runner's intersection, used as is
  infiltrator.gd      the player: movement, stance, vault, run/creep blend, poses
  guard.gd            three-tier AI, patrols, sweeps, investigation, pursuit
  sec_camera.gd       sweeping security cameras and their EMP state
  vision_cone.gd      the floor fan + the CPU twin of its occlusion test
  lure.gd             the bouncing lure / micro-EMP
  cqc.gd              bullet-time fights: steps, gesture matching, prompts, OTS cam
  pose_rig.gd         authored bone-delta poses over the animation; root-motion pin
  stealth_hud.gd      the portrait HUD, drawn in one Control
  sfx.gd              all sound, synthesized at start-up (no audio assets)
shaders/
  stealth_cone.gdshader   the occluded vision cone
  noise_ring.gdshader     your noise, and every burst
  floor_patch.gdshader    concrete, rubber, grating, gravel, water
  laser / blast_door / core .gdshader
tools/stealth_drive.gd    scripted-thumb harness (see below)
```

### The harness

`tools/stealth_drive.tscn` plays the slice with a **scripted thumb**: every
gesture goes through `Input.parse_input_event`, exactly as a finger would, and a
pilot steers by closing the loop on the player's position. `SCRIPT=` picks a
script and `OUT=` where frames go:

```sh
cd godot
SCRIPT=nav    OUT=/tmp/nav    godot --path . --fixed-fps 30 res://tools/stealth_drive.tscn
SCRIPT=cqc    OUT=/tmp/cqc    godot --path . --fixed-fps 30 res://tools/stealth_drive.tscn
SCRIPT=senses OUT=/tmp/senses godot --path . --fixed-fps 30 res://tools/stealth_drive.tscn
```

- `nav` — the whole route with the guards stood down: hop both tripwires, take
  the gallery, creep under its laser, reach the intersection. Expect `noticed=0`
  and the somersault in.
- `tour` — stills from fixed spots in every hall, with draw-call counts.
- `cqc` — creep takedown, jog takedown with carry-through, a fumbled choke into
  a won brawl, a lost brawl into a lockdown that is fought off, and a capture
  back to the checkpoint.
- `senses` — the same line toward the sentry crouched vs standing (the crouched
  pass must read `sees=0.00`), the noise radius on each floor, a lure pulling the
  sentry off its post, and the gallery camera with and without an EMP.
- `hub` — the intersection. Run in with the thumb up: it must sprint, slow to
  bullet time and hang. The camera must drift but go nowhere. Run in with the
  thumb held all the way: letting go must take nothing. A drag must only
  look. Then every way must lock (and the doorway she came in by never), and
  each one taken must go where it should: the halls land running, UP zips to
  W1, DOWN opens the wings.
- `branches` — out through each hall's doorway and along it to the next
  intersection, somersault and all. Expect `goal=` the hall's name.
- `shaft` — stills from the hover, and from every level of the well in every
  movement mode.
- `descent` — the following checks in order:
  1. Take DOWN in the hover. The wings must open just under the floor.
     Measure level, dive and flare sink rates.
  2. Walk the catwalk to its hatch. The drop must home into the aerial
     takedown on the Sky-Watcher; then walk off her balcony's gap.
  3. The fan must hold a fall above bridge level. A fold over the bridge's
     balcony must set down on it.
  4. The balcony must walk to the breaker, then off its north end, and on
     down into the next intersection. Expect `goal=WINGS DESCENT`.
  5. Drop through the grid, then deliberately onto a beam.
- `watchers` — the pitched cones. Her sweep starts at a random phase, so each
  glide is flown at four phases. A glide straight down the middle must be
  spotted by the Sky-Watcher at one or more of them; the rim route and a low
  pass must never be.
  An untucked hang must be seen by the Overlook Sentry and a tucked one must
  not. A hard landing must bring the Bridge Sweeper over.
- `ascent` — hands off but for the take, a tap on each pad and the
  pull-down. Take UP in the hover (the hook flies to the W1 rail), the lip
  under the sentry and the pull-down, the platform, the console, and the hoop
  up into the next intersection. Expect `goal=SNAP-HOOK CLIMB`.
- `routes` — the climb cannot become the descent. Steer hard at every edge of
  every climb deck in six directions, releasing to vault every 40 frames.
  Expect `left the deck 0 times`. Then climb off a hang and fail a pull-down
  (both must end on the deck). Last, every descent deck must walk you off it.

### Milestones

| | |
|---|---|
| ✅ | **Movement & camera** — portrait, one thumb, lane-free steering, analog creep, release-to-vault with a 120 ms buffer, elevated chase cam, peek through doors |
| ✅ | **The halls** — the slice moved into the runner's 28 m hall architecture: four halls, four palettes, galleries as a high path, crane, wagons, furnaces, vents, overgrowth |
| ✅ | **Vision & sound** — geometry-clipped cones with shadow wedges and posture masking, surface-dependent noise ring |
| ✅ | **AI & lures** — three-tier guards and cameras, bouncing lures, micro-EMP, close shaves, Red Lockdown with blast doors and pursuers, checkpoints |
| ✅ | **CQC bullet-time** — silent takedown (choke/drag, jog sweep), panic brawl (parry/strike/silence), body-anchored prompts, hit-stop, thud, punch |
| ✅ | **The vertical shaft** (spec v1.1) — the pipe with tiered balconies, a laser grid and a vent fan. Glide, flare, dive, fold and land, with thermals. Snap-hook aim, zip, brake, hang, tuck and climb. Sky-Watcher and Overlook Sentry pitched cones, the aerial takedown and the pull-down, two exits |
| ✅ | **The intersection** — the runner's own chamber at the end of the halls, crossed the runner's way: the sprinting run-in, the somersault through the doorway into bullet time, the weightless hover with free-look over every way (three halls, up the well, down it), lock and tap to go. The dive out into a hall, the hook up the well, or the wings down it. Every way ends at the next intersection |
| ⬜ | Tuning on real phones (swipe thresholds and steering gain are desk-tuned) |
| ⬜ | Bespoke CQC animations — fights are authored bone-delta poses over the clips |

---

# The runner

## Status: vertical slice

| | |
|---|---|
| ✅ | Pixel look — 320×180 viewport, nearest-neighbour upscale |
| ✅ | The hall: 28 m wide, 19 m to the roof, galleries, trusses, skylights |
| ✅ | Empty of gameplay objects (no obstacles, no collectibles) — only sentinels |
| ✅ | Analog steering, boost, glide, run/lean/bob animation |
| ✅ | All four tunnel variants (SERVICE / FURNACE / CRYO / OVERGROWN) |
| ✅ | Intersection: 5 exits, free-look aiming, lock, grapple-commit, 15 s timer, crash |
| ✅ | HUD (distance, mode chip, countdown) — no score, by design |
| ✅ | CLIMB / FALL vertical shafts, with conduits and balcony levels |
| ✅ | Character model, wings stowed in the hallway and deployed in the shafts |
| ✅ | Skydive and grapple-ascent poses, authored as bone deltas |
| ✅ | Sentinels patrolling the hallways, with vision cones and a detection meter |
| ⬜ | Balcony walking (latching onto a plate mid-fall) |
| ⬜ | Audio |
| ⬜ | Grapple line / VFX |

## Layout

```
godot/
  project.godot        180x320 portrait viewport (the runner switches to 320x180), GL Compatibility
  scenes/main.tscn     one node; everything else is built in code
  assets/runner.glb    the fused character model (see below)
  assets/textures/     Poly Haven surfaces (CC0) — see its CREDITS.md
  assets/sentinel.glb  the enemy unit
  assets/gun.glb       its rifle, converted from the supplied .blend
  scripts/
    tuning.gd          constants ported 1:1 from the HTML build
    main.gd            phase machine + locomotion modes
    corridor.gd        the hall — scrolling shell plus recycled structural bays
    shaft.gd           the CLIMB / FALL shaft: ring galleries, services, furnace
    hub.gd             the intersection cube and its five exits
    runner.gd          the character: mesh swap, animation, shaft poses
    sentinel.gd        one enemy: model, rifle, vision cone, detection test
    patrol.gd          streams sentinels and keeps the detection meter
    hud.gd             distance / mode chip / countdown
  shaders/
    corridor.gdshader  deck plating, painted aisle, rail road, wall courses
    light_shaft.gdshader   daylight through the roof glazing
    ps1_post.gdshader      15-bit colour and ordered dither, over the whole frame
    shaft.gdshader     plating and faint conduits on the shaft wall
    furnace.gdshader   the fire far below, and the daylight far above
    doorway.gdshader   an exit seen from inside the cube
    vision_cone.gdshader   the sentinel's field of view, as a volume
    vision_floor.gdshader  the same cone as a footprint on the deck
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

## The shafts

Structured exactly like the hall, for the same reasons: a scrolling shader
shell (the tube wall) plus real geometry that streams past (the levels). A
level is one merged set of meshes — catwalk ring, railing, brackets, pipe run,
ladder, lamps, chains — instanced 16 times and wrapped as it passes, so the
shaft is endless for a fixed cost.

The shaft is its own space, not the hall stood on end: **52 m across**, with
galleries ringing a **34 m well** and levels every 15 m.

The **well** down the middle is the gameplay. Galleries reach in to 17 m, and
bridges cross the open middle, so the diver is clamped tighter still — 10.5 m,
which clears both the spans and their own 1.8 m wing half-span. Nothing
collides yet, so this is a visual contract rather than an enforced one.

Gallery levels come in four kinds, dealt in rotation with jitter, because a
stack of identical donuts reads as a corridor texture rather than a place:
a full circuit, a broken arc, a thin catwalk set back with square landings
hung off it, and a short arc with cantilevered platforms reaching into the
well.

### Arriving

Each doorway of a crossing opens onto the REAL tube that lies behind it, not
onto a preview. The instances — three halls and two shafts — are handed out
to the faces during the approach, 145 m out where none of them can be seen
appearing, and each is placed at its wall running away from the room. So
where a hall ends, the intersection begins: there is no passage between the
two to fly down.

A face with no instance to spare is **shut** with a bulkhead rather than left
as a hole, and aiming skips it. That is what pays for the rule above: five
open exits would need five tubes standing by.

The entry is a vault. Crossing the threshold throws `Run_Jump_and_Roll` at
0.42 speed with the wings stowed; they open as the runner comes to rest, and
the run winds down to a ninth of its speed. Suspended over the well, the
runner turns slowly on the spot while you choose.

**Bridges** are the one thing that cannot simply span the shaft: a
full-diameter deck would run straight through the diver. They are dealt as
either a chord passing outside the flight path, or a broken span whose middle
section is missing — which also looks like somewhere a complex this old gave
up repairing. The first attempt put the chords at the gallery edge, where they
sat under the decks and never read as bridges at all; they now cross the open
middle where you can see them coming.

**Services** are what stop a big round room reading as a pipe: vertical runs
with flange collars and wall brackets, three-pipe bundles, horizontal runs
with elbows turning up the wall, valve wheels, junction boxes, ladders between
levels, and chains hanging through the well. All of it is built one module
tall, so it joins seamlessly as levels wrap past.

Three things carry the depth:

- **The furnace.** Two stacked discs of light 34 m and 62 m below, never
  reached. Without something burning down there a shaft reads as a tube with
  nothing at either end. Daylight sits 66 m above to answer it, so climbing
  has somewhere to be going.
- **Strip lights under the decks.** The key light comes from above, so
  climbing means looking at the underside of every gallery — without these the
  shaft is a stack of black rings. They are sodium-warm whatever the variant:
  a cyan strip light reads as sci-fi, and this is a foundry.
- **A hero light on the runner**, riding the camera side of the rig, because
  the character is backlit by the furnace falling and shadowed climbing.

Shaft materials also carry a faint self-illumination the hall's do not need.
The key light comes from above, so every gallery, bridge and platform is seen
from underneath; without it they render as flat black cut-outs.

Variant tint is deliberately held back here (`lerp` toward white) — at full
strength it buries the rust and grating the shaft is built out of.

## The intersection

A junction hall where a vertical shaft meets four galleries, built in the same
language as the shafts: 60 x 60 footprint, 46 m to the roof, a 17 m well
through the middle of the floor and the same hole above it, four doorways in
the walls at exactly the hall's own 28 x 19 section, two gallery rings inside,
corner pipe stacks, gantries overhead and a ring of lamps round the well.

**It is a place, not a transition effect.** There is no cut into it, no fade,
no reframe: the camera flies in through a doorway, drifts to a hover over the
well while you choose, and flies out through another. The hall you arrived by
is visible behind you the whole time you are deciding, because it is still
there. Each of the other five doorways opens onto a real stub of the tube that
lies that way, dressed and tinted with its own variant, and the one you pick
simply continues into the full section.

### Why the chamber looked empty

The first fill-out pass added columns, plant, crates, catwalks and hanging
lamps, and changed almost nothing on screen. The reason was not the geometry:
**the room was being eaten by fog.** The chamber is 60 m across and the hall's
fog saturates at 72 m, so the far half dissolved into a flat grey field that no
amount of detail could show through. Two further points, found the same way:

- the fog colour was mixed 30% toward the lamp colour, which made it *lighter*
  than the walls — distance brightened instead of receding, which is what read
  as a grey void. It is 18% now.
- inside the chamber the fog start pulls back to 45 m, so the near half of the
  room is clear air.

The fog opens as you approach and closes again as you leave, both slowly
enough to read as the room emerging rather than as a setting being changed.
It stops at 115 m, not further: the exit stubs are 70 m long and their far
ends must stay in cloud, because that is where the real tube is placed.

Everything in the chamber obeys one rule about WHERE it may go: the player
flies through this room, so the well column down the middle and the four
doorway lanes stay clear (`_in_lane`). All the plant lives in the corners
between them, or high enough overhead to pass under — which is also why the
roof gantries are cantilevers with their middles left out.

Seven real lamps light it, rather than ambient alone: one over the plant in
each corner, a warm one welling up out of the shaft, and two cool ones under
the roof. The walls are kept deliberately dark — they are the biggest surface
in the room, and at mid-grey the lamps have nothing to model.

### Nothing may change in a single frame

The geometry was the easy half. What made early builds read as "blinking and
quick angle switches" was a dozen things all switching state on the frame you
pressed commit. The rules now:

- **Two of every tube.** The hall you arrived by keeps existing in its own
  instance while the hall you are leaving for is built in the other, so
  nothing is ever re-pointed under the player.
- **Anything that appears or vanishes does it beyond the fog** — which is why
  crossings are planted 145 m out and exit stubs are 70 m long. Place the
  destination any closer and it pops into a clear view.
- **Palette crossfades, never switches** (`_start_blend`, 1.6 s).
- **Pose blends** (`Runner.set_pose`, 0.55 s, mesh swapped at the half-way
  point where the silhouette matches).
- **Heading swings over 1.5 s**, and the camera flies along where it is
  LOOKING rather than along the exit axis — the aim is already inside the
  lock angle, so the path is the same but there is no sideways jolt on frame
  one, and the runner (who carries the fill light) stays in front of the
  camera instead of being flung aside.

Four bugs found by measuring frame-to-frame difference across a whole
crossing rather than by watching it, each a single-frame jump:

1. The camera **fell through the furnace disc** — it was fixed in space while
   the camera now genuinely travels, so a long fall ended in a few frames of
   flat orange. The fire and the daylight are distances, not objects: they
   ride with the camera now.
2. The camera **passed through the chamber's gantry beams**, which spanned the
   well at exactly the height you descend through. They are cantilevers with
   the middle left out.
3. `fog_light_color` is already `dark.lerp(strip)`, and the crossfade read it
   back as its start colour, applying the mix twice and darkening the room in
   one frame.
4. The environment was **never given a palette at startup**, so it sat on
   Godot's default blue-grey fog and the first crossing jumped to the real
   colours. `_apply_palette_now` fixes the start; everything else blends.

Free-look is held as a **basis, not euler angles**. Yaw/pitch have a pole
straight up and straight down — exactly where the shaft exits are — and near
it a small yaw swings the whole image about the view axis, which reads as the
camera snapping between angles.

Measured: worst frame-to-frame change across all three crossings went from
124 (a full-screen flash) to 17, with no outliers above ordinary motion.

Three things had to be true for the geometry to work, and each took a fix:

- **The camera genuinely travels.** It used to sit at the origin with the
  world sliding past it, which makes flying into a room impossible. Now
  `Corridor.track` / `Shaft.track` keep the tube around the camera instead:
  the shell is re-centred every frame with its shader scroll compensated by
  exactly the same amount — invisible — while the bays and gallery levels hold
  their place in space and wrap once they are behind.
- **A tube has to be able to stop.** The hall followed the camera straight
  through the intersection and hid it. `clamp_range` rebuilds the shell to end
  at the chamber wall and hides the bays beyond, so the hall ends in a doorway.
- **Doorways must match their exits.** `Basis.looking_at(-dir)` has its +Z
  along `dir`, so every wall, frame and stub was first built on the opposite
  side of the room from the face it belonged to.

Slow motion is the arrival: the run winds down to a sixth of its speed across
the last 90 m rather than stopping dead at a threshold, and the grapple throws
you out at 1.7x. The character's run cycle is tied to speed, so it stretches
and snaps back with it.

## Sentinels and the vision cone

An enemy stands in the hallway sweeping a cone of vision; staying out of it is
the stealth. The cone the player sees is the cone that is tested —
`Sentinel.sense()` and the mesh share `VISION_RANGE` and `VISION_HALF_ANGLE`,
so there is no invisible hitbox to learn.

Three things fell out of building it that are worth keeping in mind before
retuning:

- **The cone is drawn twice.** The volumetric cone alone is unreadable from
  inside a corridor: its mouth is wider than the hallway, so you are already
  in it before you can see its shape, and it just tints the screen. The
  footprint on the deck (`vision_floor.gdshader`) is what the player actually
  steers around; the volume is a backdrop.
- **Cone size is squeezed from both ends.** The hallway is 5.8 m wide, so a
  wide cone covers it wall to wall and nothing can be dodged. But the runner
  crosses the whole cone in `range / 9.2` seconds, so a short cone can never
  fill the meter at all. Long and narrow (12 degrees, 14 m) satisfies both.
- **Closing on a sentinel can take you OUT of its cone**, because a fixed
  lateral offset is a widening angle as you approach. That is a real tactic,
  not a bug: hug the wall the sentinel is standing against.

Being seen ends the run (it reuses the CRASH state, with a SPOTTED chip). That
is the harshest option of several; `Patrol.step()` returns the moment of
detection, so softening it to a speed penalty or an alarm is a small change.

Not yet done: sentinels have no collision, so the runner passes through them,
and they do not react when they see you — no shot, no chase.

## The hall

The canvas build ran down a 5.8 m corridor with a 3 m ceiling — a service
duct. The hall replaces it: **28 m wall to wall, 19 m to the roof trusses**,
with three gallery levels up each side, columns, pipe runs, stairs, stacked
containers and glazing along the ridge. The runner is meant to be a speck in
it, and the camera sits at 1.6 m so you read the height.

It is built in two layers for two different jobs:

- **The shell** — deck, roof and wall faces: four static quads with a
  scrolling shader, infinite and free, as the old corridor was.
- **The bays** — everything structural, as real geometry on a 9 m pitch,
  recycled as they pass. A room this size needs depth you travel *through*;
  a parallax texture on a distant wall does not sell it. Each bay is merged
  down to four meshes, so the whole hall is a few dozen draw calls.

Scale changes that followed from it: the runner moves at 13 m/s (the bays
crawl past at 9.2), steering is limited to the painted aisle rather than the
full width, the intersection chamber grew to 17 m half-extent so the hall's
cross-section fits through a doorway, and the shafts widened to match.

## Surfaces, and the PS1 look

The game reads as a PS1 title and that is deliberate, so "better textures"
does not mean bigger ones. Source material is Poly Haven (CC0), pulled at 2k
by `../tools/fetch_polyhaven.py` and then put through the pipeline a 1995
artist would have used:

- downsampled to 256 px (128 for crates and containers) — PS1 texture-page
  territory
- contrast and saturation pushed, the way hand-painted low-res art was, so
  the surface still reads once it is a hundred pixels wide
- quantised to **15-bit colour** (5 bits per channel) with a 4x4 ordered
  Bayer dither, which is what the console's framebuffer did

Normal and roughness maps skip the colour steps: those are vectors, not
looks. The whole set is ~620 KB.

Sampling is **nearest everywhere** — `filter_nearest_mipmap` in the shell
shaders, `TEXTURE_FILTER_NEAREST_WITH_MIPMAPS` on the bay materials. That one
setting is most of what holds the look; linear filtering turns it into a
generic modern low-poly game immediately. Mipmaps are the single concession,
because a 28 m deck without them shimmers into noise at this resolution.

`shaders/ps1_post.gdshader` then puts the whole frame through the same 15-bit
dither, so lit geometry, fog and light shafts match the textures instead of
sitting on smooth gradients behind them. It runs on a CanvasLayer below the
HUD, so text stays clean.

Two things that bit while tuning, both the same mistake: multiplying a tint
straight by a texture. `concrete_floor_painted` has near-black worn patches
and turned the deck into an oil slick; the shaft's corrugated iron took the
tube to black and the balconies with it. Both are now mixed toward flat
(`mix(vec3(1.0), tex * k, 0.6-0.7)`) rather than multiplied.

The shell shader is unshaded, so it takes diffuse only; the bay materials are
lit and use normal and roughness too, mapped triplanar because the generated
box geometry has no real UVs.

Lighting is deliberately dim and warm: the key light is weak and steep, and
the hall is lit by its own strip lamps and the roof glazing, with depth fog
tinted toward the lamp colour so distance reads as haze rather than black.

Two things worth knowing before editing:

- **The shell does not stream, the bays do.** The shell is a single static
  mesh whose shader `scroll` advances; the bays physically move and wrap.
  There is still no gameplay-object pool, because the hall holds none.
- **Aiming is a dot product.** The hand-rolled spherical-coords projection that
  made up most of the HTML hub is gone; `Hub.aim()` is the whole thing.

## Running it

```sh
godot --path godot                       # editor
godot --path godot -- --runner           # the landscape runner instead of the infiltration
godot --path godot -- --hub              # the infiltration, on the run-in to the intersection (?hub on the web)
godot --path godot -- --hover            # ...or already hanging over its well (?hover)
godot --path godot --headless --quit-after 60   # smoke test, no window
```

On the web build, `index.html?runner` opens the runner.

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
