class_name DeterministicRng
extends RefCounted

## Engine-owned deterministic pseudo-random number generator.
##
## Algorithm: xoshiro128** with a 128-bit state seeded through SplitMix32.
## All arithmetic is explicitly 32-bit (masked to [0, 2^32 - 1]) so results do not
## depend on platform RNG implementation or 64-bit overflow behavior.
##
## Rules code must use this class (or an engine service built on it) for all
## randomness. Never use global `randi()`, `randf()`, `Array.shuffle()`, or time.

const MASK32: int = 0xFFFFFFFF
const TWO_POW_32: int = 0x100000000
const GOLDEN32: int = 0x9E3779B9

var _s0: int = 0
var _s1: int = 0
var _s2: int = 0
var _s3: int = 0


func _init(seed_value: int = 0) -> void:
	reseed(seed_value)


## Reset the generator from a signed 64-bit seed. Only the low 32 bits are used.
func reseed(seed_value: int) -> void:
	var state: int = seed_value & MASK32
	var words: Array[int] = []
	for _index: int in 4:
		state = (state + GOLDEN32) & MASK32
		words.append(_splitmix32(state))
	if words[0] == 0 and words[1] == 0 and words[2] == 0 and words[3] == 0:
		# xoshiro must never have an all-zero state.
		words = [0x9E3779B9, 0x243F6A88, 0xB7E15162, 0xDEADBEEF]
	_s0 = words[0]
	_s1 = words[1]
	_s2 = words[2]
	_s3 = words[3]


## Return the next unsigned 32-bit value as an int in [0, 2^32 - 1].
func next_u32() -> int:
	var result: int = _imul32(_rotl32(_imul32(_s1, 5), 7), 9)
	var t: int = (_s1 << 9) & MASK32
	_s2 = (_s2 ^ _s0) & MASK32
	_s3 = (_s3 ^ _s1) & MASK32
	_s1 = (_s1 ^ _s2) & MASK32
	_s0 = (_s0 ^ _s3) & MASK32
	_s2 = (_s2 ^ t) & MASK32
	_s3 = _rotl32(_s3, 11)
	return result


## Return a uniformly distributed integer in the inclusive range [min_value, max_value].
## Uses rejection sampling to avoid modulo bias.
func next_int(min_value: int, max_value: int) -> int:
	if min_value > max_value:
		push_error("DeterministicRng.next_int: min_value must be <= max_value")
		return min_value
	var span: int = max_value - min_value + 1
	if span <= 0 or span > TWO_POW_32:
		push_error("DeterministicRng.next_int: range must fit in 32 bits")
		return min_value
	var limit: int = TWO_POW_32 - (TWO_POW_32 % span)
	var value: int = next_u32()
	while value >= limit:
		value = next_u32()
	return min_value + (value % span)


## Return a float in [0.0, 1.0) using 32 bits of randomness.
func next_float() -> float:
	return float(next_u32()) / float(TWO_POW_32)


## Shuffle an array in place using Fisher-Yates and this generator.
func shuffle(items: Array) -> void:
	for index: int in range(items.size() - 1, 0, -1):
		var swap_index: int = next_int(0, index)
		var held: Variant = items[index]
		items[index] = items[swap_index]
		items[swap_index] = held


## Serialize the four 32-bit state words.
func get_state() -> Array[int]:
	return [_s0, _s1, _s2, _s3]


## Restore state previously returned by get_state(). Invalid state is rejected
## (returns false and leaves the current state unchanged); check the return value.
func set_state(state: Array) -> bool:
	if state.size() != 4:
		return false
	var words: Array[int] = []
	for value: Variant in state:
		if not (value is int):
			return false
		words.append(int(value) & MASK32)
	if words[0] == 0 and words[1] == 0 and words[2] == 0 and words[3] == 0:
		return false
	_s0 = words[0]
	_s1 = words[1]
	_s2 = words[2]
	_s3 = words[3]
	return true


## Return an independent copy positioned at the same point in the sequence.
## Typed as RefCounted because GDScript cannot resolve this script's own class_name
## before the project's global class cache exists; callers may cast to DeterministicRng.
func clone() -> RefCounted:
	var copy: RefCounted = (get_script() as GDScript).new()
	copy.call("set_state", get_state())
	return copy


func _splitmix32(value: int) -> int:
	var z: int = value & MASK32
	z = _imul32(z ^ (z >> 16), 0x85EBCA6B)
	z = _imul32(z ^ (z >> 13), 0xC2B2AE35)
	return (z ^ (z >> 16)) & MASK32


func _rotl32(value: int, shift: int) -> int:
	if shift == 0:
		return value & MASK32
	return ((value << shift) | (value >> (32 - shift))) & MASK32


## 32-bit wrapping multiplication using 16-bit partial products.
## Avoids relying on 64-bit overflow semantics.
func _imul32(a: int, b: int) -> int:
	var left: int = a & MASK32
	var right: int = b & MASK32
	var left_low: int = left & 0xFFFF
	var left_high: int = (left >> 16) & 0xFFFF
	var right_low: int = right & 0xFFFF
	var right_high: int = (right >> 16) & 0xFFFF
	var low_product: int = left_low * right_low
	var cross: int = ((left_high * right_low) + (left_low * right_high)) & 0xFFFF
	return (low_product + (cross << 16)) & MASK32
