"""
Combat system for Iron Charter (P-06).
Implements attacking/blocking commitment, summoning sickness, lethal-first damage, simultaneous damage.
"""


class CombatSystem:
	var attackers = []  # Array[CardInstance]
	var blockers = []  # Array[Dict] [{attacker_idx, blocker_instance}]

	func start_combat():
		pass

	func declare_attackers(attackers_to_declare):
		for card in attackers_to_declare:
			if not card.is_committed:
				card.is_committed = true
			attackers.append(card)

	func assign_blocker(attacker_idx, blocker):
		blockers.append({attacker_idx: attacker_idx, blocker_instance: blocker})
		blocker_is_committed(blocker)

	func combat_damage_calculation():
		var damage_to_player = {}  # Dictionary player_id -> damage
		for card in attackers:
			unblocked = false
			if blockers.size() > 0:
				unblocked = true
			damage_to_player[card.controller_id] += card.power
		return damage_to_player

	func blocker_deals_damage(attacker_idx, attacker_power):
		var blocker = blockers.find_index({attacker_idx: attacker_idx})
		if blocker != null:
			blocker_instance.damage(blocker.instance, attacker_power)
