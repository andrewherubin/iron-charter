"""
Doctrine system for Iron Charter (P-08).
Implements persistent effect + activated ability once per turn.
"""


class DoctrineSystem:
	var doctrines = {}  # Dictionary player_id -> DoctrineState

	func select_doctrine(player_id, doctrine_card_id):
		pass

	func activate_doctrine(player_id):
		pass
