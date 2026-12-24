"""
Elimination and victory checking for Iron Charter (P-10).
Implements elimination at resolution checkpoint, empty deck penalty, draw-from-empty.
"""


class EliminationVictory:
	var players = []  # Array[Player]
	var is_check_done = false

	func check_elimination_and_victory(players_to_check):
		is_check_done = true
		for player in players_to_check:
			if not player.is_alive:
				continue
			# Check empty deck
			if player.deck_size <= 0 and player.must_draw_card():
				player.state = PlayerState.ELIMINATED
