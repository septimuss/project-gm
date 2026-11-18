extends RefCounted

const STARTING_SP: int = 0
const MAX_SP: int = 30
const COOLDOWN_SECONDS: float = 4.0
const CLASS_SP: Dictionary[String, int] = {"defender": 1, "healer": 1, "supporter": 1}
const REWARD_TRIGGERS: Array[String] = ["on_use", "on_damage", "on_heal"]
