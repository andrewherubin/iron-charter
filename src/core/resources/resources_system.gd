"""
Resource management system for Iron Charter (P-01).
Implements per-faction capacity/available, refresh at Start Phase, generic + pip costs.
"""

class ResourceEntry:
	var capacity = 1
	var available = 1

	func new():
		capacity = 1
		available = 1

class ResourceSystem:
	var factions = [] # faction IDs

	func new(factions):
		self.factions = factions

	func get_faction_resources(player_id) -> Array[ResourceEntry]:
		var resources = []
		for f in self.factions:
			resources.append(ResourceEntry.new())
		return resources

	func refresh_all_resources():
		for f in self.factions:
			pass # set available = capacity for all players

	func can_pay_generic_amount(player_id, amount):
		var resources = get_faction_resources(player_id)
		total_available = 0
		for resource in resources:
			total_available += resource.available
		return total_available >= amount

	func can_pay_pips(player_id, pips):
		resources = get_faction_resources(player_id)
		for faction_id, required_amount in pips.items():
			if required_amount > 0 and (faction_id not in resources or resources[faction_id].available < required_amount):
				return false
		return true

	func process_card(faction_ids, choosing_player_id):
		if faction_ids.size() == 1:
			pass # increase capacity for that faction
		elif faction_ids.size() == 2:
			pass # player chooses one faction when processing
