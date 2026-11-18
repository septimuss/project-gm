extends Node2D
const PixelText = preload("res://scenes/battle/battle_pixel_text.gd")
const Layout = preload("res://scenes/battle/battle_layout.gd")
var sprite: Sprite2D
var hp_text: Node2D
var element_text: Node2D
var formation_text: Node2D
var actor_id: String
var actor_name: String
var slot_origin: Vector2
var timeline_position: float = 0.0
var ratio: float = 1.0
var active: bool = false
var defeated: bool = false
var selected: bool = false
var body_color: Color
var icons: Array[Sprite2D] = []
var visible_effects: Array[Dictionary] = []
var effect_ids: Array[String] = []
var border_color: Color = Color("#4f5f72")
var border_width: int = 1

func setup(actor: BattleActor, origin: Vector2, texture: Texture2D, glyphs: Array[AtlasTexture], font: Font) -> void:
	actor_id = actor.id
	actor_name = actor.name
	slot_origin = origin
	position = origin
	z_index = 100 + int(origin.y)
	body_color = Color("#2450a4") if actor.is_ally() else (Color("#7a2f7a") if actor.kind == "boss" else Color("#8a3f2b"))
	sprite = Sprite2D.new()
	sprite.name = "NativeBody"
	sprite.texture = texture
	sprite.position = Vector2(60, 96)
	sprite.centered = false
	sprite.offset = Vector2(-texture.get_width() / 2.0, -texture.get_height()) if texture != null else Vector2.ZERO
	sprite.flip_h = actor.is_ally()
	add_child(sprite)
	hp_text = PixelText.new()
	hp_text.name = "HP"
	hp_text.frames = glyphs
	hp_text.fallback_font = font
	hp_text.position = Vector2(60, 80)
	add_child(hp_text)
	element_text = PixelText.new()
	element_text.name = "ElementStacks"
	element_text.frames = glyphs
	element_text.fallback_font = font
	element_text.position = Vector2(60, 66)
	element_text.hide()
	add_child(element_text)
	formation_text = PixelText.new()
	formation_text.name = "FormationBonus"
	formation_text.frames = glyphs
	formation_text.fallback_font = font
	formation_text.position = Vector2(60, 106)
	formation_text.hide()
	add_child(formation_text)
	for index: int in range(5):
		var icon: Sprite2D = Sprite2D.new()
		icon.name = "Effect%d" % index
		icon.visible = false
		add_child(icon)
		icons.append(icon)

func refresh(actor: BattleActor, is_active: bool, is_selected: bool, indicators: Array[Dictionary], textures: Dictionary, formation: Dictionary = {}) -> void:
	active = is_active and actor.current_hp > 0
	selected = is_selected
	defeated = actor.current_hp <= 0
	modulate = Color(1, 1, 1, 0.45 if defeated else 1.0)
	ratio = clampf(actor.current_hp / float(actor.stats["maxHp"]), 0, 1) if actor.stats["maxHp"] > 0 else 0.0
	border_color = Color("#ffd15c") if active else Color("#4f5f72")
	border_color.a = 0.65 if defeated else 1.0
	border_width = 2 if active else 1
	hp_text.configure("%s/%s" % [Layout.number(maxf(0, actor.current_hp)), Layout.number(actor.stats["maxHp"])], "center")
	element_text.visible = actor.element_stacks > 0 and not defeated
	if element_text.visible:
		element_text.configure("%s X%d" % [actor.element, actor.element_stacks], "center", Color.WHITE, 1, true)
	formation_text.visible = not formation.is_empty() and not defeated
	if formation_text.visible:
		var label: String = "FORMATION"
		if formation.size() == 1:
			var stat: String = formation.keys()[0]
			var value: float = formation[stat]
			label = "FORM %s %s%s" % [stat, "+" if value >= 0.0 else "", Layout.number(value)]
		formation_text.configure(label, "center", Color("#b6f4bb"), 1, true)
	effect_ids.clear()
	for definition: Dictionary in indicators:
		effect_ids.append(str(definition["id"]))
	visible_effects = indicators.slice(0, 4) if indicators.size() > 5 else indicators.duplicate(true)
	if indicators.size() > 5:
		visible_effects.append({"id": "...", "category": "overflow"})
	set_meta("effect_ids", effect_ids.duplicate())
	var width: int = visible_effects.size() * 8 + maxi(0, visible_effects.size() - 1) * 2
	var start: int = int(round(-width / 2.0 + 4))
	for index: int in range(icons.size()):
		var icon: Sprite2D = icons[index]
		icon.visible = index < visible_effects.size()
		icon.texture = null
		if icon.visible:
			icon.position = Vector2(60 + start + index * 10, 100)
			icon.texture = textures.get(visible_effects[index].get("iconTextureKey", ""))
			icon.scale = Vector2(8, 8) / icon.texture.get_size() if icon.texture != null else Vector2.ONE
	queue_redraw()

func set_timeline_position(nodes: float) -> void:
	if timeline_position != nodes:
		timeline_position = nodes
		queue_redraw()

func _draw() -> void:
	if sprite.texture == null:
		draw_rect(Rect2(36, 40, 48, 56), body_color)
		draw_rect(Rect2(36, 40, 48, 56), Color(0.4, 0.9, 1, 1) if selected else Color(1, 1, 1, 0.35 if defeated else 0.45), false, 4 if selected else 2)
	draw_rect(Rect2(36, 87.5, 48, 5), Color("#1f2530"))
	draw_rect(Rect2(36, 87.5, 48 * ratio, 5), Color("#58c76f"))
	draw_rect(Rect2(36, 87.5, 48, 5), border_color, false, border_width)
	draw_rect(Rect2(36, 93, 48, 3), Color("#1f2530"))
	var progress: float = 48.0 * timeline_position / Layout.TimelineConfig.READY_POSITION
	draw_rect(Rect2(36, 93, progress, 3), Color("#ffd15c") if active else Color("#64d5ff"))
	draw_rect(Rect2(36 + clampf(progress - 1.0, 0.0, 46.0), 93, 2, 3), Color("#ecf9ff"))
	for index: int in range(visible_effects.size()):
		if icons[index].texture != null:
			continue
		var center: Vector2 = icons[index].position
		var definition: Dictionary = visible_effects[index]
		var category: String = definition["category"]
		var color: Color = Color("#3c8dff") if category == "buff" else (Color("#f08a35") if category == "debuff" else (Color("#7b8491") if category == "overflow" else Color("#9a5de8")))
		draw_rect(Rect2(center - Vector2(4, 4), Vector2(8, 8)), color)
		draw_rect(Rect2(center - Vector2(4, 4), Vector2(8, 8)), Color(1, 1, 1, 0.8), false, 1)
		match str(definition["id"]):
			"...":
				for x: int in [-2, 0, 2]:
					draw_rect(Rect2(center + Vector2(x - 0.5, -0.5), Vector2.ONE), Color.WHITE)
			"attack_up":
				draw_rect(Rect2(center + Vector2(-1, -1), Vector2(2, 4)), Color.WHITE)
				draw_rect(Rect2(center + Vector2(-3, -2), Vector2(2, 2)), Color.WHITE)
				draw_rect(Rect2(center + Vector2(1, -2), Vector2(2, 2)), Color.WHITE)
			"defense_down":
				draw_set_transform(center, -PI / 4)
				draw_rect(Rect2(-3, -1, 6, 2), Color.WHITE)
				draw_set_transform(Vector2.ZERO)
			_:
				draw_rect(Rect2(center + Vector2(-3, -2), Vector2(2, 2)), Color.WHITE)
				draw_rect(Rect2(center, Vector2(2, 2)), Color.WHITE)
