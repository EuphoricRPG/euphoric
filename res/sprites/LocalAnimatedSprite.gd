extends AnimatedSprite2D
class_name LocalAnimatedSprite

## Plays horizontal sprite strips made of square frames.
##
## A 64x32 image holds two 32x32 frames and a 128x32 image holds four; the
## frames are alternated at a steady rate. A single 32x32 image simply plays
## its only frame.

const DEFAULT_FPS := 8.0

# Exported variable to load the image file
@export var cell_image: Texture2D
# Number of cells in the image
@export var num_cells: int = -1

@export var size_x: int = -1
@export var size_y: int = -1
@export var frames_per_second: float = DEFAULT_FPS

var anim_name = "default"

func _init() -> void:
	sprite_frames = SpriteFrames.new()

func _ready() -> void:
	if not cell_image:
		push_error("cell_image not set")
		return
	setup()
	play(anim_name)

## Split a horizontal strip into square frames. Frames are assumed to be as
## tall as the image; `size_x`/`size_y` and `num_cells` can override that.
static func build_frames(
	texture: Texture2D,
	frame_width: int = -1,
	frame_height: int = -1,
	cell_count: int = -1,
	fps: float = DEFAULT_FPS,
	animation: String = "default"
) -> SpriteFrames:
	var frames := SpriteFrames.new()
	if texture == null:
		return frames

	var texture_size := texture.get_size()
	if frame_height <= 0:
		frame_height = int(texture_size.y)
	if frame_width <= 0:
		frame_width = frame_height
	if frame_width <= 0 or frame_height <= 0:
		return frames
	if cell_count <= 0:
		cell_count = maxi(1, int(texture_size.x) / frame_width)

	var image := texture.get_image()
	if image == null:
		return frames
	if image.get_format() != Image.FORMAT_RGBA8:
		image.convert(Image.FORMAT_RGBA8)

	if not frames.has_animation(animation):
		frames.add_animation(animation)
	frames.set_animation_loop(animation, true)
	frames.set_animation_speed(animation, maxf(fps, 0.01))
	for i in range(cell_count):
		# Copy each cell into its own texture so linear filtering cannot bleed
		# pixels from the neighbouring frame.
		var frame := Image.create(frame_width, frame_height, false, Image.FORMAT_RGBA8)
		frame.blit_rect(
			image,
			Rect2i(i * frame_width, 0, frame_width, frame_height),
			Vector2i.ZERO
		)
		frames.add_frame(animation, ImageTexture.create_from_image(frame))
	return frames

# Rebuild the frames from the cell image.
func setup() -> void:
	if not cell_image:
		return
	sprite_frames = build_frames(
		cell_image,
		size_x,
		size_y,
		num_cells,
		frames_per_second,
		anim_name
	)
	play(anim_name)
