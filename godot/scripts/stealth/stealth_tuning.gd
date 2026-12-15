class_name StealthTuning
extends RefCounted
## Every number the infiltration slice is tuned by, in one place.
##
## Units are metres, seconds and radians unless a name says otherwise. Screen
## distances are in BASE pixels — the 180x320 portrait viewport — because that
## is the space input events and Camera3D.unproject_position both report in.

# ---- the thumb --------------------------------------------------------------
## Steering is a slider, not a stick: the character moves laterally by however
## far the thumb moves, so weaving round a pillar is as precise as the thumb.
## A hall is 28 m across and a screen is 180 px, so a thumb held against
## either edge keeps drifting that way — the slider runs on past the glass.
const STEER_M_PER_PX := 0.085         ## lateral metres per pixel of drag
const STEER_MAX_SPEED := 8.5          ## cap, so a flick does not teleport
const EDGE_PX := 18.0                 ## this close to a side of the screen...
const EDGE_DRIFT := 4.5               ## ...drifts that way at this many m/s
## Pulling the thumb down from where it landed lowers the stance. The anchor
## follows the thumb UP, so pushing forward always restores the jog at once.
const CREEP_RANGE_PX := 46.0
const TAP_MAX_TIME := 0.2             ## seconds a touch may last and be a tap
const TAP_MAX_MOVE_PX := 7.0
const RELEASE_BUFFER := 0.12          ## re-grip window before a release vaults
const SWIPE_MIN_PX := 22.0            ## how far a CQC swipe has to travel
const SWIPE_WINDOW := 0.32            ## seconds of thumb history a swipe is read from
const SWIPE_MATCH_DEG := 50.0         ## allowed error against the prompt direction
const TAP_TARGET_PX := 46.0           ## generous: thumbs are fat and this is 15% slow-mo
## In the air and on the line: how far up or down from the neutral point is a
## full dive / flare, a full climb / brake.
const VERT_RANGE_PX := 40.0

# ---- locomotion -------------------------------------------------------------
const JOG_SPEED := 5.6
const CREEP_SPEED_FRAC := 0.35        ## the spec's floor: ~35% of the jog
const ACCEL := 6.0                    ## speed lerp rate
const RADIUS := 0.34                  ## the player's collider
const STAND_HEAD := 1.55              ## where guards look for you, standing
const CROUCH_HEAD := 0.8              ## ...and at a full creep
const STEP_UP := 0.45                 ## floors this much higher can be walked onto
## Turn rate onto the path heading. Slower at a jog, so corners taken fast
## swing wide — the spec's "wider lateral momentum".
const TURN_RATE_JOG := 2.6
const TURN_RATE_CREEP := 5.5
const VAULT_REACH := 2.4              ## how far ahead a release looks for something to clear
const VAULT_MAX_H := 1.25             ## anything taller is not a vault
const VAULT_TIME := 0.5
const VAULT_MIN_SPEED := 4.2

# ---- camera -----------------------------------------------------------------
## A chase camera that shows the room: behind and above, but low enough that
## the frame reaches up past the galleries to the trusses — the halls are the
## point. Still steeper than a stock runner's, so the cones and rings painted on
## the floor read, and the runner sits low in the frame, the threats above it,
## clear of the thumb.
const CAM_PITCH_DEG := 15.0
const CAM_DIST := 9.4
const CAM_FOV := 72.0
const CAM_LOOK_AHEAD := 4.8           ## the camera aims this far in front of you
const CAM_LOOK_UP := 1.8              ## ...and this high off the floor
const CAM_PEEK := 7.0                 ## extra look-around a creep buys at a door
const OTS_FOV := 48.0                 ## over-the-shoulder, in CQC
const FOG_BEGIN := 16.0
const FOG_END := 96.0

# ---- noise ------------------------------------------------------------------
const NOISE_JOG := 4.0                ## ring radius at a jog on plain concrete
const NOISE_CREEP := 0.22             ## inside the collider: silent
const LURE_NOISE := 9.0
const THUD_NOISE := 11.0              ## a brawl is not quiet
const LASER_NOISE := 16.0
## Surface multipliers. Amplifying floors only bite above a creep; at a full
## creep every floor is silent.
const SURFACES := {
	"concrete": {"mult": 1.0, "label": "CONCRETE"},
	"rubber": {"mult": 0.55, "label": "RUBBER"},
	"grate": {"mult": 1.65, "label": "GRATING"},
	"gravel": {"mult": 1.5, "label": "GRAVEL"},
	"water": {"mult": 1.85, "label": "WATER"},
}

# ---- vision -----------------------------------------------------------------
const GUARD_EYE := 1.6
const GUARD_RANGE := 10.5
const GUARD_HALF_DEG := 24.0
const SUSPICIOUS_HALF_DEG := 15.0     ## the narrower flashlight beam
const SUSPICIOUS_RANGE_MULT := 1.2
const CAMERA_RANGE := 15.0
const CAMERA_HALF_DEG := 20.0
const MAX_OCCLUDERS := 24             ## boxes handed to each cone's shader

# ---- awareness --------------------------------------------------------------
## A meter per guard: a ~0.5 s glimpse at the edge of a cone reaches SUSPECT,
## sustained sight reaches 1 and the radio comes up.
const AWARE_RATE := 1.15
const AWARE_SUSPECT := 0.34
const AWARE_DECAY := 0.32
const SUSPICIOUS_TIME := 2.6          ## the spec's 2-3 s look-around
const HEAR_REACT := 0.5               ## a footstep: the beat before a calm guard turns round
const INVESTIGATE_SPEED := 2.4
const RADIO_WINDUP := 1.2
const PATROL_SPEED := 1.6

# ---- gadget -----------------------------------------------------------------
const LURE_MAX := 3
const LURE_REGEN := 14.0              ## seconds per charge
const LURE_SPEED := 17.0
const LURE_RANGE := 24.0
const LURE_BOUNCES := 2
const EMP_RADIUS := 3.2
const EMP_TIME := 2.0

# ---- CQC --------------------------------------------------------------------
const BULLET_TIME := 0.15
const TIME_RAMP := 0.12               ## real seconds to slow down / speed up
const HIT_STOP := 0.04
const TAKEDOWN_RETICLE := 5.0         ## reticle shows from here
const TAKEDOWN_RANGE := 2.1           ## ...and bullet-time starts here
const TAKEDOWN_ARC_DEG := 80.0        ## off the guard's facing that counts as behind/flank
const BRAWL_RANGE := 2.4
const BUMP_RANGE := 0.95
const STEP_WINDOW := 1.35             ## real seconds per prompt
const STEP_WINDOW_FAST := 1.05        ## brawl prompts are quicker
const ARMOR_MAX := 3
const KNOCKBACK := 2.6

# ---- lockdown ---------------------------------------------------------------
const PURSUERS := 2
const PURSUER_SPEED := 6.6
const PURSUER_SPAWN_BACK := 17.0
const DOOR_TIME := 1.1

# ---- the shaft: wings -------------------------------------------------------
## A glide is a slow, readable thing: about 5:1 in neutral, near-hover with
## the wings flared, a steep fast stoop with them tucked. Banking is the
## ground slider turned into a turn rate.
const GLIDE_SPEED := 8.5
const GLIDE_SINK := -1.6
const FLARE_SPEED := 3.8
const FLARE_SINK := -0.45
const DIVE_SPEED := 12.0
const DIVE_SINK := -8.5
const GLIDE_TURN_PER_PX := 0.03       ## radians of bank per pixel of drag
const GLIDE_TURN_RATE := 2.1          ## cap, rad/s
const FOLD_GRAVITY := 24.0            ## wings folded: a stone
const FOLD_MAX_FALL := 18.0
const HARD_LANDING := 13.0             ## landing faster than this is heard
const LAND_CROUCH := 0.7              ## seconds of auto-crouch on touchdown
const THERMAL_LIFT := 2.3             ## a hot column under the wings
const UPDRAFT_BURST := 5.5            ## tapping inside one
const UPDRAFT_TIME := 1.1
const FAN_LIFT := 9.0                 ## the vent fan's blast: back up to the bridge with you
const AERIAL_RETICLE := 5.0           ## a guard this close below shows the dive mark
const AERIAL_REACH := 2.2             ## ...and a fold-drop this close starts the takedown
const AERIAL_HOMING := 6.0            ## m/s a fold-drop is steered onto its mark

# ---- the shaft: snap-hook ------------------------------------------------------
const HOOK_SPEED := 11.0
const HANG_REACH := 2.0               ## hands to feet, hanging
const HANG_OUT := 0.5                 ## swung out from under a lip: in plain view
const HANG_IN := 0.8                  ## pulled tight under it: under the slab
const HANG_GRACE := 2.0               ## tucked on arrival this long; after it, hold to stay tucked
const MANTLE_TIME := 0.5
const PULL_RANGE := 2.6               ## a guard this close over your lip can be yanked
const PULL_HOLD := 0.35
const SHAFT_LOCKDOWN := 10.0          ## no pursuit units can follow you in here
const REEL_TIME := 2.6                ## a long line reels fast enough to take about this long
const DROP_OPEN_Y := -4.0             ## dropped into the well: the wings open below the floor

# ---- the intersection: the runner's own entrance, hover and exits -----------------
const RUN_IN := 12.0                  ## within this of a doorway the jog opens into a sprint
const SPRINT_MULT := 1.6              ## ...this much faster than the jog
const ENTRY_AT := 0.4                 ## past the doorway's plane by this, she throws the somersault
const ENTRY_SPEED := 13.0             ## the runner's own speed, across the chamber
const ENTRY_V0 := 9.0                 ## at least this fast off the take-off
const ENTRY_LOFT := 1.8               ## the somersault's arc over the floor
const ENTRY_SLOW_FROM := 9.0          ## the runner's SLOW_FROM: slow motion over the last metres...
const ENTRY_SLOWEST := 0.11           ## ...down to this, where she comes to hang
const HUB_LOOK_PER_PX := 0.0095       ## the free-look: radians per pixel dragged (a swipe across the screen turns ~90°)
const HUB_LOOK_FRICTION := 2.4        ## a flung look slows by this (per second)
## The runner frames its hover for a landscape screen. On a phone held upright
## the same numbers put her wings across every doorway, so the view opens out
## while she hangs and she sits further ahead and lower, under the doorways.
const HUB_FOV := 92.0
const HUB_AHEAD := 4.3
const HUB_DROP := 1.25
const EXIT_LAND := 23.0               ## the dive out to a doorway lands this far from the middle
const ARRIVE_REACH := 3.0             ## the last hook: this short of the rim, she flips up into the chamber
const ARRIVE_HOLD := 1.6              ## seconds hanging in the next intersection before the result
const LEAP_UNSLOW := 0.5              ## real seconds back up to full speed once a way is taken

# ---- palette ----------------------------------------------------------------
const COL_CALM := Color8(120, 220, 255)
const COL_SUSPECT := Color8(255, 176, 40)
const COL_ALERT := Color8(255, 60, 48)
const COL_PROMPT := Color8(110, 255, 230)
const COL_THREAT := Color8(255, 70, 60)
const COL_SAFE := Color8(150, 255, 140)
