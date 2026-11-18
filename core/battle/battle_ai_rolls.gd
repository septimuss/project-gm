class_name BattleAiRolls
extends RefCounted
var consumed: int = 0
var _rng: RandomNumberGenerator
var _fixed_mode: bool = false
var _sequence: Array[float] = []
var _index: int = 0

func _init(rng: RandomNumberGenerator = null) -> void:
	_rng = rng if rng != null else RandomNumberGenerator.new()

static func fixed(sequence: Array[float]) -> BattleAiRolls:
	var provider: BattleAiRolls = BattleAiRolls.new()
	provider._fixed_mode = true
	provider._sequence = sequence.duplicate()
	return provider

static func unit_from_uint32(value: int) -> float:
	return float(value) / 4294967296.0

func next_unit() -> Dictionary:
	var value: float
	if _fixed_mode:
		if _index >= _sequence.size():
			return {"ok": false, "error": "insufficient_ai_rolls"}
		value = _sequence[_index]
	else:
		value = unit_from_uint32(_rng.randi())
	if not is_finite(value) or value < 0 or value >= 1:
		return {"ok": false, "error": "invalid_ai_roll"}
	_index += 1
	consumed += 1
	return {"ok": true, "value": value, "error": ""}
