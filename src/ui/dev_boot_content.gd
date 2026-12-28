class_name UiDevBootContent
extends RefCounted
## Dev/test-only boot content switch for the RESET-31 slice UI preview.
## `--slice-proxy` loads the compiled dev reset alpha bundle + proxy fixture;
## default boot loads the live reset alpha content (same 65-card pool). No rules computation.

const SliceProxyScript = preload("res://src/sim/slice_proxy.gd")
const UiSetupView = preload("res://src/ui/setup_view.gd")


static func slice_proxy_requested(args: PackedStringArray = OS.get_cmdline_user_args()) -> bool:
	return SliceProxyScript.dev_ui_enabled(args)


static func content_for_args(args: PackedStringArray) -> Dictionary:
	if slice_proxy_requested(args):
		return SliceProxyScript.content()
	return UiSetupView.load_content()


static func seat_entry_for_selection(
	slice_proxy_mode: bool,
	content: Dictionary,
	display_name: String,
	faction_id: String,
	leader_id: String,
	doctrine_id: String
) -> Dictionary:
	if slice_proxy_mode:
		return SliceProxyScript.seat_entry(faction_id, display_name, leader_id, doctrine_id, content)
	return UiSetupView.seat_entry_for_selection(content, display_name, faction_id, leader_id, doctrine_id)
