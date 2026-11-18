extends AnimatedSprite2D
# Scene-local presentation. Persistent reveal state is owned by GameSession.
signal completed(operation_token: int)

const ANIMATION: StringName = &"reveal"
const FRAME_SECONDS: float = 0.15
const FRAME_KEYS: PackedStringArray = [
	"field_panel_reveal_battle_01", "field_panel_reveal_battle_02",
	"field_panel_reveal_battle_03", "field_panel_reveal_battle_04",
	"field_panel_reveal_battle_05", "field_panel_reveal_battle_06",
	"field_panel_reveal_battle_07",
]
var last_error: String = ""
var _active_token: int = 0
var _finish_callback: Callable
var _cached_frames: SpriteFrames
var _cached_registry: DataRegistry

func start(operation_token: int, panel_position: Vector2, registry: DataRegistry) -> bool:
	cancel()
	last_error = ""
	if _cached_frames == null or _cached_registry != registry:
		var frames: SpriteFrames = SpriteFrames.new()
		frames.remove_animation(&"default")
		frames.add_animation(ANIMATION)
		frames.set_animation_loop(ANIMATION, false)
		frames.set_animation_speed(ANIMATION, 1.0 / FRAME_SECONDS)
		for key: String in FRAME_KEYS:
			var texture: Texture2D = _load_frame(key, registry)
			if texture == null:
				return false
			frames.add_frame(ANIMATION, texture, 1.0)
		_cached_frames = frames
		_cached_registry = registry
	sprite_frames = _cached_frames
	animation = ANIMATION
	centered = false
	position = panel_position
	speed_scale = 1.0
	set_frame_and_progress(0, 0.0)
	_active_token = operation_token
	_finish_callback = _on_animation_finished.bind(operation_token)
	animation_finished.connect(_finish_callback)
	show()
	play(ANIMATION)
	return true

# Virtual loader supports scoped failure fixtures without changing real resources.
func _load_frame(key: String, registry: DataRegistry) -> Texture2D:
	var path: String = registry.get_asset_path(key)
	if path.is_empty() or not ResourceLoader.exists(path):
		last_error = "Missing reveal frame '%s' at '%s'." % [key, path]
		return null
	var texture: Texture2D = ResourceLoader.load(path) as Texture2D
	if texture == null or texture.get_size() != Vector2(48, 48):
		last_error = "Invalid reveal frame '%s' at '%s'; expected native 48x48 Texture2D." % [key, path]
		return null
	return texture

func is_active() -> bool:
	return _active_token != 0

func cancel() -> void:
	_active_token = 0
	if _finish_callback.is_valid() and animation_finished.is_connected(_finish_callback):
		animation_finished.disconnect(_finish_callback)
	stop()
	hide()

func _on_animation_finished(operation_token: int) -> void:
	if operation_token != _active_token or frame != FRAME_KEYS.size() - 1 or is_playing():
		return
	_active_token = 0
	if animation_finished.is_connected(_finish_callback):
		animation_finished.disconnect(_finish_callback)
	hide()
	completed.emit(operation_token)

func _exit_tree() -> void:
	cancel()
