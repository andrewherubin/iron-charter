"""
Leader system for Iron Charter (P-07).
Implements redeployment tax, combat as unit, destruction not automatic loss.
"""


class LeaderSystem:
	var players = []  # Array[Player]
	var leaders_on_battlefield = {}  # Dictionary player_id -> CardInstance

	func deploy_leader(_player_id, _leader_card):
		pass  # check cost including tax, move to battlefield

	func increase_deployment_tax(_player_id, _amount):
		pass  # adds generic tax for rest of game

	func leader_on_battlefield_destroyed(player_id, card):
		card.zone = CardZone.LEADER_ZONE
		increase_deployment_tax(player_id, 2)
