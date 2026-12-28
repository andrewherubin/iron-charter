class_name GameEngine
extends RefCounted
## Validated action protocol for Iron Charter (M2); all mutations happen here; invalid actions do not mutate state.

const CardPlayActions = preload("res://src/core/card_play_actions.gd")
const CombatActions = preload("res://src/core/combat_actions.gd")
const EffectExecutor = preload("res://src/core/effect_executor.gd")
const EliminationScript = preload("res://src/core/elimination.gd")
const TurnFlowScript = preload("res://src/core/turn_flow.gd")
const TokenHelperScript = preload("res://src/core/token_helper.gd")

const ACTION_TYPES := {
	"START_MATCH": "start_match",
	"END_PHASE": "end_phase",
	"CONCEDE": "concede",
	"PROCESS_CARD": "process_card",
	"DEPLOY_UNIT": "deploy_unit",
	"DEPLOY_LEADER": "deploy_leader",
	"DEPLOY_INFRASTRUCTURE": "deploy_infrastructure",
	"PLAY_DIRECTIVE": "play_directive",
	"SET_OPERATION": "set_operation",
	"ACTIVATE_DOCTRINE": "activate_doctrine",
	"ACTIVATE_ABILITY": "activate_ability",
	"RESOLVE_OPERATION": "resolve_operation",
	"RESOLVE_TRIGGER": "resolve_trigger",
	"ORDER_TRIGGERS": "order_triggers",
	"ANSWER_DECISION": "answer_decision",
	"DECLINE_OPERATION": "decline_operation",
	"DECLARE_ATTACKERS": "declare_attackers",
	"ASSIGN_BLOCKERS": "assign_blockers",
	"SKIP_BLOCKS": "skip_blocks",
	"RESOLVE_COMBAT": "resolve_combat",
}

const STARTING_LIFE := 30
const OPENING_HAND_SIZE := 5
const ERROR_CODES := {
	"INVALID_ACTION": "INVALID_ACTION",
	"UNKNOWN_ACTION": "UNKNOWN_ACTION",
	"MATCH_ALREADY_STARTED": "MATCH_ALREADY_STARTED",
	"MATCH_NOT_STARTED": "MATCH_NOT_STARTED",
	"GAME_OVER": "GAME_OVER",
	"NOT_ACTIVE_PLAYER": "NOT_ACTIVE_PLAYER",
	"WRONG_PHASE": "WRONG_PHASE",
	"INVALID_SEAT": "INVALID_SEAT",
	"DUPLICATE_ACTION_ID": "DUPLICATE_ACTION_ID",
	"CARD_NOT_IN_HAND": "CARD_NOT_IN_HAND",
	"PROCESS_ALREADY_USED": "PROCESS_ALREADY_USED",
	"INVALID_PROCESS_CHOICE": "INVALID_PROCESS_CHOICE",
	"CARD_NOT_PROCESSABLE": "CARD_NOT_PROCESSABLE",
	"MISSING_PAYLOAD": "MISSING_PAYLOAD",
	"DECK_EMPTY": "DECK_EMPTY",
	"INSUFFICIENT_RESOURCES": "INSUFFICIENT_RESOURCES",
	"INVALID_PAYMENT": "INVALID_PAYMENT",
	"INVALID_COST": "INVALID_COST",
	"CANNOT_PAY_COST": "CANNOT_PAY_COST",
	"COST_CHOICE_REQUIRED": "COST_CHOICE_REQUIRED",
	"INVALID_ATTACKER_ORDER": "INVALID_ATTACKER_ORDER",
	"INVALID_TARGET": "INVALID_TARGET",
	"LEADER_ALREADY_DEPLOYED": "LEADER_ALREADY_DEPLOYED",
	"LEADER_NOT_AVAILABLE": "LEADER_NOT_AVAILABLE",
	"CARD_NOT_DEPLOYABLE": "CARD_NOT_DEPLOYABLE",
	"INVALID_ATTACKER": "INVALID_ATTACKER",
	"MUST_ATTACK_REQUIRED": "MUST_ATTACK_REQUIRED",
	"NOT_IN_COMBAT": "NOT_IN_COMBAT",
	"COMBAT_ALREADY_DECLARED": "COMBAT_ALREADY_DECLARED",
	"BLOCKS_NOT_RESOLVED": "BLOCKS_NOT_RESOLVED",
	"INVALID_BLOCKER": "INVALID_BLOCKER",
	"BLOCKS_ALREADY_SUBMITTED": "BLOCKS_ALREADY_SUBMITTED",
	"NOT_DEFENDING_PLAYER": "NOT_DEFENDING_PLAYER",
	"UNBLOCKABLE_ATTACKER": "UNBLOCKABLE_ATTACKER",
	"MUST_BE_BLOCKED_REQUIRED": "MUST_BE_BLOCKED_REQUIRED",
	"INVALID_COMBAT_STATE": "INVALID_COMBAT_STATE",
	"CARD_NOT_OPERATION": "CARD_NOT_OPERATION",
	"CARD_NOT_DIRECTIVE": "CARD_NOT_DIRECTIVE",
	"CARD_NOT_INFRASTRUCTURE": "CARD_NOT_INFRASTRUCTURE",
	"DOCTRINE_ALREADY_USED": "DOCTRINE_ALREADY_USED",
	"DOCTRINE_NOT_AVAILABLE": "DOCTRINE_NOT_AVAILABLE",
	"NO_PENDING_OPERATION": "NO_PENDING_OPERATION",
	"NOT_DECISION_CONTROLLER": "NOT_DECISION_CONTROLLER",
	"PENDING_DECISION": "PENDING_DECISION",
	"ABILITY_NOT_AVAILABLE": "ABILITY_NOT_AVAILABLE",
	"ABILITY_ALREADY_USED": "ABILITY_ALREADY_USED",
	"INVALID_ABILITY_TIMING": "INVALID_ABILITY_TIMING",
	"NO_PENDING_TRIGGER": "NO_PENDING_TRIGGER",
	"NO_PENDING_TRIGGER_ORDER": "NO_PENDING_TRIGGER_ORDER",
	"INVALID_TRIGGER_ORDER": "INVALID_TRIGGER_ORDER",
	"NO_PENDING_DECISION": "NO_PENDING_DECISION",
	"DECISION_STALE": "DECISION_STALE",
	"DECISION_ALREADY_ANSWERED": "DECISION_ALREADY_ANSWERED",
	"INVALID_DECISION_RESPONSE": "INVALID_DECISION_RESPONSE",
}

var state: GameState
var event_log: Array = []
var seen_action_ids: Dictionary = {}
var token_defs: Dictionary = {}
var definition_registry: Dictionary = {}
var _resolving_triggers := false


func _init(initial_state: GameState = null) -> void:
	state = initial_state if initial_state != null else GameState.new()


static func create_match(config: Dictionary) -> GameEngine:
	var validation: Dictionary = preload("res://src/core/match_config.gd").validate(config)
	var engine := GameEngine.new()
	if validation.get("ok", false):
		engine._setup_state(config)
	else:
		engine.state = GameState.new()
		engine.state.phase = GameState.Phase.GAME_OVER
		engine.state.game_over = true
		engine._append_event(
			engine.event_log, "match_setup_rejected", -1, {"error": str(validation.get("error", "INVALID_CONFIG"))}
		)
	return engine


func _setup_state(config: Dictionary) -> void:
	state = GameState.new()
	state.match_id = str(config.get("match_id", "match"))
	state.seed = int(config.get("seed", 0))
	state.content_hash = str(config.get("content_hash", ""))
	var raw_token_defs = config.get("token_defs", {})
	token_defs = (raw_token_defs as Dictionary).duplicate(true) if raw_token_defs is Dictionary else {}
	var raw_definition_registry = config.get("definition_registry", {})
	definition_registry = raw_definition_registry.duplicate(true) if raw_definition_registry is Dictionary else {}
	var rng := DeterministicRng.new(state.seed)
	state.phase = GameState.Phase.SETUP
	state.step = GameState.Step.NONE
	state.turn_number = 0
	state.next_action_id = 1
	state.next_instance_id = 1
	state.next_event_seq = 1
	state.players = []
	state.card_instances = {}
	state.pending_decision = {}
	state.decision_protocol = "canonical" if str(config.get("decision_protocol", "legacy")) == "canonical" else "legacy"
	state.pending_triggers = []
	state.deferred_combat = {}
	state.limits = {}
	state.game_over = false
	state.is_draw = false
	state.winner_seat = -1
	TurnFlowScript.configure_rules(state, config)

	var opening_hand := clampi(int(config.get("opening_hand", OPENING_HAND_SIZE)), 0, 20)
	var players_config: Array = config.get("players", [])
	for i in range(players_config.size()):
		var player_config: Dictionary = players_config[i]
		state.players.append(_build_player(i, player_config))

	var seats := state.get_living_seats_in_turn_order()
	if not seats.is_empty():
		if bool(config.get("random_first_player", false)):
			state.first_player_seat = int(seats[rng.next_int(0, seats.size() - 1)])
		else:
			var requested_first := int(config.get("first_player_seat", seats[0]))
			state.first_player_seat = requested_first if seats.has(requested_first) else seats[0]
		state.active_seat = state.first_player_seat
		state.priority_seat = state.first_player_seat
		TurnFlowScript.configure_initiative_seat(state)

	for player in state.players:
		_setup_player_cards(player, rng, opening_hand)
	_apply_persistent_doctrine_effects()
	StatEffects.recompute(self)

	state.rng_state = rng.get_state()
	event_log = []
	seen_action_ids = {}


func _build_player(seat: int, config: Dictionary) -> Dictionary:
	var primary_faction := str(config.get("primary_faction", "industry"))
	var secondary_raw: Variant = config.get("secondary_faction", null)
	var secondary_faction: String = "" if secondary_raw == null else str(secondary_raw)
	var default_life := STARTING_LIFE
	if state.rules_mode == "reset":
		default_life = int(state.format_rules.get("starting_life", 24))
	var resources: Dictionary = {}
	for resource_id in GameState.RESOURCE_IDS:
		resources[resource_id] = {"capacity": 0, "available": 0}
	if resources.has(primary_faction):
		resources[primary_faction] = {"capacity": 1, "available": 1}
	return {
		"seat": seat,
		"name": str(config.get("name", "Player %d" % (seat + 1))),
		"status": GameState.PlayerStatus.ALIVE,
		"team": str(config.get("team", "")),
		"primary_faction": primary_faction,
		"secondary_faction": secondary_faction,
		"life": int(config.get("life", default_life)),
		"shield": 0,
		"debt": 0,
		"counters": {},
		"statuses": {},
		"resources": resources,
		"zones":
		{
			"deck": [],
			"hand": [],
			"battlefield": [],
			"processing_zone": [],
			"operation_zone": [],
			"graveyard": [],
			"exile": [],
			"leader_zone": [],
		},
		"turn":
		{
			"has_processed": false,
			"doctrine_activated": false,
			"skips_next_draw": false,
		},
		"leader":
		{
			"instance_id": -1,
			"tax_generic": 0,
		},
		"doctrine":
		{
			"id": str(config.get("doctrine_id", "")),
			"config": config.get("doctrine_config", {}),
		},
		"deck_config": config.get("deck_config", []),
		"leader_config": config.get("leader_config", {}),
	}


func get_player_view(seat: int) -> Dictionary:
	var view := PlayerView.build(state, seat)
	if not view.is_empty():
		view["event_count"] = event_log.size()
	return view


func validate_action(action: Dictionary) -> Dictionary:
	var validation := _validate_action_internal(action)
	if validation.get("ok", false):
		return {"ok": true, "error": ""}
	return {"ok": false, "error": str(validation.get("error", ERROR_CODES.INVALID_ACTION))}


func submit_action(action: Dictionary) -> Dictionary:
	var validation := _validate_action_internal(action)
	if not validation.get("ok", false):
		return {
			"ok": false,
			"error": str(validation.get("error", ERROR_CODES.INVALID_ACTION)),
			"events": [],
		}

	var events: Array = []
	_apply_action_internal(action, events)
	return {"ok": true, "error": "", "events": events}


func _validate_action_internal(action: Dictionary) -> Dictionary:
	var result := {"ok": false, "error": ERROR_CODES.INVALID_ACTION}
	if not (action is Dictionary):
		result = {"ok": false, "error": ERROR_CODES.INVALID_ACTION}
	elif str(action.get("type", "")) == "":
		result = {"ok": false, "error": ERROR_CODES.INVALID_ACTION}
	else:
		var action_type := str(action.get("type", ""))
		var actor := int(action.get("actor", -1))
		var action_id := int(action.get("action_id", 0))
		if actor < 0 or actor >= state.players.size():
			result = {"ok": false, "error": ERROR_CODES.INVALID_SEAT}
		elif action_id <= 0:
			result = {"ok": false, "error": ERROR_CODES.INVALID_ACTION}
		elif seen_action_ids.has(str(action_id)):
			result = {"ok": false, "error": ERROR_CODES.DUPLICATE_ACTION_ID}
		elif action_id != state.next_action_id:
			# Keep deterministic ordering for M2.A.
			result = {"ok": false, "error": ERROR_CODES.INVALID_ACTION}
		elif not _is_action_allowed_while_pending(action_type):
			result = {"ok": false, "error": ERROR_CODES.PENDING_DECISION}
		else:
			match action_type:
				ACTION_TYPES.START_MATCH:
					result = _validate_start_match(actor)
				ACTION_TYPES.END_PHASE:
					result = _validate_end_phase(actor)
				ACTION_TYPES.CONCEDE:
					result = _validate_concede(actor)
				ACTION_TYPES.PROCESS_CARD:
					result = _validate_process_card(actor, action)
				ACTION_TYPES.DEPLOY_UNIT:
					result = CardPlayActions.validate_hand_card_play(
						self, actor, action, "unit", ERROR_CODES.CARD_NOT_DEPLOYABLE
					)
				ACTION_TYPES.DEPLOY_LEADER:
					result = _validate_deploy_leader(actor, action)
				ACTION_TYPES.DEPLOY_INFRASTRUCTURE:
					result = CardPlayActions.validate_hand_card_play(
						self, actor, action, "infrastructure", ERROR_CODES.CARD_NOT_INFRASTRUCTURE
					)
				ACTION_TYPES.PLAY_DIRECTIVE:
					result = _validate_play_directive(actor, action)
				ACTION_TYPES.SET_OPERATION:
					result = CardPlayActions.validate_hand_card_play(
						self, actor, action, "operation", ERROR_CODES.CARD_NOT_OPERATION
					)
				ACTION_TYPES.ACTIVATE_DOCTRINE:
					result = CardPlayActions.validate_activate_doctrine(self, actor, action)
				ACTION_TYPES.ACTIVATE_ABILITY:
					result = CardPlayActions.validate_activate_ability(self, actor, action)
				ACTION_TYPES.RESOLVE_OPERATION:
					result = CardPlayActions.validate_resolve_operation(self, actor, action)
				ACTION_TYPES.RESOLVE_TRIGGER:
					result = CardPlayActions.validate_resolve_trigger(self, actor, action)
				ACTION_TYPES.ORDER_TRIGGERS:
					result = TriggerSystem.validate_trigger_order(self, actor, action)
				ACTION_TYPES.ANSWER_DECISION:
					result = DecisionManager.validate_answer(self, actor, action)
				ACTION_TYPES.DECLINE_OPERATION:
					result = CardPlayActions.validate_decline_operation(self, actor, action)
				ACTION_TYPES.DECLARE_ATTACKERS:
					result = CombatActions.validate_declare_attackers(self, actor, action)
				ACTION_TYPES.ASSIGN_BLOCKERS:
					result = CombatActions.validate_assign_blockers(self, actor, action)
				ACTION_TYPES.SKIP_BLOCKS:
					result = CombatActions.validate_skip_blocks(self, actor)
				ACTION_TYPES.RESOLVE_COMBAT:
					result = CombatActions.validate_resolve_combat(self, actor, action)
				_:
					result = {"ok": false, "error": ERROR_CODES.UNKNOWN_ACTION}
	return result


func _apply_action_internal(action: Dictionary, events: Array) -> void:
	var action_type := str(action.get("type", ""))
	var actor := int(action.get("actor", -1))
	var action_id := int(action.get("action_id", 0))
	seen_action_ids[str(action_id)] = true
	state.next_action_id = maxi(state.next_action_id, action_id + 1)
	_append_event(events, "action_accepted", actor, {"action_id": action_id, "type": action_type})

	match action_type:
		ACTION_TYPES.START_MATCH:
			_apply_start_match(actor, events)
		ACTION_TYPES.END_PHASE:
			_apply_end_phase(actor, events)
		ACTION_TYPES.CONCEDE:
			_apply_concede(actor, events)
		ACTION_TYPES.PROCESS_CARD:
			_apply_process_card(actor, action, events)
		ACTION_TYPES.DEPLOY_UNIT:
			_apply_deploy_unit(actor, action, events)
		ACTION_TYPES.DEPLOY_LEADER:
			_apply_deploy_leader(actor, action, events)
		ACTION_TYPES.DEPLOY_INFRASTRUCTURE:
			CardPlayActions.apply_play_from_hand(
				self, actor, action, "battlefield", true, "infrastructure_deployed", events, false
			)
		ACTION_TYPES.PLAY_DIRECTIVE:
			CardPlayActions.apply_directive(self, actor, action, events)
		ACTION_TYPES.SET_OPERATION:
			CardPlayActions.apply_play_from_hand(
				self, actor, action, "operation_zone", false, "operation_set", events, false
			)
		ACTION_TYPES.ACTIVATE_DOCTRINE:
			CardPlayActions.apply_activate_doctrine(self, actor, action, events)
		ACTION_TYPES.ACTIVATE_ABILITY:
			CardPlayActions.apply_activate_ability(self, actor, action, events)
		ACTION_TYPES.RESOLVE_OPERATION:
			CardPlayActions.apply_resolve_operation(self, actor, action, events)
		ACTION_TYPES.RESOLVE_TRIGGER:
			CardPlayActions.apply_resolve_trigger(self, actor, action, events)
		ACTION_TYPES.ORDER_TRIGGERS:
			TriggerSystem.apply_trigger_order(self, actor, action, events)
		ACTION_TYPES.ANSWER_DECISION:
			DecisionManager.apply_answer(self, actor, action, events)
		ACTION_TYPES.DECLINE_OPERATION:
			CardPlayActions.apply_decline_operation(self, actor, action, events)
		ACTION_TYPES.DECLARE_ATTACKERS:
			CombatActions.apply_declare_attackers(self, actor, action, events)
		ACTION_TYPES.ASSIGN_BLOCKERS:
			CombatActions.apply_assign_blockers(self, actor, action, events)
		ACTION_TYPES.SKIP_BLOCKS:
			CombatActions.apply_skip_blocks(self, actor, events)
		ACTION_TYPES.RESOLVE_COMBAT:
			CombatActions.apply_resolve_combat(self, actor, action, events)
	# Resolve any automatically queued triggers before checking turn advancement.
	if state.can_resolve_pending_triggers():
		_resolve_pending_triggers(events)
	# A resumable decision (e.g. optional attack trigger Warrant) can finish
	# while a combat window is parked in deferred_combat; resume when clear.
	if not state.deferred_combat.is_empty():
		TriggerSystem.promote_deferred_combat(self, events)
	# If active player was eliminated during action resolution, advance turn (P-10/§1.5).
	if not state.game_over and state.phase != GameState.Phase.SETUP and state.phase != GameState.Phase.GAME_OVER:
		var active := state.get_player(state.active_seat)
		if (
			not active.is_empty()
			and (int(active.get("status", GameState.PlayerStatus.ALIVE)) != GameState.PlayerStatus.ALIVE)
		):
			_advance_to_next_turn(events)


func _is_action_allowed_while_pending(action_type: String) -> bool:
	if not state.pending_decisions.is_empty():
		return action_type in [ACTION_TYPES.ANSWER_DECISION, ACTION_TYPES.CONCEDE]
	var ptype := str(state.pending_decision.get("type", ""))
	if ptype == "":
		return true
	if action_type == ACTION_TYPES.CONCEDE:
		return true
	var allowed := false
	match ptype:
		"operation_trigger":
			allowed = action_type in [ACTION_TYPES.RESOLVE_OPERATION, ACTION_TYPES.DECLINE_OPERATION]
		"ability_trigger":
			allowed = action_type == ACTION_TYPES.RESOLVE_TRIGGER
		"trigger_order":
			allowed = action_type == ACTION_TYPES.ORDER_TRIGGERS
		"combat":
			allowed = (
				action_type
				in [
					ACTION_TYPES.ASSIGN_BLOCKERS,
					ACTION_TYPES.SKIP_BLOCKS,
					ACTION_TYPES.RESOLVE_COMBAT,
					ACTION_TYPES.DECLARE_ATTACKERS,
				]
			)
		_:
			allowed = false
	return allowed


func _validate_start_match(_actor: int) -> Dictionary:
	if state.phase != GameState.Phase.SETUP or state.turn_number > 0 or event_log.size() > 0:
		return _err(ERROR_CODES.MATCH_ALREADY_STARTED)
	if state.players.size() < 2:
		return _err(ERROR_CODES.INVALID_ACTION)
	return {"ok": true}


func _apply_start_match(_actor: int, events: Array) -> void:
	state.turn_number = 1
	state.phase = GameState.Phase.START
	state.step = GameState.Step.NONE
	state.active_seat = state.first_player_seat
	state.priority_seat = state.active_seat
	for player in state.players:
		var extra_draw_pending := bool(player.get("turn", {}).get("initiative_extra_draw_pending", false))
		player["turn"] = {
			"has_processed": false,
			"doctrine_activated": false,
			"skips_next_draw": int(player.get("seat", -1)) == state.first_player_seat,
		}
		if extra_draw_pending:
			player["turn"]["initiative_extra_draw_pending"] = true
	_append_event(
		events,
		"match_started",
		state.active_seat,
		{
			"turn_number": state.turn_number,
			"active_seat": state.active_seat,
			"first_player_seat": state.first_player_seat,
		}
	)
	_begin_start_phase(state.active_seat, events)


func _validate_end_phase(actor: int) -> Dictionary:
	if state.game_over:
		return _err(ERROR_CODES.GAME_OVER)
	if state.phase == GameState.Phase.SETUP:
		return _err(ERROR_CODES.MATCH_NOT_STARTED)
	if actor != state.active_seat:
		return _err(ERROR_CODES.NOT_ACTIVE_PLAYER)
	if (
		state.phase == GameState.Phase.COMBAT
		and state.pending_decision.is_empty()
		and state.pending_decisions.is_empty()
		and state.deferred_combat.is_empty()
		and CombatActions.has_forced_attackers(state, actor)
	):
		return _err(ERROR_CODES.MUST_ATTACK_REQUIRED)
	return {"ok": true}


func _apply_end_phase(actor: int, events: Array) -> void:
	var from_phase := state.phase
	if state.phase == GameState.Phase.END:
		EventEmitters.emit_phase_ended(self, events, actor, "end", state.turn_number)
		_advance_to_next_turn(events)
		return
	match state.phase:
		GameState.Phase.START:
			state.phase = GameState.Phase.DRAW
		GameState.Phase.DRAW:
			state.phase = GameState.Phase.DEVELOPMENT
		GameState.Phase.DEVELOPMENT:
			state.phase = GameState.Phase.COMBAT
		GameState.Phase.COMBAT:
			state.phase = GameState.Phase.POST_COMBAT_DEVELOPMENT
		GameState.Phase.POST_COMBAT_DEVELOPMENT:
			state.phase = GameState.Phase.END
		_:
			pass
	if state.phase != from_phase:
		var from_phase_name := EventContext.phase_name(int(from_phase))
		var to_phase_name := EventContext.phase_name(int(state.phase))
		EventEmitters.emit_phase_ended(self, events, actor, from_phase_name, state.turn_number)
		EventEmitters.emit_phase_started(self, events, actor, to_phase_name, state.turn_number)
	state.step = GameState.Step.NONE
	state.priority_seat = state.active_seat
	_append_event(
		events,
		"phase_changed",
		actor,
		{
			"from_phase": from_phase,
			"to_phase": state.phase,
			"turn_number": state.turn_number,
			"active_seat": state.active_seat,
		}
	)

	if state.phase == GameState.Phase.DRAW:
		_begin_draw_phase(state.active_seat, events)
	if state.phase == GameState.Phase.END:
		if state.rules_mode == "reset":
			# Reset End pipeline E1-E5: expire until-end modifiers (E2), remove
			# temporary initiative bonus (E3), clear damage (E4), emit turn_ended (E5).
			_clear_until_end_of_turn_effects()
			TurnFlowScript.remove_initiative_bonus(self, state.active_seat, events)
			_clear_end_of_turn_damage()
			EventEmitters.emit_turn_ended(self, events, state.active_seat, state.turn_number, true)
		else:
			EventEmitters.emit_turn_ended(self, events, state.active_seat, state.turn_number, true)
			_clear_end_of_turn_damage()


func _advance_to_next_turn(events: Array) -> void:
	TurnFlowScript.advance_to_next_turn(self, events)


func _validate_concede(actor: int) -> Dictionary:
	if state.game_over:
		return _err(ERROR_CODES.GAME_OVER)
	if state.phase == GameState.Phase.SETUP:
		return _err(ERROR_CODES.MATCH_NOT_STARTED)
	if not state.is_player_alive(actor):
		return _err(ERROR_CODES.INVALID_SEAT)
	return {"ok": true}


func _apply_concede(actor: int, events: Array) -> void:
	_eliminate_player(actor, "", events)
	_append_event(events, "player_conceded", actor, {"seat": actor})
	_check_victory(events)
	if not state.game_over and actor == state.active_seat:
		_advance_to_next_turn(events)


func _eliminate_player(seat: int, reason: String = "", events: Array = []) -> void:
	EliminationScript.eliminate_player(self, seat, reason, events)


func _check_victory(events: Array) -> void:
	TurnFlowScript.check_victory(self, events)


func _append_event(events: Array, event_type: String, actor: int, payload: Dictionary) -> Dictionary:
	var event := {
		"seq": state.next_event_seq,
		"type": event_type,
		"actor": actor,
		"turn_number": state.turn_number,
		"phase": state.phase,
		"payload": EventContext.canonicalize_event_value(payload),
	}
	state.next_event_seq += 1
	events.append(event)
	event_log.append(event)
	return event


func _err(code: String) -> Dictionary:
	return {"ok": false, "error": code}


func _setup_player_cards(player: Dictionary, rng: DeterministicRng, opening_hand: int = OPENING_HAND_SIZE) -> void:
	var seat := int(player.get("seat", -1))
	var primary := str(player.get("primary_faction", ""))
	var leader_config: Dictionary = player.get("leader_config", {})
	if leader_config.is_empty():
		leader_config = {
			"card_id": str(player.get("leader", {}).get("id", "leader_%s" % primary)),
			"kind": "leader",
			"factions": [primary],
			"name": str(player.get("leader", {}).get("id", "Leader")),
		}
	var leader_id := _create_card_instance(seat, leader_config, "leader_zone")
	player["zones"]["leader_zone"].append(leader_id)
	player["leader"]["instance_id"] = leader_id

	var deck_configs: Array = player.get("deck_config", [])
	var deck_ids: Array = []
	for card_config in deck_configs:
		if card_config is Dictionary:
			deck_ids.append(_create_card_instance(seat, card_config, "deck"))
	player["zones"]["deck"] = deck_ids
	if not player["zones"]["deck"].is_empty():
		rng.shuffle(player["zones"]["deck"])

	for _i in range(maxi(0, opening_hand)):
		if player["zones"]["deck"].is_empty():
			break
		_draw_one_card(player)


func create_token_instance(seat: int, token_id: String) -> int:
	return TokenHelperScript.create_token(self, seat, token_id)


func _create_card_instance(seat: int, config: Dictionary, zone: String) -> int:
	var resolved_config := config
	if not config.has("kind") and not config.has("abilities") and not config.has("effects") and config.has("card_id"):
		var ref_id := str(config.get("card_id", ""))
		var referenced = definition_registry.get(ref_id, null)
		if referenced is Dictionary:
			resolved_config = referenced
	var instance_id := state.next_instance_id
	state.next_instance_id += 1
	var factions: Array = []
	for faction in resolved_config.get("factions", []):
		factions.append(str(faction))
	var raw_cost: Variant = resolved_config.get("cost", {})
	if resolved_config.get("cost_components", null) is Array:
		raw_cost = resolved_config.get("cost_components")
	var cost_fields := CostManager.runtime_cost_fields(raw_cost)
	var cost_shorthand: Dictionary = cost_fields.get("cost", {"generic": 0, "pips": {}})
	var pips: Dictionary = cost_shorthand.get("pips", {})
	var base_power := int(resolved_config.get("power", 0))
	var base_toughness := int(resolved_config.get("toughness", 0))
	var abilities_raw: Variant = resolved_config.get("abilities", [])
	var abilities: Array = []
	if abilities_raw is Array:
		abilities = abilities_raw.duplicate(true)
	var card := {
		"instance_id": instance_id,
		"card_id": str(resolved_config.get("card_id", "card_%d" % instance_id)),
		"name": str(resolved_config.get("name", resolved_config.get("card_id", "Card %d" % instance_id))),
		"kind": str(resolved_config.get("kind", "unit")),
		"factions": factions,
		"cost": {"generic": int(cost_shorthand.get("generic", 0)), "pips": pips},
		"power": base_power,
		"toughness": base_toughness,
		"base_power": base_power,
		"base_toughness": base_toughness,
		"abilities": abilities,
		"abilities_used": {},
		"effects": ContentRuntime._effects(resolved_config.get("effects", [])),
		"trigger": str(resolved_config.get("trigger", "")),
		"may": bool(resolved_config.get("may", false)),
		"owner_seat": seat,
		"controller_seat": seat,
		"zone": zone,
		"face_up": zone != "deck" and zone != "hand" and zone != "operation_zone",
		"ready": false,
		"committed": false,
		"summoning_sick": false,
		"damage": 0,
		"processed_faction": "",
		"counters": {},
		"statuses": {},
	}
	if resolved_config.has("condition"):
		var raw_condition = resolved_config.get("condition", "")
		card["condition"] = "" if raw_condition == null else str(raw_condition)
	if cost_fields.has("cost_components"):
		card["cost_components"] = (cost_fields.get("cost_components", []) as Array).duplicate(true)
	var raw_flags = resolved_config.get("capability_flags", null)
	if raw_flags is Array and not (raw_flags as Array).is_empty():
		card["capability_flags"] = (raw_flags as Array).duplicate()
	CombatModifiers.apply_card_combat_fields(card, resolved_config)
	state.card_instances[str(instance_id)] = card
	return instance_id


func _draw_one_card(player: Dictionary) -> Dictionary:
	if player["zones"]["deck"].is_empty():
		return {"ok": false, "error": ERROR_CODES.DECK_EMPTY}
	var instance_id := int(player["zones"]["deck"].pop_front())
	player["zones"]["hand"].append(instance_id)
	var card: Dictionary = state.card_instances.get(str(instance_id), {})
	if not card.is_empty():
		card["zone"] = "hand"
		card["face_up"] = false
	return {"ok": true, "instance_id": instance_id}


func _remove_from_zone(player: Dictionary, zone_name: String, instance_id: int, events: Array = []) -> bool:
	return ZoneRules.remove_from_zone(self, player, zone_name, instance_id, events)


func _add_to_zone(player: Dictionary, zone_name: String, instance_id: int) -> void:
	ZoneMover.add_to_zone(self, player, zone_name, instance_id)


func _validate_process_card(actor: int, action: Dictionary) -> Dictionary:
	var result := _validate_active_development(actor)
	if result.get("ok", false):
		var player := state.get_player(actor)
		var payload: Dictionary = action.get("payload", {})
		var instance_id := int(payload.get("instance_id", -1))
		var card: Dictionary = state.card_instances.get(str(instance_id), {})
		var factions: Array = card.get("factions", [])
		var chosen := str(payload.get("resource_faction", ""))
		if not LimitsLedger.shared_available(self, actor, LimitsLedger.SHARED_PROCESSING):
			result = _err(ERROR_CODES.PROCESS_ALREADY_USED)
		elif instance_id < 0:
			result = _err(ERROR_CODES.MISSING_PAYLOAD)
		elif not player.get("zones", {}).get("hand", []).has(instance_id):
			result = _err(ERROR_CODES.CARD_NOT_IN_HAND)
		elif card.is_empty():
			result = _err(ERROR_CODES.CARD_NOT_IN_HAND)
		elif str(card.get("kind", "")) != "unit":
			result = _err(ERROR_CODES.CARD_NOT_PROCESSABLE)
		elif bool(card.get("is_token", false)):
			result = _err(ERROR_CODES.CARD_NOT_PROCESSABLE)
		elif factions.size() == 1:
			if chosen != "" and chosen != str(factions[0]):
				result = _err(ERROR_CODES.INVALID_PROCESS_CHOICE)
		elif factions.size() == 2:
			if chosen == "" or not factions.has(chosen):
				result = _err(ERROR_CODES.INVALID_PROCESS_CHOICE)
		else:
			result = _err(ERROR_CODES.INVALID_PROCESS_CHOICE)
	return result


func _validate_active_development(actor: int) -> Dictionary:
	if state.game_over:
		return _err(ERROR_CODES.GAME_OVER)
	if state.phase == GameState.Phase.SETUP:
		return _err(ERROR_CODES.MATCH_NOT_STARTED)
	if actor != state.active_seat:
		return _err(ERROR_CODES.NOT_ACTIVE_PLAYER)
	if not GameState._is_development_phase(state.phase):
		return _err(ERROR_CODES.WRONG_PHASE)
	return {"ok": true}


func _apply_process_card(actor: int, action: Dictionary, events: Array) -> void:
	var payload: Dictionary = action.get("payload", {})
	var instance_id := int(payload.get("instance_id", -1))
	var card: Dictionary = state.card_instances[str(instance_id)]
	var factions: Array = card.get("factions", [])
	var chosen := str(payload.get("resource_faction", ""))
	if factions.size() == 1:
		chosen = str(factions[0])

	var process_options := {
		"events": events,
		"actor_seat": actor,
		"reason": "process",
		"processed_faction": chosen,
		"emit_capacity_event": true,
	}
	var move_result := ZoneMover.move_card(self, instance_id, "processing_zone", process_options)
	if not bool(move_result.get("ok", false)):
		card["processed_faction"] = chosen
	LimitsLedger.mark_shared_used(self, actor, LimitsLedger.SHARED_PROCESSING)
	var processed_card_id := str(card.get("card_id", ""))
	EventEmitters.emit_unit_processed(self, events, actor, instance_id, processed_card_id, chosen)


func _begin_start_phase(seat: int, events: Array) -> void:
	TurnFlowScript.begin_start_phase(self, seat, events)


func _refresh_resources(player: Dictionary) -> void:
	TurnFlowScript.refresh_resources(player)


func _ready_battlefield_cards(player: Dictionary) -> void:
	TurnFlowScript.ready_battlefield_cards(self, player)


func _clear_end_of_turn_damage() -> void:
	TurnFlowScript.clear_end_of_turn_damage(self)


func _clear_until_end_of_turn_effects() -> void:
	TurnFlowScript.clear_until_end_of_turn_effects(self)
	StatEffects.recompute(self)


func _clear_while_source_temporary_effects(source_instance_id: int) -> void:
	TurnFlowScript.clear_while_source_temporary_effects(self, source_instance_id)


func _resolve_triggered_operations(seat: int, trigger_event: String, events: Array, _fresh_scan: bool = true) -> void:
	_trigger_event(trigger_event, [seat], {}, events)


func _apply_persistent_doctrine_effects() -> void:
	Checkpoint.apply_persistent_doctrine_effects(self)


func _trigger_event(trigger_name: String, seats: Array, context: Dictionary, events: Array) -> void:
	TriggerSystem.trigger_event(self, trigger_name, seats, context, events)


func _queue_trigger_events(entries: Array) -> void:
	TriggerSystem.queue_events(self, entries)


func _apnap_order(seats: Array) -> Array:
	return TriggerSystem.apnap_order(self, seats)


func _resolve_pending_triggers(events: Array) -> void:
	TriggerSystem.resolve_pending(self, events)


func _resolve_trigger_entry(entry: Dictionary, targets: Array, events: Array) -> bool:
	return TriggerSystem.resolve_entry(self, entry, targets, events)


func _run_checkpoint(events: Array) -> void:
	Checkpoint.run(self, events)


func _destroy_nonleader(player: Dictionary, instance_id: int, events: Array, source: String = "effect") -> bool:
	return Checkpoint.destroy_nonleader(self, player, instance_id, events, source)


func _rng_next_int(min_value: int, max_value: int) -> int:
	return Checkpoint.next_random_int(self, min_value, max_value)


func _destroy_or_sacrifice_leader(seat: int, iid: int, events: Array, reason: String, src: String = "effect") -> void:
	TurnFlowScript.destroy_or_sacrifice_leader(self, seat, iid, events, reason, src)


func _begin_draw_phase(seat: int, events: Array) -> void:
	TurnFlowScript.begin_draw_phase(self, seat, events)


func _draw_card_for_turn(player: Dictionary, events: Array) -> void:
	TurnFlowScript.draw_card_for_turn(self, player, events)


func _card_cost(card: Dictionary) -> Dictionary:
	var cost: Dictionary = card.get("cost", {})
	var pips: Dictionary = {}
	for key in cost.get("pips", {}).keys():
		pips[str(key)] = int(cost["pips"][key])
	return {"generic": int(cost.get("generic", 0)), "pips": pips}


func _card_cost_raw(card: Dictionary) -> Variant:
	return CostManager.card_cost_raw(card)


func _ability_cost_raw(ability: Dictionary) -> Variant:
	return CostManager.ability_cost_raw(ability)


func _leader_cost_raw(player: Dictionary, card: Dictionary) -> Variant:
	var raw: Variant = _card_cost_raw(card)
	var leader: Dictionary = player.get("leader", {})
	var tax := int(leader.get("tax_generic", 0))
	return CostManager.with_generic_added(raw, tax)


func _leader_cost(player: Dictionary, card: Dictionary) -> Dictionary:
	var cost := _card_cost(card)
	var leader: Dictionary = player.get("leader", {})
	cost["generic"] = int(cost.get("generic", 0)) + int(leader.get("tax_generic", 0))
	return cost


func _validate_payment(player: Dictionary, cost: Dictionary, payment: Dictionary) -> Dictionary:
	# Payment keys are resource ids; generic pays only the generic portion, never colored pips.
	return CostManager.validate_resources(player, cost, payment)


func _apply_payment(player: Dictionary, payment: Dictionary) -> void:
	CostManager.apply_resources(player, payment)


func _apply_deploy_unit(actor: int, action: Dictionary, events: Array) -> void:
	var payload: Dictionary = action.get("payload", {})
	var instance_id := int(payload.get("instance_id", -1))
	var card: Dictionary = state.card_instances[str(instance_id)]
	var payment: Variant = payload.get("payment", {})
	var pay_result := CostManager.pay(
		self, actor, _card_cost_raw(card), payment, events, {"source_instance_id": instance_id, "reason": "deploy_unit"}
	)
	if not bool(pay_result.get("ok", false)):
		return
	var deploy_options := {"events": events, "actor_seat": actor, "reason": "deploy_from_hand"}
	ZoneMover.move_card(self, instance_id, "battlefield", deploy_options)
	var card_id := str(card.get("card_id", ""))
	EventEmitters.emit_unit_deployed(self, events, actor, instance_id, card_id, payment)
	_resolve_pending_triggers(events)


func _validate_deploy_leader(actor: int, action: Dictionary) -> Dictionary:
	var result := _validate_active_development(actor)
	if not result.get("ok", false):
		return result
	var player := state.get_player(actor)
	var leader: Dictionary = player.get("leader", {})
	var instance_id := int(leader.get("instance_id", -1))
	if instance_id < 0 or str(state.card_instances.get(str(instance_id), {}).get("zone", "")) == "exile":
		return _err(ERROR_CODES.LEADER_NOT_AVAILABLE)
	if not player.get("zones", {}).get("leader_zone", []).has(instance_id):
		return _err(ERROR_CODES.LEADER_ALREADY_DEPLOYED)
	var card: Dictionary = state.card_instances.get(str(instance_id), {})
	if card.is_empty():
		return _err(ERROR_CODES.LEADER_NOT_AVAILABLE)
	# Redeployment tax (+2 generic per prior death) is part of the raw cost.
	var payload: Dictionary = action.get("payload", {})
	return CostManager.validate(
		self,
		actor,
		_leader_cost_raw(player, card),
		payload.get("payment", {}),
		{"source_instance_id": instance_id, "reason": "leader_deploy"}
	)


func _apply_deploy_leader(actor: int, action: Dictionary, events: Array) -> void:
	var player := state.get_player(actor)
	var leader: Dictionary = player.get("leader", {})
	var instance_id := int(leader.get("instance_id", -1))
	var card: Dictionary = state.card_instances[str(instance_id)]
	var payload: Dictionary = action.get("payload", {})
	var payment: Variant = payload.get("payment", {})
	var pay_result := CostManager.pay(
		self,
		actor,
		_leader_cost_raw(player, card),
		payment,
		events,
		{"source_instance_id": instance_id, "reason": "leader_deploy"}
	)
	if not bool(pay_result.get("ok", false)):
		return
	var deploy_options := {"events": events, "actor_seat": actor, "reason": "leader_deploy"}
	ZoneMover.move_card(self, instance_id, "battlefield", deploy_options)
	var card_id := str(card.get("card_id", ""))
	var tax_generic := int(leader.get("tax_generic", 0))
	EventEmitters.emit_leader_deployed(self, events, actor, instance_id, card_id, payment, tax_generic)
	_resolve_pending_triggers(events)


func _validate_play_directive(actor: int, action: Dictionary) -> Dictionary:
	var result := CardPlayActions.validate_hand_card_play(
		self, actor, action, "directive", ERROR_CODES.CARD_NOT_DIRECTIVE
	)
	if not result.get("ok", false):
		return result
	var payload: Dictionary = action.get("payload", {})
	var instance_id := int(payload.get("instance_id", -1))
	var card: Dictionary = state.card_instances.get(str(instance_id), {})
	var fx: Array = card.get("effects", [])
	if fx.is_empty():
		return result
	return EffectExecutor.validate_effect_targets(self, actor, fx, payload.get("targets", []))


func serialize() -> Dictionary:
	return {
		"state": state.to_dict(),
		"event_log": EventContext.canonicalize_event_value(event_log),
		"seen_action_ids": GameState.canonicalize(seen_action_ids),
		"token_defs": GameState.canonicalize(token_defs),
		"content_hash": state.content_hash,
	}


static func deserialize(data: Dictionary) -> GameEngine:
	var engine := GameEngine.new(GameState.from_dict(data.get("state", {})))
	engine.event_log = GameState._deep_copy_variant(data.get("event_log", []))
	engine.seen_action_ids = GameState._deep_copy_variant(data.get("seen_action_ids", {}))
	var raw_token_defs = data.get("token_defs", {})
	engine.token_defs = GameState._deep_copy_variant(raw_token_defs) if raw_token_defs is Dictionary else {}
	engine.state.content_hash = str(data.get("content_hash", engine.state.content_hash))
	return engine
