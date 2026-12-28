class_name ResolutionFrame
extends RefCounted
## Plain-data continuation frames for resumable AST/decision resolution (RESET-15).
##
## Frames live in GameState.resolution_frames as JSON-safe dictionaries (no
## closures/callables) so mid-decision state can be cloned, serialized, hashed,
## and resumed deterministically. Frames are internal and never projected into
## PlayerView.

const KIND_EFFECT_LIST := "effect_list"
const KIND_TRIGGER_ORDER := "trigger_order"


static func effect_list_frame(
	seat: int, effects: Array, source: Dictionary, context: Dictionary, targets: Array = []
) -> Dictionary:
	return {
		"frame_kind": KIND_EFFECT_LIST,
		"seat": seat,
		"effects": _copy_plain(effects),
		"index": 0,
		"source": _copy_plain(source),
		"context": _copy_plain(context),
		"targets": _copy_plain(targets),
		"awaiting": {},
	}


static func trigger_order_frame(seat: int, candidates: Array) -> Dictionary:
	return {
		"frame_kind": KIND_TRIGGER_ORDER,
		"seat": seat,
		"candidates": _copy_plain(candidates),
		"awaiting": {},
	}


static func top(state: GameState) -> Dictionary:
	if state == null or state.resolution_frames.is_empty():
		return {}
	var raw = state.resolution_frames[state.resolution_frames.size() - 1]
	return raw if raw is Dictionary else {}


static func size(state: GameState) -> int:
	return state.resolution_frames.size() if state != null else 0


static func push(state: GameState, frame: Dictionary) -> void:
	if state != null:
		state.resolution_frames.append(frame)


static func pop(state: GameState) -> Dictionary:
	if state == null or state.resolution_frames.is_empty():
		return {}
	var raw = state.resolution_frames.pop_back()
	return raw if raw is Dictionary else {}


static func clear(state: GameState) -> void:
	if state != null:
		state.resolution_frames.clear()


static func is_effect_list(frame: Dictionary) -> bool:
	return not frame.is_empty() and str(frame.get("frame_kind", "")) == KIND_EFFECT_LIST


static func is_trigger_order(frame: Dictionary) -> bool:
	return not frame.is_empty() and str(frame.get("frame_kind", "")) == KIND_TRIGGER_ORDER


static func _copy_plain(value: Variant) -> Variant:
	if value is Dictionary:
		var dict_value: Dictionary = value
		var result: Dictionary = {}
		for key in dict_value.keys():
			result[key] = _copy_plain(dict_value[key])
		return result
	if value is Array:
		var result_array: Array = []
		for item in value:
			result_array.append(_copy_plain(item))
		return result_array
	return value
