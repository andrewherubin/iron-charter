class_name MatchConfig
extends RefCounted
## Match config validation (M2 minimal).


static func validate(config: Dictionary) -> Dictionary:
	var players: Array = config.get("players", [])
	var result := {"ok": true}
	if players.size() < 2 or players.size() > 6:
		result = {"ok": false, "error": "INVALID_PLAYER_COUNT"}
	else:
		var teams: Array = []
		var all_blank := true
		var all_set := true
		for i in range(players.size()):
			var pc: Dictionary = players[i]
			var pf := str(pc.get("primary_faction", "industry"))
			if pf == "":
				result = {"ok": false, "error": "MISSING_PRIMARY_FACTION"}
				break
			var team := str(pc.get("team", ""))
			if team == "":
				all_set = false
			else:
				all_blank = false
				if not teams.has(team):
					teams.append(team)
		if result.get("ok", false):
			var rules_mode := str(config.get("rules_mode", "legacy"))
			if rules_mode not in ["legacy", "reset"]:
				result = {"ok": false, "error": "INVALID_RULES_MODE"}
			elif config.has("starting_life") and int(config.get("starting_life", 0)) <= 0:
				result = {"ok": false, "error": "INVALID_STARTING_LIFE"}
			elif (
				config.has("opening_hand")
				and (int(config.get("opening_hand", 0)) < 0 or int(config.get("opening_hand", 0)) > 20)
			):
				result = {"ok": false, "error": "INVALID_OPENING_HAND"}
			elif (
				int(config.get("second_player_bonus_capacity_turns", 0)) < 0
				or int(config.get("second_player_bonus_capacity_turns", 0)) > 2
			):
				result = {"ok": false, "error": "INVALID_INITIATIVE_CONFIG"}
			elif (
				int(config.get("second_player_first_turn_extra_draw", 0)) < 0
				or int(config.get("second_player_first_turn_extra_draw", 0)) > 1
			):
				result = {"ok": false, "error": "INVALID_INITIATIVE_CONFIG"}
		if result.get("ok", false):
			if not all_blank and not all_set:
				result = {"ok": false, "error": "INVALID_TEAM_CONFIG"}
			elif all_set:
				if teams.size() != 2:
					result = {"ok": false, "error": "INVALID_TEAM_CONFIG"}
				else:
					var counts := {}
					for pc2 in players:
						var tm := str((pc2 as Dictionary).get("team", ""))
						counts[tm] = int(counts.get(tm, 0)) + 1
					var sizes: Array = counts.values()
					if sizes.size() != 2 or int(sizes[0]) != int(sizes[1]):
						result = {"ok": false, "error": "INVALID_TEAM_CONFIG"}
					else:
						# Alternating seats for 2-team play.
						for i in range(players.size()):
							var t0 := str((players[i] as Dictionary).get("team", ""))
							var t_prev := str(
								(players[(i - 1 + players.size()) % players.size()] as Dictionary).get("team", "")
							)
							if t0 == t_prev:
								result = {"ok": false, "error": "INVALID_TEAM_SEATING"}
								break
	return result
