extends "res://tests/framework/test_case.gd"

const Rng = preload("res://src/core/rng.gd")

const SEED_0_VECTOR: Array[int] = [
	3809008728, 1133695204, 53579671, 2891528803, 139681546, 2203266335, 104831812, 1587294886
]
const SEED_1_VECTOR: Array[int] = [
	2442144158, 3238099751, 3819917871, 2104621829, 2021136066, 4223536128, 1515984730, 2298887649
]
const SEED_123456789_VECTOR: Array[int] = [
	4284103975, 1001954530, 2701803082, 2658065534, 3104308804, 4033197306, 2121505443, 3804340767
]
const SEED_MAX_U32_VECTOR: Array[int] = [
	835879718, 1921286648, 2356205009, 1885780724, 980451116, 1053911718, 3677392737, 2464361898
]


func test_reference_vectors_for_core_seeds() -> void:
	assert_eq(_first_words(0, 8), SEED_0_VECTOR, "seed 0")
	assert_eq(_first_words(1, 8), SEED_1_VECTOR, "seed 1")
	assert_eq(_first_words(123456789, 8), SEED_123456789_VECTOR, "seed 123456789")
	assert_eq(_first_words(4294967295, 8), SEED_MAX_U32_VECTOR, "seed 4294967295")


func test_negative_seed_uses_low_32_bits() -> void:
	assert_eq(_first_words(-1, 8), _first_words(4294967295, 8))
	assert_eq(_first_words(-1, 8), SEED_MAX_U32_VECTOR)


func test_reseed_reproduces_sequence() -> void:
	var rng: Rng = Rng.new(99)
	var first: Array[int] = _next_words(rng, 6)
	rng.next_u32()
	rng.reseed(99)
	assert_eq(_next_words(rng, 6), first)


func test_different_seeds_produce_different_sequences() -> void:
	var first: Array[int] = _first_words(10, 4)
	var second: Array[int] = _first_words(11, 4)
	assert_ne(first, second)


func test_values_stay_in_unsigned_32_bit_range() -> void:
	var rng: Rng = Rng.new(2026)
	for _index: int in 200:
		var value: int = rng.next_u32()
		assert_greater_equal(value, 0)
		assert_less_equal(value, 4294967295)


func test_next_int_reference_vector_and_bounds() -> void:
	var rng: Rng = Rng.new(42)
	var expected: Array[int] = [1, 2, 3, 1, 1, 1, 5, 5, 1, 3]
	var actual: Array[int] = []
	for _index: int in expected.size():
		actual.append(rng.next_int(1, 6))
	assert_eq(actual, expected)

	for bounds: Array in [
		[-3, 3], [0, 0], [-100, -50], [5, 5], [-2147483648, 2147483647], [0, 4294967295]
	]:
		for _index: int in 20:
			var value: int = rng.next_int(bounds[0], bounds[1])
			assert_greater_equal(value, bounds[0])
			assert_less_equal(value, bounds[1])


func test_next_int_same_seed_same_values() -> void:
	var first: Rng = Rng.new(77)
	var second: Rng = Rng.new(77)
	for _index: int in 50:
		assert_eq(first.next_int(-1000, 1000), second.next_int(-1000, 1000))


func test_next_float_range_and_relation_to_u32() -> void:
	var rng: Rng = Rng.new(314159)
	var reference: Rng = Rng.new(314159)
	for _index: int in 100:
		var value: float = rng.next_float()
		var expected: float = float(reference.next_u32()) / 4294967296.0
		assert_greater_equal(value, 0.0)
		assert_less(value, 1.0)
		assert_eq(value, expected)


func test_shuffle_reference_vectors() -> void:
	var digits: Array = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9]
	Rng.new(42).shuffle(digits)
	assert_eq(digits, [3, 6, 8, 7, 5, 0, 9, 2, 1, 4])

	var letters: Array = "abcdefghijklmnopqrstuvwxyz".split("")
	Rng.new(123).shuffle(letters)
	assert_eq("".join(letters), "jvashbcglowrumdtxqpeiyznkf")


func test_shuffle_is_deterministic_permutation() -> void:
	var first: Array = []
	var second: Array = []
	for index: int in 100:
		first.append(index)
		second.append(index)
	Rng.new(555).shuffle(first)
	Rng.new(555).shuffle(second)
	assert_eq(first, second)
	assert_eq(first.size(), 100)
	for index: int in 100:
		assert_has(first, index)
	for index: int in 100:
		# A permutation contains each value from 0..99 exactly once.
		assert_eq(first.count(index), 1)


func test_shuffle_handles_empty_and_single_item() -> void:
	var empty: Array = []
	Rng.new(1).shuffle(empty)
	assert_eq(empty, [])

	var single: Array = ["only"]
	Rng.new(1).shuffle(single)
	assert_eq(single, ["only"])


func test_state_round_trip_and_clone() -> void:
	var rng: Rng = Rng.new(7)
	for _index: int in 5:
		rng.next_u32()
	assert_eq(rng.get_state(), [0x2B76265A, 0xD08DEBCB, 0x4814D8FB, 0x1AD4662E])

	var clone = rng.clone()
	assert_eq(clone.next_u32(), 2033801169)
	assert_eq(rng.next_u32(), 2033801169)

	var restored: Rng = Rng.new(0)
	assert_true(restored.set_state([0x2B76265A, 0xD08DEBCB, 0x4814D8FB, 0x1AD4662E]))
	assert_eq(restored.next_u32(), 2033801169)

	# Clone independence: advancing one must not advance the other.
	var original_next: int = rng.next_u32()
	var clone_after_extra_advance: int = clone.next_u32()
	assert_eq(original_next, clone_after_extra_advance)


func test_set_state_rejects_invalid_states() -> void:
	var rng: Rng = Rng.new(55)
	var before: Array[int] = rng.get_state()
	assert_false(rng.set_state([1, 2, 3]))
	assert_false(rng.set_state([1, 2, 3, "four"]))
	assert_false(rng.set_state([0, 0, 0, 0]))
	assert_eq(rng.get_state(), before)


func test_zero_seed_produces_usable_sequence() -> void:
	# The SplitMix32 seeding path should never leave an all-zero xoshiro state.
	var rng: Rng = Rng.new(0)
	var seen: Dictionary = {}
	for _index: int in 20:
		seen[rng.next_u32()] = true
	assert_greater(seen.size(), 1)


func _first_words(seed_value: int, count: int) -> Array[int]:
	return _next_words(Rng.new(seed_value), count)


func _next_words(rng: Rng, count: int) -> Array[int]:
	var values: Array[int] = []
	for _index: int in count:
		values.append(rng.next_u32())
	return values
