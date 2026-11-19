extends RefCounted


static func dataset(baseline: Dictionary) -> Dictionary:
	var records: Dictionary = baseline.duplicate(true)
	records["battle_effects"].append({
		"id": "regeneration", "name": "Regeneration",
		"description": "Restores up to 8 HP each battle second for 4 seconds.",
		"category": "buff", "durationSeconds": 4, "stackPolicy": "refresh",
		"intervalHeal": {"seconds": 1, "amount": 8},
	})
	records["skills"].append_array([
		{"id": "S_901", "name": "Regenerate", "skillType": "battle", "target": "ally_one",
			"effectKind": "buff", "power": null, "appliedEffectId": "regeneration", "spCost": 3, "cooldownSeconds": 4},
		{"id": "S_902", "name": "Group Cleanse", "skillType": "battle", "target": "ally_all",
			"effectKind": "cleanse", "power": null, "spCost": 4, "cooldownSeconds": 4},
		{"id": "S_903", "name": "Cleanse", "skillType": "battle", "target": "ally_one",
			"effectKind": "cleanse", "power": null, "spCost": 3, "cooldownSeconds": 4},
	])
	return records
