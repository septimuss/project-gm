extends Control

const AssetCatalog = preload("res://dev/asset_catalog.gd")
const PAGE_NAMES: PackedStringArray = ["Field samples", "Battle reveal frames", "Battle and UI", "Font comparison"]

var page_index: int = 0
var resources: Dictionary[String, Resource] = {}

@onready var router: Node = get_node("/root/SceneRouter")

@onready var pages: Array[Control] = [$Pages/FieldSamples, $Pages/RevealFrames, $Pages/BattleSamples, $Pages/Fonts]
@onready var page_label: Label = $PageLabel
@onready var load_status: Label = $LoadStatus

func _ready() -> void:
	resources = AssetCatalog.load_all()
	var expected: int = AssetCatalog.IMAGE_PATHS.size() + AssetCatalog.FONT_PATHS.size()
	load_status.text = "Resources: %d / %d loaded" % [resources.size(), expected]
	_apply_resources($Pages)
	_show_page()

func _apply_resources(node: Node) -> void:
	if node.has_meta(&"asset_path"):
		var path: String = str(node.get_meta(&"asset_path"))
		if node is TextureRect:
			node.texture = resources.get(path) as Texture2D
		elif node is Label:
			var sample_font: Font = resources.get(path) as Font
			if sample_font != null:
				node.add_theme_font_override(&"font", sample_font)
	for child: Node in node.get_children():
		_apply_resources(child)

func _show_page() -> void:
	for index: int in range(pages.size()):
		pages[index].visible = index == page_index
	page_label.text = "Page %d / %d - %s" % [page_index + 1, pages.size(), PAGE_NAMES[page_index]]

func _unhandled_key_input(event: InputEvent) -> void:
	if router.is_busy() or event.is_echo() or not event.is_pressed():
		return
	if event.is_action_pressed(&"cancel"):
		get_viewport().set_input_as_handled()
		if not router.to_title():
			load_status.text = router.get_last_error()
	elif event.is_action_pressed(&"asset_preview_previous"):
		get_viewport().set_input_as_handled()
		page_index = posmod(page_index - 1, pages.size())
		_show_page()
	elif event.is_action_pressed(&"asset_preview_next"):
		get_viewport().set_input_as_handled()
		page_index = posmod(page_index + 1, pages.size())
		_show_page()
