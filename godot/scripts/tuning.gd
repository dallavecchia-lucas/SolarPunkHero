class_name Tuning
extends RefCounted
## Tuning constants ported verbatim from the canvas build (../SolarPunkHero.html).
##
## The HTML game is the design reference: when a number here and a number there
## disagree, the HTML one is right and this file is stale. Units are world
## units and seconds in both, so values transfer 1:1 — what does NOT transfer is
## anything in the HTML's `projection constants` block (FOV in px, HORIZON,
## Z_NEAR/Z_FAR), since a real 3D camera replaces all of that.

# ---- the hall ---------------------------------------------------------------
## This is NOT the canvas build's corridor. That one was 5.8 m across with a
## 3 m ceiling — a service duct. The hall is a foundry floor: 28 m wall to
## wall, 19 m to the roof trusses, with stacked galleries up both sides. The
## runner is meant to be a speck in it.
const TUN_HW := 14.0          ## hall half-width
const TUN_CEIL := 17.4        ## roof height above the camera axis
const CAM_Y := 1.6            ## camera height above the deck
const LANE_W := 0.58          ## kept: the shafts and old spacing maths use it
const RUNG_GAP := 2.5         ## floor plate seams
const LAMP_GAP := 2.9
const BAY_LEN := 9.0          ## structural bay: columns, galleries, roof truss
const DECK_YS := [4.8, 9.4, 14.0]   ## gallery levels up each wall
const DECK_DEPTH := 4.2       ## how far a gallery juts in from the wall
const AISLE := 6.0            ## the clear run down the middle

# ---- locomotion -------------------------------------------------------------
## A bigger room needs more speed through it, or the bays crawl past.
const BASE_SPEED := 13.0      ## world units / second
const BOOST_MULT := 3.0
const GLIDE_MULT := 0.5
const STEER_SPEED := 9.0      ## analog slide across the floor, units/sec
const STEER_LIMIT := AISLE    ## the runner stays in the central aisle
const BOOST_DUR := 1.1
const BOOST_CD := 1.7

# ---- intersection ("hub") ---------------------------------------------------
## The chamber has to swallow the hall's cross-section, or the doorways
## overflow the cube — the same constraint the canvas build called out.
const GATE_CHAMBER_R := 17.0  ## half-extent of the cube you're suspended inside
const HUB_TIMER := 15.0       ## seconds to pick an exit
const HUB_ENTRY_DUR := 0.75   ## camera glide from the tunnel mouth to cube centre
const COMMIT_DUR := 0.58      ## grapple-launch tween
const HUB_LOOK_SPEED := 1.7   ## radians/sec of free-look
const LOCK_DOT := 0.93        ## aim tightness required to lock an exit
const GATE_FIRST_MIN := 150.0
const GATE_FIRST_MAX := 190.0
const GATE_NEXT_MIN := 210.0
const GATE_NEXT_MAX := 260.0

# ---- the 4 tunnel variants --------------------------------------------------
## One parameter set drives both the corridor you run down and the exit tubes
## previewing it from inside an intersection — same rule as the HTML build:
## never hardcode a visual param in one renderer, put it in the variant.
const VARIANTS := [
	{
		"name": "SERVICE",
		"wall": Color8(98, 101, 110),
		"dark": Color8(13, 13, 17),
		"grid": Color8(255, 208, 74),
		"sig": Color8(255, 208, 74),
		"strip": Color8(255, 244, 220),
		"lamp": Color8(255, 214, 150),
		"bright": Vector3(0.58, 0.44, 0.30),  # floor, wall, ceiling
	},
	{
		"name": "FURNACE",
		"wall": Color8(128, 86, 58),
		"dark": Color8(22, 10, 7),
		"grid": Color8(255, 126, 54),
		"sig": Color8(255, 140, 66),
		"strip": Color8(255, 178, 96),
		"lamp": Color8(255, 150, 80),
		"bright": Vector3(0.60, 0.46, 0.30),
	},
	{
		"name": "CRYO",
		"wall": Color8(86, 106, 128),
		"dark": Color8(7, 13, 22),
		"grid": Color8(110, 220, 255),
		"sig": Color8(120, 225, 255),
		"strip": Color8(214, 246, 255),
		"lamp": Color8(150, 220, 255),
		"bright": Vector3(0.66, 0.52, 0.36),
	},
	{
		# The chemical plant. Same build as every other zone; only the palette
		# (teal-cyan, kept apart from CRYO's pale ice blue) and, once they are
		# dropped into assets/textures/chemical/, its own surfaces.
		"name": "CHEMICAL",
		"wall": Color8(60, 96, 112),
		"dark": Color8(5, 12, 17),
		"grid": Color8(40, 232, 226),
		"sig": Color8(60, 236, 240),
		"strip": Color8(188, 250, 255),
		"lamp": Color8(110, 226, 240),
		"bright": Vector3(0.54, 0.42, 0.27),
		"tex_dir": "chemical",
	},
]

# ---- the 5 exits of an intersection -----------------------------------------
## Directions are Godot world space, so "forward" is -Z (the HTML build used +Z
## into the screen). Everything else matches the original exit table.
const EXITS := [
	{"key": "fwd", "dir": Vector3(0, 0, -1), "label": "STRAIGHT"},
	{"key": "up", "dir": Vector3(0, 1, 0), "label": "UP"},
	{"key": "down", "dir": Vector3(0, -1, 0), "label": "DOWN"},
	{"key": "left", "dir": Vector3(-1, 0, 0), "label": "LEFT"},
	{"key": "right", "dir": Vector3(1, 0, 0), "label": "RIGHT"},
]

## Which tube TYPE each exit leads into, keyed by the locomotion mode you
## arrived in — ported from EXIT_TYPES in the canvas build.
const EXIT_TYPES := {
	"flat": {"fwd": "flat", "up": "climb", "down": "fall", "left": "flat", "right": "flat"},
	"fall": {"fwd": "fall", "up": "climb", "down": "flat", "left": "flat", "right": "flat"},
	"climb": {"fwd": "climb", "up": "fall", "down": "flat", "left": "flat", "right": "flat"},
}

# ---- shaft (vertical CLIMB / FALL well) -------------------------------------
## The shaft is its own space, not the hall stood on end: 52 m across, with
## galleries ringing a 34 m well. The hall's half-width is far too small for a
## room that is supposed to read as the spine of the complex.
const SHAFT_R := 26.0         ## shaft radius, wall to axis
const SHAFT_WELL := 17.0      ## inner edge of the galleries — the clear drop
const SHAFT_LEVEL_GAP := 15.0 ## height between ring galleries
const FALL_MULT := 0.36       ## a fall is a gentle drift, not a plummet
const FALL_BOOST := 0.85
const CLIMB_MULT := 0.62
const CLIMB_BOOST := 1.0
const SHAFT_STEER := 7.0      ## cross-section movement, units/sec
## Tighter than the well's 17 m: bridges cross the open middle, so the flight
## path has to clear them AND the diver's 1.8 m wing half-span.
const SHAFT_LIMIT := 10.5
const PAN_MAX := 7.0

# ---- sentinels --------------------------------------------------------------
## The vision cone is both the mesh and the test, so these drive both.
## Two constraints fight here. The hallway is only 5.8 m wide, so a wide cone
## covers it wall to wall and there is nothing to dodge. But the runner crosses
## the whole cone in reach/9.2 seconds, so a short one can never fill the meter
## at all. Long and narrow satisfies both: 12 degrees at 14 m is 1.5 m wide
## where the player meets it, widening to roughly the corridor at the sentinel.
const VISION_RANGE := 20.0        ## metres from the eye to the mouth of the cone
const VISION_HALF_ANGLE := 13.0   ## degrees off centre
const VISION_SWEEP_ARC := 46.0    ## degrees a standing unit sweeps either way
const VISION_SWEEP_SPEED := 1.1
const DETECT_FILL := 0.5          ## seconds squarely in a cone before you are seen
const DETECT_DECAY := 1.0         ## seconds to clear a full meter once out of sight

const MODE_COL := {
	"BASE": Color8(255, 210, 74),
	"GLIDE": Color8(111, 211, 232),
	"BOOST": Color8(140, 240, 122),
	"CLIMB": Color8(111, 211, 232),
	"FALL": Color8(196, 120, 255),
	"HUB": Color8(196, 140, 255),
	"GRAPPLE": Color8(255, 255, 255),
	"CRASH": Color8(255, 90, 70),
	"SPOTTED": Color8(255, 70, 60),
}


## Every intersection offers all 4 variants across its 5 exits (one repeats).
static func roll_exit_variants() -> Array[int]:
	var a: Array[int] = [0, 1, 2, 3, randi() % 4]
	a.shuffle()
	return a


# ---- per-zone surfaces ------------------------------------------------------
## A zone can wear its own textures without touching any geometry. Every
## textured surface in the game belongs to one SLOT, and a variant with a
## "tex_dir" looks for `assets/textures/<tex_dir>/<slot>_diff.png` (plus
## optional `_nor` and `_rough`). A slot with no file of its own falls back to
## the shared texture below, so a zone can be re-skinned one surface at a time.
const TEX_ROOT := "res://assets/textures/"
const TEX_SLOTS := {
	"deck": "concrete_floor_painted",   ## hall floor
	"wall": "factory_wall",             ## hall walls, intersection walls
	"shaft_wall": "corrugated_iron_02", ## the CLIMB / FALL cylinder
	"struct": "rusty_metal",            ## beams, columns, rails, machinery
	"walk": "metal_grate_rusty",        ## gratings and walkways
	"plate": "metal_plate",             ## plate, ducts, machine housings
	"container": "container_side",      ## shipping containers and crates
	"crate": "blue_metal_plate",        ## small crates in the hall bays
}


## Path of the texture a slot wears in this variant, or "" if there is none.
## An override diffuse that ships without its own normal or roughness map gets
## none, rather than borrowing the default's: relief from one texture under the
## colour of another reads as noise.
static func tex_path(v: Dictionary, slot: String, map := "diff") -> String:
	if v.has("tex_dir"):
		var dir := "%s%s/" % [TEX_ROOT, v["tex_dir"]]
		var own := "%s%s_%s.png" % [dir, slot, map]
		if ResourceLoader.exists(own):
			return own
		if map != "diff" and ResourceLoader.exists("%s%s_diff.png" % [dir, slot]):
			return ""
	var shared := "%s%s_%s.png" % [TEX_ROOT, TEX_SLOTS[slot], map]
	return shared if ResourceLoader.exists(shared) else ""


static func tex(v: Dictionary, slot: String, map := "diff") -> Texture2D:
	var path := tex_path(v, slot, map)
	return load(path) if path != "" else null


## Re-skin a lit material for this variant: colour, relief and, where the
## material was built with one, roughness.
static func apply_tex(mat: StandardMaterial3D, v: Dictionary, slot: String) -> void:
	mat.albedo_texture = tex(v, slot)
	mat.normal_texture = tex(v, slot, "nor")
	mat.normal_enabled = mat.normal_texture != null
	if mat.has_meta("rough_map"):
		mat.roughness_texture = tex(v, slot, "rough")
