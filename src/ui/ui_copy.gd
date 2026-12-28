class_name UiCopy
extends RefCounted
## Player-facing static UI copy, pile labels, confirmations, and help content (no rules).


## Returns confirmation modal copy for destructive UI actions, or {} when no
## confirmation is needed. Pure UI helper so the flow is unit-testable.
static func confirm_prompt(kind: String) -> Dictionary:
	if kind == "concede":
		return {
			"title": "CONCEDE MATCH",
			"message": "Concede this match? The game ends immediately and your opponent wins.",
			"confirm_label": "Concede Match",
			"danger": true,
		}
	if kind == "quit":
		return {
			"title": "QUIT IRON CHARTER",
			"message": "Quit the game? The current match will be lost.",
			"confirm_label": "Quit Game",
			"danger": true,
		}
	return {}


## Friendly payment text, e.g. "2 Industry + 1 Military" or "Free".
static func friendly_payment(payment: Dictionary) -> String:
	var order := ["industry", "military", "commerce", "government", "underworld", "generic"]
	var parts: Array[String] = []
	for faction_id in order:
		var amount := int(payment.get(faction_id, 0))
		if amount > 0:
			parts.append("%d %s" % [amount, faction_id.capitalize()])
	if parts.is_empty():
		return "Free"
	return " + ".join(parts)


## Minimum scroll height for modal bodies. Confirmation dialogs must keep enough
## height for their message and action buttons to remain visible.
static func modal_body_min_height(kind: String) -> float:
	if kind == "confirm":
		return 132.0
	if kind == "pile" or kind == "info":
		return 210.0
	return 300.0


## Short explanation shown when a player clicks a card/Doctrine that has no
## legal actions right now, so clicks always produce feedback.
static func inspect_note(view: Dictionary, human_seat: int) -> String:
	if view.is_empty():
		return ""
	if bool(view.get("game_over", false)):
		return "Match complete."
	var raw_decisions = view.get("pending_decisions", [])
	if raw_decisions is Array and not (raw_decisions as Array).is_empty():
		return "Resolve the current decision prompt first."
	var raw_pending = view.get("pending_decision", {})
	if raw_pending is Dictionary and not (raw_pending as Dictionary).is_empty():
		return "Resolve the current decision prompt first."
	if int(view.get("active_seat", -1)) != human_seat:
		return "Wait for your turn."
	return "No legal actions for this card right now."


static func pile_title(zone_name: String) -> String:
	var names := {
		"graveyard": "GRAVEYARD",
		"processing_zone": "PROCESSED",
		"exile": "EXILE",
		"deck": "DECK",
		"hand": "HAND",
	}
	return str(names.get(zone_name, zone_name.to_upper()))


## Compact label for narrow support-rail pile tiles (full title stays in tooltips/modals).
static func pile_short_title(zone_name: String) -> String:
	var names := {
		"graveyard": "GRAVE",
		"processing_zone": "PROCESS",
		"exile": "EXILE",
		"deck": "DECK",
		"hand": "HAND",
	}
	return str(names.get(zone_name, zone_name.to_upper()))


static func pile_description(zone_name: String) -> String:
	var descriptions := {
		"graveyard": "Destroyed, discarded, and spent cards. Public to all players.",
		"processing_zone": "Face-up Unit cards processed into resources. Public to all players.",
		"exile": "Face-up exiled cards. Public to all players; exiled cards are not in the Graveyard.",
		"deck": "Face-down draw pile. Card order is hidden.",
		"hand": "Cards currently held.",
	}
	return str(descriptions.get(zone_name, "Public card pile."))


## Concise in-game help content shown by the top-bar Help modal.
static func help_sections() -> Array[Dictionary]:
	return [
		{
			"title": "GOAL",
			"lines":
			[
				(
					"Reduce your opponent to 0 life (24 life in live reset formats). "
					+ "Each turn moves through Start, Draw, Development, Combat, Post-Combat Development, and End."
				),
			],
		},
		{
			"title": "PLAYING CARDS",
			"lines":
			[
				(
					"Drag cards from your hand to the matching section: Units, Infrastructure, "
					+ "Operations, or Leader to deploy your Leader."
				),
				(
					"Click a card or Doctrine to act: outside combat staging, a single available action "
					+ "runs immediately, multiple choices open a menu, and cards with no action open their details."
				),
				(
					"When more than one resource type could pay a generic cost, a payment prompt "
					+ "lets you choose which resources to spend, including generic capacity (GEN)."
				),
				"Drop any card or Doctrine on DROP TO PLAY to let the game pick the first legal action.",
				(
					"Doctrines are persistent policies: passive abilities resolve automatically; only a Doctrine "
					+ "with an activated ability can be activated during your Development Phase."
				),
				(
					"Only Unit cards can be processed into resources: drop a Unit on Resources, "
					+ "or on a colored resource chip to choose its faction."
				),
			],
		},
		{
			"title": "READING THE BOARD",
			"lines":
			[
				(
					"Resource chips show per-turn available/capacity mana (for example IND 2/2 or GEN 1/1); "
					+ "they refresh at the start of that player's turn and unspent mana does not carry over. "
					+ "A dim chip has no resources left this turn."
				),
				(
					"GEN is generic capacity: it pays generic costs only and never colored pips. "
					+ "Colored faction resources pay their own colored pips and can also pay generic costs. "
					+ "Command and Leverage are not resource chips: they are banked on the player's banner."
				),
				(
					"Each player banner has a BANKED cluster with persistent Leverage (cap 6) and Command "
					+ "(cap 5) slots, shown even at 0. Banked currencies are pooled on that player's banner, "
					+ "persist across turns, and are not per-turn faction resources; gains and spends flash on the slot."
				),
				"Cards glow green when they have a legal action now. Hover any card to expand its full rules text.",
				"A deployed Leader moves from the Leader section into Units. Ready units show a READY badge.",
				(
					"Click the Graveyard, Exile, Processed, Deck, or Hand pile to inspect its cards. "
					+ "Graveyard, Exile, and Processed tiles show the actual top cards; "
					+ "exiled cards are public to both players and stay face-up in Exile."
				),
				(
					"When an effect targets a card in a Graveyard, Exile, or Processed pile, "
					+ "click that pile and use Select Target on the card, or drag the effect onto the pile."
				),
			],
		},
		{
			"title": "COMBAT",
			"lines":
			[
				(
					"In Combat, drag or click a ready unit to stage an attack on the opponent's LIFE bar, "
					+ "then click Confirm Attack. All attackers are declared together in one attack declaration. "
					+ "Click a staged unit again or Clear to reset staging."
				),
				(
					"When blocking, drag or click a ready unit onto an attacking enemy to stage a block, "
					+ "then click Confirm Blocks. Click a staged unit again or Clear to change it, or click Skip Blocks. "
					+ "Every defending player submits all of their blocks simultaneously; other defenders' "
					+ "choices stay hidden until all defenders have submitted, then all blocks are revealed together."
				),
				"Combat choices never submit on click or drag alone; they wait for Confirm Attack or Confirm Blocks.",
				(
					"If an attacker is blocked by several units, Resolve Combat opens a blocker-order prompt "
					+ "so you can choose which blocker takes damage first."
				),
			],
		},
		{
			"title": "PHASES & SAFETY",
			"lines":
			[
				(
					"Development and Post-Combat Development both allow deploying, processing (once per turn total), "
					+ "setting Operations, playing Directives, and activating development-timed abilities. "
					+ "Combat is followed by Post-Combat Development before End."
				),
				"When you have no action other than ending the phase, the game advances automatically after a short pause.",
				(
					"Click the center-bar button to end a phase early or resolve a prompt. "
					+ "Pending trigger decisions open a dialog that you can minimize "
					+ "(or press Esc) to inspect the board; it stays pending until answered."
				),
				(
					"When you have two or more simultaneous triggers, the order dialog "
					+ "lets you choose which trigger resolves next."
				),
				(
					"Press Esc to close an open dialog or cancel Match Setup. "
					+ "Concede Match and quitting a live match ask for confirmation."
				),
			],
		},
		{
			"title": "PLAYER COUNTERS (RESET)",
			"lines":
			[
				(
					"Debt (cap 2): at the start of your turn, auto-pay 1 available primary resource per Debt; "
					+ "each unpaid Debt costs 1 life (lose_life, not damage). All Debt clears after collection. "
					+ "Unpaid Debt is shown as a projected next-start life-loss warning."
				),
				(
					"Ward: absorbs damage to you 1-for-1 before life is lost; expires at the start of your "
					+ "next turn. Ward never stops lose_life or protects units."
				),
				(
					"Command (cap 5, Military) and Leverage (cap 6, Underworld) are banked player currencies "
					+ "pooled on that player's banner in the persistent BANKED slots (shown even at 0). "
					+ "They are gained by cards and spent as costs, persist across turns, and are NOT "
					+ "per-turn faction resources; resource chips are per-turn mana that refreshes each turn."
				),
				(
					"The second player gets initiative: +1 temporary primary capacity and +1 available for "
					+ "their first two turns (format configurable). The initiative indicator appears in the center bar."
				),
			],
		},
		{
			"title": "RESET MECHANICS & KEYWORDS",
			"lines":
			[
				(
					"Exert: commit a ready, non-summoning-sick friendly unit as a cost; pinned units may still exert. "
					+ "Pinned units cannot attack or block, can still be targeted and use abilities, and clear at "
					+ "their controller's next Start."
				),
				(
					"+1/+1 counters add +1 power and +1 toughness per counter and leave with the card when it "
					+ "changes zone. Citizen tokens are 1/1 vanilla; Conscript tokens are 1/1 with Cannot block "
					+ "and Must attack if able."
				),
				(
					"Breakthrough N: while blocked, up to N excess combat damage beyond lethal for its blockers "
					+ "is dealt to the defending player (Ward absorbs it). Vigil N: when this unit blocks, the "
					+ "blocked attacker gets -N power until end of turn."
				),
				(
					"Launch keywords: Muster, Assess, Warrant, Command, Vigil, Breakthrough, Mobilize, Assemble, "
					+ "Refit, Collect, Buyout, Extort, Fallback. Hover cards and details for keyword reminder text."
				),
			],
		},
	]
