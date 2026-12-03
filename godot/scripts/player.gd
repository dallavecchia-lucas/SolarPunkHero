class_name Player
extends Node3D
## The runner. A pixel sprite on a billboard, built in code so the slice has no
## binary assets — swap `PIXELS` for a real texture whenever art exists.

const HEIGHT := 1.7           ## metres, which sets the sprite's pixel size
const AHEAD := 3.2            ## how far in front of the camera the runner sits

const PALETTE := {
	"h": Color8(150, 96, 56),    # hair
	"s": Color8(235, 170, 130),  # skin
	"v": Color8(120, 220, 235),  # visor
	"t": Color8(222, 228, 234),  # jacket
	"p": Color8(38, 110, 118),   # trousers
	"b": Color8(40, 34, 46),     # boots
}

const PIXELS := [
	"....hhhh....",
	"...hhhhhh...",
	"..hhhhhhhh..",
	"..hssssssh..",
	"..hvvvvvvh..",
	"..ssssssss..",
	"...ssssss...",
	"....tttt....",
	"..tttttttt..",
	".stttttttts.",
	".stttttttts.",
	"..tttttttt..",
	"..pppppppp..",
	"..pppppppp..",
	"..ppp..ppp..",
	"..ppp..ppp..",
	"..bbb..bbb..",
	"..bbb..bbb..",
]

var run_phase := 0.0
var lean := 0.0
var _sprite: Sprite3D


func _ready() -> void:
	_sprite = Sprite3D.new()
	_sprite.texture = _build_texture()
	_sprite.pixel_size = HEIGHT / float(PIXELS.size())
	_sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_sprite.shaded = false
	_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	_sprite.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	add_child(_sprite)
	_sprite.position.y = HEIGHT * 0.5


func _build_texture() -> ImageTexture:
	var w := PIXELS[0].length()
	var h := PIXELS.size()
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in h:
		var row: String = PIXELS[y]
		for x in w:
			var key := row[x]
			if PALETTE.has(key):
				img.set_pixel(x, y, PALETTE[key])
	return ImageTexture.create_from_image(img)


## `steer` is -1..1 (held input), `speed` drives the run cycle.
func step(delta: float, steer: float, speed: float, gliding: bool) -> void:
	run_phase += delta * (6.0 + speed * 0.9)
	lean = lerpf(lean, steer * 0.22, clampf(delta * 9.0, 0.0, 1.0))
	rotation.z = -lean
	var bob := sin(run_phase * 2.0) * 0.02
	var float_y := -0.09 if gliding else 0.0
	_sprite.position.y = HEIGHT * 0.5 + bob + float_y
