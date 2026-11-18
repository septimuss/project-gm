extends RefCounted
const TimelineConfig = preload("res://data/battle_timeline_config.gd")
const ORDER = TimelineConfig.FORMATION_SLOT_IDS
const VIEWPORT: Vector2 = Vector2(640, 360)
const COMMANDS: Array[String] = ["Attack", "Battle Skill", "Wait"]

static func slot(ally: bool, slot_id: int) -> Vector2:
	if slot_id < 1 or slot_id > ORDER.size():
		return Vector2(-1000, -1000)
	var ordered: int = slot_id - 1
	return Vector2((400 if ally else 0) + (ordered % 2) * 120, int(ordered / 2.0) * 120)

static func can_place(x: float, width: float) -> bool:
	return x >= 6 and x + width <= 634

static func command(slot_origin: Vector2, ally: bool, height: float = COMMANDS.size() * 22 + 12) -> Rect2:
	var preferred: float = slot_origin.x - 108 if ally else slot_origin.x + 124
	var other: float = slot_origin.x + 124 if ally else slot_origin.x - 108
	return Rect2(clampf(preferred if can_place(preferred, 104) else other, 6, 530), clampf(slot_origin.y + 20, 6, 354 - height), 104, height)

static func skill(command_bounds: Rect2, ally: bool, height: float) -> Rect2:
	var preferred: float = command_bounds.position.x - 164 if ally else command_bounds.end.x + 4
	var other: float = command_bounds.end.x + 4 if ally else command_bounds.position.x - 164
	return Rect2(clampf(preferred if can_place(preferred, 160) else other, 6, 474), clampf(command_bounds.position.y, 6, 354 - height), 160, height)

static func number(value: float) -> String:
	return str(int(value)) if BattleActor.integral(value) else str(value)
