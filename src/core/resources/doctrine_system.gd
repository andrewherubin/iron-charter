"""
Doctrine system for Iron Charter (P-08).
Implements persistent effect + activated ability once per turn.
"""


class DoctrineSystem:
	var doctrines = {}  # Dictionary player_id -> DoctrineState

	func select_doctrine(_player_id, _doctrine_card_id):
		pass

	func activate_doctrine(_player_id):
		pass
