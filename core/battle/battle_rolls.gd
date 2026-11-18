class_name BattleRolls
extends RefCounted

var consumed_bundles: int = 0
var _rng: RandomNumberGenerator
var _fixed: Array[Dictionary] = []
var _fixed_mode: bool = false
var _index: int = 0

func _init(rng: RandomNumberGenerator = null) -> void:
	_rng = rng if rng != null else RandomNumberGenerator.new()

static func fixed(sequence: Array[Dictionary]) -> BattleRolls:
	var provider: BattleRolls = BattleRolls.new()
	provider._fixed_mode = true
	provider._fixed = sequence.duplicate(true)
	return provider

static func valid_bundle(bundle: Dictionary) -> bool:
	for key: String in ["hitRoll", "criticalRoll", "damageRoll"]:
		if typeof(bundle.get(key)) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(bundle[key])):
			return false
	return true

func next_bundle() -> Dictionary:
	var bundle: Dictionary
	if _fixed_mode:
		if _index >= _fixed.size():
			return {"ok": false, "error": "insufficient_rolls"}
		bundle = _fixed[_index].duplicate(true)
		if not valid_bundle(bundle):
			return {"ok": false, "error": "invalid_rolls"}
		_index += 1
	else:
		bundle = {"hitRoll": _rng.randi_range(1, 100), "criticalRoll": _rng.randi_range(1, 100), "damageRoll": _rng.randi_range(1, 100)}
	consumed_bundles += 1
	return {"ok": true, "rolls": bundle}

func checkpoint() -> Dictionary:
	return {"index": _index, "consumed": consumed_bundles, "rngState": _rng.state}

func restore(saved: Dictionary) -> void:
	_index = saved["index"]
	consumed_bundles = saved["consumed"]
	_rng.state = saved["rngState"]

