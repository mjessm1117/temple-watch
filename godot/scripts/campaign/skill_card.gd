extends Button
## Shared ability tile. Full cards grow with their untrimmed name; compact cards
## keep promotion grids short and reserve extra detail for the owning screen.
const UI = preload("res://scripts/campaign/ui.gd")
var icon_path := ""
var ability_name := ""
var cost_text := ""
var is_active := true
var is_compact := false
var content: VBoxContainer
var name_label: Label
var cost_label: Label
var icon_rect: TextureRect
var _height_floor := 52.0

func _ready() -> void:
	if content == null: build()

func build() -> void:
	if content != null:
		remove_child(content)
		content.queue_free()
	UI.style_button(self)
	custom_minimum_size.x = maxf(custom_minimum_size.x, 52.0)
	custom_minimum_size.y = maxf(custom_minimum_size.y, 52.0)
	_height_floor = custom_minimum_size.y
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_PASS
	disabled = not is_active
	content = VBoxContainer.new()
	content.name = "CardContent"
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_theme_constant_override("separation", 0 if is_compact else 2)
	add_child(content)
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content.offset_left = 12 if is_compact else 6
	content.offset_right = -content.offset_left
	content.offset_top = 6
	content.offset_bottom = -6
	var heading: BoxContainer = HBoxContainer.new() if is_compact else VBoxContainer.new()
	heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heading.add_theme_constant_override("separation", 4)
	content.add_child(heading)
	icon_rect = TextureRect.new()
	icon_rect.name = "SkillIcon"
	var path := icon_path if ResourceLoader.exists(icon_path) else "res://assets/loadout/icons/sense.svg"
	icon_rect.texture = load(path) as Texture2D
	icon_rect.custom_minimum_size = Vector2(18, 18) if is_compact else Vector2(24, 24)
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not is_compact: icon_rect.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	heading.add_child(icon_rect)
	name_label = UI.label(ability_name, 14, UI.GOLD)
	name_label.name = "AbilityName"
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_label.custom_minimum_size.y = 20
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.autowrap_mode = TextServer.AUTOWRAP_OFF if is_compact else TextServer.AUTOWRAP_WORD_SMART
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS if is_compact else TextServer.OVERRUN_NO_TRIMMING
	name_label.clip_text = is_compact
	heading.add_child(name_label)
	cost_label = UI.label(cost_text, 14, UI.ACCENT)
	cost_label.name = "Cost"
	cost_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cost_label.autowrap_mode = TextServer.AUTOWRAP_OFF if is_compact else TextServer.AUTOWRAP_WORD_SMART
	cost_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS if is_compact else TextServer.OVERRUN_NO_TRIMMING
	cost_label.visible = cost_text != ""
	content.add_child(cost_label)
	content.minimum_size_changed.connect(_fit_content_height)
	_fit_content_height.call_deferred()

func _fit_content_height() -> void:
	if content == null: return
	custom_minimum_size.y = maxf(_height_floor, content.get_combined_minimum_size().y + 12.0)
