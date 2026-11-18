extends Node2D
# Shared imported atlas frames; no glyph Nodes are allocated on redraw.
const CHARS: String = " 0123456789+-/ABCDEFGHIJKLMNOPQRSTUVWXYZ:!?."
const FRAME: Vector2 = Vector2(6, 13)
var frames: Array[AtlasTexture] = []
var text: String = ""
var alignment: String = "left"
var tint: Color = Color.WHITE
var outline: bool = false
var letter_spacing: int = 0
var indices: PackedInt32Array = PackedInt32Array()
var fallback_font: Font
var text_width: int = 0
var start_x: int = 0

static func slice_atlas(texture: Texture2D) -> Array[AtlasTexture]:
	var result: Array[AtlasTexture] = []
	if texture == null:
		return result
	var columns: int = int(texture.get_width() / 6.0)
	for index: int in range(CHARS.length()):
		var frame: AtlasTexture = AtlasTexture.new()
		frame.atlas = texture
		frame.region = Rect2((index % columns) * 6, int(index / float(columns)) * 13, 6, 13)
		result.append(frame)
	return result

func set_text(value: String) -> void:
	text = value.to_upper()
	indices.resize(text.length())
	for index: int in range(text.length()):
		var frame: int = CHARS.find(text[index])
		indices[index] = frame if frame >= 0 else CHARS.find("?")
	text_width = 0 if text.is_empty() else text.length() * 6 + (text.length() - 1) * letter_spacing
	start_x = -int(floor(text_width / 2.0)) if alignment == "center" else (-text_width if alignment == "right" else 0)
	queue_redraw()

func configure(value: String, align: String = "left", color: Color = Color.WHITE, integer_scale: int = 1, outlined: bool = false) -> void:
	alignment = align
	tint = color
	scale = Vector2.ONE * maxi(1, integer_scale)
	outline = outlined
	set_text(value)

func _draw() -> void:
	if frames.is_empty():
		if fallback_font != null:
			draw_string(fallback_font, Vector2(start_x, 11), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, tint)
		return
	for index: int in range(indices.size()):
		var point: Vector2 = Vector2(start_x + index * (6 + letter_spacing), 0)
		var frame: AtlasTexture = frames[indices[index]]
		if outline:
			for offset: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
				draw_texture(frame, point + offset, Color.BLACK)
		draw_texture(frame, point, tint)
