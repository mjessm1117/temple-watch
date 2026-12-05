extends RefCounted
## Keeps the existing offer/rules model while presenting a bounded workspace.
const S = preload("res://scripts/campaign/loadout_style.gd")

static func attach(a) -> void:
	for child in a.get_children(): child.hide()
	a.add_theme_constant_override("separation", 0)
	a.fixed_panel = preload("res://scripts/campaign/loadout_inline_gear.gd").new()
	a.add_child(a.fixed_panel)
	a.fixed_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	a.fixed_panel.setup(a)
	filter(a)

static func filter(a) -> void:
	for child in a.get_children(): child.hide()
	a.fixed_panel.visible = not a.skill_view
	if a.skill_view:
		a.picker.show()
		for child in a.picker.get_children(): child.hide()
		var tree = a.picker.get_node_or_null("SkillTree")
		if tree == null:
			a._build_skills(); tree = a.picker.get_node("SkillTree")
		tree.show()
		a.picker.size_flags_vertical = Control.SIZE_EXPAND_FILL
		tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	else:
		a.fixed_panel.refresh()
	layout(a)

static func layout(a) -> void:
	if not is_instance_valid(a.fixed_panel): return
	a.fixed_panel.position = Vector2.ZERO; a.fixed_panel.size = a.size
	if a.skill_view:
		a.picker.position = Vector2.ZERO; a.picker.size = a.size
		var tree = a.picker.get_node_or_null("SkillTree")
		if tree != null:
			tree.position = Vector2.ZERO; tree.size = a.size
			if is_instance_valid(tree.fixed_pages):
				tree.fixed_pages.position = Vector2.ZERO; tree.fixed_pages.size = a.size
				tree.fixed_pages._layout()
