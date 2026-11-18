extends RefCounted

const READY_POSITION: float = 100.0
const INITIAL_POSITION: float = 0.0
const DEFAULT_SPEED: float = 100.0
const MAX_SPEED: float = 200.0
const DEFAULT_SKILL_DELAY: float = 50.0
const WAIT_DELAY: float = 20.0
# Existing visual placement order, expressed as one-based row-major IDs.
const FORMATION_SLOT_IDS: Array[int] = [3, 4, 5, 6, 1, 2]
