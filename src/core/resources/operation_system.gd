"""
Operation system for Iron Charter (P-09).
Implements setting face-down, trigger windows, optional/automatic resolution.
"""


class OperationSystem:
	var operations = {}  # Dictionary player_id -> Array[OperationState]

	func set_operation(player_id, operation_card):
		pass

	func resolve_operation(player_id, index):
		pass
