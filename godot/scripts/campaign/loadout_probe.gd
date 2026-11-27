extends RefCounted
## Browser inspection data for the current loadout screen.
const Details = preload("res://scripts/campaign/loadout_details.gd")
const Phone = preload("res://scripts/phone_layout.gd")

static func rect(host: Control, control: Control) -> Array:
	var rect := control.get_global_rect()
	var origin := host.get_global_rect().position
	return [rect.position.x - origin.x, rect.position.y - origin.y, rect.size.x, rect.size.y]

static func publish(host) -> void:
	var buttons: Array = []
	for node in host.find_children("*", "Button", true, false):
		var button := node as Button
		if not button.is_visible_in_tree(): continue
		buttons.append({"name": button.name, "text": button.text, "rect": rect(host, button), "enabled": not button.disabled})
	var kit: Array = []
	if host.focus_index >= 0 and host.focus_index < host.selected.size(): kit = Details.kit_lines(host.flow.session().soldier(str(host.selected[host.focus_index])))
	var roster_names: Array = []
	for soldier in host.flow.session().state.roster: roster_names.append({"id": str(soldier.id), "name": str(soldier.n)})
	var drawer_scroll: ScrollContainer = host.inventory_scroll if host.focus_index >= 0 and is_instance_valid(host.inventory_scroll) else null
	if drawer_scroll == null and host.focus_index >= 0 and host.drawer.visible and is_instance_valid(host.drawer_content):
		for child in host.drawer_content.get_children():
			if child is ScrollContainer:
				drawer_scroll = child
				break
	var data := {"size": [host.size.x, host.size.y], "origin": [host.get_global_rect().position.x, host.get_global_rect().position.y],
		"safe": [Phone.safe_margins(host.size).x, Phone.safe_margins(host.size).y, Phone.safe_margins(host.size).z, Phone.safe_margins(host.size).w],
		"selected": host.selected.duplicate(), "roster": roster_names, "focus": host.focus_index, "tab": host.drawer_tab, "skills": host.armory_skills,
		"credits": int(host.flow.session().state.res.credits), "kit": kit,
		"footer": rect(host, host.footer), "deploy": rect(host, host.deploy), "drawer": rect(host, host.drawer),
		"footerLocal": [host.footer.position.x, host.footer.position.y, host.footer.size.x, host.footer.size.y],
		"deployLocal": [host.footer.position.x + host.deploy.position.x, host.footer.position.y + host.deploy.position.y, host.deploy.size.x, host.deploy.size.y],
		"reviewBar": rect(host, host.review_bar) if host.review_bar.visible else [],
		"rosterScroll": rect(host, host.card_scroll), "drawerScroll": rect(host, drawer_scroll) if drawer_scroll != null else [],
		"rosterOffset": host.card_scroll.scroll_horizontal, "gearOffset": drawer_scroll.scroll_vertical if drawer_scroll != null else 0,
		"buttons": buttons}
	JavaScriptBridge.eval("window.tw_loadout_data = " + JSON.stringify(data))
