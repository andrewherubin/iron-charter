"""
Action protocol for Iron Charter (M2).
Actions are serializable commands {action_id, actor, type, payload}.
The engine validates actions and returns {events, error?} without mutating state until validated.
"""

enum ActionType {
	PAY_GENERIC,
	SPEND_PIPS,
	PROCESS_CARD,
	PLAY_UNIT,
	PLAY_LEADER,
	PLAY_INFRASTRUCTURE,
	PLAY_DIRECTIVE,
	SET_OPERATION,
	ACTIVATE_ABILITY,
	END_PHASE,
	START_COMBAT,
	DECLARE_ATTACKERS,
	ASSIGN_BLOCKER,
	RESOLVE_COMBAT,
	END_TURN
}


class Action:
	var action_id = 0
	var actor = -1  # player_id
	var type = ActionType.PAY_GENERIC
	var payload = {}

	func new(action_type, payload = {}, actor_id = -1):
		action_id = 0
		type = action_type
		payload = payload
		actor = actor_id


func validate_action(_game_state, action):
	var error = ""
	var events = []

	match action.type:
		ActionType.PAY_GENERIC:
			pass  # check resources in game state
		ActionType.SPEND_PIPS:
			pass
		ActionType.PROCESS_CARD:
			pass
		ActionType.PLAY_UNIT:
			pass
		ActionType.PLAY_LEADER:
			pass
		ActionType.PLAY_INFRASTRUCTURE:
			pass
		ActionType.PLAY_DIRECTIVE:
			pass
		ActionType.SET_OPERATION:
			pass
		ActionType.ACTIVATE_ABILITY:
			pass
		ActionType.END_PHASE:
			pass
		ActionType.START_COMBAT:
			pass
		ActionType.DECLARE_ATTACKERS:
			pass
		ActionType.ASSIGN_BLOCKER:
			pass
		ActionType.RESOLVE_COMBAT:
			pass
		ActionType.END_TURN:
			pass

	return {"error": error, "events": events}


func apply_action(_game_state, action):
	var result = {}

	match action.type:
		ActionType.PAY_GENERIC:
			result["event"] = "resources_spent"
		ActionType.SPEND_PIPS:
			result["event"] = "pips_spent"
		ActionType.PROCESS_CARD:
			result["event"] = "card_processed"
		ActionType.PLAY_UNIT:
			result["event"] = "unit_played"
		ActionType.PLAY_LEADER:
			result["event"] = "leader_deployed"
		ActionType.PLAY_INFRASTRUCTURE:
			result["event"] = "infrastructure_played"
		ActionType.PLAY_DIRECTIVE:
			result["event"] = "directive_played"
		ActionType.SET_OPERATION:
			result["event"] = "operation_set"
		ActionType.ACTIVATE_ABILITY:
			result["event"] = "ability_activated"
		ActionType.END_PHASE:
			result["event"] = "phase_ended"
		ActionType.START_COMBAT:
			result["event"] = "combat_started"
		ActionType.DECLARE_ATTACKERS:
			result["event"] = "attackers_declared"
		ActionType.ASSIGN_BLOCKER:
			result["event"] = "blocker_assigned"
		ActionType.RESOLVE_COMBAT:
			result["event"] = "combat_resolved"
		ActionType.END_TURN:
			result["event"] = "turn_ended"

	return result
