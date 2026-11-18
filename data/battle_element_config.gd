extends RefCounted

const MAX_STACKS: int = 4
const REACTIONS: Dictionary = {
	"fire": {"status": "ignite", "damage": 10.0, "seconds": 2.0},
	"water": {"status": "freeze", "damage": 10.0, "seconds": 1.0},
	"electric": {"status": "shock", "damage": 10.0, "seconds": 1.0},
}
