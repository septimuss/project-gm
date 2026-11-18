class_name BattleRolls
extends RefCounted

var consumed_rolls: int = 0
var _rng: RandomNumberGenerator
var _fixed: Array[int] = []
var _fixed_mode: bool = false

func _init(rng: RandomNumberGenerator = null) -> void:
	_rng = rng if rng != null else RandomNumberGenerator.new()

static func fixed(sequence: Array[int]) -> BattleRolls:
	var provider: BattleRolls = BattleRolls.new()
	provider._fixed_mode = true
	provider._fixed = sequence.duplicate()
	return provider

func next_critical() -> Dictionary:
	var value: int
	if _fixed_mode:
		if consumed_rolls >= _fixed.size():
			return {"ok": false, "error": "insufficient_critical_rolls"}
		value = _fixed[consumed_rolls]
		if value < 1 or value > 100:
			return {"ok": false, "error": "invalid_critical_roll"}
	else:
		value = _rng.randi_range(1, 100)
	consumed_rolls += 1
	return {"ok": true, "value": value}

func checkpoint() -> Dictionary:
	return {"consumed": consumed_rolls, "rngState": _rng.state}

func restore(saved: Dictionary) -> void:
	consumed_rolls = saved["consumed"]
	_rng.state = saved["rngState"]
