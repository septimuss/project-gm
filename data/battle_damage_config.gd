extends RefCounted

const DEFENSE_K: float = 100.0
const CRITICAL_MULTIPLIER: float = 1.5
const RESISTANCE_FACTORS: Dictionary[String, float] = {
	"weak": 1.5, "normal": 1.0, "resist": 0.5, "null": 0.0,
}
const TYPED_DAMAGE: Array[String] = ["physical", "fire", "water", "electric"]
const DAMAGE_TYPES: Array[String] = ["physical", "fire", "water", "electric", "fixed"]
