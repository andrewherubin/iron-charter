"""
Headless game state for Iron Charter.
Implements M2 core rules: players, teams, seats, turn order, zones, cards, resources, life, combat,
leaders, doctrines, operations, and elimination.
"""

enum PlayerState { ALIVE, ELIMINATED }
enum TeamType { NONE, TEAM_A, TEAM_B }
enum CardZone { DECK, HAND, BATTLEFIELD, PROCESSING_ZONE, OPERATION_ZONE, DISCARD, LEADER_ZONE }
enum CardType { LEADER, UNIT, INFRASTRUCTURE, DIRECTIVE, OPERATION }


class Player:
	var id = -1
	var name = ""
	var state = PlayerState.ALIVE
	var team = TeamType.NONE
	var seat_idx = 0  # 0-based turn order index among living players
	var resources = []  # Array[ResourceEntry]
	var life = 30
	var current_turn_idx = -1
	var turn_order_idx = -1  # Index in the living players list
	var is_first_player_of_match = false
	var deck_size = 40
	var hand_size = 5
	var battlefield_card_count = 0
	var operation_count = 0
	var can_process_this_turn = false

	class ResourceEntry:
		var capacity = 1
		var available = 1

	func new_player():
		return Player.new()


class CardInstance:
	var card_id = ""  # "ind_assembly_line" or numeric ID
	var zone = CardZone.DISCARD
	var type = CardType.UNIT
	var faction_ids = []  # Array[int] for dual-faction
	var power = 0
	var toughness = 1
	var cost_generic = 0
	var cost_pips = {}  # Dictionary faction_id -> int
	var rules_text = ""
	var abilities = []  # Array[Ability]
	var flavor_text = ""
	var tags = []  # Array[String]

	# Combat state
	var is_ready = false
	var is_committed = false
	var damage_marked_on_me = 0
	var was_processed_this_turn = false

	# Operation zone specific
	var trigger_condition = ""  # machine-readable
	var effect_payload = {}  # Dictionary
	var window_type = ""  # "when_attacked", "start_of_turn", etc.
	var is_optional_resolve = false

	func new_card_instance():
		return CardInstance.new()


# Global game state variables
var elimination_checked = false
var victory_or_draw_check_done = false
