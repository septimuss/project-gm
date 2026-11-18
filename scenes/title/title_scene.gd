extends Control

@onready var router: Node = get_node("/root/SceneRouter")
@onready var session: Node = get_node("/root/GameSession")

func _ready() -> void:
	# Release templates disable --script; this explicit test-only CLI entry uses
	# the already initialized real SceneTree/Autoloads, never normal player input.
	if OS.get_cmdline_user_args().has("--packaged-acceptance") and not get_tree().has_meta("packaged_acceptance_started"):
		get_tree().set_meta("packaged_acceptance_started", true)
		_run_packaged_acceptance.call_deferred()
	if not session.definitions_ready():
		$Status.text = "Definitions unavailable. Party Setup can show the error."
	if OS.is_debug_build() and OS.get_cmdline_user_args().has("--verify-assets"):
		_open_asset_verification.call_deferred()

func _open_asset_verification() -> void:
	if not router.open_assets():
		$Status.text = router.get_last_error()

func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_echo() or not event.is_pressed() or router.is_busy():
		return
	if event.is_action_pressed(&"confirm"):
		get_viewport().set_input_as_handled()
		if not router.open_party_setup():
			$Status.text = router.get_last_error()
	elif event.is_action_pressed(&"debug_open_assets"):
		get_viewport().set_input_as_handled()
		_open_asset_verification()

func _run_packaged_acceptance() -> void:
	var tree: SceneTree = get_tree()
	var probe: Script = load("res://dev/packaged_acceptance_smoke.gd")
	tree.set_script(probe)
	tree.call_deferred("_run")
