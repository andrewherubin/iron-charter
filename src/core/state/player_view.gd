"""
Player view projection for Iron Charter (I-10).
Same view serves AI and network clients; redacts hidden info.
"""


class PlayerView:
	var player_id = -1
	var visible_life = 30
	var visible_hand_size = 5
	var visible_battlefield_card_count = 0
	var visible_operation_count = 0
	var visible_resources = {}  # Dictionary faction -> {capacity, available}

	func hide_hidden_info():
		pass  # reveal hand size, life, etc. but not card identities
